import Foundation

/// 整个 App 的数据，一次全量读写。
///
/// `schema` 用于版本迁移：v3 加入了 `settings`（主题/个人烘焙署名）与熟豆完饮/配图字段，
/// 完全向后兼容 v2 本地 JSON 与网页版导出的 JSON。
struct BeanDatabase: Codable, Equatable {
    var schema: Int = 3
    var brewSources: [String: BrewSource] = [:]
    var greens: [GreenBean] = []
    var roasts: [RoastBatch] = []
    var roasted: [RoastedBean] = []
    var settings: AppSettings = AppSettings()

    static let currentSchema = 3

    init(schema: Int = 3,
         greens: [GreenBean] = [],
         roasts: [RoastBatch] = [],
         roasted: [RoastedBean] = [],
         settings: AppSettings = AppSettings()) {
        self.schema = schema
        self.greens = greens
        self.roasts = roasts
        self.roasted = roasted
        self.settings = settings
    }

    enum CodingKeys: String, CodingKey {
        case schema, greens, roasts, roasted, settings, brewSources
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        brewSources = try c.decodeIfPresent([String: BrewSource].self, forKey: .brewSources) ?? [:]
        schema = (try? c.decodeIfPresent(Int.self, forKey: .schema)) ?? 2
        greens = (try? c.decodeIfPresent([GreenBean].self, forKey: .greens)) ?? []
        roasts = (try? c.decodeIfPresent([RoastBatch].self, forKey: .roasts)) ?? []
        roasted = (try? c.decodeIfPresent([RoastedBean].self, forKey: .roasted)) ?? []
        settings = (try? c.decodeIfPresent(AppSettings.self, forKey: .settings)) ?? AppSettings()
    }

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

    /// 某支生豆还剩多少克（同时统计单品烘焙与拼配烘焙中的消耗）。
    func greenRemaining(_ greenID: UUID) -> Double {
        guard let g = green(id: greenID) else { return 0 }
        if let remaining = brewRecord(greenID)?.remoteRemaining { return remaining }
        let used = roasts.reduce(0.0) { $0 + $1.gramsUsed(ofGreen: greenID) }
        return max(0, g.weightGrams - used)
    }

    /// 某支生豆参与的所有烘焙记录（含单品与拼配，最新在前）。
    func roasts(ofGreen id: UUID) -> [RoastBatch] {
        roasts.filter { $0.gramsUsed(ofGreen: id) > 0 || $0.greenID == id }
            .sorted { $0.roastDate > $1.roastDate }
    }

    /// 某支熟豆对应的烘焙记录（如果有）。
    func roastBatch(forRoasted id: UUID) -> RoastBatch? {
        roasts.first { $0.roastedID == id }
    }

    /// 某支生豆烘过几次（含拼配）。
    func roastCount(ofGreen id: UUID) -> Int {
        roasts(ofGreen: id).count
    }

    /// 熟豆列表默认排序：在喝的在前、已喝完沉底；组内按烘焙日期新到旧。
    var roastedSorted: [RoastedBean] {
        roasted.sorted {
            if $0.isFinished != $1.isFinished { return !$0.isFinished }
            if $0.roastDate != $1.roastDate { return $0.roastDate > $1.roastDate }
            return $0.displayTitle < $1.displayTitle
        }
    }

    var greensSorted: [GreenBean] {
        greens.sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: - 迁移

    /// 从旧版本（或网页导出的 JSON）读上来之后调用。
    static func decode(from data: Data) throws -> BeanDatabase {
        // 1) 原生 JSON 一定带整型 "schema"，先精确命中，避免吞掉网页版 JSON
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           obj["schema"] is Int {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let db = try? decoder.decode(BeanDatabase.self, from: data) {
                return db.migrated()
            }
        }

        // 2) 网页版（v2 三张表 / v1 扁平数组）
        if let imported = try? WebImport.database(from: data) {
            return imported.migrated()
        }

        // 3) 兜底：手工删掉 schema 字段的原生对象
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           (obj["greens"] != nil || obj["roasted"] != nil || obj["roasts"] != nil) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let db = try? decoder.decode(BeanDatabase.self, from: data) {
                return db.migrated()
            }
        }
        throw StoreError.unreadable
    }

    /// 补齐缺失字段、修好悬空外键。
    func migrated() -> BeanDatabase {
        var db = self
        db.schema = Self.currentSchema

        let greenIDs = Set(db.greens.map(\.id))
        for i in db.roasted.indices {
            if let gid = db.roasted[i].greenID, !greenIDs.contains(gid) {
                db.roasted[i].greenID = nil
            }
            for j in db.roasted[i].components.indices {
                if let gid = db.roasted[i].components[j].greenID, !greenIDs.contains(gid) {
                    db.roasted[i].components[j].greenID = nil
                }
            }
        }
        let roastedIDs = Set(db.roasted.map(\.id))
        for i in db.roasts.indices {
            if let rid = db.roasts[i].roastedID, !roastedIDs.contains(rid) {
                db.roasts[i].roastedID = nil
            }
            if let gid = db.roasts[i].greenID, !greenIDs.contains(gid) {
                db.roasts[i].greenID = nil
            }
            for j in db.roasts[i].inputs.indices {
                if let gid = db.roasts[i].inputs[j].greenID, !greenIDs.contains(gid) {
                    db.roasts[i].inputs[j].greenID = nil
                }
            }
        }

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
        case .unreadable: return "数据文件读不出来，请确认是豆卡导出的备份文件"
        case .writeFailed(let m): return "保存失败：\(m)"
        }
    }
}
