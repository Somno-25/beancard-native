import Foundation
import UIKit
import ImageIO

/// 从开源 App `chuthree/brew-guide` 导出的备份 JSON 无损合并导入到豆卡。
///
/// 支持三种常见导出形态：
/// 1. Brew Guide 完整备份：`{ "exportDate": "...", "data": { "coffeeBeans": [...], ... } }`
/// 2. 仅含豆库对象：`{ "coffeeBeans": [...] }`
/// 3. 豆子数组：`[ { "id": "...", "name": "...", "blendComponents": [...] } ]`
///
/// 特点：
/// - 区分 `beanState == "green"`（进生豆库）与熟豆（进熟豆库）
/// - 完整映射 `blendComponents`（单品产地/处理/品种/海拔，以及多成分拼配与占比）
/// - 还原 `sourceGreenBeanId` 外键、Base64 豆袋照片，并与现有豆卡数据**合并去重**（绝不覆盖已有记录）
enum BrewGuideImport {

    struct Summary: Equatable {
        var addedGreens: Int = 0
        var addedRoasted: Int = 0
        var skippedDuplicates: Int = 0
        var savedImages: Int = 0

        var totalAdded: Int { addedGreens + addedRoasted }

        var message: String {
            var parts: [String] = []
            if addedGreens > 0 { parts.append("\(addedGreens) 支生豆") }
            if addedRoasted > 0 { parts.append("\(addedRoasted) 支熟豆") }
            if parts.isEmpty {
                return skippedDuplicates > 0
                    ? "这批 Brew Guide 豆子都已在豆库中（跳过 \(skippedDuplicates) 条重复）"
                    : "文件里没有找到可导入的咖啡豆"
            }
            var text = "已导入 " + parts.joined(separator: "、")
            if savedImages > 0 { text += "，\(savedImages) 张照片" }
            if skippedDuplicates > 0 { text += "（跳过 \(skippedDuplicates) 条重复）" }
            return text
        }
    }

    enum ImportError: LocalizedError {
        case notBrewGuideFormat
        case emptyBeans

        var errorDescription: String? {
            switch self {
            case .notBrewGuideFormat:
                return "这个文件不是 Brew Guide 导出的 JSON 备份。"
            case .emptyBeans:
                return "Brew Guide 备份里没有找到任何咖啡豆记录。"
            }
        }
    }

    /// 快速判断一段 JSON 数据是不是 Brew Guide 备份格式（避免误判豆卡原生 JSON / 网页版 JSON）。
    static func isBrewGuideJSON(_ data: Data) -> Bool {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else { return false }
        if let dict = obj as? [String: Any] {
            if let inner = dict["data"] as? [String: Any], inner["coffeeBeans"] is [Any] {
                return true
            }
            if dict["coffeeBeans"] is [Any] {
                return true
            }
            return false
        }
        if let arr = obj as? [[String: Any]], let first = arr.first {
            // Brew Guide 豆子对象特征字段
            return first["blendComponents"] != nil
                || first["beanState"] != nil
                || first["beanType"] != nil
                || (first["capacity"] != nil && first["roastLevel"] != nil)
        }
        return false
    }

