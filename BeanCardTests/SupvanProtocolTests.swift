import XCTest
import UIKit
@testable import BeanCard

final class SupvanProtocolTests: XCTestCase {

    func testCommandFrameMatchesSpec() {
        // INQUIRY_STA (0x11), a=0, b=0 -> sum([00, 01, 00, 00, 00, 00]) = 1 -> 01 00
        let f1 = SupvanProtocol.commandFrame(.inquirySta)
        XCTAssertEqual(f1.count, 16)
        XCTAssertEqual([UInt8](f1), [
            0x7E, 0x5A, 0x0C, 0x00, 0x10, 0x01, 0xAA, 0x11,
            0x01, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00
        ])

        // NEXTFRM_BULK (0x5C), a=512 (0x00 0x02), b=3 (0x03 0x00) -> sum = 1 + 2 + 3 = 6
        let f2 = SupvanProtocol.commandFrame(.nextFrmBulk, a: 512, b: 3)
        XCTAssertEqual([UInt8](f2), [
            0x7E, 0x5A, 0x0C, 0x00, 0x10, 0x01, 0xAA, 0x5C,
            0x06, 0x00, 0x00, 0x01, 0x00, 0x02, 0x03, 0x00
        ])
    }

    func testDataFramesFramingAndChecksum() {
        let payload = Data((0..<620).map { UInt8($0 & 0xFF) })
        let frames = SupvanProtocol.dataFrames(for: payload)
        XCTAssertEqual(frames.count, 2)
        XCTAssertEqual(frames[0].count, 512)
        XCTAssertEqual(frames[1].count, 512)

        let b0 = [UInt8](frames[0])
        XCTAssertEqual(Array(b0[0..<8]), [0x7E, 0x5A, 0xFC, 0x01, 0x10, 0x02, 0xAA, 0xBB])
        XCTAssertEqual(b0[10], 0)
        XCTAssertEqual(b0[11], 2)
        let expectedSum0 = SupvanProtocol.checksum16(b0, from: 10, to: 512)
        XCTAssertEqual(UInt16(b0[8]) | (UInt16(b0[9]) << 8), expectedSum0)

        let b1 = [UInt8](frames[1])
        XCTAssertEqual(b1[10], 1)
        XCTAssertEqual(b1[11], 2)
        // 第二帧 120 字节负载后应全补零
        XCTAssertTrue(b1[132..<512].allSatisfy { $0 == 0 })
    }

    func testStatusParseAndThirdPartyPaperMode() throws {
        // 模拟无芯片第三方纸回包：b0 = 0x02 (labelRWError), b2 = 0x40 (printing), battery = 7800mV
        var raw = [UInt8](repeating: 0, count: 26)
        raw[0] = 0x7E; raw[1] = 0x5A; raw[7] = 0x11
        raw[14] = 0x02
        raw[16] = 0x40
        raw[24] = UInt8(7800 & 0xFF)
        raw[25] = UInt8((7800 >> 8) & 0xFF)

        let st = try XCTUnwrap(SupvanProtocol.Status.parse(Data(raw)))
        XCTAssertTrue(st.labelRWError)
        XCTAssertTrue(st.printing)
        XCTAssertEqual(st.batteryBars, 3)
        XCTAssertNotNil(st.blockingError(ignoreNoChip: false), "默认模式应提示无芯片")
        XCTAssertNil(st.blockingError(ignoreNoChip: true), "第三方纸模式应放行无芯片警告")

        // 开盖即使开启第三方纸模式也必须拦截
        raw[16] = 0x08
        let openCover = try XCTUnwrap(SupvanProtocol.Status.parse(Data(raw)))
        XCTAssertNotNil(openCover.blockingError(ignoreNoChip: true))
    }

    func testLZMAAloneRoundTripAndHeader() throws {
        // 1) 4096 字节全零缓冲（常见热敏空白页）
        let zeros = Data(repeating: 0, count: 4096)
        let cz = SupvanLZMA.compressAlone(zeros)
        XCTAssertEqual(Array(cz.prefix(5)), [0x5D, 0x00, 0x20, 0x00, 0x00])
        XCTAssertLessThan(cz.count, 100, "全零块应有极高压缩比")
        XCTAssertEqual(SupvanLZMA.decompressAlone(cz), zeros)

        // 2) 模拟热敏豆签点阵（含文本条纹 + 重复列 + 伪随机噪声）
        var pattern = [UInt8](repeating: 0, count: 4096)
        for i in 0..<4096 {
            if i % 48 >= 6 && i % 48 <= 38 {
                pattern[i] = UInt8((i / 48) % 3 == 0 ? ((i * 37) & 0xFF) : 0xAA)
            }
        }
        let pData = Data(pattern)
        let cp = SupvanLZMA.compressAlone(pData)
        XCTAssertLessThan(cp.count, 4096)
        XCTAssertEqual(SupvanLZMA.decompressAlone(cp), pData)
    }

