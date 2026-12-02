import Foundation
import CoreBluetooth
import Observation
import UIKit

/// 硕方（SUPVAN）T50 Pro / T50 系列原生 CoreBluetooth BLE 直连驱动。
///
/// 协议与特征探测完全对齐 `supvan-katasymbol-printer-web-ui`（`ble.ts` / `t5080-bt.ts`）
/// 与 `labelibre`（`ble.py`）：
/// - 广播包不含 Service UUID，需全扫描后按名称前缀（T0 / T5 / T8 / Supvan）过滤，也支持显示全部蓝牙设备；
/// - 自动依次匹配 5 组硕方 GATT 服务（优先 `0000e0ff-...` + `FFE9`/`FFE1`）；
/// - 128 字节分片写 + 10ms 节流；指令等待回包，512 字节图像数据帧不等待逐帧 ack。
@MainActor
@Observable
final class SupvanBLEPrinter: NSObject {

    struct DiscoveredDevice: Identifiable, Equatable {
        let id: UUID
        let name: String
        let rssi: Int
        let looksLikeSupvan: Bool
    }

    enum ConnectionState: Equatable {
        case idle
        case scanning
        case connecting(String)
        case connected(String)
        case printing(String)
        case failed(String)

        var isConnected: Bool {
            if case .connected = self { return true }
            if case .printing = self { return true }
            return false
        }

        var isBusy: Bool {
            if case .connecting = self { return true }
            if case .printing = self { return true }
            return false
        }

        var title: String {
            switch self {
            case .idle: return "未连接打印机"
            case .scanning: return "正在搜索附近蓝牙…"
            case .connecting(let n): return "正在连接 \(n)…"
            case .connected(let n): return "已连接 \(n)"
            case .printing(let step): return step
            case .failed(let msg): return msg
            }
        }
    }

    enum PrinterError: LocalizedError {
        case bluetoothUnavailable(String)
        case notConnected
        case serviceNotFound
        case timeout(String)
        case deviceError(String)
        case rasterFailed

        var errorDescription: String? {
            switch self {
            case .bluetoothUnavailable(let m): return m
            case .notConnected: return "请先连接硕方打印机"
            case .serviceNotFound: return "未找到硕方打印服务（请确认未选错蓝牙设备，且官方 App 未在后台占用）"
            case .timeout(let m): return m
            case .deviceError(let m): return m
            case .rasterFailed: return "标签点阵转换失败"
            }
        }
    }

    // 5 组硕方已知 GATT 服务（按 T50/T80 优先级排序）
    private struct ServiceSpec {
        let service: CBUUID
        let write: CBUUID
        let notify: CBUUID
        let notifyAlt: CBUUID?
    }

    private static let knownServices: [ServiceSpec] = [
        ServiceSpec(service: CBUUID(string: "0000e0ff-3c17-d293-8e48-14fe2e4da212"),
                    write: CBUUID(string: "0000ffe9-0000-1000-8000-00805f9b34fb"),
                    notify: CBUUID(string: "0000ffe1-0000-1000-8000-00805f9b34fb"),
                    notifyAlt: CBUUID(string: "0000ffea-0000-1000-8000-00805f9b34fb")),
        ServiceSpec(service: CBUUID(string: "0000a002-0000-1000-8000-00805f9b34fb"),
                    write: CBUUID(string: "0000c302-0000-1000-8000-00805f9b34fb"),
                    notify: CBUUID(string: "0000c305-0000-1000-8000-00805f9b34fb"),
                    notifyAlt: nil),
        ServiceSpec(service: CBUUID(string: "0000ff00-0000-1000-8000-00805f9b34fb"),
                    write: CBUUID(string: "0000ff02-0000-1000-8000-00805f9b34fb"),
                    notify: CBUUID(string: "0000ff01-0000-1000-8000-00805f9b34fb"),
                    notifyAlt: nil),
        ServiceSpec(service: CBUUID(string: "000018f0-0000-1000-8000-00805f9b34fb"),
                    write: CBUUID(string: "00002af1-0000-1000-8000-00805f9b34fb"),
                    notify: CBUUID(string: "00002af0-0000-1000-8000-00805f9b34fb"),
                    notifyAlt: nil),
        ServiceSpec(service: CBUUID(string: "0000fee7-0000-1000-8000-00805f9b34fb"),
                    write: CBUUID(string: "0000fec1-0000-1000-8000-00805f9b34fb"),
                    notify: CBUUID(string: "0000fec1-0000-1000-8000-00805f9b34fb"),
                    notifyAlt: nil),
    ]