    /// 解析 Brew Guide JSON 并合并进现有的 `BeanDatabase`（不破坏原有数据，自动去重）。
    static func merge(from data: Data,
                      into db: inout BeanDatabase,
                      syncIDs: [String: UUID]? = nil,
                      sourceGreenNames: [String: String] = [:],
                      saveImage: (UIImage) -> String?) throws -> Summary {
        let rawBeans = try extractBeans(from: data)
        guard !rawBeans.isEmpty else { throw ImportError.emptyBeans }

        var summary = Summary()
        var greenIDMap = (syncIDs ?? [:]).filter { sourceGreenNames[$0.key] != nil }
        var greenNameMap = sourceGreenNames

        // 1) 先导生豆，建立旧 ID → 新 UUID 映射
        for item in rawBeans where item.isGreen {
            let name = item.cleanName
            guard !name.isEmpty else { continue }

            let createdAt = item.resolvedCreatedAt
            let capGrams = parseGrams(item.capacity?.rawText)
            let hasRem = !(item.remaining?.rawText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let remGrams = parseGrams(item.remaining?.rawText)
            // 豆卡生豆余量按 weightGrams - roasts 动态计算，导入历史余量时以当前剩余量落库最准确
            let effectiveWeight: Double = {
                if hasRem { return max(0, remGrams) }
                return max(0, capGrams)
            }()

            if syncIDs == nil, let existing = findExistingGreen(name: name, createdAt: createdAt, weight: effectiveWeight, in: db.greens) {
                if let oldID = item.id, !oldID.isEmpty {
                    greenIDMap[oldID] = existing.id
                    greenNameMap[oldID] = existing.name
                }
                summary.skippedDuplicates += 1
                continue
            }

            var g = GreenBean()
            if let key = item.id, let id = syncIDs?[key] { g.id = id }
            g.name = name
            g.createdAt = createdAt
            g.updatedAt = Date()
            g.source = .manual

            let comp = item.primaryComponent
            g.country = comp?.countryText ?? ""
            g.region = comp?.regionText ?? ""
            g.farm = comp?.farmText ?? ""
            g.altitude = comp?.altitudeText ?? ""
            g.variety = comp?.varietyText ?? ""
            g.process = comp?.processText ?? ""
            g.batch = comp?.batchText ?? ""
            if g.country.isEmpty && g.region.isEmpty, let origin = comp?.originText, !origin.isEmpty {
                g.country = origin
            }

            g.importer = item.cleanRoaster
            g.weightGrams = effectiveWeight
            if let bagPrice = parseNumber(item.price?.rawText), bagPrice > 0 {
                let basis = capGrams > 0 ? capGrams : effectiveWeight
                g.pricePerKg = basis > 0 ? (bagPrice / basis * 1000.0).rounded() : bagPrice
            }
            if let purchase = item.purchaseDate, let year = extractYear(from: purchase) {
                g.cropYear = year
            }
            g.flavors = item.cleanFlavors

            var noteParts: [String] = []
            if let n = item.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
                noteParts.append(n)
            }
            if capGrams > 0 && hasRem && abs(capGrams - remGrams) > 0.5 {
                noteParts.append("Brew Guide 原购入 \(Int(capGrams.rounded()))g")
            }
            g.notes = noteParts.joined(separator: "\n")

            if let img = decodeBase64Image(item.image ?? item.backImage),
               let savedName = saveImage(img) {
                g.labelImageFile = savedName
                summary.savedImages += 1
            }

            db.greens.append(g)
            if let oldID = item.id, !oldID.isEmpty {
                greenIDMap[oldID] = g.id
                greenNameMap[oldID] = g.name
            }
            summary.addedGreens += 1
        }

        // 2) 再导熟豆（含单品与拼配），并关联来源生豆外键
        for item in rawBeans where !item.isGreen {
            let name = item.cleanName
            guard !name.isEmpty else { continue }

            let roastDate = item.resolvedRoastDate
            let capGrams = parseGrams(item.capacity?.rawText)
            let hasRem = !(item.remaining?.rawText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let remGrams = parseGrams(item.remaining?.rawText)
            let weight = capGrams > 0 ? capGrams : max(0, remGrams)
            let remaining = hasRem ? max(0, remGrams) : weight

            if syncIDs == nil, isExistingRoasted(name: name, roastDate: roastDate, weight: weight, in: db.roasted) {
                summary.skippedDuplicates += 1
                continue
            }

            var r = RoastedBean()
            if let key = item.id, let id = syncIDs?[key] { r.id = id }
            r.name = name
            r.roastDate = roastDate
            r.createdAt = item.resolvedCreatedAt
            r.updatedAt = Date()
            r.level = parseRoastLevel(item.roastLevel, beanType: item.beanType)
            r.weightGrams = weight
            r.remainingGrams = remaining
            r.isFinished = (weight > 0 && remaining <= 0.01)

            if let price = parseNumber(item.price?.rawText), price > 0 {
                r.price = price
            }
            if let rating = item.overallRating, rating >= 50 && rating <= 100 {
                r.score = rating
            }
            r.flavors = Array(item.cleanFlavors.prefix(Flavor.maxOnCard))

            // 关联生豆外键
            let srcIDs = item.allSourceGreenIDs
            if let firstSrc = srcIDs.first, let mapped = greenIDMap[firstSrc] {
                r.greenID = mapped
                r.greenName = greenNameMap[firstSrc] ?? ""
            }

            // 产地 / 拼配成分
            let comps = item.blendComponents ?? []
            if comps.count >= 2 {
                r.isBlend = true
                var mappedComps: [BlendComponent] = []
                var processes: [String] = []
                var varieties: [String] = []
                for (idx, c) in comps.enumerated() {
                    let origin = [c.countryText, c.regionText].filter { !$0.isEmpty }.joined(separator: " ")
                    let fallbackOrigin = origin.isEmpty ? c.originText : origin
                    let compName = !c.farmText.isEmpty ? c.farmText : (!fallbackOrigin.isEmpty ? fallbackOrigin : "成分 \(idx + 1)")
                    let pct = c.percentage ?? Int((100.0 / Double(comps.count)).rounded())
                    let linkedGreenID: UUID? = (idx < srcIDs.count) ? greenIDMap[srcIDs[idx]] : nil
                    let estGrams = weight > 0 ? (weight * Double(pct) / 100.0) : 0
                    mappedComps.append(BlendComponent(
                        greenID: linkedGreenID,
                        name: compName,
                        origin: fallbackOrigin,
                        process: c.processText,
                        variety: c.varietyText,
                        grams: estGrams,
                        percentage: pct
                    ))
                    if !c.processText.isEmpty && !processes.contains(c.processText) {
                        processes.append(c.processText)
                    }
                    if !c.varietyText.isEmpty && !varieties.contains(c.varietyText) {
                        varieties.append(c.varietyText)
                    }
                }
                r.components = mappedComps
                r.process = processes.prefix(2).joined(separator: " / ")
                r.variety = varieties.prefix(2).joined(separator: " / ")
            } else if let c = comps.first {
                r.country = c.countryText
                r.region = c.regionText
                r.farm = c.farmText
                r.altitude = c.altitudeText
                r.variety = c.varietyText
                r.process = c.processText
                if r.country.isEmpty && r.region.isEmpty && !c.originText.isEmpty {
                    r.country = c.originText
                }
            }

            // 合并备注 / 烘焙商 / 评价
            var storyParts: [String] = []
            if !item.cleanRoaster.isEmpty && !name.localizedCaseInsensitiveContains(item.cleanRoaster) {
                storyParts.append("烘焙商：\(item.cleanRoaster)")
            }
            if let n = item.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
                storyParts.append(n)
            }
            if let rn = item.ratingNotes?.trimmingCharacters(in: .whitespacesAndNewlines), !rn.isEmpty {
                storyParts.append(rn)
            }
            if let rating = item.overallRating, rating > 0 && rating <= 5 {
                let formatted = rating.truncatingRemainder(dividingBy: 1) == 0
                    ? "\(Int(rating))"
                    : String(format: "%.1f", rating)
                storyParts.append("Brew Guide 评分：\(formatted)/5")
            }
            r.story = storyParts.joined(separator: "\n")

            if let img = decodeBase64Image(item.image ?? item.backImage),
               let savedName = saveImage(img) {
                r.photoFile = savedName
                summary.savedImages += 1
            }

            db.roasted.append(r)
            summary.addedRoasted += 1
        }

        return summary
    }

