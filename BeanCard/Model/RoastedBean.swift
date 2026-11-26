import Foundation

/// 熟豆：烘完之后真正用来日常追踪赏味期、记录消耗并出卡的那一支。
///
/// 产地信息可以从生豆继承（`greenID`），但母本仍存在自己身上：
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
    var isFinished: Bool = false       // 显式「已喝完」状态，即使没填净重也能标记
    var price: Double = 0
    var score: Double = 0              // SCA 分数，0 表示没打

    var flavors: [String] = []         // 最多 5 个（版式硬限制，支持自定义风味词）
    var dims: BeanDims = BeanDims()
    var story: String = ""             // 卡面上那句小字

    var photoFile: String? = nil       // 熟豆独立配图；nil 时自动回退到关联生豆的标签图
    var preferredTemplate: CardTemplate? = nil
    var preferredSize: CardSize? = nil

    var notes: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init() {}

    enum CodingKeys: String, CodingKey {
        case id, greenID, greenName, name, nameEn, country, region, farm, altitude, variety, process
        case level, roastDate, weightGrams, remainingGrams, isFinished, price, score
        case flavors, dims, story, photoFile, preferredTemplate, preferredSize, notes, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        greenID = try? c.decodeIfPresent(UUID.self, forKey: .greenID)
        greenName = (try? c.decodeIfPresent(String.self, forKey: .greenName)) ?? ""
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        nameEn = (try? c.decodeIfPresent(String.self, forKey: .nameEn)) ?? ""
        country = (try? c.decodeIfPresent(String.self, forKey: .country)) ?? ""
        region = (try? c.decodeIfPresent(String.self, forKey: .region)) ?? ""
        farm = (try? c.decodeIfPresent(String.self, forKey: .farm)) ?? ""
        altitude = (try? c.decodeIfPresent(String.self, forKey: .altitude)) ?? ""
        variety = (try? c.decodeIfPresent(String.self, forKey: .variety)) ?? ""
        process = (try? c.decodeIfPresent(String.self, forKey: .process)) ?? ""
        level = (try? c.decodeIfPresent(RoastLevel.self, forKey: .level)) ?? .medium
        roastDate = (try? c.decodeIfPresent(Date.self, forKey: .roastDate)) ?? Date()
        weightGrams = (try? c.decodeIfPresent(Double.self, forKey: .weightGrams)) ?? 0
        remainingGrams = (try? c.decodeIfPresent(Double.self, forKey: .remainingGrams)) ?? weightGrams
        if let f = try? c.decodeIfPresent(Bool.self, forKey: .isFinished) {
            isFinished = f
        } else {
            isFinished = weightGrams > 0 && remainingGrams <= 0
        }
        price = (try? c.decodeIfPresent(Double.self, forKey: .price)) ?? 0
        score = (try? c.decodeIfPresent(Double.self, forKey: .score)) ?? 0
        flavors = (try? c.decodeIfPresent([String].self, forKey: .flavors)) ?? []
        dims = (try? c.decodeIfPresent(BeanDims.self, forKey: .dims)) ?? BeanDims()
        story = (try? c.decodeIfPresent(String.self, forKey: .story)) ?? ""
        photoFile = try? c.decodeIfPresent(String.self, forKey: .photoFile)
        preferredTemplate = try? c.decodeIfPresent(CardTemplate.self, forKey: .preferredTemplate)
        preferredSize = try? c.decodeIfPresent(CardSize.self, forKey: .preferredSize)
        notes = (try? c.decodeIfPresent(String.self, forKey: .notes)) ?? ""
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
        updatedAt = (try? c.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? Date()
    }

    var displayTitle: String {
        if !name.isEmpty { return name }
        if !nameEn.isEmpty { return nameEn }
        return "未命名熟豆"
    }

    var originLine: String {
        [country, region, farm].filter { !$0.isEmpty }.joined(separator: " / ")
    }

    /// 剩余比例（0...1）。
    var remainingRatio: Double {
        guard weightGrams > 0, !isFinished else { return 0 }
        return min(1, max(0, remainingGrams / weightGrams))
    }

    /// 卡片底栏那行重量显示：卡面上印净含量更规整；列表里则显示剩余/总量。
    var cardWeightText: String {
        guard weightGrams > 0 else { return "" }
        return "\(Int(weightGrams))g"
    }

    var weightText: String {
        if weightGrams <= 0 { return "" }
        if isFinished { return "0g/\(Int(weightGrams))g" }
        if remainingGrams >= 0 && remainingGrams < weightGrams {
            return "\(Int(remainingGrams))g/\(Int(weightGrams))g"
        }
        return "\(Int(weightGrams))g"
    }
}