    private static let maxWriteChunk = 128

    static let shared = SupvanBLEPrinter()

    private(set) var state: ConnectionState = .idle
    private(set) var discovered: [DiscoveredDevice] = []
    private(set) var lastStatus: SupvanProtocol.Status?
    private(set) var lastMedia: SupvanProtocol.MediaInfo?
    private(set) var debugLines: [String] = []
    var showAllDevices = false

    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var activePeripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var notifyChar: CBCharacteristic?
    private var useWriteWithoutResponse = false
    private var pendingScan = false

    // 接收缓冲与异步等待器
    private var rxBuffer = Data()
    private var connectContinuation: CheckedContinuation<Void, Error>?
    private var writeContinuation: CheckedContinuation<Void, Error>?
    private var cmdWaiter: (cmd: UInt8, cont: CheckedContinuation<Data, Error>)?

    override init() {
        super.init()
    }

    var visibleDevices: [DiscoveredDevice] {
        let list = showAllDevices ? discovered : discovered.filter(\.looksLikeSupvan)
        return list.sorted {
            if $0.looksLikeSupvan != $1.looksLikeSupvan { return $0.looksLikeSupvan }
            return $0.rssi > $1.rssi
        }
    }

    // MARK: - 扫描与连接

    func startScan() {
        ensureCentral()
        discovered.removeAll()
        peripherals.removeAll()
        guard let central else { return }

        if central.state == .poweredOn {
            beginScanNow(central)
        } else if central.state == .unknown || central.state == .resetting {
            pendingScan = true
            state = .scanning
            log("等待蓝牙初始化…")
        } else {
            state = .failed(bluetoothStateHint(central.state))
        }
    }

    func stopScan() {
        pendingScan = false
        central?.stopScan()
        if case .scanning = state { state = .idle }
    }

    func connect(deviceID: UUID) async throws {
        guard let peripheral = peripherals[deviceID], let central else {
            throw PrinterError.notConnected
        }
        stopScan()
        let name = peripheral.name ?? "硕方打印机"
        state = .connecting(name)
        log("开始连接 \(name)")

        rxBuffer.removeAll()
        writeChar = nil
        notifyChar = nil
        activePeripheral = peripheral
        peripheral.delegate = self

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            connectContinuation = cont
            central.connect(peripheral, options: nil)
        }