    // MARK: - 内部解析工具

    private static func extractBeans(from data: Data) throws -> [BGCoffeeBean] {
        let decoder = JSONDecoder()
        if let wrapped = try? decoder.decode(BGExportEnvelope.self, from: data),
           let beans = wrapped.data?.coffeeBeans {
            return beans
        }
        if let direct = try? decoder.decode(BGDataBlock.self, from: data),
           let beans = direct.coffeeBeans {
            return beans
        }
        if let array = try? decoder.decode([BGCoffeeBean].self, from: data),
           !array.isEmpty,
           isBrewGuideJSON(data) {
            return array
        }
        throw ImportError.notBrewGuideFormat
    }

    private static func findExistingGreen(name: String, createdAt: Date, weight: Double, in list: [GreenBean]) -> GreenBean? {
        list.first { existing in
            existing.name == name && (
                abs(existing.createdAt.timeIntervalSince(createdAt)) < 120
                || abs(existing.weightGrams - weight) < 0.5
            )
        }
    }

    private static func isExistingRoasted(name: String, roastDate: Date, weight: Double, in list: [RoastedBean]) -> Bool {
        let cal = Calendar(identifier: .gregorian)
        return list.contains { existing in
            existing.name == name
                && cal.isDate(existing.roastDate, inSameDayAs: roastDate)
                && abs(existing.weightGrams - weight) < 0.5
        }
    }

