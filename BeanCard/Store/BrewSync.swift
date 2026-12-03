import Foundation
import CryptoKit
import UIKit

struct BrewIssue: LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

struct BrewRecord: Codable, Equatable {
    var id: UUID
    var hash: String
    var green: Bool
    var archived = false
    var remoteRemaining: Double?
}

struct BrewSource: Codable, Equatable {
    var records: [String: BrewRecord] = [:]
    var etag: String?
    var checked = Date()
    var summary = ""
}

extension BeanDatabase {
    func brewRecord(_ id: UUID) -> BrewRecord? {
        for source in brewSources.values {
            if let match = source.records.values.first(where: { $0.id == id }) { return match }
        }
        return nil
    }
}

struct BrewSnapshot {
    struct Row {
        let key: String
        let green: Bool
        let name: String
        let hash: String
        let fields: [String: Any]
    }
    let rows: [Row]
    static let limit = 64 * 1024 * 1024

    init(data: Data) throws {
        guard data.count <= Self.limit,
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let inner = root["data"] as? [String: Any],
              let beans = inner["coffeeBeans"] as? [[String: Any]] else {
            throw BrewIssue("缺少完整的 Brew Guide 豆库快照，或文件超过 64 MB。")
        }
        var keys = Set<String>()
        rows = try beans.enumerated().map { index, fields in
            guard let key = fields["id"] as? String, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  keys.insert(key).inserted, let name = fields["name"] as? String,
                  !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw BrewIssue("第 \(index + 1) 条豆子缺少名称、ID 或 ID 重复。请在 Brew Guide 修正后重试。")
            }
            let bytes = try JSONSerialization.data(withJSONObject: fields, options: .sortedKeys)
            let hash = Data(SHA256.hash(data: bytes)).base64EncodedString()
            return Row(key: key, green: (fields["beanState"] as? String)?.lowercased() == "green",
                       name: name, hash: hash, fields: fields)
        }
    }

    func applying(to db: inout BeanDatabase, sourceKey: String, etag: String?,
                  links: [String: UUID], saveImage: (UIImage) -> String?) throws -> String {
        var source = db.brewSources[sourceKey] ?? BrewSource()
        var changed: [[String: Any]] = []
        var ids: [String: UUID] = [:]
        var greenNames: [String: String] = [:]
        var added = 0, updated = 0, archived = 0
        for row in rows {
            let old = source.records[row.key]
            guard old == nil || old?.green == row.green else {
                throw BrewIssue("「\(row.name)」的生熟分类已改变，请在 Brew Guide 确认。")
            }
            let id = old?.id ?? links[row.key] ?? UUID()
            ids[row.key] = id
            if row.green { greenNames[row.key] = row.name }
            let exists = row.green ? db.green(id: id) != nil : db.roasted(id: id) != nil
            if exists, old?.hash == row.hash, old?.archived == false { continue }
            if exists { updated += 1 } else { added += 1 }
            changed.append(row.fields)
            source.records[row.key] = BrewRecord(id: id, hash: row.hash, green: row.green)
        }
        for (key, record) in source.records where ids[key] == nil && !record.archived {
            source.records[key]?.archived = true
            archived += 1
        }
        var converted = BeanDatabase()
        if !changed.isEmpty {
            let payload = try JSONSerialization.data(withJSONObject: ["coffeeBeans": changed])
            _ = try BrewGuideImport.merge(from: payload, into: &converted, syncIDs: ids,
                                          sourceGreenNames: greenNames, saveImage: saveImage)
        }
        guard Set(ids.values).count == ids.count else { throw BrewIssue("多条云端记录关联了同一支本机豆，请重新选择。") }
        let keysByID = Dictionary(uniqueKeysWithValues: ids.map { ($0.value, $0.key) })
        for var green in converted.greens {
            if let key = keysByID[green.id] { source.records[key]?.remoteRemaining = green.weightGrams }
            if let i = db.greens.firstIndex(where: { $0.id == green.id }) {
                green.notes = db.greens[i].notes
                green.createdAt = db.greens[i].createdAt
                db.greens[i] = green
            } else { db.greens.append(green) }
        }
        for var bean in converted.roasted {
            if let i = db.roasted.firstIndex(where: { $0.id == bean.id }) {
                let old = db.roasted[i]
                bean.notes = old.notes
                bean.createdAt = old.createdAt
                bean.preferredTemplate = old.preferredTemplate
                bean.preferredSize = old.preferredSize
                bean.dims = old.dims
                db.roasted[i] = bean
            } else { db.roasted.append(bean) }
        }
        // 同一支熟豆可能没有修改，但其来源生豆已改名或刚刚加入。
        for row in rows where !row.green {
            let sources = row.fields["sourceGreenBeanIds"] as? [String] ?? []
            let keys = sources.isEmpty ? [row.fields["sourceGreenBeanId"] as? String].compactMap { $0 } : sources
            guard let first = keys.first, let name = greenNames[first],
                  let i = db.roasted.firstIndex(where: { $0.id == ids[row.key] }) else { continue }
            db.roasted[i].greenID = ids[first]
            db.roasted[i].greenName = name
            for (index, key) in keys.enumerated() where db.roasted[i].components.indices.contains(index) && greenNames[key] != nil {
                db.roasted[i].components[index].greenID = ids[key]
            }
        }
        source.etag = etag
        source.checked = Date()
        source.summary = "新增 \(added) · 更新 \(updated) · 来源已移除 \(archived)"
        db.brewSources[sourceKey] = source
        return source.summary
    }
}