        // 握手查询状态与耗材（最多重试 4 次等待链路稳定）
        var status: SupvanProtocol.Status?
        for attempt in 1...4 {
            do {
                let reply = try await sendCommand(.inquirySta, timeout: 2.0)
                if let parsed = SupvanProtocol.Status.parse(reply) {
                    status = parsed
                    break
                }
            } catch {
                log("握手重试 \(attempt)/4: \(error.localizedDescription)")
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
        lastStatus = status
        if let mediaReply = try? await sendCommand(.returnMat, timeout: 3.0) {
            lastMedia = SupvanProtocol.MediaInfo.parse(mediaReply)
            if let m = lastMedia {
                log("纸张信息: \(m.widthMm)×\(m.lengthMm)mm 间隙\(m.gapMm)mm \(m.isThirdPartyOrBlank ? "(无芯片/第三方纸)" : "(原装RFID)")")
            }
        }
        state = .connected(name)
        log("就绪：\(name)")
    }

    func disconnect() {
        if let p = activePeripheral {
            central?.cancelPeripheralConnection(p)
        }
        cleanupConnection()
        state = .idle
        log("已断开蓝牙连接")
    }

    // MARK: - 完整蓝牙打印流程（T50 Pro）

    func printSticker(image: UIImage,
                      widthMm: Int,
                      lengthMm: Int,
                      density: Int = 8,
                      paperType: SupvanProtocol.PaperType = .gap,
                      ignoreNoChip: Bool = true,
                      mirror: Bool = true,
                      offsetXmm: Double = 0,
                      offsetYmm: Double = 0) async throws {
        guard activePeripheral != nil, writeChar != nil else {
            throw PrinterError.notConnected
        }
        let printerName = activePeripheral?.name ?? "硕方打印机"

        state = .printing("正在生成 203 DPI 黑白点阵…")
        guard let lines = SupvanProtocol.rasterize(image: image,
                                                   widthMm: widthMm,
                                                   lengthMm: lengthMm,
                                                   headDots: SupvanProtocol.t50HeadDots,
                                                   mirror: mirror,
                                                   offsetXmm: offsetXmm,
                                                   offsetYmm: offsetYmm) else {
            state = .connected(printerName)
            throw PrinterError.rasterFailed
        }

        let buffers = SupvanProtocol.buildPrintBuffers(lines: lines,
                                                       bytesPerLine: SupvanProtocol.t50BytesPerLine,
                                                       density: density,
                                                       paperType: paperType,
                                                       printEnd: true)
        let job = SupvanProtocol.packJob(buffers: buffers, maxGroup: 4)
        let totalCompressed = job.chunks.reduce(0) { $0 + $1.count }
        log("点阵打包完成：\(widthMm)×\(lengthMm)mm（偏移 X:\(String(format: "%.1f", offsetXmm))mm Y:\(String(format: "%.1f", offsetYmm))mm），\(job.bufferCount) 缓冲 → \(job.chunks.count) 块 LZMA（共 \(totalCompressed) B）")

        do {
            // 1. CHECK_DEVICE + 等待就绪
            state = .printing("检查打印机状态…")
            _ = try await sendCommand(.checkDevice, timeout: 4.0)
            var status = try await pollStatus(attempts: 40, intervalMs: 100, ignoreNoChip: ignoreNoChip) { s in
                !s.busy && !s.printing
            }
            lastStatus = status

            // 2. START_PRINT(0) + 等待进入打印态
            state = .printing("启动打印任务…")
            _ = try await sendCommand(.startPrint, a: 0, b: 0, timeout: 4.0)
            status = try await pollStatus(attempts: 50, intervalMs: 100, ignoreNoChip: ignoreNoChip) { s in
                s.printing
            }
            lastStatus = status

            // 3. 逐块发送 LZMA 数据
            for (idx, chunk) in job.chunks.enumerated() {
                state = .printing("正在传输数据 \(idx + 1)/\(job.chunks.count)…")
                _ = try await pollStatus(attempts: 250, intervalMs: 20, ignoreNoChip: ignoreNoChip) { s in
                    !s.bufferFull
                }

                let frames = SupvanProtocol.dataFrames(for: chunk)
                _ = try await sendCommand(.nextFrmBulk,
                                          a: UInt16(SupvanProtocol.dataFrameSize),
                                          b: UInt16(frames.count),
                                          timeout: 4.0)
                for fr in frames {
                    try await writeBytes(fr)
                }
                try await Task.sleep(nanoseconds: 20_000_000)

                // BUF_FULL 偶尔在尾块无回包，记录后继续轮询完成态
                do {
                    _ = try await sendCommand(.bufFull, a: UInt16(chunk.count), b: job.speed, timeout: 3.0)
                } catch {
                    log("BUF_FULL 回包超时，继续等待出纸：\(error.localizedDescription)")
                }
            }

            // 4. 等待打印完成
            state = .printing("正在出纸…")
            for _ in 0..<240 {
                try await Task.sleep(nanoseconds: 100_000_000)
                let reply = try await sendCommand(.inquirySta, timeout: 3.0)
                if let s = SupvanProtocol.Status.parse(reply) {
                    lastStatus = s
                    if let err = s.blockingError(ignoreNoChip: ignoreNoChip) {
                        throw PrinterError.deviceError(err)
                    }
                    if !s.printing && !s.busy {
                        log("打印完成")
                        state = .connected(printerName)
                        return
                    }
                }
            }
            state = .connected(printerName)
            log("打印结束（轮询超时退出）")
        } catch {
            log("打印中断：\(error.localizedDescription)")
            _ = try? await sendCommand(.stopPrint, timeout: 1.5)
            if activePeripheral != nil {
                state = .connected(printerName)
            }
            throw error
        }
    }

    func clearLogs() {
        debugLines.removeAll()
    }

    // MARK: - 底层指令与分片传输

    private func pollStatus(attempts: Int,
                            intervalMs: UInt64,
                            ignoreNoChip: Bool,
                            condition: (SupvanProtocol.Status) -> Bool) async throws -> SupvanProtocol.Status {
        for _ in 0..<attempts {
            let reply = try await sendCommand(.inquirySta, timeout: 3.0)
            if let s = SupvanProtocol.Status.parse(reply) {
                lastStatus = s
                if let err = s.blockingError(ignoreNoChip: ignoreNoChip) {
                    throw PrinterError.deviceError(err)
                }
                if condition(s) { return s }
            }
            try await Task.sleep(nanoseconds: intervalMs * 1_000_000)
        }
        throw PrinterError.timeout("等待打印机就绪超时")
    }

    private func sendCommand(_ cmd: SupvanProtocol.Opcode,
                             a: UInt16 = 0,
                             b: UInt16 = 0,
                             timeout: TimeInterval = 4.0) async throws -> Data {
        let frame = SupvanProtocol.commandFrame(cmd, a: a, b: b)
        rxBuffer.removeAll()
        log("-> \(hexPreview(frame))")

        return try await withThrowingTaskGroup(of: Data.self) { group in
            group.addTask { @MainActor in
                let reply = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
                    self.cmdWaiter = (cmd.rawValue, cont)
                    Task { @MainActor in
                        do {
                            try await self.writeBytes(frame)
                        } catch {
                            if let w = self.cmdWaiter {
                                self.cmdWaiter = nil
                                w.cont.resume(throwing: error)
                            }
                        }
                    }
                }
                return reply
            }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw PrinterError.timeout("指令 0x\(String(format: "%02X", cmd.rawValue)) 超时无响应")
            }

            do {
                let first = try await group.next()!
                group.cancelAll()
                return first
            } catch {
                group.cancelAll()
                if let w = cmdWaiter, w.cmd == cmd.rawValue {
                    cmdWaiter = nil
                    w.cont.resume(throwing: error)
                }
                throw error
            }
        }
    }

    private func writeBytes(_ data: Data) async throws {
        guard let peripheral = activePeripheral, let char = writeChar else {
            throw PrinterError.notConnected
        }
        var offset = 0
        while offset < data.count {
            let end = min(data.count, offset + Self.maxWriteChunk)
            let slice = data.subdata(in: offset..<end)
            if useWriteWithoutResponse {
                peripheral.writeValue(slice, for: char, type: .withoutResponse)
                try await Task.sleep(nanoseconds: 10_000_000)
            } else {
                try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                    writeContinuation = cont
                    peripheral.writeValue(slice, for: char, type: .withResponse)
                }
                try await Task.sleep(nanoseconds: 8_000_000)
            }
            offset = end
        }
    }

    // MARK: - 内部辅助

    private func ensureCentral() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
        }
    }

    private func beginScanNow(_ central: CBCentralManager) {
        pendingScan = false
        state = .scanning
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        log("开始扫描附近 BLE 设备…")
    }

    private func cleanupConnection() {
        activePeripheral = nil
        writeChar = nil
        notifyChar = nil
        rxBuffer.removeAll()
        if let c = connectContinuation {
            connectContinuation = nil
            c.resume(throwing: PrinterError.notConnected)
        }
        if let w = writeContinuation {
            writeContinuation = nil
            w.resume(throwing: PrinterError.notConnected)
        }
        if let cw = cmdWaiter {
            cmdWaiter = nil
            cw.cont.resume(throwing: PrinterError.notConnected)
        }
    }

    private func looksLikeSupvanName(_ name: String) -> Bool {
        let upper = name.uppercased()
        return upper.hasPrefix("T0") || upper.hasPrefix("T5") || upper.hasPrefix("T8")
            || upper.hasPrefix("E1") || upper.contains("SUPVAN") || upper.contains("KATASYMBOL")
    }

    private func bluetoothStateHint(_ st: CBManagerState) -> String {
        switch st {
        case .poweredOff: return "手机蓝牙未开启"
        case .unauthorized: return "未授予蓝牙权限，请到「设置 → 豆卡 → 蓝牙」打开"
        case .unsupported: return "当前设备不支持低功耗蓝牙（BLE）"
        default: return "蓝牙暂不可用"
        }
    }

    private func log(_ msg: String) {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        debugLines.append("[\(f.string(from: Date()))] \(msg)")
        if debugLines.count > 120 { debugLines.removeFirst(debugLines.count - 120) }
    }

    private func hexPreview(_ data: Data) -> String {
        let prefix = data.prefix(16).map { String(format: "%02X", $0) }.joined(separator: " ")
        return data.count > 16 ? "\(prefix) … (\(data.count)B)" : prefix
    }

    // MARK: - 接收帧重组

    private func ingestNotification(_ chunk: Data) {
        rxBuffer.append(chunk)
        while rxBuffer.count >= 4 {
            guard let magicIdx = findMagic(in: rxBuffer) else {
                rxBuffer.removeAll()
                return
            }
            if magicIdx > 0 { rxBuffer.removeSubrange(0..<magicIdx) }
            guard rxBuffer.count >= 4 else { return }

            let payloadLen = Int(rxBuffer[2]) | (Int(rxBuffer[3]) << 8)
            let total = payloadLen + 4
            if total < 8 || total > 2048 {
                rxBuffer.removeFirst(2)
                continue
            }
            guard rxBuffer.count >= total else { return }

            let frame = rxBuffer.prefix(total)
            rxBuffer.removeFirst(total)
            log("<- \(hexPreview(frame))")

            if let waiter = cmdWaiter, frame.count > 7, frame[7] == waiter.cmd {
                cmdWaiter = nil
                waiter.cont.resume(returning: Data(frame))
            }
        }
    }

    private func findMagic(in data: Data) -> Int? {
        guard data.count >= 2 else { return nil }
        let bytes = [UInt8](data)
        for i in 0..<(bytes.count - 1) {
            if bytes[i] == 0x7E && bytes[i + 1] == 0x5A { return i }
        }
        return nil
    }
}

