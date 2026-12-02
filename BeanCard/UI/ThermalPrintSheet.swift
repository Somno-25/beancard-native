import SwiftUI

/// 硕方 T50 Pro 蓝牙直连打印面板（方案 A · 原味手账风格）：
/// 集成 BLE 设备搜索配对、浓度与纸型调节、第三方无芯片纸模式、实时打印状态以及可复制的十六进制通信日志；
/// 同时也保留 AirPrint 与存黑白图兜底。
struct ThermalPrintSheet: View {
    let baseSpec: CardSpec

    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var printer = SupvanBLEPrinter.shared

    @State private var labelSize: CardSize
    @State private var density: Double = 8
    @State private var paperType: SupvanProtocol.PaperType = .gap
    @State private var ignoreNoChip = true
    @State private var mirrorHead = true
    @State private var offsetXmm: Double = -2.0
    @State private var offsetYmm: Double = 1.0
    @State private var prefsLoaded = false
    @State private var showCalibration = false
    @State private var showDebugLog = false
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var errorText: String?

    private let thermalSizes: [CardSize] = [.thermal40x30, .thermal50x70, .thermal40x60]

    init(spec: CardSpec) {
        self.baseSpec = spec
        let initial: CardSize = spec.style.size.isThermal ? spec.style.size : .thermal40x30
        _labelSize = State(initialValue: initial)
    }

