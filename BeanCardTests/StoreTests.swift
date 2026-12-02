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

    func testBlendRoastDeductsMultipleGreensAndWeightedCost() throws {
        let store = BeanStore(file: tempFile)
        var g1 = GreenBean()
        g1.name = "巴西喜拉多"
        g1.country = "巴西"
        g1.process = "日晒"
        g1.weightGrams = 1000
        g1.pricePerKg = 100
        g1.flavors = ["黑巧", "榛果"]
        store.addGreen(g1)

        var g2 = GreenBean()
        g2.name = "埃塞耶加"
        g2.country = "埃塞俄比亚"
        g2.process = "水洗"
        g2.weightGrams = 500
        g2.pricePerKg = 200
        g2.flavors = ["茉莉", "柑橘"]
        store.addGreen(g2)

        // 120g @ ¥100/kg (¥12) + 80g @ ¥200/kg (¥16) = ¥28 total -> 170g output -> ¥164.7059/kg
        let blend = store.commitBlendRoast(
            items: [(g1, 120), (g2, 80)],
            roastDate: Date(),
            level: .mediumDark,
            outputGrams: 170,
            roastedName: "意式一号拼配"
        )

        XCTAssertTrue(blend.isBlend)
        XCTAssertEqual(blend.components.count, 2)
        XCTAssertEqual(blend.components[0].percentage, 60)
        XCTAssertEqual(blend.components[1].percentage, 40)
        XCTAssertTrue(blend.originLine.contains("60%"))
        XCTAssertTrue(blend.originLine.contains("40%"))

        // 两支生豆库存均需原子扣减
        XCTAssertEqual(store.remaining(ofGreen: g1.id), 880, accuracy: 0.001)
        XCTAssertEqual(store.remaining(ofGreen: g2.id), 420, accuracy: 0.001)
        XCTAssertEqual(store.roasts(ofGreen: g1.id).count, 1)
        XCTAssertEqual(store.roasts(ofGreen: g2.id).count, 1)

        // 加权成本校验
        let batch = try XCTUnwrap(store.roasts.first)
        XCTAssertTrue(batch.isBlend)
        XCTAssertEqual(batch.gramsUsed(ofGreen: g1.id), 120, accuracy: 0.001)
        XCTAssertEqual(batch.gramsUsed(ofGreen: g2.id), 80, accuracy: 0.001)
        XCTAssertEqual(batch.cost ?? 0, 28.0, accuracy: 0.001)
        XCTAssertEqual(batch.costPerKgRoasted ?? 0, 28.0 / 0.17, accuracy: 0.01)

        // 删掉其中一支生豆：拼配熟豆与烘焙记录保留，仅对应外键置空
        store.deleteGreen(g1.id)
        XCTAssertEqual(store.roasted.count, 1)
        XCTAssertNil(store.roasted[0].components[0].greenID)
        XCTAssertEqual(store.roasted[0].components[1].greenID, g2.id)
        XCTAssertNil(store.roasts[0].inputs[0].greenID)
        XCTAssertEqual(store.roasts[0].inputs[1].greenID, g2.id)
    }

    @MainActor
    func testGreenBeanCardAndBlendCardRender() throws {
        let store = BeanStore(file: tempFile)
        var green = GreenBean()
        green.name = "哥伦比亚 粉红波旁"
        green.nameEn = "COLOMBIA PINK BOURBON"
        green.country = "哥伦比亚"
        green.region = "乌伊拉"
        green.process = "厌氧水洗"
        green.variety = "粉红波旁"
        green.altitude = "1,850 m"
        green.weightGrams = 1000
        green.moisture = "10.8%"
        green.density = "712 g/L"
        green.importer = "生豆商A"
        green.cropYear = "2026"
        green.flavors = ["西柚", "白花", "红茶"]
        store.addGreen(green)

        for tpl in CardTemplate.allCases {
            let sz: CardSize = (tpl == .thermal) ? .thermal40x30 : .portrait
            let spec = store.cardSpec(for: green, style: CardStyle(template: tpl, size: sz))
            XCTAssertTrue(spec.isGreenBean)
            XCTAssertEqual(spec.defaultHeaderTitle, "GREEN BEAN")
            let png = CardExporter.renderPNG(spec: spec)
            XCTAssertNotNil(png, "生豆模板 \(tpl.rawValue) 渲染 PNG 不应为空")
            let pdf = CardExporter.renderPDF(spec: spec)
            XCTAssertNotNil(pdf, "生豆模板 \(tpl.rawValue) 渲染 PDF 不应为空")
        }

        // 验证 40×30mm 生豆热敏贴纸可直接生成硕方 T50 Pro 打印作业
        let thermalSpec = store.cardSpec(for: green, style: CardStyle(template: .thermal, size: .thermal40x30))
        let thermalImg = try XCTUnwrap(CardExporter.renderPNG(spec: thermalSpec))
        let lines = try XCTUnwrap(SupvanProtocol.rasterize(image: thermalImg, widthMm: 40, lengthMm: 30))
        let buffers = SupvanProtocol.buildPrintBuffers(lines: lines, density: 8, paperType: .gap, printEnd: true)
        let job = SupvanProtocol.packJob(buffers: buffers, maxGroup: 4)
        XCTAssertFalse(job.chunks.isEmpty)

        // 拼配熟豆豆卡
        var blend = RoastedBean()
        blend.isBlend = true
        blend.name = "冬日暖阳拼配"
        blend.level = .medium
        blend.weightGrams = 250
        blend.components = [
            BlendComponent(name: "巴西", origin: "巴西", grams: 150, percentage: 60),
            BlendComponent(name: "耶加", origin: "埃塞", grams: 100, percentage: 40)
        ]
        let blendSpec = CardSpec(roasted: blend, style: CardStyle(template: .paper, size: .portrait))
        XCTAssertTrue(blendSpec.isBlend)
        XCTAssertEqual(blendSpec.defaultHeaderTitle, "HOUSE BLEND")
        XCTAssertNotNil(CardExporter.renderPNG(spec: blendSpec))
    }

    func testV05SettingsBackwardCompat() throws {
        // 模拟 v0.5.x 磁盘设置 JSON：缺少 thermalPrint 字段
        let legacySettings = """
        {
          "theme": "深色",
          "roasterSignature": "自烘小馆",
          "defaultTemplate": "纸感豆卡",
          "defaultSize": "竖版 4:5",
          "defaultBrewGrams": 16
        }
        """
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacySettings.utf8))
        XCTAssertEqual(decoded.theme, .dark)
        XCTAssertEqual(decoded.roasterSignature, "自烘小馆")
        XCTAssertEqual(decoded.defaultBrewGrams, 16, accuracy: 0.001)
        XCTAssertEqual(decoded.thermalPrint.defaultLabelSize, .thermal40x30)
        XCTAssertEqual(decoded.thermalPrint.density, 8)
        XCTAssertTrue(decoded.thermalPrint.ignoreNoChip)
        XCTAssertTrue(decoded.thermalPrint.mirrorHead)
    }

    func testBrewGuideImportMergeAndDedup() throws {
        let store = BeanStore(file: tempFile)
        var existing = GreenBean()
        existing.name = "豆卡原有生豆"
        existing.weightGrams = 500
        store.addGreen(existing)

        // 生成一张合法的 16x16 Base64 JPEG 用于验证 Brew Guide 豆袋图还原
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16))
        let img = renderer.image { ctx in
            UIColor.systemOrange.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        let b64 = try XCTUnwrap(img.jpegData(compressionQuality: 0.8)?.base64EncodedString())
        let dataURL = "data:image/jpeg;base64,\(b64)"

        let bgJSON = """
        {
          "exportDate": "2026-12-02T05:00:00+08:00",
          "data": {
            "coffeeBeans": [
              {
                "id": "bg-green-1",
                "timestamp": 1764600000000,
                "name": "蓝色火山庄园",
                "roaster": "生豆商X",
                "beanState": "green",
                "capacity": "1000",
                "remaining": "750",
                "price": "120",
                "purchaseDate": "2026-11-10",
                "flavor": ["杏脯", "黄桃", "草莓"],
                "image": "\(dataURL)",
                "blendComponents": [{
                  "country": "哥斯达黎加",
                  "region": "西部山谷",
                  "process": "厌氧日晒",
                  "variety": ["埃塞原生种", "Heirloom"],
                  "altitude": "1650-1700M"
                }]
              },
              {
                "id": "bg-roasted-1",
                "timestamp": 1764650000000,
                "name": "蓝色火山 浅烘一锅",
                "beanState": "roasted",
                "sourceGreenBeanId": "bg-green-1",
                "roastLevel": "浅度烘焙",
                "roastDate": "2026-11-28",
                "capacity": "200",
                "remaining": "0",
                "price": "68",
                "flavor": ["杏脯", "红糖"],
                "overallRating": 4.5,
                "notes": "甜感突出",
                "blendComponents": [{
                  "country": "哥斯达黎加",
                  "process": "厌氧日晒"
                }]
              },
              {
                "id": "bg-blend-1",
                "timestamp": 1764660000000,
                "name": "冬日意式拼配",
                "beanType": "espresso",
                "roastLevel": "中深烘焙",
                "roastDate": "2026-11-29",
                "capacity": "250",
                "remaining": "180",
                "flavor": ["黑巧", "榛果"],
                "blendComponents": [
                  { "percentage": 60, "country": "巴西", "process": "日晒" },
                  { "percentage": 40, "country": "埃塞俄比亚", "process": "水洗" }
                ]
              }
            ]
          }
        }
        """

        let payload = Data(bgJSON.utf8)
        XCTAssertTrue(BrewGuideImport.isBrewGuideJSON(payload))

        let s1 = try store.mergeBrewGuideBackup(payload)
        XCTAssertEqual(s1.addedGreens, 1)
        XCTAssertEqual(s1.addedRoasted, 2)
        XCTAssertEqual(s1.savedImages, 1)
        XCTAssertEqual(s1.skippedDuplicates, 0)

        // 原有生豆不能被覆盖
        XCTAssertEqual(store.greens.count, 2)
        let importedGreen = try XCTUnwrap(store.greens.first { $0.name == "蓝色火山庄园" })
        XCTAssertEqual(importedGreen.weightGrams, 750, accuracy: 0.01)
        XCTAssertEqual(importedGreen.pricePerKg, 120, accuracy: 0.5)
        XCTAssertEqual(importedGreen.country, "哥斯达黎加")
        XCTAssertEqual(importedGreen.variety, "埃塞原生种 / Heirloom")
        XCTAssertNotNil(store.image(named: importedGreen.labelImageFile))

        // 熟豆外键 & 喝完状态
        let single = try XCTUnwrap(store.roasted.first { $0.name == "蓝色火山 浅烘一锅" })
        XCTAssertEqual(single.greenID, importedGreen.id)
        XCTAssertEqual(single.level, .light)
        XCTAssertTrue(single.isFinished)
        XCTAssertTrue(single.story.contains("4.5/5"))

        // 拼配熟豆
        let blend = try XCTUnwrap(store.roasted.first { $0.name == "冬日意式拼配" })
        XCTAssertTrue(blend.isBlend)
        XCTAssertEqual(blend.components.count, 2)
        XCTAssertEqual(blend.components[0].percentage, 60)
        XCTAssertEqual(blend.remainingGrams, 180, accuracy: 0.01)

        // 重复导入同一份文件应全部去重跳过
        let s2 = try store.mergeBrewGuideBackup(payload)
        XCTAssertEqual(s2.totalAdded, 0)
        XCTAssertEqual(s2.skippedDuplicates, 3)
        XCTAssertEqual(store.greens.count, 2)
        XCTAssertEqual(store.roasted.count, 2)
    }

    func testUpdateRoastSyncsLinkedRoastedBeanAndDefaultCardThumb() throws {
        let store = BeanStore(file: tempFile)
        XCTAssertEqual(store.settings.thumbStyle, .card, "v0.9 默认应采用迷你豆卡缩略图")

        var g = GreenBean()
        g.name = "同步测试豆"
        g.weightGrams = 1000
        store.addGreen(g)

        let roasted = store.commitRoast(green: store.greens[0],
                                        roastDate: Date(timeIntervalSince1970: 1_760_000_000),
                                        level: .light,
                                        inputGrams: 200,
                                        outputGrams: 170)
        store.consumeRoasted(roasted.id, grams: 20) // remaining = 150
        let batchID = try XCTUnwrap(store.roasts.first?.id)

        let newDate = Date(timeIntervalSince1970: 1_761_000_000)
        store.updateRoast(batchID) { b in
            b.roastDate = newDate
            b.level = .medium
            b.outputGrams = 180 // +10g delta -> remaining should become 160
        }

        let updatedRoasted = try XCTUnwrap(store.roasted(roasted.id))
        XCTAssertEqual(updatedRoasted.level, .medium)
        XCTAssertEqual(updatedRoasted.roastDate.timeIntervalSince1970, newDate.timeIntervalSince1970, accuracy: 1)
        XCTAssertEqual(updatedRoasted.weightGrams, 180, accuracy: 0.01)
        XCTAssertEqual(updatedRoasted.remainingGrams, 160, accuracy: 0.01)
    }

    func testLabelScannerApplyToRoastedBean() throws {
        var parsed = ParsedLabel()
        parsed.name = "耶加雪菲 沃卡"
        parsed.country = "埃塞俄比亚"
        parsed.process = "日晒"
        parsed.variety = "Heirloom"
        parsed.weightGrams = 200
        parsed.price = 78
        parsed.flavors = ["草莓", "蓝莓", "蜂蜜"]
        parsed.importer = "某精品烘焙商"

        var roasted = RoastedBean()
        LabelScanner.apply(parsed, to: &roasted, overwrite: true)

        XCTAssertEqual(roasted.name, "耶加雪菲 沃卡")
        XCTAssertEqual(roasted.country, "埃塞俄比亚")
        XCTAssertEqual(roasted.process, "日晒")
        XCTAssertEqual(roasted.weightGrams, 200, accuracy: 0.01)
        XCTAssertEqual(roasted.remainingGrams, 200, accuracy: 0.01)
        XCTAssertEqual(roasted.price, 78, accuracy: 0.01)
        XCTAssertEqual(roasted.flavors, ["草莓", "蓝莓", "蜂蜜"])
        XCTAssertTrue(roasted.story.contains("某精品烘焙商"))
    }
}
