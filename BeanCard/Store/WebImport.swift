import Foundation

/// 导入网页版导出的 JSON（`beancard.db.v2` / `beancard.lib.v1`）。
///
/// 为什么要做：你已经用网页版录过几支豆了，换 App 不该从零开始。
/// 网页的 id 是字符串（`uid()` 生成的），这里统一换成 UUID，
/// 并用「旧 id → 新 UUID」的映射修好外键。
enum WebImport {

    static func database(from data: Data) throws -> BeanDatabase? {
        let decoder = JSONDecoder()

        if let web = try? decoder.decode(WebDatabase.self, from: data) {
            var db = BeanDatabase()
            var greenMap: [String: UUID] = [:]
            var roastedMap: [String: UUID] = [:]

            for g in web.greens {
                var bean = GreenBean()
                let newID = UUID()
                greenMap[g.id ?? ""] = newID
                bean.id = newID
                bean.name = g.name ?? ""
                bean.nameEn = g.en ?? ""
                bean.country = g.country ?? ""
                bean.region = g.region ?? ""
                bean.farm = g.farm ?? ""
                bean.altitude = g.altitude ?? ""
                bean.variety = g.variety ?? ""
                bean.process = g.process ?? ""
                bean.cropYear = g.cropYear ?? ""
                bean.batch = g.batch ?? ""
                bean.importer = g.importer ?? ""
                bean.moisture = g.moisture ?? ""
                bean.density = g.density ?? ""
                bean.weightGrams = g.weight ?? 0
                bean.pricePerKg = g.price ?? 0
                bean.flavors = g.flavors ?? []
                bean.notes = g.notes ?? ""
                bean.source = .manual
                bean.createdAt = Date(timeIntervalSince1970: (g.created ?? 0) / 1000)
                bean.updatedAt = Date(timeIntervalSince1970: (g.updated ?? 0) / 1000)
                db.greens.append(bean)
            }

            for r in web.roasted {
                var bean = RoastedBean()
                let newID = UUID()
                roastedMap[r.id ?? ""] = newID
                bean.id = newID
                bean.greenID = greenMap[r.greenId ?? ""]
                bean.greenName = r.greenName ?? ""
                bean.name = r.name ?? ""
                bean.nameEn = r.en ?? ""
                bean.country = r.country ?? ""
                bean.region = r.region ?? ""
                bean.farm = r.farm ?? ""
                bean.altitude = r.altitude ?? ""
                bean.variety = r.variety ?? ""
                bean.process = r.process ?? ""
                bean.level = RoastLevel(rawValue: r.roast ?? "") ?? .medium
                bean.roastDate = Date(timeIntervalSince1970: (r.date ?? 0) / 1000)
                bean.weightGrams = r.weight ?? 0
                bean.remainingGrams = r.remaining ?? bean.weightGrams
                bean.price = r.price ?? 0
                bean.score = r.score ?? 0
                bean.flavors = Array((r.flavors ?? []).prefix(Flavor.maxOnCard))
                if let d = r.dims, d.count == 5 {
                    bean.dims = BeanDims(acidity: d[0], sweetness: d[1], body: d[2],
                                         aftertaste: d[3], clean: d[4])
                }
                bean.story = r.story ?? ""
                bean.createdAt = Date(timeIntervalSince1970: (r.created ?? 0) / 1000)
                bean.updatedAt = Date(timeIntervalSince1970: (r.updated ?? 0) / 1000)
                db.roasted.append(bean)
            }

            for b in web.roasts {
                var batch = RoastBatch()
                batch.greenID = greenMap[b.greenId ?? ""]
                batch.greenName = b.greenName ?? ""
                batch.roastedID = roastedMap[b.roastedId ?? ""]
                batch.roastedName = b.roastedName ?? ""
                batch.roastDate = Date(timeIntervalSince1970: (b.date ?? 0) / 1000)
                batch.level = RoastLevel(rawValue: b.level ?? "") ?? .medium
                batch.inputGrams = b.input ?? 0
                batch.outputGrams = b.output ?? 0
                db.roasts.append(batch)
            }

            return db.isEmpty ? nil : db
        }

        // v1：扁平豆库数组（只有熟豆）
        if let legacy = try? decoder.decode([WebLegacyBean].self, from: data), !legacy.isEmpty {
            var db = BeanDatabase()
            db.roasted = legacy.map { b in
                var r = RoastedBean()
                r.name = b.name ?? ""
                r.nameEn = b.en ?? ""
                r.country = b.country ?? ""
                r.region = b.region ?? ""
                r.farm = b.farm ?? ""
                r.altitude = b.altitude ?? ""
                r.variety = b.variety ?? ""
                r.process = b.process ?? ""
                r.level = RoastLevel(rawValue: b.roast ?? "") ?? .medium
                if let s = b.date, !s.isEmpty {
                    r.roastDate = ISO8601DateFormatter.dayOnly.date(from: s) ?? Date()
                }
                r.weightGrams = Double((b.weight ?? "").replacingOccurrences(of: "g", with: "")) ?? 0
                r.remainingGrams = r.weightGrams
                r.price = Double((b.price ?? "").replacingOccurrences(of: "¥", with: "")) ?? 0
                r.score = b.score ?? 0
                r.flavors = Array((b.flavors ?? []).prefix(Flavor.maxOnCard))
                r.story = b.story ?? ""
                if let d = b.dims, d.count == 5 {
                    r.dims = BeanDims(acidity: d[0], sweetness: d[1], body: d[2],
                                      aftertaste: d[3], clean: d[4])
                }
                return r
            }
            return db
        }

        return nil
    }
}