// MARK: - CoreBluetooth Delegates

extension SupvanBLEPrinter: CBCentralManagerDelegate, CBPeripheralDelegate {

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            if central.state == .poweredOn && pendingScan {
                beginScanNow(central)
            } else if central.state != .poweredOn && pendingScan {
                pendingScan = false
                state = .failed(bluetoothStateHint(central.state))
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any],
                                    rssi RSSI: NSNumber) {
        let localName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? ""
        guard !localName.isEmpty else { return }
        let rssiVal = RSSI.intValue
        Task { @MainActor in
            peripherals[peripheral.identifier] = peripheral
            let item = DiscoveredDevice(id: peripheral.identifier,
                                        name: localName,
                                        rssi: rssiVal,
                                        looksLikeSupvan: looksLikeSupvanName(localName))
            if let idx = discovered.firstIndex(where: { $0.id == item.id }) {
                discovered[idx] = item
            } else {
                discovered.append(item)
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            log("BLE 已连接，正在发现服务…")
            peripheral.discoverServices(nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didFailToConnect peripheral: CBPeripheral,
                                    error: Error?) {
        Task { @MainActor in
            let msg = error?.localizedDescription ?? "蓝牙连接失败"
            state = .failed(msg)
            if let cont = connectContinuation {
                connectContinuation = nil
                cont.resume(throwing: PrinterError.deviceError(msg))
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDisconnectPeripheral peripheral: CBPeripheral,
                                    error: Error?) {
        Task { @MainActor in
            cleanupConnection()
            state = .idle
            log("打印机连接已断开")
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        Task { @MainActor in
            if let error {
                finishConnect(error: error)
                return
            }
            let services = peripheral.services ?? []
            for spec in Self.knownServices {
                if let matched = services.first(where: { $0.uuid == spec.service }) {
                    log("匹配服务 \(matched.uuid.uuidString)")
                    peripheral.discoverCharacteristics(nil, for: matched)
                    return
                }
            }
            finishConnect(error: PrinterError.serviceNotFound)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didDiscoverCharacteristicsFor service: CBService,
                                error: Error?) {
        Task { @MainActor in
            if let error {
                finishConnect(error: error)
                return
            }
            guard let spec = Self.knownServices.first(where: { $0.service == service.uuid }) else {
                finishConnect(error: PrinterError.serviceNotFound)
                return
            }
            let chars = service.characteristics ?? []
            guard let w = chars.first(where: { $0.uuid == spec.write }),
                  let n = chars.first(where: { $0.uuid == spec.notify }) else {
                finishConnect(error: PrinterError.serviceNotFound)
                return
            }
            writeChar = w
            notifyChar = n
            useWriteWithoutResponse = !w.properties.contains(.write) && w.properties.contains(.writeWithoutResponse)
            peripheral.setNotifyValue(true, for: n)
            if let altUUID = spec.notifyAlt, let alt = chars.first(where: { $0.uuid == altUUID }) {
                peripheral.setNotifyValue(true, for: alt)
            }
            log("特征就绪：write=\(w.uuid.uuidString) (\(useWriteWithoutResponse ? "noResp" : "withResp")), notify=\(n.uuid.uuidString)")
            finishConnect(error: nil)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didWriteValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        Task { @MainActor in
            if let cont = writeContinuation {
                writeContinuation = nil
                if let error { cont.resume(throwing: error) }
                else { cont.resume() }
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didUpdateValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        guard error == nil, let value = characteristic.value, !value.isEmpty else { return }
        Task { @MainActor in
            ingestNotification(value)
        }
    }

    private func finishConnect(error: Error?) {
        guard let cont = connectContinuation else { return }
        connectContinuation = nil
        if let error {
            state = .failed(error.localizedDescription)
            cont.resume(throwing: error)
        } else {
            cont.resume()
        }
    }
}
