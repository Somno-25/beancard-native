import Foundation

/// 熟豆：烘完之后真正用来出卡的那一支。
///
/// 产地信息可以从生豆继承（`greenID`），但**母本仍存在自己身上**：
/// 允许同一支生豆烘两锅、写成不同的风味描述，也允许脱离生豆单独建（买来的熟豆）。
struct RoastedBean: Codable, Identifiable, Hashable {
    var id: UUID = UUID()

    var greenID: UUID?
    var greenName: String = ""

    var name: String = ""
    var nameEn: String = ""
    var country: String = ""
    var region: String = ""
    var farm: String = ""
    var altitude: String = ""
    var variety: String = ""
    var process: String = ""

    var level: RoastLevel = .medium
    var roastDate: Date = Date()
    var weightGrams: Double = 0
    var remainingGrams: Double = 0
    var price: Double = 0
    var score: Double = 0          // SCA 分数，0 表示没打

    var flavors: [String] = []     // 最多 5 个（版式硬限制）
    var dims: BeanDims = BeanDims()
    var story: String = ""         // 卡面上那句小字

    var notes: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var displayTitle: String {
        if !name.isEmpty { return name }
        if !nameEn.isEmpty { return nameEn }
        return "未命名熟豆"
    }

    var originLine: String {
        [country, region, farm].filter { !$0.isEmpty }.joined(separator: " / ")
    }

    /// 卡片底栏那行「120g / 200g」。
    var weightText: String {
        if weightGrams <= 0 { return "" }
        if remainingGrams > 0 && remainingGrams < weightGrams {
            return "\(Int(remainingGrams))g/\(Int(weightGrams))g"
        }
        return "\(Int(weightGrams))g"
    }
}