// MARK: - 网页 v2 的形状（字段名照抄 JSON，允许缺）

struct WebDatabase: Decodable {
    var greens: [WebGreen] = []
    var roasted: [WebRoasted] = []
    var roasts: [WebRoast] = []

    enum CodingKeys: String, CodingKey { case green, greens, roasted, roasts }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let a = try c.decodeIfPresent([WebGreen].self, forKey: .green) {
            greens = a
        } else if let b = try c.decodeIfPresent([WebGreen].self, forKey: .greens) {
            greens = b
        }
        roasted = try c.decodeIfPresent([WebRoasted].self, forKey: .roasted) ?? []
        roasts = try c.decodeIfPresent([WebRoast].self, forKey: .roasts) ?? []
    }
}

struct WebGreen: Decodable {
    var id: String?
    var name: String?
    var en: String?
    var country: String?
    var region: String?
    var farm: String?
    var altitude: String?
    var variety: String?
    var process: String?
    var cropYear: String?
    var batch: String?
    var importer: String?
    var moisture: String?
    var density: String?
    var weight: Double?
    var price: Double?
    var flavors: [String]?
    var notes: String?
    var created: Double?
    var updated: Double?
}

struct WebRoasted: Decodable {
    var id: String?
    var greenId: String?
    var greenName: String?
    var name: String?
    var en: String?
    var country: String?
    var region: String?
    var farm: String?
    var altitude: String?
    var variety: String?
    var process: String?
    var roast: String?
    var date: Double?
    var weight: Double?
    var remaining: Double?
    var price: Double?
    var score: Double?
    var flavors: [String]?
    var dims: [Double]?
    var story: String?
    var created: Double?
    var updated: Double?
}

struct WebRoast: Decodable {
    var greenId: String?
    var greenName: String?
    var roastedId: String?
    var roastedName: String?
    var date: Double?
    var level: String?
    var input: Double?
    var output: Double?
}

struct WebLegacyBean: Decodable {
    var name: String?
    var en: String?
    var country: String?
    var region: String?
    var farm: String?
    var altitude: String?
    var variety: String?
    var process: String?
    var roast: String?
    var date: String?
    var weight: String?
    var price: String?
    var score: Double?
    var flavors: [String]?
    var story: String?
    var dims: [Double]?
}
