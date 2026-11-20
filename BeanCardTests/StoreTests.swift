import XCTest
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

        // 新建一个 store 从磁盘读回来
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

        // 失重率 15%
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
        // 再存一次产生 .bak
        var g2 = g
        g2.name = "第二支"
        store.addGreen(g2)

        // 砸掉主文件
        try Data("{{{ 坏掉的 json".utf8).write(to: tempFile.url)

        let recovered = BeanStore(file: tempFile)
        XCTAssertFalse(recovered.greens.isEmpty, "应当从 .bak 恢复出数据")
        XCTAssertNotNil(recovered.lastProblem)
    }

    func testPhaseBoundaries() throws {
        let cal = Calendar(identifier: .gregorian)
        let roast = cal.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let light = RoastLevel.light   // 养豆 7 天，赏味到第 45 天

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
        // 网页 v2 的导出形状（key 是单数，id 是字符串，时间是毫秒）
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

        var bean = RoastedBean()
        bean.name = "科契尔 一号"
        bean.level = .light
        bean.weightGrams = 200
        // 熟豆没填产区，应当回退到生豆

        let spec = CardSpec(roasted: bean, green: green)
        XCTAssertEqual(spec.name, "科契尔 一号")
        XCTAssertEqual(spec.country, "埃塞俄比亚")
        XCTAssertEqual(spec.originLine, "埃塞俄比亚 · 耶加雪菲")
        XCTAssertEqual(spec.flavors, ["茉莉"])
        XCTAssertFalse(spec.hasDims, "没填五维就不该画条")
    }
}
