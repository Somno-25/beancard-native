import Foundation
import Observation

/// 单一数据源。视图只跟它说话，它只跟 `StoreFile` 说话。
///
/// 用 `@Observable`（iOS 17）而不是 `ObservableObject`：
/// 只有真正读到的属性才触发重绘，三张表各自订阅，列表不会因为改备注而整页刷新。
@Observable
final class BeanStore {

    private(set) var database: BeanDatabase
    /// 上一次保存失败的原因；界面顶部挂一条细提示，不要弹窗打断。
    private(set) var lastProblem: String?

    private let file: StoreFile

    init(file: StoreFile = .default) {
        self.file = file
        let (db, problem) = file.loadOrRecover()
        self.database = db
        self.lastProblem = problem
    }

    // MARK: - 读

    var greens: [GreenBean] { database.greensSorted }
    var roasted: [RoastedBean] { database.roastedSorted }
    var roasts: [RoastBatch] { database.roasts.sorted { $0.roastDate > $1.roastDate } }

    func green(_ id: UUID?) -> GreenBean? { database.green(id: id) }
    func roasted(_ id: UUID?) -> RoastedBean? { database.roasted(id: id) }
    func remaining(ofGreen id: UUID) -> Double { database.greenRemaining(id) }

    func phase(of bean: RoastedBean, now: Date = Date()) -> BeanPhaseInfo {
        BeanPhaseCalculator.info(roastDate: bean.roastDate, level: bean.level, now: now)
    }

    // MARK: - 写（全部走 mutate + save，不暴露裸数组）

    private func mutate(_ change: (inout BeanDatabase) -> Void) {
        var next = database
        change(&next)
        database = next
        persist()
    }

    private func persist() {
        do {
            try file.save(database)
            if lastProblem?.contains("保存") == true { lastProblem = nil }
        } catch {
            lastProblem = error.localizedDescription
        }
    }

    // MARK: 生豆

    @discardableResult
    func addGreen(_ bean: GreenBean) -> GreenBean {
        var b = bean
        b.updatedAt = Date()
        mutate { $0.greens.append(b) }
        return b
    }

    func updateGreen(_ id: UUID, _ change: (inout GreenBean) -> Void) {
        mutate { db in
            guard let i = db.greens.firstIndex(where: { $0.id == id }) else { return }
            change(&db.greens[i])
            db.greens[i].updatedAt = Date()
        }
    }

    /// 删生豆：不删它的烘焙记录和熟豆，只把外键置空、保留名字快照。
    /// 理由：豆子喝完了但「我烘过它」这件事要留在历史里。
    func deleteGreen(_ id: UUID) {
        mutate { db in
            db.greens.removeAll { $0.id == id }
            for i in db.roasts.indices where db.roasts[i].greenID == id {
                db.roasts[i].greenID = nil
            }
            for i in db.roasted.indices where db.roasted[i].greenID == id {
                db.roasted[i].greenID = nil
            }
        }
    }

    // MARK: 熟豆

    @discardableResult
    func addRoasted(_ bean: RoastedBean) -> RoastedBean {
        var b = bean
        b.updatedAt = Date()
        mutate { $0.roasted.append(b) }
        return b
    }

    func updateRoasted(_ id: UUID, _ change: (inout RoastedBean) -> Void) {
        mutate { db in
            guard let i = db.roasted.firstIndex(where: { $0.id == id }) else { return }
            change(&db.roasted[i])
            db.roasted[i].updatedAt = Date()
        }
    }

    func deleteRoasted(_ id: UUID) {
        mutate { db in
            db.roasted.removeAll { $0.id == id }
            for i in db.roasts.indices where db.roasts[i].roastedID == id {
                db.roasts[i].roastedID = nil
            }
        }
    }

    // MARK: 烘焙（一次操作改三张表，必须原子）

    /// 烘一锅：记一条烘焙、减生豆库存、加一支熟豆。
    ///
    /// 做成一个函数而不是让界面调三次，是因为中间任何一步失败都会让
    /// 「生豆少了但熟豆没出现」，之后很难查。
    @discardableResult
    func commitRoast(green: GreenBean,
                     roastDate: Date,
                     level: RoastLevel,
                     inputGrams: Double,
                     outputGrams: Double,
                     roastedName: String? = nil,
                     machine: String = "",
                     notes: String = "") -> RoastedBean {

        let trimmed = roastedName?.trimmingCharacters(in: .whitespaces) ?? ""
        let name = trimmed.isEmpty ? green.displayTitle : trimmed

        var bean = RoastedBean()
        bean.greenID = green.id
        bean.greenName = green.name
        bean.name = name
        bean.nameEn = green.nameEn
        bean.country = green.country
        bean.region = green.region
        bean.farm = green.farm
        bean.altitude = green.altitude
        bean.variety = green.variety
        bean.process = green.process
        bean.level = level
        bean.roastDate = roastDate
        bean.weightGrams = outputGrams
        bean.remainingGrams = outputGrams
        bean.flavors = Array(green.flavors.prefix(Flavor.maxOnCard))

        var batch = RoastBatch()
        batch.greenID = green.id
        batch.greenName = green.name
        batch.greenPricePerKg = green.pricePerKg
        batch.roastedID = bean.id
        batch.roastedName = name
        batch.roastDate = roastDate
        batch.level = level
        batch.inputGrams = inputGrams
        batch.outputGrams = outputGrams
        batch.machine = machine
        batch.notes = notes

        mutate { db in
            db.roasted.append(bean)
            db.roasts.append(batch)
        }
        return bean
    }

    func updateRoast(_ id: UUID, _ change: (inout RoastBatch) -> Void) {
        mutate { db in
            guard let i = db.roasts.firstIndex(where: { $0.id == id }) else { return }
            change(&db.roasts[i])
        }
    }

    func deleteRoast(_ id: UUID) {
        mutate { db in
            db.roasts.removeAll { $0.id == id }
        }
    }

    // MARK: 整体替换（导入 / 清空）

    func replaceAll(with db: BeanDatabase) {
        mutate { $0 = db.migrated() }
    }

    func importJSON(_ data: Data) throws {
        let db = try file.importData(data)
        replaceAll(with: db)
    }

    func exportJSON() throws -> Data {
        try file.exportData(database)
    }

    func clearProblem() { lastProblem = nil }
}
