import Foundation

/// 拼配烘焙里的单支生豆投料明细。
struct RoastInput: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var greenID: UUID?
    var greenName: String = ""
    var greenPricePerKg: Double = 0
    var inputGrams: Double = 0

    init(id: UUID = UUID(),
         greenID: UUID? = nil,
         greenName: String = "",
         greenPricePerKg: Double = 0,
         inputGrams: Double = 0) {
        self.id = id
        self.greenID = greenID
        self.greenName = greenName
        self.greenPricePerKg = greenPricePerKg
        self.inputGrams = inputGrams
    }
}

/// 一次烘焙记录：支持「单品」与「多生豆拼配」。
///
/// 存在的意义是让每支生豆的库存和加权成本说得清：
/// - 单品时兼容旧版 `greenID` + `inputGrams`；
/// - 拼配时由 `inputs` 记录每支生豆各自投入的克数与单价快照。
struct RoastBatch: Codable, Identifiable, Hashable {
    var id: UUID = UUID()

    var greenID: UUID?              // 单品时的关联生豆；拼配时为 nil（看 inputs）
    var greenName: String = ""      // 快照
    var greenPricePerKg: Double = 0 // 单品单价快照

    /// 拼配投料明细（≥2 支时为拼配；空数组表示单品，完全兼容旧数据）。
    var inputs: [RoastInput] = []

    var roastedID: UUID?
    var roastedName: String = ""

    var roastDate: Date = Date()
    var level: RoastLevel = .medium
    var inputGrams: Double = 0      // 总入豆量
    var outputGrams: Double = 0     // 出豆量
    var machine: String = ""
    var notes: String = ""
    var createdAt: Date = Date()

    init() {}

    enum CodingKeys: String, CodingKey {
        case id, greenID, greenName, greenPricePerKg, inputs
        case roastedID, roastedName, roastDate, level, inputGrams, outputGrams, machine, notes, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        greenID = try? c.decodeIfPresent(UUID.self, forKey: .greenID)
        greenName = (try? c.decodeIfPresent(String.self, forKey: .greenName)) ?? ""
        greenPricePerKg = (try? c.decodeIfPresent(Double.self, forKey: .greenPricePerKg)) ?? 0
        inputs = (try? c.decodeIfPresent([RoastInput].self, forKey: .inputs)) ?? []
        roastedID = try? c.decodeIfPresent(UUID.self, forKey: .roastedID)
        roastedName = (try? c.decodeIfPresent(String.self, forKey: .roastedName)) ?? ""
        roastDate = (try? c.decodeIfPresent(Date.self, forKey: .roastDate)) ?? Date()
        level = (try? c.decodeIfPresent(RoastLevel.self, forKey: .level)) ?? .medium
        inputGrams = (try? c.decodeIfPresent(Double.self, forKey: .inputGrams)) ?? 0
        outputGrams = (try? c.decodeIfPresent(Double.self, forKey: .outputGrams)) ?? 0
        machine = (try? c.decodeIfPresent(String.self, forKey: .machine)) ?? ""
        notes = (try? c.decodeIfPresent(String.self, forKey: .notes)) ?? ""
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
    }

    var isBlend: Bool { inputs.count > 1 }

    /// 某支生豆在这一炉中消耗了多少克（同时支持单品与拼配）。
    func gramsUsed(ofGreen id: UUID) -> Double {
        if !inputs.isEmpty {
            return inputs.filter { $0.greenID == id }.reduce(0) { $0 + $1.inputGrams }
        }
        return greenID == id ? inputGrams : 0
    }

    /// 失重率。
    var lossRate: Double? {
        guard inputGrams > 0 else { return nil }
        return (inputGrams - outputGrams) / inputGrams
    }

    /// 本炉原料总成本（元）：拼配按各支生豆单价加权求和。
    var cost: Double? {
        if !inputs.isEmpty {
            let priced = inputs.filter { $0.greenPricePerKg > 0 && $0.inputGrams > 0 }
            guard !priced.isEmpty else { return nil }
            return priced.reduce(0) { $0 + ($1.greenPricePerKg * $1.inputGrams / 1000.0) }
        }
        guard greenPricePerKg > 0, inputGrams > 0 else { return nil }
        return greenPricePerKg * inputGrams / 1000.0
    }

    /// 每公斤熟豆折算成本（元/kg）。
    var costPerKgRoasted: Double? {
        guard let cost, outputGrams > 0 else { return nil }
        return cost / (outputGrams / 1000.0)
    }
}
