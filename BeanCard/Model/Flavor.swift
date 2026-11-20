import Foundation

/// 风味词表：12 个，和网页 v2 完全一致。
///
/// 为什么要固定词表而不是自由输入：
/// 1. 卡片上最多放 5 个，字体排版按词宽算过；
/// 2. 每个词绑一个颜色，情绪色块模板靠它的色点；
/// 3. 拍照识别时把自由文本归一到这里，写错字也能匹配上。
enum Flavor: String, CaseIterable, Identifiable {
    case jasmine = "茉莉"
    case citrus = "柑橘"
    case berry = "莓果"
    case tropical = "热带水果"
    case honey = "蜂蜜"
    case caramel = "焦糖"
    case nutty = "坚果"
    case cocoa = "可可"
    case spice = "香料"
    case wine = "酒香"
    case smoky = "烟熏"
    case herbal = "草本"

    var id: String { rawValue }

    /// 每个风味的代表色（十六进制，卡片色点 / 胶囊用）。
    var hex: String {
        switch self {
        case .jasmine: return "C9A7D8"
        case .citrus: return "E8B33C"
        case .berry: return "C2456A"
        case .tropical: return "E9784A"
        case .honey: return "E0A93B"
        case .caramel: return "B8752E"
        case .nutty: return "A97C50"
        case .cocoa: return "6B4A33"
        case .spice: return "B4543A"
        case .wine: return "8E5A6E"
        case .smoky: return "4A4A4A"
        case .herbal: return "6E8B5A"
        }
    }

    /// 把任意文字归一到词表：先精确匹配，再看同义词，
    /// 都匹配不上返回 nil（**不要硬塞一个最接近的**，那会让卡面说谎）。
    static func match(_ text: String) -> Flavor? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !t.isEmpty else { return nil }

        if let exact = allCases.first(where: { $0.rawValue == text.trimmingCharacters(in: .whitespacesAndNewlines) }) {
            return exact
        }
        for (flavor, words) in synonyms {
            if words.contains(where: { t.contains($0) }) { return flavor }
        }
        return nil
    }

    /// 同义词表：中英都收，够覆盖常见标签写法。
    static let synonyms: [Flavor: [String]] = [
        .jasmine: ["茉莉", "白花", "花香", "jasmine", "floral white"],
        .citrus: ["柑橘", "柠檬", "橙", "柚子", "citrus", "lemon", "orange", "bergamot"],
        .berry: ["莓", "蓝莓", "草莓", "樱桃", "berry", "blueberry", "strawberry", "cherry"],
        .tropical: ["热带", "芒果", "菠萝", "百香果", "tropical", "mango", "pineapple", "passion"],
        .honey: ["蜂蜜", "蜜", "honey"],
        .caramel: ["焦糖", "太妃", "红糖", "caramel", "toffee", "brown sugar"],
        .nutty: ["坚果", "杏仁", "榛果", "核桃", "nut", "almond", "hazelnut", "walnut"],
        .cocoa: ["可可", "巧克力", "黑巧", "cocoa", "chocolate"],
        .spice: ["香料", "肉桂", "丁香", "spice", "cinnamon", "clove"],
        .wine: ["酒香", "红酒", "威士忌", "发酵", "wine", "whisky", "rum"],
        .smoky: ["烟熏", "炭", "smoky", "smoke"],
        .herbal: ["草本", "青草", "茶", "herbal", "grass", "tea"],
    ]

    /// 卡面最多 5 个（版式硬限制，超过会被截断）。
    static let maxOnCard = 5
}