    static func parseRoastLevel(_ raw: String?, beanType: String?) -> RoastLevel {
        let s = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.contains("中浅") || s.contains("medium-light") || s.contains("light-medium") { return .mediumLight }
        if s.contains("中深") || s.contains("medium-dark") || s.contains("dark-medium") { return .mediumDark }
        if s.contains("浅") || s.contains("light") { return .light }
        if s.contains("深") || s.contains("dark") { return .dark }
        if s.contains("意式") || s.contains("espresso") { return .espresso }
        if s.contains("中") || s.contains("medium") { return .medium }
        if (beanType ?? "").lowercased() == "espresso" { return .espresso }
        return .medium
    }

    private static func parseNumber(_ text: String?) -> Double? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let pattern = #"-?\d+(?:\.\d+)?"#
        guard let range = text.range(of: pattern, options: .regularExpression) else { return nil }
        return Double(text[range])
    }

    private static func parseGrams(_ text: String?) -> Double {
        guard let text = text, let val = parseNumber(text) else { return 0 }
        let lower = text.lowercased()
        if lower.contains("kg") || text.contains("公斤") || text.contains("千克") {
            return val * 1000.0
        }
        return val
    }

    private static func extractYear(from text: String) -> String? {
        guard let range = text.range(of: #"20\d{2}"#, options: .regularExpression) else { return nil }
        return String(text[range])
    }

    private static func parseDate(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let normalized = raw
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ".", with: "-")
        let fmts = ["yyyy-MM-dd", "yyyy-M-d", "yyyy-MM"]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone.current
        for f in fmts {
            df.dateFormat = f
            if let d = df.date(from: normalized) { return d }
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: raw) { return d }
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: raw)
    }

    private static func decodeBase64Image(_ raw: String?) -> UIImage? {
        guard var s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        if s.hasPrefix("http://") || s.hasPrefix("https://") || s.hasPrefix("idb://") || s.hasPrefix("file://") {
            return nil
        }
        if let comma = s.firstIndex(of: ","), s.prefix(40).contains("base64") {
            s = String(s[s.index(after: comma)...])
        }
        guard s.utf8.count <= 16 * 1024 * 1024,
              let bytes = Data(base64Encoded: s, options: .ignoreUnknownCharacters),
              let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 1400]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: thumbnail)
    }
}

// MARK: - Brew Guide JSON 解码模型

private struct BGExportEnvelope: Decodable {
    var exportDate: String?
    var data: BGDataBlock?
}

private struct BGDataBlock: Decodable {
    var coffeeBeans: [BGCoffeeBean]?
}

private struct BGCoffeeBean: Decodable {
    var id: String?
    var timestamp: Double?
    var createdAt: Double?
    var name: String?
    var roaster: String?
    var brand: String?
    var image: String?
    var backImage: String?
    var capacity: FlexibleScalar?
    var remaining: FlexibleScalar?
    var price: FlexibleScalar?
    var roastLevel: String?
    var roastDate: String?
    var purchaseDate: String?
    var flavor: [String]?
    var notes: String?
    var beanType: String?
    var beanState: String?
    var sourceGreenBeanId: String?
    var sourceGreenBeanIds: [String]?
    var overallRating: Double?
    var ratingNotes: String?
    var blendComponents: [BGBlendComponent]?

    var isGreen: Bool {
        (beanState ?? "").lowercased() == "green"
    }

