import Foundation

/// 一次烘焙记录：入多少生豆、出多少熟豆、什么时候烘的、用的什么机器。
///
/// 存在的意义是**让库存说得清**：生豆剩下多少 = 买入 - 所有烘焙记录的入豆之和；
/// 成本也能落到每一批上（`greenPricePerKg` 存快照，生豆改价不影响历史记录）。
struct RoastBatch: Codable, Identifiable, Hashable {
    var id: UUID = UUID()

    var greenID: UUID?             // 关联生豆；生豆被删就置空，靠快照名保留可读性
    var greenName: String = ""     // 快照，避免生豆改名后历史记录变空
    var greenPricePerKg: Double = 0 // 快照，用来算这批的成本

    var roastedID: UUID?           // 产出的熟豆
    var roastedName: String = ""   // 快照

    var roastDate: Date = Date()
    var level: RoastLevel = .medium
    var inputGrams: Double = 0     // 入豆
    var outputGrams: Double = 0    // 出豆
    var machine: String = ""
    var notes: String = ""
    var createdAt: Date = Date()

    /// 失重率。入豆为 0 时返回 nil，界面显示「—」而不是 0%。
    var lossRate: Double? {
        guard inputGrams > 0 else { return nil }
        return (inputGrams - outputGrams) / inputGrams
    }

    /// 这批的原料成本（元）。没有单价就返回 nil。
    var cost: Double? {
        guard greenPricePerKg > 0, inputGrams > 0 else { return nil }
        return greenPricePerKg * inputGrams / 1000
    }

    /// 每公斤熟豆成本，用来给熟豆定价做参考。
    var costPerKgRoasted: Double? {
        guard let cost, outputGrams > 0 else { return nil }
        return cost / (outputGrams / 1000)
    }
}
