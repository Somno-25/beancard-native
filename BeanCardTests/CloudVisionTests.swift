import XCTest
@testable import BeanCard

final class CloudVisionTests: XCTestCase {

    func testParseCleanGreenBeanJSON() throws {
        let raw = """
        {
          "name": "花魁 8.0",
          "nameEn": "HAMBELA WAMENA",
          "country": "Ethiopia",
          "region": "古吉 罕贝拉",
          "farm": "Buku Abel 处理站",
          "altitude": "2100-2250 MASL",
          "variety": "74110 / Heirloom",
          "process": "日晒",
          "importer": "裂豆师",
          "batch": "GUJI-26-08",
          "cropYear": "2025/26",
          "moisture": "10.6",
          "density": "735 g/L",
          "weightGrams": 1000,
          "pricePerKg": 138,
          "flavors": ["白桃", "草莓", "茉莉", "蜂蜜", "佛手柑", "多余第六个"]
        }
        """

        let parsed = try XCTUnwrap(CloudVisionExtractor.parseJSON(raw))
        XCTAssertEqual(parsed.name, "花魁 8.0")
        XCTAssertEqual(parsed.nameEn, "HAMBELA WAMENA")
        XCTAssertEqual(parsed.country, "埃塞俄比亚")
        XCTAssertEqual(parsed.region, "古吉 罕贝拉")
        XCTAssertEqual(parsed.farm, "Buku Abel 处理站")
        XCTAssertEqual(parsed.altitude, "2100-2250 m")
        XCTAssertEqual(parsed.variety, "74110 / Heirloom")
        XCTAssertEqual(parsed.process, "日晒")
        XCTAssertEqual(parsed.importer, "裂豆师")
        XCTAssertEqual(parsed.batch, "GUJI-26-08")
        XCTAssertEqual(parsed.cropYear, "2025/26")
        XCTAssertEqual(parsed.moisture, "10.6%")
        XCTAssertEqual(parsed.density, "735 g/L")
        XCTAssertEqual(parsed.weightGrams ?? 0, 1000, accuracy: 0.001)
        XCTAssertEqual(parsed.price ?? 0, 138, accuracy: 0.001)
        XCTAssertEqual(parsed.flavors, ["白桃", "草莓", "茉莉", "蜂蜜", "佛手柑"])
    }

    func testParseNoisyExternalAIResponseWithMarkdownFence() throws {
        let noisy = """
        好的，这是我从你发的生豆标签里提取的 JSON：

        ```json
        {
          "name": "巴拿马 翡翠庄园 绿标瑰夏",
          "country": "巴拿马",
          "region": "波奎特",
          "altitude": "1750",
          "process": "水洗",
          "variety": "瑰夏",
          "batch": "未标注",
          "importer": "N/A",
          "flavors": ["茉莉", "白桃", "锁鲜装", "柑橘"]
        }
        ```

        如果有需要补充的字段可以告诉我！
        """

        let parsed = try XCTUnwrap(CloudVisionExtractor.parseJSON(noisy))
        XCTAssertEqual(parsed.name, "巴拿马 翡翠庄园 绿标瑰夏")
        XCTAssertEqual(parsed.altitude, "1750 m")
        XCTAssertTrue(parsed.batch.isEmpty, "未标注占位符应被过滤")
        XCTAssertTrue(parsed.importer.isEmpty, "N/A 占位符应被过滤")
        XCTAssertEqual(parsed.flavors, ["茉莉", "白桃", "柑橘"], "广告词应被过滤")
    }

    func testParseBrewGuideBlendComponentsShape() throws {
        let brewGuideShape = """
        {
          "name": "哥伦比亚 粉红波旁",
          "capacity": "500",
          "flavor": ["红柚", "乌龙茶", "蔗糖"],
          "blendComponents": [{
            "origin": "哥伦比亚 慧兰",
            "estate": "圣何塞庄园",
            "processingStation": "El Paraiso",
            "process": "厌氧水洗",
            "variety": "粉红波旁"
          }]
        }
        """

        let parsed = try XCTUnwrap(CloudVisionExtractor.parseJSON(brewGuideShape))
        XCTAssertEqual(parsed.name, "哥伦比亚 粉红波旁")
        XCTAssertEqual(parsed.country, "哥伦比亚")
        XCTAssertEqual(parsed.region, "慧兰")
        XCTAssertEqual(parsed.farm, "圣何塞庄园 · El Paraiso")
        XCTAssertEqual(parsed.process, "厌氧水洗")
        XCTAssertEqual(parsed.variety, "粉红波旁")
        XCTAssertEqual(parsed.weightGrams ?? 0, 500, accuracy: 0.001)
        XCTAssertEqual(parsed.flavors, ["红柚", "乌龙茶", "蔗糖"])
    }

    func testZeroKeyJSONRoutingInLabelExtractor() async {
        let raw = #"{"name":"肯尼亚 AA","country":"肯尼亚","variety":"SL28/34","process":"水洗"}"#
        let draft = await LabelExtractor.shared.extract(text: raw)
        XCTAssertEqual(draft.engine, .pastedJSON)
        XCTAssertEqual(draft.parsed.name, "肯尼亚 AA")
        XCTAssertEqual(draft.parsed.variety, "SL28/34")
    }

    func testSettingsBackwardCompatibilityAndNoKeyInExport() throws {
        let v030Settings = #"{"theme":"深色","roasterSignature":"自烘","defaultBrewGrams":18}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(v030Settings.utf8))
        XCTAssertEqual(decoded.theme, .dark)
        XCTAssertEqual(decoded.roasterSignature, "自烘")
        XCTAssertFalse(decoded.visionAI.enabled)
        XCTAssertEqual(decoded.visionAI.preset, .qiniu)

        var db = BeanDatabase()
        db.settings.visionAI.enabled = true
        db.settings.visionAI.model = "doubao-seed-2.0-mini"
        let exported = try StoreFile(directory: FileManager.default.temporaryDirectory).exportData(db)
        let text = String(data: exported, encoding: .utf8) ?? ""
        XCTAssertFalse(text.contains("apiKey"), "导出 JSON 不应包含任何 API Key 字段")
    }
}