    var cleanName: String {
        (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var cleanRoaster: String {
        let r = (roaster ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !r.isEmpty { return r }
        return (brand ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var cleanFlavors: [String] {
        (flavor ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var primaryComponent: BGBlendComponent? {
        blendComponents?.first
    }

    var allSourceGreenIDs: [String] {
        if let ids = sourceGreenBeanIds, !ids.isEmpty {
            return ids.filter { !$0.isEmpty }
        }
        if let single = sourceGreenBeanId, !single.isEmpty {
            return [single]
        }
        return []
    }

    var resolvedCreatedAt: Date {
        if let ms = createdAt ?? timestamp, ms > 0 {
            return Date(timeIntervalSince1970: ms > 10_000_000_000 ? ms / 1000.0 : ms)
        }
        if let p = BrewGuideImport.parseDatePublic(purchaseDate) { return p }
        return Date()
    }

    var resolvedRoastDate: Date {
        if let d = BrewGuideImport.parseDatePublic(roastDate) { return d }
        return resolvedCreatedAt
    }
}

private extension BrewGuideImport {
    static func parseDatePublic(_ raw: String?) -> Date? {
        parseDate(raw)
    }
}

private struct BGBlendComponent: Decodable {
    var percentage: Int?
    var origin: FlexibleStringList?
    var country: FlexibleStringList?
    var region: FlexibleStringList?
    var estate: FlexibleStringList?
    var processingStation: FlexibleStringList?
    var altitude: FlexibleStringList?
    var process: FlexibleStringList?
    var batch: FlexibleStringList?
    var variety: FlexibleStringList?

    enum CodingKeys: String, CodingKey {
        case percentage, origin, country, region, estate, processingStation, altitude, process, batch, variety
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let i = try? c.decodeIfPresent(Int.self, forKey: .percentage) {
            percentage = i
        } else if let d = try? c.decodeIfPresent(Double.self, forKey: .percentage) {
            percentage = Int(d.rounded())
        } else if let s = try? c.decodeIfPresent(String.self, forKey: .percentage), let d = Double(s) {
            percentage = Int(d.rounded())
        }
        origin = try? c.decodeIfPresent(FlexibleStringList.self, forKey: .origin)
        country = try? c.decodeIfPresent(FlexibleStringList.self, forKey: .country)
        region = try? c.decodeIfPresent(FlexibleStringList.self, forKey: .region)
        estate = try? c.decodeIfPresent(FlexibleStringList.self, forKey: .estate)
        processingStation = try? c.decodeIfPresent(FlexibleStringList.self, forKey: .processingStation)
        altitude = try? c.decodeIfPresent(FlexibleStringList.self, forKey: .altitude)
        process = try? c.decodeIfPresent(FlexibleStringList.self, forKey: .process)
        batch = try? c.decodeIfPresent(FlexibleStringList.self, forKey: .batch)
        variety = try? c.decodeIfPresent(FlexibleStringList.self, forKey: .variety)
    }

    var originText: String { origin?.joined ?? "" }
    var countryText: String { country?.joined ?? "" }
    var regionText: String { region?.joined ?? "" }
    var farmText: String {
        let e = estate?.joined ?? ""
        let p = processingStation?.joined ?? ""
        return [e, p].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    var altitudeText: String { altitude?.joined ?? "" }
    var processText: String { process?.joined ?? "" }
    var batchText: String { batch?.joined ?? "" }
    var varietyText: String { variety?.joined ?? "" }
}

/// 兼容 `string | string[]`。
private struct FlexibleStringList: Decodable {
    let values: [String]

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let arr = try? c.decode([String].self) {
            values = arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        } else if let s = try? c.decode(String.self) {
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            values = trimmed.isEmpty ? [] : [trimmed]
        } else {
            values = []
        }
    }

    var joined: String { values.joined(separator: " / ") }
}

/// 兼容 `string | number`。
private struct FlexibleScalar: Decodable {
    let rawText: String

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            rawText = s
        } else if let d = try? c.decode(Double.self) {
            rawText = String(d)
        } else if let i = try? c.decode(Int.self) {
            rawText = String(i)
        } else {
            rawText = ""
        }
    }
}
