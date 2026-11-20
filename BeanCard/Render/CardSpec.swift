import Foundation
import CoreGraphics

/// 卡面数据：**界面唯一认的东西**，也是传给模板的唯一形状。
///
/// 熟豆 + 关联生豆在这里拍平：
/// - 熟豆没填的产地字段，回退到生豆（同一支豆的产区不会因为换了一锅就变）
/// - 风味取熟豆的；熟豆没写就用生豆商的「期待风味」
/// - 日期/重量/价格都预先格式化成字符串，模板不碰格式化逻辑
struct CardSpec: Hashable {
    var name: String
    var nameEn: String
    var country: String
    var region: String
    var farm: String
    var altitude: String
    var variety: String
    var process: String
    var roast: String
    var dateText: String
    var weightText: String
    var priceText: String
    var score: Double
    var flavors: [String]
    var dims: [Double]
    var story: String
    var style: CardStyle

    init(roasted bean: RoastedBean,
         green: GreenBean? = nil,
         style: CardStyle = CardStyle()) {

        func pick(_ a: String, _ b: String) -> String { a.isEmpty ? b : a }

        name = pick(bean.name, green?.name ?? "")
        nameEn = pick(bean.nameEn, green?.nameEn ?? "")
        country = pick(bean.country, green?.country ?? "")
        region = pick(bean.region, green?.region ?? "")
        farm = pick(bean.farm, green?.farm ?? "")
        altitude = pick(bean.altitude, green?.altitude ?? "")
        variety = pick(bean.variety, green?.variety ?? "")
        process = pick(bean.process, green?.process ?? "")

        roast = bean.level.short
        dateText = CardSpec.dayFormatter.string(from: bean.roastDate)
        weightText = bean.weightText
        priceText = bean.price > 0 ? "¥\(Int(bean.price))" : ""

        score = bean.score
        flavors = Array(bean.flavors.prefix(Flavor.maxOnCard))
        if flavors.isEmpty { flavors = Array((green?.flavors ?? []).prefix(Flavor.maxOnCard)) }
        dims = bean.dims.isEmpty ? [] : bean.dims.values
        story = bean.story
        self.style = style
    }

    /// 卡面「产区」那一行。国家 + 大区 + 庄园，缺哪个就少一段，不留空分隔符。
    var originLine: String {
        [country, region, farm].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var hasOrigin: Bool { !originLine.isEmpty }
    var hasDims: Bool { dims.count == 5 }

    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.dateFormat = "yyyy.MM.dd"
        return f
    }()

    /// 复制到剪贴板的文案（发朋友圈/小红书用）。
    var caption: String {
        var lines: [String] = []
        let title = nameEn.isEmpty ? name : "\(name) \(nameEn)"
        lines.append(title)
        if !originLine.isEmpty { lines.append(originLine) }
        if !variety.isEmpty || !process.isEmpty {
            lines.append([variety, process, altitude].filter { !$0.isEmpty }.joined(separator: " / "))
        }
        if !flavors.isEmpty { lines.append(flavors.joined(separator: " · ")) }
        if score > 0 { lines.append("SCA \(String(format: "%.1f", score))") }
        if !story.isEmpty { lines.append(story) }
        return lines.joined(separator: "\n")
    }
}
