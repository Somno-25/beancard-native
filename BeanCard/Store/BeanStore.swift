import Foundation
import Observation
import UIKit

/// 单一数据源。视图只跟它说话，它只跟 `StoreFile` 说话。
@Observable
final class BeanStore {

    private(set) var database: BeanDatabase
    /// 上一次保存失败的原因；界面顶部挂一条细提示，不要弹窗打断。
    private(set) var lastProblem: String?

    private let file: StoreFile
    private let imageCache = NSCache<NSString, UIImage>()

    init(file: StoreFile = .default) {
        self.file = file
        self.imageCache.countLimit = 80
        let (db, problem) = file.loadOrRecover()
        self.database = db
        self.lastProblem = problem
    }

    // MARK: - 读

    var greens: [GreenBean] { database.greensSorted }
    var roasted: [RoastedBean] { database.roastedSorted }
    var roasts: [RoastBatch] { database.roasts.sorted { $0.roastDate > $1.roastDate } }
    var settings: AppSettings { database.settings }

    func green(_ id: UUID?) -> GreenBean? { database.green(id: id) }
    func roasted(_ id: UUID?) -> RoastedBean? { database.roasted(id: id) }
    func remaining(ofGreen id: UUID) -> Double { database.greenRemaining(id) }
    func roasts(ofGreen id: UUID) -> [RoastBatch] { database.roasts(ofGreen: id) }
    func roastBatch(forRoasted id: UUID) -> RoastBatch? { database.roastBatch(forRoasted: id) }

    func phase(of bean: RoastedBean, now: Date = Date()) -> BeanPhaseInfo {
        BeanPhaseCalculator.info(roastDate: bean.roastDate, level: bean.level, now: now)
    }

    /// 熟豆实际显示的照片：优先用熟豆自己配的图，没有就沿用关联生豆的标签图。
    func effectivePhotoFile(for bean: RoastedBean) -> String? {
        if let own = bean.photoFile, !own.isEmpty { return own }
        return green(bean.greenID)?.labelImageFile
    }

    /// 构造某支熟豆的完整 `CardSpec`（合并生豆产地、烘焙批次失重、个人署名）。
    func cardSpec(for bean: RoastedBean, style: CardStyle? = nil) -> CardSpec {
        let linkedGreen = green(bean.greenID)
        let batch = roastBatch(forRoasted: bean.id)
        let resolvedStyle = style ?? CardStyle(
            template: bean.preferredTemplate ?? settings.defaultTemplate,
            size: bean.preferredSize ?? settings.defaultSize
        )
        return CardSpec(roasted: bean,
                        green: linkedGreen,
                        batch: batch,
                        roasterSignature: settings.roasterSignature,
                        style: resolvedStyle)
    }

    // MARK: - 照片

    func image(named fileName: String?) -> UIImage? {
        guard let fileName, !fileName.isEmpty else { return nil }
        let key = fileName as NSString
        if let cached = imageCache.object(forKey: key) { return cached }
        guard let loaded = file.loadImage(named: fileName) else { return nil }
        imageCache.setObject(loaded, forKey: key)
        return loaded
    }

    @discardableResult
    func savePhoto(_ image: UIImage) -> String? {
        do {
            let name = try file.saveImage(image)
            if let reloaded = file.loadImage(named: name) {
                imageCache.setObject(reloaded, forKey: name as NSString)
            }
            return name
        } catch {
            lastProblem = error.localizedDescription
            return nil
        }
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

    // MARK: 偏好设置

    func updateSettings(_ change: (inout AppSettings) -> Void) {
        mutate { change(&$0.settings) }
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

    /// 快捷扣减克数（比如一次手冲 -15g）。扣到 0 自动标记为已喝完。
    func consumeRoasted(_ id: UUID, grams: Double) {
        guard grams > 0 else { return }
        updateRoasted(id) { bean in
            if bean.weightGrams > 0 {
                let next = max(0, bean.remainingGrams - grams)
                bean.remainingGrams = next
                if next <= 0 { bean.isFinished = true }
            }
        }
    }

    /// 一键标记喝完。
    func markRoastedFinished(_ id: UUID) {
        updateRoasted(id) { bean in
            bean.remainingGrams = 0
            bean.isFinished = true
        }
    }

    /// 误标喝完后重新恢复为在喝。
    func reopenRoasted(_ id: UUID) {
        updateRoasted(id) { bean in
            bean.isFinished = false
            if bean.weightGrams > 0 && bean.remainingGrams <= 0 {
                bean.remainingGrams = min(bean.weightGrams, settings.defaultBrewGrams)
            }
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
        bean.isFinished = false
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
        imageCache.removeAllObjects()
        mutate { $0 = db.migrated() }
    }

    func importJSON(_ data: Data) throws {
        _ = try importBackup(data)
    }

    @discardableResult
    func importBackup(_ data: Data) throws -> Int {
        let (db, imgCount) = try file.importArchiveOrJSON(data)
        replaceAll(with: db)
        return imgCount
    }

    func exportJSON() throws -> Data {
        try file.exportData(database)
    }

    func exportBackup(includeImages: Bool = true) throws -> Data {
        try file.exportArchive(database, includeImages: includeImages)
    }

    func clearProblem() { lastProblem = nil }
}
