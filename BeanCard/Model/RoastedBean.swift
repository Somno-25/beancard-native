import Foundation

/// 拼配熟豆的单个成分（既可由拼配烘焙自动生成，也可在熟豆编辑页手填）。
struct BlendComponent: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var greenID: UUID? = nil
    var name: String = ""
    var origin: String = ""
    var process: String = ""
    var variety: String = ""
    var grams: Double = 0
    var percentage: Int = 0

    init(id: UUID = UUID(),
         greenID: UUID? = nil,
         name: String = "",
         origin: String = "",
         process: String = "",
         variety: String = "",
         grams: Double = 0,
         percentage: Int = 0) {
        self.id = id
        self.greenID = greenID
        self.name = name
        self.origin = origin
        self.process = process
        self.variety = variety
        self.grams = grams
        self.percentage = percentage
    }

    var displayLabel: String {
        let title = !name.isEmpty ? name : origin
        if percentage > 0 { return "\(title) \(percentage)%" }
        if grams > 0 { return "\(title) \(Int(grams))g" }
        return title
    }
}

/// 熟豆：烘完之后真正用来日常追踪赏味期、记录消耗并出卡的那一支（支持单品与拼配）。
struct RoastedBean: Codable, Identifiable, Hashable {
    var id: UUID = UUID()

    var greenID: UUID?
    var greenName: String = ""

    /// 是否为拼配豆及其配方成分列表。
    var isBlend: Bool = false
    var components: [BlendComponent] = []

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
    var isFinished: Bool = false
    var price: Double = 0
    var score: Double = 0

    var flavors: [String] = []
    var dims: BeanDims = BeanDims()
    var story: String = ""

    var photoFile: String? = nil
    var preferredTemplate: CardTemplate? = nil
    var preferredSize: CardSize? = nil

    var notes: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init() {}

    enum CodingKeys: String, CodingKey {
        case id, greenID, greenName, isBlend, components
        case name, nameEn, country, region, farm, altitude, variety, process
        case level, roastDate, weightGrams, remainingGrams, isFinished, price, score
        case flavors, dims, story, photoFile, preferredTemplate, preferredSize, notes, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        greenID = try? c.decodeIfPresent(UUID.self, forKey: .greenID)
        greenName = (try? c.decodeIfPresent(String.self, forKey: .greenName)) ?? ""
        components = (try? c.decodeIfPresent([BlendComponent].self, forKey: .components)) ?? []
        isBlend = (try? c.decodeIfPresent(Bool.self, forKey: .isBlend)) ?? (components.count > 1)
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
        return isBlend ? "未命名拼配" : "未命名熟豆"
    }

    var originLine: String {
        if isBlend && !components.isEmpty {
            return components.map(\.displayLabel).joined(separator: " · ")
        }
        return [country, region, farm].filter { !$0.isEmpty }.joined(separator: " / ")
    }

    var remainingRatio: Double {
        guard weightGrams > 0, !isFinished else { return 0 }
        return min(1, max(0, remainingGrams / weightGrams))
    }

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
