import Foundation

/// 生豆：买回来、还没烘的那一支。
///
/// 字段分三组：
/// 1. 产地（国家 / 大区 / 庄园 / 海拔 / 品种 / 处理法）
/// 2. 进货（产季 / 批次 / 生豆商 / 含水率 / 密度 / 总量 / 单价）
/// 3. 主观（风味期待 / 备注）
///
/// 全部给默认值，OCR 只填认得出的，认不出的留空——**不要猜**。
struct GreenBean: Codable, Identifiable, Hashable {
    var id: UUID = UUID()

    // 产地
    var name: String = ""          // 中文名，主标题
    var nameEn: String = ""
    var country: String = ""
    var region: String = ""
    var farm: String = ""          // 庄园 / 合作社 / 处理站
    var altitude: String = ""      // 保留原始写法：1,950 m / 1950 masl
    var variety: String = ""
    var process: String = ""

    // 进货
    var cropYear: String = ""      // 产季，如 2025-2026
    var batch: String = ""         // 批次号 / Lot
    var importer: String = ""      // 生豆商、进口商、出口商
    var moisture: String = ""      // 含水率 %
    var density: String = ""       // 密度 g/L
    var weightGrams: Double = 0    // 买入总量（克）
    var pricePerKg: Double = 0     // 每公斤价（元）

    // 主观
    var flavors: [String] = []     // 生豆商标的风味，作为「期待」保存
    var notes: String = ""

    var labelImageFile: String?    // 标签原图，存在 Application Support/BeanCard/labels 下
    var source: Source = .manual
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    enum Source: String, Codable {
        case manual   // 手填
        case ocr      // 拍照识别
    }

    init() {}

    enum CodingKeys: String, CodingKey {
        case id, name, nameEn, country, region, farm, altitude, variety, process
        case cropYear, batch, importer, moisture, density, weightGrams, pricePerKg
        case flavors, notes, labelImageFile, source, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        nameEn = (try? c.decodeIfPresent(String.self, forKey: .nameEn)) ?? ""
        country = (try? c.decodeIfPresent(String.self, forKey: .country)) ?? ""
        region = (try? c.decodeIfPresent(String.self, forKey: .region)) ?? ""
        farm = (try? c.decodeIfPresent(String.self, forKey: .farm)) ?? ""
        altitude = (try? c.decodeIfPresent(String.self, forKey: .altitude)) ?? ""
        variety = (try? c.decodeIfPresent(String.self, forKey: .variety)) ?? ""
        process = (try? c.decodeIfPresent(String.self, forKey: .process)) ?? ""
        cropYear = (try? c.decodeIfPresent(String.self, forKey: .cropYear)) ?? ""
        batch = (try? c.decodeIfPresent(String.self, forKey: .batch)) ?? ""
        importer = (try? c.decodeIfPresent(String.self, forKey: .importer)) ?? ""
        moisture = (try? c.decodeIfPresent(String.self, forKey: .moisture)) ?? ""
        density = (try? c.decodeIfPresent(String.self, forKey: .density)) ?? ""
        weightGrams = (try? c.decodeIfPresent(Double.self, forKey: .weightGrams)) ?? 0
        pricePerKg = (try? c.decodeIfPresent(Double.self, forKey: .pricePerKg)) ?? 0
        flavors = (try? c.decodeIfPresent([String].self, forKey: .flavors)) ?? []
        notes = (try? c.decodeIfPresent(String.self, forKey: .notes)) ?? ""
        labelImageFile = try? c.decodeIfPresent(String.self, forKey: .labelImageFile)
        source = (try? c.decodeIfPresent(Source.self, forKey: .source)) ?? .manual
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
        updatedAt = (try? c.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? Date()
    }

    /// 列表里显示的主标题：没中文名就用英文名，都没有就是「未命名生豆」。
    var displayTitle: String {
        if !name.isEmpty { return name }
        if !nameEn.isEmpty { return nameEn }
        return "未命名生豆"
    }

    /// 一行式产地，如「埃塞俄比亚 / 耶加雪菲 / 科契尔」。
    var originLine: String {
        [country, region, farm].filter { !$0.isEmpty }.joined(separator: " / ")
    }
}
