import Foundation
import CoreGraphics

/// 传给网页模板的 JSON 形状。
///
/// 字段名必须和 `prototype.html` 里 `buildBody(tpl, size, d)` 读的 `d` 完全一致：
/// `name / en / country / region / farm / altitude / variety / process /
///  roast / date / weight / price / score / flavors / dims / story`。
///
/// 之所以单独一个类型而不是直接序列化 `CardSpec`：Swift 的命名习惯
/// （nameEn、dateText）和 JS 的短名不同，混着改容易两边都错。
struct CardPayload: Codable, Hashable {
    var name: String
    var en: String
    var country: String
    var region: String
    var farm: String
    var altitude: String
    var variety: String
    var process: String
    var roast: String
    var date: String
    var weight: String
    var price: String
    var score: Double
    var flavors: [String]
    var dims: [Double]
    var story: String

    init(spec: CardSpec) {
        name = spec.name
        en = spec.nameEn
        country = spec.country
        region = spec.region
        farm = spec.farm
        altitude = spec.altitude
        variety = spec.variety
        process = spec.process
        roast = spec.roast
        date = spec.dateText
        weight = spec.weightText
        price = spec.priceText
        score = spec.score
        flavors = spec.flavors
        dims = spec.dims
        story = spec.story
    }

    /// 给 `evaluateJavaScript` 用的 JSON 字面量（不包在字符串里）。
    func jsonLiteral() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard let data = try? encoder.encode(self),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }
}

/// 「渲染一张卡」的完整请求：模板 + 尺寸 + 数据。
/// 网页端、原生端、批量导出都走这一个结构。
struct CardRequest: Hashable {
    var spec: CardSpec
    var template: CardTemplate
    var size: CardSize

    init(spec: CardSpec) {
        self.spec = spec
        self.template = spec.style.template
        self.size = spec.style.size
    }

    /// 生成一段能直接在页面上跑的 JS，返回值是 SVG 字符串。
    ///
    /// 必须调 `renderCard` 而不是 `buildSVG`：后者只 return 一个字符串，
    /// 不会写进 DOM —— WebView 上就是一片空白（曾经就是这么白屏的）。
    func svgJavaScript() -> String {
        let payload = CardPayload(spec: spec).jsonLiteral()
        return "window.renderCard('\(template.key)', '\(size.rawValue)', \(payload))"
    }

    /// 导出 PNG 时的目标像素尺寸（2x）。
    var exportPixels: CGSize {
        let base = size.pixels
        let s = CardStyle.exportScale
        return CGSize(width: base.width * s, height: base.height * s)
    }
}
