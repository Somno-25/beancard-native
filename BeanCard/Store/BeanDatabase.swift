import Foundation

/// 整个 App 的数据，一次全量读写。
///
/// `schema` 是给未来的自己留的：改结构时 +1，`migrate()` 里按版本号补。
struct BeanDatabase: Codable, Equatable {
    var schema: Int = 2
    var greens: [GreenBean] = []
    var roasts: [RoastBatch] = []
    var roasted: [RoastedBean] = []

    static let currentSchema = 2

    var isEmpty: Bool { greens.isEmpty && roasts.isEmpty && roasted.isEmpty }

    // MARK: - 查询

    func green(id: UUID?) -> GreenBean? {
        guard let id else { return nil }
        return greens.first { $0.id == id }
    }

    func roasted(id: UUID?) -> RoastedBean? {
        guard let id else { return nil }
        return roasted.first { $0.id == id }
    }

    /// 某支生豆还剩多少克。没有烘焙记录就返回买入总量。
    func greenRemaining(_ greenID: UUID) -> Double {
        guard let g = green(id: greenID) else { return 0 }
        let used = roasts.filter { $0.greenID == greenID }.reduce(0) { $0 + $1.inputGrams }
        return max(0, g.weightGrams - used)
    }

    /// 某支生豆烘过几次。
    func roastCount(ofGreen id: UUID) -> Int {
        roasts.filter { $0.greenID == id }.count
    }

    /// 熟豆列表默认排序：新烘的在前；同一天按名字。
    var roastedSorted: [RoastedBean] {
        roasted.sorted {
            if $0.roastDate != $1.roastDate { return $0.roastDate > $1.roastDate }
            return $0.displayTitle < $1.displayTitle
        }
    }

    var greensSorted: [GreenBean] {
        greens.sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: - 迁移

    /// 从旧版本（或网页导出的 JSON）读上来之后调用。
    ///
    /// v1 是网页早期的扁平豆库（只有熟豆、没有生豆和烘焙），
    /// 迁移策略：全部当熟豆，`greenID` 置空，不编造生豆。
    static func decode(from data: Data) throws -> BeanDatabase {
        // 网页版（v2 三张表 / v1 扁平数组）优先走导入器
        if let imported = try? WebImport.database(from: data) {
            return imported.migrated()
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let db = try? decoder.decode(BeanDatabase.self, from: data) {
            return db.migrated()
        }
        throw StoreError.unreadable
    }

    /// 补齐缺失字段、去重、修好悬空外键。
    func migrated() -> BeanDatabase {
        var db = self
        db.schema = Self.currentSchema

        // 熟豆的 greenID 指向不存在的生豆 → 置空（保留 greenName 快照）
        let greenIDs = Set(db.greens.map(\.id))
        for i in db.roasted.indices {
            if let gid = db.roasted[i].greenID, !greenIDs.contains(gid) {
                db.roasted[i].greenID = nil
            }
        }
        let roastedIDs = Set(db.roasted.map(\.id))
        for i in db.roasts.indices {
            if let rid = db.roasts[i].roastedID, !roastedIDs.contains(rid) {
                db.roasts[i].roastedID = nil
            }
        }

        // 卡面最多 5 个风味，多的截掉（模板本来就放不下）
        for i in db.roasted.indices where db.roasted[i].flavors.count > Flavor.maxOnCard {
            db.roasted[i].flavors = Array(db.roasted[i].flavors.prefix(Flavor.maxOnCard))
        }
        return db
    }
}

extension ISO8601DateFormatter {
    /// 只到天，用于 `2026-11-18` 这种。
    static let dayOnly: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}

enum StoreError: LocalizedError {
    case unreadable
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .unreadable: return "数据文件读不出来，已用空库启动"
        case .writeFailed(let m): return "保存失败：\(m)"
        }
    }
}
