import Foundation
import CoreGraphics

/// 卡面数据：**渲染层唯一认的东西**。
///
/// 熟豆 + 关联生豆 + 烘焙批次 + 个人署名在这里拍平：
/// - 熟豆没填的产地字段，自动回退到关联生豆；
/// - 风味优先取熟豆，没有则取生豆商的「期待风味」；
/// - 日期/重量/价格/批次号都预先格式化成干净字符串，模板只管排版。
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
    var roastFull: String
    var dateText: String
    var weightText: String
    var priceText: String
    var score: Double
    var flavors: [String]
    var dims: [Double]
    var story: String
    var roasterSignature: String
    var batchCode: String
    var lossRateText: String
    var style: CardStyle

    init(roasted bean: RoastedBean,
         green: GreenBean? = nil,
         batch: RoastBatch? = nil,
         roasterSignature: String = "",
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
        roastFull = bean.level.rawValue
        dateText = CardSpec.dayFormatter.string(from: bean.roastDate)
        weightText = bean.cardWeightText
        priceText = bean.price > 0 ? "¥\(Int(bean.price))" : ""

        score = bean.score
        flavors = Array(bean.flavors.prefix(Flavor.maxOnCard))
        if flavors.isEmpty { flavors = Array((green?.flavors ?? []).prefix(Flavor.maxOnCard)) }
        dims = bean.dims.isEmpty ? [] : bean.dims.values
        story = bean.story.trimmingCharacters(in: .whitespacesAndNewlines)
        self.roasterSignature = roasterSignature.trimmingCharacters(in: .whitespacesAndNewlines)

        let rawBatch = (green?.batch ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        batchCode = rawBatch.isEmpty ? "R\(CardSpec.compactDayFormatter.string(from: bean.roastDate))" : rawBatch

        if let rate = batch?.lossRate {
            lossRateText = String(format: "失重 %.1f%%", rate * 100)
        } else {
            lossRateText = ""
        }
        self.style = style
    }

    var displayTitle: String {
        if !name.isEmpty { return name }
        if !nameEn.isEmpty { return nameEn }
        return "未命名熟豆"
    }

    /// 卡面「产地」一行：国家 · 大区 · 庄园，缺哪项就省哪项。
    var originLine: String {
        [country, region, farm].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// 短产地（热敏小贴纸用）：优先「国家 · 大区」，没有再退回庄园。
    var compactOrigin: String {
        let base = [country, region].filter { !$0.isEmpty }.joined(separator: " · ")
        if !base.isEmpty { return base }
        return farm
    }

    var hasOrigin: Bool { !originLine.isEmpty }
    var hasDims: Bool { dims.count == 5 }

    /// 确定性装饰条码宽度序列（仅用于视觉档案编号感）。
    var barcodeWidths: [CGFloat] {
        var hash: UInt64 = 5381
        for scalar in (displayTitle + dateText + batchCode).unicodeScalars {
            hash = ((hash << 5) &+ hash) &+ UInt64(scalar.value)
        }
        var bars: [CGFloat] = []
        for i in 0..<24 {
            hash = (hash &* 1103515245 &+ 12345) & 0x7fffffff
            let thick = (hash % 3 == 0) || (i == 0) || (i == 23)
            bars.append(thick ? 2.1 : 1.0)
        }
        return bars
    }

    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.dateFormat = "yyyy.MM.dd"
        return f
    }()

    static let compactDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyMMdd"
        return f
    }()

    /// 复制到剪贴板的分享文案（朋友圈 / 小红书）。
    var caption: String {
        var lines: [String] = []
        let title = nameEn.isEmpty ? displayTitle : "\(displayTitle) \(nameEn)"
        lines.append(title)
        if !originLine.isEmpty { lines.append(originLine) }
        let meta = [variety, process, altitude, roastFull].filter { !$0.isEmpty }
        if !meta.isEmpty { lines.append(meta.joined(separator: " / ")) }
        if !flavors.isEmpty { lines.append("风味：\(flavors.joined(separator: " · "))") }
        if score > 0 { lines.append("SCA \(String(format: "%.1f", score))") }
        if !story.isEmpty { lines.append(story) }
        if !roasterSignature.isEmpty { lines.append("— \(roasterSignature) · \(dateText)") }
        return lines.joined(separator: "\n")
    }
}