    private var printSpec: CardSpec {
        var s = baseSpec
        s.style = CardStyle(template: .thermal, size: labelSize)
        return s
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        // 1) 实时 1-bit 黑白热敏预览
                        VStack(spacing: 10) {
                            ScaledCardView(spec: printSpec)
                                .frame(maxWidth: .infinity)
                                .frame(height: 220)

                            HStack(spacing: 14) {
                                ForEach(thermalSizes) { sz in
                                    let on = labelSize == sz
                                    Button {
                                        withAnimation(.easeOut(duration: 0.14)) { labelSize = sz }
                                    } label: {
                                        Text(sz.rawValue)
                                            .font(Theme.monoSmall)
                                            .foregroundStyle(on ? Theme.fg : Theme.fg3)
                                            .padding(.bottom, 3)
                                            .overlay(alignment: .bottom) {
                                                if on { Rectangle().fill(Theme.fg).frame(height: 1.5) }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                                Text("· 203 DPI · 384 dots")
                                    .font(Theme.monoSmall)
                                    .foregroundStyle(Theme.fg3)
                            }
                        }
                        .padding(.top, 8)
                        .padding(.bottom, 16)

                        Rectangle().fill(Theme.line).frame(height: 0.6)

                        // 2) 硕方蓝牙设备连接区
                        bluetoothSection
                            .padding(.vertical, 16)

                        Rectangle().fill(Theme.line).frame(height: 0.6)

                        // 3) 打印校准与纸型（默认收起，平时打开即可一步直打）
                        DisclosureGroup(isExpanded: $showCalibration) {
                            VStack(alignment: .leading, spacing: 14) {
                                Text("以下参数修改后会同步保存为默认打印校准（与设置页一致）。")
                                    .font(Theme.text(11))
                                    .foregroundStyle(Theme.fg3)

                                BrewKVRow(label: "打印浓度") {
                                    HStack(spacing: 10) {
                                        Slider(value: $density, in: 1...15, step: 1)
                                            .tint(Theme.fg)
                                        Text("\(Int(density))")
                                            .font(Theme.mono)
                                            .foregroundStyle(Theme.fg)
                                            .frame(width: 24, alignment: .trailing)
                                    }
                                }

                                BrewKVRow(label: "纸张类型") {
                                    HStack(spacing: 8) {
                                        ForEach(SupvanProtocol.PaperType.allCases) { pt in
                                            let on = paperType == pt
                                            Button { paperType = pt } label: {
                                                Text(pt.title)
                                                    .font(Theme.text(11.5, weight: on ? .medium : .regular))
                                                    .foregroundStyle(on ? Theme.bg : Theme.fg2)
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 5)
                                                    .background(on ? Theme.fg : Theme.panel,
                                                                in: RoundedRectangle(cornerRadius: 5))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }

                                BrewKVRow(label: "第三方纸") {
                                    Toggle(isOn: $ignoreNoChip) {
                                        Text("忽略无芯片提醒（使用第三方热敏纸时保持开启）")
                                            .font(Theme.text(11.5))
                                            .foregroundStyle(Theme.fg2)
                                    }
                                    .tint(Theme.fg)
                                }

                                BrewKVRow(label: "打印头") {
                                    Toggle(isOn: $mirrorHead) {
                                        Text("水平镜像对齐（T50/T56 Pro 默认开启，反字再关）")
                                            .font(Theme.text(11.5))
                                            .foregroundStyle(Theme.fg2)
                                    }
                                    .tint(Theme.fg)
                                }

                                BrewKVRow(label: "左右微调") {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(spacing: 10) {
                                            Slider(value: $offsetXmm, in: -8...8, step: 0.5)
                                                .tint(Theme.fg)
                                            Text(String(format: "%+.1fmm", offsetXmm))
                                                .font(Theme.monoSmall)
                                                .foregroundStyle(Theme.fg)
                                                .frame(width: 54, alignment: .trailing)
                                        }
                                        HStack(spacing: 8) {
                                            ForEach([-4.0, -2.0, 0.0, 2.0], id: \.self) { preset in
                                                let on = abs(offsetXmm - preset) < 0.01
                                                Button {
                                                    offsetXmm = preset
                                                } label: {
                                                    Text(preset == 0 ? "居中 0" : String(format: "%+.0fmm", preset))
                                                        .font(Theme.text(11, weight: on ? .medium : .regular))
                                                        .foregroundStyle(on ? Theme.bg : Theme.fg2)
                                                        .padding(.horizontal, 8)
                                                        .padding(.vertical, 4)
                                                        .background(on ? Theme.fg : Theme.panel,
                                                                    in: RoundedRectangle(cornerRadius: 4))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                }

                                BrewKVRow(label: "上下微调") {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(spacing: 10) {
                                            Slider(value: $offsetYmm, in: -5...5, step: 0.5)
                                                .tint(Theme.fg)
                                            Text(String(format: "%+.1fmm", offsetYmm))
                                                .font(Theme.monoSmall)
                                                .foregroundStyle(Theme.fg)
                                                .frame(width: 54, alignment: .trailing)
                                        }
                                        HStack(spacing: 8) {
                                            ForEach([-1.0, 0.0, 1.0, 2.0], id: \.self) { preset in
                                                let on = abs(offsetYmm - preset) < 0.01
                                                Button {
                                                    offsetYmm = preset
                                                } label: {
                                                    Text(preset == 0 ? "默认 0" : String(format: "%+.0fmm", preset))
                                                        .font(Theme.text(11, weight: on ? .medium : .regular))
                                                        .foregroundStyle(on ? Theme.bg : Theme.fg2)
                                                        .padding(.horizontal, 8)
                                                        .padding(.vertical, 4)
                                                        .background(on ? Theme.fg : Theme.panel,
                                                                    in: RoundedRectangle(cornerRadius: 4))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(.top, 12)
                        } label: {
                            HStack {
                                Text("打印校准与纸型")
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg2)
                                Spacer()
                                Text("浓度 \(Int(density)) · \(paperType.title) · X\(String(format: "%+.1f", offsetXmm)) Y\(String(format: "%+.1f", offsetYmm))")
                                    .font(Theme.monoSmall)
                                    .foregroundStyle(Theme.fg3)
                                    .lineLimit(1)
                            }
                        }
                        .tint(Theme.fg3)
                        .padding(.vertical, 14)

                        Rectangle().fill(Theme.line).frame(height: 0.6)

                        // 4) 蓝牙调试日志（便于真机首次排查）
                        DisclosureGroup(isExpanded: $showDebugLog) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Button("复制日志") {
                                        UIPasteboard.general.string = printer.debugLines.joined(separator: "\n")
                                        showToast("蓝牙日志已复制")
                                    }
                                    .font(Theme.text(11.5, weight: .medium))
                                    .foregroundStyle(Theme.fg2)
                                    .buttonStyle(.plain)

                                    Spacer()

                                    Button("清空") { printer.clearLogs() }
                                        .font(Theme.text(11.5))
                                        .foregroundStyle(Theme.fg3)
                                        .buttonStyle(.plain)
                                }
                                .padding(.top, 6)

                                Text(printer.debugLines.isEmpty ? "暂无通信日志。" : printer.debugLines.joined(separator: "\n"))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(Theme.fg2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                        } label: {
                            HStack {
                                Text("蓝牙通信日志")
                                    .font(Theme.text(12, weight: .medium))
                                    .foregroundStyle(Theme.fg3)
                                Spacer()
                                Text("\(printer.debugLines.count) 条")
                                    .font(Theme.monoSmall)
                                    .foregroundStyle(Theme.fg3)
                            }
                        }
                        .tint(Theme.fg3)
                        .padding(.top, 14)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 96)
                }
                .scrollIndicators(.hidden)

                BrewBottomActionBar(actions: [
                    BrewBottomAction(title: printer.state.isConnected ? "蓝牙直打" : "请先连蓝牙",
                                     icon: "printer",
                                     emphasized: printer.state.isConnected) {
                        Task { await runBLEPrint() }
                    },
                    BrewBottomAction(title: "存黑白图", icon: "square.and.arrow.down") {
                        Task { await saveBWImage() }
                    },
                ])
                .disabled(printer.state.isBusy)
            }
            .panelBackground()
            .navigationTitle("打印热敏豆签")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        printer.stopScan()
                        dismiss()
                    }
                    .foregroundStyle(Theme.fg2)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            Task { @MainActor in runAirPrint() }
                        } label: {
                            Label("AirPrint 矢量打印", systemImage: "airplayaudio")
                        }
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) { showCalibration.toggle() }
                        } label: {
                            Label(showCalibration ? "收起打印校准" : "展开打印校准", systemImage: "slider.horizontal.3")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.fg2)
                    }
                }
            }
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast)
                        .font(Theme.text(12, weight: .medium))
                        .foregroundStyle(Theme.bg)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Theme.fg, in: Capsule())
                        .padding(.top, 10)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .alert("打印提示", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("好") { errorText = nil }
            } message: {
                Text(errorText ?? "")
            }
            .onAppear {
                if !prefsLoaded {
                    let tp = store.settings.thermalPrint
                    if !baseSpec.style.size.isThermal {
                        labelSize = tp.defaultLabelSize
                    }
                    density = Double(tp.density)
                    paperType = tp.paperType
                    ignoreNoChip = tp.ignoreNoChip
                    mirrorHead = tp.mirrorHead
                    offsetXmm = tp.offsetXmm
                    offsetYmm = tp.offsetYmm
                    prefsLoaded = true
                }
                if !printer.state.isConnected {
                    printer.startScan()
                }
            }
            .onChange(of: labelSize) { _, v in store.updateSettings { $0.thermalPrint.defaultLabelSize = v } }
            .onChange(of: density) { _, v in store.updateSettings { $0.thermalPrint.density = Int(v) } }
            .onChange(of: paperType) { _, v in store.updateSettings { $0.thermalPrint.paperType = v } }
            .onChange(of: ignoreNoChip) { _, v in store.updateSettings { $0.thermalPrint.ignoreNoChip = v } }
            .onChange(of: mirrorHead) { _, v in store.updateSettings { $0.thermalPrint.mirrorHead = v } }
            .onChange(of: offsetXmm) { _, v in store.updateSettings { $0.thermalPrint.offsetXmm = v } }
            .onChange(of: offsetYmm) { _, v in store.updateSettings { $0.thermalPrint.offsetYmm = v } }
            .onDisappear {
                printer.stopScan()
            }
        }
    }

    // MARK: 蓝牙连接区

    private var bluetoothSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(printer.state.isConnected ? Theme.green : Theme.fg3.opacity(0.45))
                    .frame(width: 7, height: 7)
                Text(printer.state.title)
                    .font(Theme.text(12.5, weight: .medium))
                    .foregroundStyle(Theme.fg)
                    .lineLimit(1)

                if let bars = printer.lastStatus?.batteryBars, printer.state.isConnected {
                    Text("· 电量 \(bars)/4")
                        .font(Theme.monoSmall)
                        .foregroundStyle(Theme.fg3)
                }

                Spacer()

                if printer.state.isConnected {
                    Button("断开") { printer.disconnect() }
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.fg3)
                        .buttonStyle(.plain)
                } else {
                    Button(printer.state == .scanning ? "停止" : "重新扫描") {
                        if printer.state == .scanning { printer.stopScan() }
                        else { printer.startScan() }
                    }
                    .font(Theme.text(12, weight: .medium))
                    .foregroundStyle(Theme.fg2)
                    .buttonStyle(.plain)
                }
            }

            if !printer.state.isConnected {
                Text("开机后保持硕方官方 App 未在后台占用蓝牙，点击下方 T50 / T0 开头设备连接。")
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.fg3)

                if printer.visibleDevices.isEmpty {
                    HStack(spacing: 8) {
                        if printer.state == .scanning {
                            ProgressView().controlSize(.mini).tint(Theme.fg3)
                        }
                        Text(printer.state == .scanning ? "正在搜索硕方 T50 / T0 设备…" : "未发现硕方蓝牙设备")
                            .font(Theme.text(11.5))
                            .foregroundStyle(Theme.fg3)
                    }
                    .padding(.vertical, 6)
                } else {
                    VStack(spacing: 6) {
                        ForEach(printer.visibleDevices) { dev in
                            Button {
                                Task { await connect(dev) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(dev.name)
                                            .font(Theme.text(12.5, weight: .medium))
                                            .foregroundStyle(Theme.fg)
                                        Text(dev.looksLikeSupvan ? "硕方热敏打印机 · 信号 \(dev.rssi) dBm" : "附近蓝牙设备 · \(dev.rssi) dBm")
                                            .font(Theme.monoSmall)
                                            .foregroundStyle(Theme.fg3)
                                    }
                                    Spacer()
                                    Text("连接")
                                        .font(Theme.text(11.5, weight: .medium))
                                        .foregroundStyle(Theme.fg2)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 9)
                                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Toggle(isOn: $printer.showAllDevices) {
                    Text("显示全部附近蓝牙设备（未自动筛出时打开）")
                        .font(Theme.text(11))
                        .foregroundStyle(Theme.fg3)
                }
                .tint(Theme.fg)
                .padding(.top, 2)
            }
        }
    }

    // MARK: 动作

    @MainActor
    private func connect(_ device: SupvanBLEPrinter.DiscoveredDevice) async {
        do {
            try await printer.connect(deviceID: device.id)
            showToast("已连接 \(device.name)")
        } catch {
            errorText = error.localizedDescription
        }
    }

    @MainActor
    private func runBLEPrint() async {
        guard printer.state.isConnected else {
            showToast("请先点击上方设备连接蓝牙")
            return
        }
        let mm = labelSize.millimeters
        let wMm = Int(mm.width.rounded())
        let hMm = Int(mm.height.rounded())
        guard let image = CardExporter.renderThermalPNG(spec: printSpec, widthMm: wMm, lengthMm: hMm) else {
            errorText = "热敏标签渲染失败。"
            return
        }
        do {
            try await printer.printSticker(image: image,
                                           widthMm: wMm,
                                           lengthMm: hMm,
                                           density: Int(density),
                                           paperType: paperType,
                                           ignoreNoChip: ignoreNoChip,
                                           mirror: mirrorHead,
                                           offsetXmm: offsetXmm,
                                           offsetYmm: offsetYmm)
            Haptics.success()
            showToast("已发送到硕方打印机")
        } catch {
            errorText = error.localizedDescription
        }
    }

    @MainActor
    private func runAirPrint() {
        do { try CardExporter.presentAirPrint(spec: printSpec) }
        catch { errorText = error.localizedDescription }
    }

    @MainActor
    private func saveBWImage() async {
        guard let image = CardExporter.renderPNG(spec: printSpec) else {
            errorText = "图片渲染失败。"
            return
        }
        do {
            try await PhotoSaver.save(image)
            Haptics.success()
            showToast("黑白贴纸已存到相册")
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }
}
