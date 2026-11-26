import XCTest
import UIKit
@testable import BeanCard

final class StoreTests: XCTestCase {

    private var tempFile: StoreFile!

    override func setUpWithError() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("beancard-tests-" + UUID().uuidString, isDirectory: true)
        tempFile = StoreFile(directory: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempFile.directory)
    }

    func testRoundTrip() throws {
        let store = BeanStore(file: tempFile)
        var g = GreenBean()
        g.name = "科契尔"
        g.weightGrams = 1000
        g.pricePerKg = 120
        store.addGreen(g)

        let reloaded = BeanStore(file: tempFile)
        XCTAssertEqual(reloaded.greens.count, 1)
        XCTAssertEqual(reloaded.greens[0].name, "科契尔")
    }

    func testCommitRoastIsAtomic() throws {
        let store = BeanStore(file: tempFile)
        var g = GreenBean()
        g.name = "耶加"
        g.weightGrams = 1000
        store.addGreen(g)

        let bean = store.commitRoast(green: store.greens[0],
                                     roastDate: Date(),
                                     level: .light,
                                     inputGrams: 300,
                                     outputGrams: 255)

        XCTAssertEqual(store.roasted.count, 1)
        XCTAssertEqual(store.roasts.count, 1)
        XCTAssertEqual(store.remaining(ofGreen: g.id), 700, accuracy: 0.001)
        XCTAssertEqual(bean.weightGrams, 255, accuracy: 0.001)

        let loss = store.roasts[0].lossRate ?? 0
        XCTAssertEqual(loss, 0.15, accuracy: 0.0001)
    }

    func testDeleteGreenKeepsHistory() throws {
        let store = BeanStore(file: tempFile)
        var g = GreenBean()
        g.name = "买不到第二包的豆"
        g.weightGrams = 500
        store.addGreen(g)
        store.commitRoast(green: store.greens[0], roastDate: Date(), level: .medium,
                          inputGrams: 200, outputGrams: 170)

        store.deleteGreen(g.id)

        XCTAssertTrue(store.greens.isEmpty)
        XCTAssertEqual(store.roasted.count, 1, "熟豆要留着")
        XCTAssertNil(store.roasted[0].greenID, "外键置空")
        XCTAssertEqual(store.roasts.count, 1, "烘焙记录要留着")
    }

    func testCorruptFileFallsBackToBackup() throws {
        let store = BeanStore(file: tempFile)
        var g = GreenBean()
        g.name = "第一支"
        store.addGreen(g)
        var g2 = g
        g2.name = "第二支"
        store.addGreen(g2)

        try Data("{{{ 坏掉的 json".utf8).write(to: tempFile.url)

        let recovered = BeanStore(file: tempFile)
        XCTAssertFalse(recovered.greens.isEmpty, "应当从 .bak 恢复出数据")
        XCTAssertNotNil(recovered.lastProblem)
    }

    func testPhaseBoundaries() throws {
        let cal = Calendar(identifier: .gregorian)
        let roast = cal.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let light = RoastLevel.light

        func info(day: Int) -> BeanPhaseInfo {
            let now = cal.date(byAdding: .day, value: day, to: roast)!
            return BeanPhaseCalculator.info(roastDate: roast, level: light, now: now, calendar: cal)
        }

        XCTAssertEqual(info(day: 0).phase, .resting)
        XCTAssertEqual(info(day: 6).phase, .resting)
        XCTAssertEqual(info(day: 7).phase, .peak)
        XCTAssertEqual(info(day: 45).phase, .peak)
        XCTAssertEqual(info(day: 46).phase, .declining)
    }

    func testWebImport() throws {
        let json = """
        {
          "green": [{"id":"g1","name":"科契尔","country":"埃塞俄比亚","weight":1000,"price":120,
                     "created":1735689600000,"updated":1735689600000}],
          "roasted": [{"id":"r1","greenId":"g1","name":"科契尔","roast":"浅烘",
                       "date":1735862400000,"weight":200,"remaining":120,"flavors":["茉莉"],
                       "dims":[8.6,8.2,6.4,8,9],"created":1735862400000,"updated":1735862400000}],
          "roasts": [{"greenId":"g1","roastedId":"r1","date":1735862400000,"level":"浅烘",
                      "input":250,"output":200}]
        }
        """
        let db = try BeanDatabase.decode(from: Data(json.utf8))
        XCTAssertEqual(db.greens.count, 1)
        XCTAssertEqual(db.roasted.count, 1)
        XCTAssertEqual(db.roasts.count, 1)
        XCTAssertEqual(db.roasted[0].greenID, db.greens[0].id, "外键要重新映射到同一个 UUID")
        XCTAssertEqual(db.roasted[0].dims.acidity, 8.6, accuracy: 0.001)
    }

    func testCardSpecFallsBackToGreen() throws {
        var green = GreenBean()
        green.name = "科契尔"
        green.country = "埃塞俄比亚"
        green.region = "耶加雪菲"
        green.altitude = "1,950 m"
        green.flavors = ["茉莉"]
        green.batch = "LOT-26"

        var bean = RoastedBean()
        bean.name = "科契尔 一号"
        bean.level = .light
        bean.weightGrams = 200

        let spec = CardSpec(roasted: bean, green: green, roasterSignature: "自烘")
        XCTAssertEqual(spec.name, "科契尔 一号")
        XCTAssertEqual(spec.country, "埃塞俄比亚")
        XCTAssertEqual(spec.originLine, "埃塞俄比亚 · 耶加雪菲")
        XCTAssertEqual(spec.flavors, ["茉莉"])
        XCTAssertEqual(spec.roasterSignature, "自烘")
        XCTAssertEqual(spec.batchCode, "LOT-26")
        XCTAssertFalse(spec.hasDims, "没填五维就不该画条")
    }

    func testBackwardCompatibilityWithV2JSON() throws {
        // 模拟 v0.2.x 磁盘文件：缺少 settings、isFinished、photoFile、preferredTemplate
        let legacyV2 = """
        {
          "schema": 2,
          "greens": [{
            "id": "11111111-1111-1111-1111-111111111111",
            "name": "老版本生豆",
            "weightGrams": 500,
            "createdAt": "2026-11-20T08:00:00Z",
            "updatedAt": "2026-11-20T08:00:00Z"
          }],
          "roasts": [],
          "roasted": [{
            "id": "22222222-2222-2222-2222-222222222222",
            "name": "老版本熟豆",
            "level": "浅烘",
            "roastDate": "2026-11-20T08:00:00Z",
            "weightGrams": 200,
            "remainingGrams": 120,
            "createdAt": "2026-11-20T08:00:00Z",
            "updatedAt": "2026-11-20T08:00:00Z"
          }]
        }
        """
        let db = try BeanDatabase.decode(from: Data(legacyV2.utf8))
        XCTAssertEqual(db.schema, BeanDatabase.currentSchema)
        XCTAssertEqual(db.greens.count, 1)
        XCTAssertEqual(db.roasted.count, 1)
        XCTAssertFalse(db.roasted[0].isFinished)
        XCTAssertEqual(db.settings.theme, .system)

        // 旧模板名「情绪色块」应温和退回 .paper，不崩溃
        let oldTpl = try JSONDecoder().decode(CardTemplate.self, from: Data("\"情绪色块\"".utf8))
        XCTAssertEqual(oldTpl, .paper)
    }

    func testRoastedConsumptionAndFinishFlow() throws {
        let store = BeanStore(file: tempFile)
        var r = RoastedBean()
        r.name = "古吉"
        r.weightGrams = 30
        r.remainingGrams = 30
        store.addRoasted(r)

        store.consumeRoasted(r.id, grams: 15)
        XCTAssertEqual(store.roasted(r.id)?.remainingGrams ?? -1, 15, accuracy: 0.001)
        XCTAssertEqual(store.roasted(r.id)?.isFinished, false)

        store.consumeRoasted(r.id, grams: 20)
        XCTAssertEqual(store.roasted(r.id)?.remainingGrams ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(store.roasted(r.id)?.isFinished, true)

        store.reopenRoasted(r.id)
        XCTAssertEqual(store.roasted(r.id)?.isFinished, false)
        XCTAssertGreaterThan(store.roasted(r.id)?.remainingGrams ?? 0, 0)
    }

    func testBackupArchiveRoundTripWithImages() throws {
        let store = BeanStore(file: tempFile)
        store.updateSettings { $0.roasterSignature = "自家小烘" }

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40))
        let sampleImg = renderer.image { ctx in
            UIColor.systemBrown.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let photoName = try XCTUnwrap(store.savePhoto(sampleImg))

        var g = GreenBean()
        g.name = "带图生豆"
        g.labelImageFile = photoName
        store.addGreen(g)

        let archiveData = try store.exportBackup(includeImages: true)

        // 导入到全新的干净目录中验证数据库 + 设置 + 图片全部还原
        let dir2 = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("beancard-restore-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir2) }
        try FileManager.default.createDirectory(at: dir2, withIntermediateDirectories: true)

        let restoredStore = BeanStore(file: StoreFile(directory: dir2))
        let imgCount = try restoredStore.importBackup(archiveData)

        XCTAssertEqual(imgCount, 1)
        XCTAssertEqual(restoredStore.settings.roasterSignature, "自家小烘")
        XCTAssertEqual(restoredStore.greens.count, 1)
        XCTAssertNotNil(restoredStore.image(named: restoredStore.greens[0].labelImageFile))
    }

    @MainActor
    func testPureSwiftUICardExporterAllTemplatesAndThermalPDF() throws {
        var bean = RoastedBean()
        bean.name = "巴拿马翡翠庄园 绿标瑰夏"
        bean.nameEn = "PANAMA ESMERALDA GEISHA"
        bean.country = "巴拿马"
        bean.region = "波奎特"
        bean.process = "水洗"
        bean.variety = "瑰夏"
        bean.altitude = "1,750 m"
        bean.weightGrams = 150
        bean.score = 89.5
        bean.flavors = ["白桃", "佛手柑", "茉莉", "蜂蜜"]
        bean.dims = BeanDims(acidity: 8.8, sweetness: 8.6, body: 7.0, aftertaste: 8.5, clean: 9.2)
        bean.story = "入口清亮花香，中段白桃甜感饱满，尾韵干净悠长。"

        for tpl in CardTemplate.allCases {
            let sz: CardSize = (tpl == .thermal) ? .thermal50x70 : .portrait
            let spec = CardSpec(roasted: bean, roasterSignature: "自烘", style: CardStyle(template: tpl, size: sz))
            let png = CardExporter.renderPNG(spec: spec)
            XCTAssertNotNil(png, "模板 \(tpl.rawValue) 渲染 PNG 不应为空")
            let pdf = CardExporter.renderPDF(spec: spec)
            XCTAssertNotNil(pdf, "模板 \(tpl.rawValue) 渲染 PDF 不应为空")
            XCTAssertGreaterThan(pdf?.count ?? 0, 500)
        }
    }
}
