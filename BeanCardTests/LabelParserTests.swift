import XCTest
@testable import BeanCard

/// 用真实标签的写法做用例。这些字符串都是生豆商标签上真会出现的格式。
final class LabelParserTests: XCTestCase {

    func testFullChineseLabel() {
        let text = """
        埃塞俄比亚 耶加雪菲 科契尔
        ETHIOPIA YIRGACHEFFE KOCHE
        产区: 耶加雪菲
        庄园: 科契尔合作社
        海拔: 1,950 m
        品种: Heirloom
        处理法: 水洗
        产季: 2025-2026
        批次: EC-2025-118
        生豆商: 某某生豆贸易
        含水率: 10.8%
        密度: 812
        风味: 茉莉、柑橘、蜂蜜
        """
        let p = LabelParser.parse(text)

        XCTAssertEqual(p.country, "埃塞俄比亚")
        XCTAssertEqual(p.region, "耶加雪菲")
        XCTAssertEqual(p.farm, "科契尔合作社")
        XCTAssertEqual(p.altitude, "1,950 m")
        XCTAssertEqual(p.variety, "Heirloom")
        XCTAssertEqual(p.process, "水洗")
        XCTAssertEqual(p.cropYear, "2025-2026")
        XCTAssertEqual(p.batch, "EC-2025-118")
        XCTAssertEqual(p.importer, "某某生豆贸易")
        XCTAssertEqual(p.moisture, "10.8%")
        XCTAssertEqual(p.density, "812")
        XCTAssertEqual(p.flavors, ["茉莉", "柑橘", "蜂蜜"])
        XCTAssertEqual(p.name, "埃塞俄比亚 耶加雪菲 科契尔")
    }

    func testAnaerobicTakesPriorityOverNatural() {
        // 「厌氧日晒」应当识别成厌氧，不是日晒——处理法优先级
        let p = LabelParser.parse("哥伦比亚 厌氧日晒 粉红波旁")
        XCTAssertEqual(p.process, "厌氧")
        XCTAssertEqual(p.country, "哥伦比亚")
    }

    func testEnglishOnly() {
        let p = LabelParser.parse("""
        PANAMA GEISHA
        Finca La Esmeralda
        Altitude 1600 masl
        Washed
        Notes: jasmine, bergamot, honey
        """)
        XCTAssertEqual(p.country, "巴拿马")
        XCTAssertEqual(p.altitude, "1,600 m")
        XCTAssertEqual(p.process, "水洗")
        XCTAssertEqual(p.flavors, ["茉莉", "柑橘", "蜂蜜"])
    }

    func testEmptyInputDoesNotCrash() {
        let p = LabelParser.parse("")
        XCTAssertTrue(p.hits.isEmpty)
        XCTAssertEqual(p.flavors, [])
    }

    func testNoFabrication() {
        // 标签上没有的东西必须是空的，不能靠「常见值」补
        let p = LabelParser.parse("云南 保山 水洗")
        XCTAssertEqual(p.country, "中国云南")
        XCTAssertTrue(p.altitude.isEmpty)
        XCTAssertTrue(p.moisture.isEmpty)
        XCTAssertNil(p.price)
    }

    func testFlavorCappedAtFive() {
        let p = LabelParser.parse("""
        风味: 茉莉、柑橘、莓果、热带水果、蜂蜜、焦糖、坚果
        """)
        XCTAssertEqual(p.flavors.count, Flavor.maxOnCard)
    }
}