    @MainActor
    func testFullThermalBeanCardToSupvanT50ProJob() throws {
        var bean = RoastedBean()
        bean.name = "耶加雪菲 科契尔"
        bean.nameEn = "YIRGACHEFFE KOCHERE"
        bean.country = "埃塞俄比亚"
        bean.region = "耶加雪菲"
        bean.process = "水洗"
        bean.variety = "Heirloom"
        bean.altitude = "1,950 m"
        bean.weightGrams = 200
        bean.flavors = ["茉莉", "佛手柑", "白桃", "蜂蜜"]

        let spec = CardSpec(roasted: bean,
                            roasterSignature: "自烘",
                            style: CardStyle(template: .thermal, size: .thermal50x70))
        let img = try XCTUnwrap(CardExporter.renderPNG(spec: spec))
        let lines = try XCTUnwrap(SupvanProtocol.rasterize(image: img, widthMm: 50, lengthMm: 70))
        XCTAssertEqual(lines.count, 70 * 8 * 48)

        let buffers = SupvanProtocol.buildPrintBuffers(lines: lines, density: 8, paperType: .gap, printEnd: true)
        XCTAssertGreaterThan(buffers.count, 1)
        XCTAssertTrue(buffers.allSatisfy { $0.count == SupvanProtocol.printBufSize })

        let job = SupvanProtocol.packJob(buffers: buffers, maxGroup: 4)
        XCTAssertFalse(job.chunks.isEmpty)
        for chunk in job.chunks {
            XCTAssertLessThanOrEqual(chunk.count, SupvanProtocol.maxCompressedBlock,
                                     "每个 LZMA 块必须 ≤ 4096 字节才能进 T50 Pro 蓝牙缓冲")
            let restored = try XCTUnwrap(SupvanLZMA.decompressAlone(chunk))
            XCTAssertEqual(restored.count % SupvanProtocol.printBufSize, 0)
        }
    }

    @MainActor
    func testCompact40x30LandscapeStickerJob() throws {
        var bean = RoastedBean()
        bean.name = "花魁 8.0 日晒"
        bean.country = "埃塞俄比亚"
        bean.region = "古吉"
        bean.process = "日晒"
        bean.variety = "74110"
        bean.altitude = "2,150 m"
        bean.weightGrams = 150
        bean.flavors = ["草莓", "百香果", "甜橙"]

        let spec = CardSpec(roasted: bean,
                            roasterSignature: "自烘",
                            style: CardStyle(template: .thermal, size: .thermal40x30))
        let img = try XCTUnwrap(CardExporter.renderThermalPNG(spec: spec, widthMm: 40, lengthMm: 30))
        XCTAssertEqual(img.cgImage?.width, 320, "40mm @ 203 DPI 应 1:1 直出 320 像素宽")
        let lines = try XCTUnwrap(SupvanProtocol.rasterize(image: img, widthMm: 40, lengthMm: 30, offsetXmm: -2.0))
        XCTAssertEqual(lines.count, 30 * 8 * 48)
        let shiftedY = try XCTUnwrap(SupvanProtocol.rasterize(image: img, widthMm: 40, lengthMm: 30, offsetXmm: -2.0, offsetYmm: 1.0))
        XCTAssertGreaterThanOrEqual(shiftedY.count, 30 * 8 * 48, "正值下移时不应裁掉底部边框")

        let buffers = SupvanProtocol.buildPrintBuffers(lines: lines, density: 8, paperType: .gap, printEnd: true)
        let job = SupvanProtocol.packJob(buffers: buffers, maxGroup: 4)
        XCTAssertFalse(job.chunks.isEmpty)
        for chunk in job.chunks {
            XCTAssertLessThanOrEqual(chunk.count, SupvanProtocol.maxCompressedBlock)
            XCTAssertNotNil(SupvanLZMA.decompressAlone(chunk))
        }
    }
}
