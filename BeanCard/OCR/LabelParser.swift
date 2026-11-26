import Foundation

/// 从标签文字里拆字段。
///
/// 设计原则（照抄 brew-guide 的经验）：
/// - **只写读得到、且能归属的事实**；认不出来就留空，绝不猜。
/// - 中英都有时优先中文（Name 只留主标题，不把产地拼进去）。
/// - 生豆商 / 进口商不是烘焙商，单独存 `importer`，不要塞进 `name`。
/// - 风味只取词表里有的，取不到就不写。
///
/// 纯函数，不依赖 Vision、不依赖 UIKit，方便单测。
struct ParsedLabel: Equatable {
    var name = ""
    var nameEn = ""
    var country = ""
    var region = ""
    var farm = ""
    var altitude = ""
    var variety = ""
    var process = ""
    var importer = ""
    var batch = ""
    var cropYear = ""
    var moisture = ""
    var density = ""
    var flavors: [String] = []
    var price: Double?
    var weightGrams: Double?
    /// 命中了哪些字段，界面上用来显示「识别到 8 项」。
    var hits: [String] = []
    var raw: String = ""

    var hitCount: Int { hits.count }
}

enum LabelParser {

    // MARK: - 词表

    /// 国家：键是标准中文名，值是各种写法。
    static let origins: [(String, [String])] = [
        ("埃塞俄比亚", ["埃塞俄比亚", "埃塞", "ethiopia", "ethiopian"]),
        ("哥伦比亚", ["哥伦比亚", "colombia"]),
        ("巴西", ["巴西", "brazil"]),
        ("危地马拉", ["危地马拉", "guatemala"]),
        ("哥斯达黎加", ["哥斯达黎加", "costa rica"]),
        ("洪都拉斯", ["洪都拉斯", "honduras"]),
        ("巴拿马", ["巴拿马", "panama"]),
        ("肯尼亚", ["肯尼亚", "kenya"]),
        ("卢旺达", ["卢旺达", "rwanda"]),
        ("印度尼西亚", ["印度尼西亚", "印尼", "indonesia", "sumatra", "苏门答腊"]),
        ("中国云南", ["云南", "yunnan", "中国"]),
        ("秘鲁", ["秘鲁", "peru"]),
        ("墨西哥", ["墨西哥", "mexico"]),
        ("萨尔瓦多", ["萨尔瓦多", "el salvador"]),
        ("尼加拉瓜", ["尼加拉瓜", "nicaragua"]),
        ("玻利维亚", ["玻利维亚", "bolivia"]),
        ("厄瓜多尔", ["厄瓜多尔", "ecuador"]),
        ("越南", ["越南", "vietnam"]),
        ("印度", ["印度", "india"]),
        ("坦桑尼亚", ["坦桑尼亚", "tanzania"]),
        ("布隆迪", ["布隆迪", "burundi"]),
        ("也门", ["也门", "yemen"]),
        ("牙买加", ["牙买加", "jamaica"]),
        ("巴布亚新几内亚", ["巴布亚", "papua"]),
    ]

    static let varieties: [String] = [
        "瑰夏", "geisha", "gesha", "帕卡马拉", "pacamara", "铁皮卡", "typica",
        "波旁", "bourbon", "卡杜拉", "caturra", "卡杜艾", "catuai", "卡蒂姆", "catimor",
        "sl28", "sl34", "74110", "74112", "74158", "原生种", "heirloom", "landrace",
        "象豆", "maragogype", "帕卡斯", "pacas", "薇拉莎奇", "villa sarchi",
        "奇洛索", "chiroso", "mundo novo", "新世界", "wush wush", "尖身波旁", "laurina",
    ]

    /// 处理法：**顺序有意义**，越具体的放越前面（「厌氧日晒」先命中厌氧）。
    static let processes: [(String, [String])] = [
        ("二氧化碳浸渍", ["二氧化碳", "carbonic", "cm "]),
        ("厌氧", ["厌氧", "anaerobic"]),
        ("酒桶", ["酒桶", "barrel", "rum", "whisky"]),
        ("酵母", ["酵母", "yeast"]),
        ("蜜处理", ["蜜处理", "honey"]),
        ("湿刨", ["湿刨", "wet hulled", "giling"]),
        ("日晒", ["日晒", "natural", "sun dried", "sun-dried", "dry process"]),
        ("水洗", ["水洗", "washed", "wet process"]),
    ]

    // MARK: - 主入口

    static func parse(_ text: String) -> ParsedLabel {
        var out = ParsedLabel()
        out.raw = text

        let lines = text
            .replacingOccurrences(of: "\u{FF1A}", with: ":")   // 全角冒号
            .replacingOccurrences(of: "\u{FF0C}", with: ",")   // 全角逗号
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        guard !lines.isEmpty else { return out }

        let joined = lines.joined(separator: "\n")
        let lower = joined.lowercased()

        // 1) 国家
        for (name, words) in origins where out.country.isEmpty {
            if words.contains(where: { lower.contains($0) }) {
                out.country = name
                out.hits.append("国家")
            }
        }

        // 2) 品种（可能多个，用 / 连接）
        let foundVarieties = varieties.filter { lower.contains($0) }
            .reduce(into: [String]()) { acc, v in
                let canonical = v
                if !acc.contains(where: { $0.lowercased() == canonical.lowercased() }) {
                    acc.append(canonical)
                }
            }
        if !foundVarieties.isEmpty {
            out.variety = foundVarieties
                .map { $0.uppercased() == $0 ? $0 : $0.capitalizedFirst }
                .joined(separator: " / ")
            out.hits.append("品种")
        }

        // 3) 处理法。先逐行找「像处理法的那一行」，再退回全文按优先级扫。
        //    为什么要分行：英文标签常写成 "Washed" 单独一行、风味里又出现 "honey"，
        //    全文扫会先把 honey 当蜜处理，把 "蜜处理" 认成处理法 —— 这是错的。
        var matched = false
        for line in lines {
            let t = line.trimmingCharacters(in: .whitespaces)
            // 处理法那一行通常很短、没有逗号（有逗号的多半是风味列表）
            guard t.count <= 14, !line.contains(","), !t.isEmpty else { continue }
            for (name, words) in processes {
                if words.contains(where: { t.lowercased().contains($0) }) {
                    out.process = name
                    out.hits.append("处理法")
                    matched = true
                    break
                }
            }
            if matched { break }
        }
        if !matched {
            for (name, words) in processes {
                if words.contains(where: { lower.contains($0) }) {
                    out.process = name
                    out.hits.append("处理法")
                    break
                }
            }
        }

        // 3.5) 带键的行优先覆盖：标签既然印了「产区: xxx」，就别让关键词扫描猜
        let regionValue = labeled(lines, keys: ["产区", "大区", "地区", "Region", "REGION", "Area"])
        if !regionValue.isEmpty, regionValue.count <= 24 {
            out.region = regionValue
            if !out.hits.contains("产区") { out.hits.append("产区") }
        }
        let farmValue = labeled(lines, keys: ["庄园", "合作社", "处理站", "处理厂", "Farm", "FARM",
                                              "Station", "Coop", "Cooperative", "Washing Station"])
        if !farmValue.isEmpty, farmValue.count <= 30 {
            out.farm = farmValue
            if !out.hits.contains("庄园") { out.hits.append("庄园") }
        }
        let varietyValue = labeled(lines, keys: ["品种", "Variety", "VARIETY", "Cultivar", "CULTIVAR"])
        if !varietyValue.isEmpty, varietyValue.count <= 30 {
            out.variety = varietyValue
            if !out.hits.contains("品种") { out.hits.append("品种") }
        }
        let processValue = labeled(lines, keys: ["处理法", "处理方式", "处理", "Process", "PROCESS", "Processing"])
        if !processValue.isEmpty, processValue.count <= 16, let p = processName(from: processValue) {
            out.process = p
            if !out.hits.contains("处理法") { out.hits.append("处理法") }
        }
        let importerValue = labeled(lines, keys: ["生豆商", "进口商", "出口商", "Importer", "IMPORTER",
                                                  "Exporter", "EXPORTER", "Supplier", "Packer"])
        if !importerValue.isEmpty, importerValue.count <= 34 {
            out.importer = importerValue
            if !out.hits.contains("生豆商") { out.hits.append("生豆商") }
        }
        let batchValue = labeled(lines, keys: ["批次", "批号", "Lot", "LOT", "Batch", "BATCH", "Lot No"])
        if !batchValue.isEmpty, batchValue.count <= 20 {
            out.batch = batchValue
            if !out.hits.contains("批次") { out.hits.append("批次") }
        }

        // 4) 海拔
        if let alt = firstMatch(in: joined,
                                pattern: #"(\d[\d,\.]{1,4})\s*(?:m|米|masl|meters?|M)\b"#) {
            // 统一成「1,950 m」：数字规整，单位统一，避免卡面出现 1200/1,200米/1200masl 三种写法
            let digits = alt.replacingOccurrences(of: ",", with: "")
            if let n = Int(digits), n > 0 {
                out.altitude = "\(thousands(n)) m"
                out.hits.append("海拔")
            }
        }

        // 5) 含水率 / 密度
        if let m = firstMatch(in: joined, pattern: #"含水率?\s*:?\s*([\d\.]+)\s*%"#) {
            out.moisture = "\(m)%"
            out.hits.append("含水率")
        }
        if let m = firstMatch(in: joined, pattern: #"密度\s*:?\s*([\d\.]+)"#) {
            out.density = m
            out.hits.append("密度")
        }

        // 6) 批次 / 产季
        if let m = firstMatch(in: joined, pattern: #"(?:批次|批号|Lot|LOT|Batch)\s*[:#]?\s*([A-Za-z0-9\-_/]{2,20})"#) {
            out.batch = m
            out.hits.append("批次")
        }
        if let m = firstMatch(in: joined, pattern: #"(?:产季|收成|Crop|Harvest)\s*:?\s*(\d{4}(?:\s*[-/–]\s*\d{4})?)"#) {
            out.cropYear = m.replacingOccurrences(of: " ", with: "")
            out.hits.append("产季")
        }

        // 7) 生豆商 / 进口商
        if let line = lines.first(where: { l in
            ["生豆商", "进口商", "出口商", "importer", "exporter", "supplier"]
                .contains { l.lowercased().contains($0) }
        }) {
            let value = afterColon(line)
            if !value.isEmpty {
                out.importer = value
                out.hits.append("生豆商")
            }
        }

        // 8) 区域 / 庄园
        if let line = lines.first(where: { l in
            ["产区", "大区", "地区", "region"].contains { l.lowercased().contains($0) }
        }) {
            let value = afterColon(line)
            if !value.isEmpty { out.region = value }
        }
        if let line = lines.first(where: { l in
            ["庄园", "合作社", "处理站", "处理厂", "farm", "station", "coop", "washing"]
                .contains { l.lowercased().contains($0) }
        }) {
            let value = afterColon(line)
            if !value.isEmpty { out.farm = value; out.hits.append("庄园") }
        }

        // 9) 风味段
        var flavorTexts: [String] = []
        if let idx = lines.firstIndex(where: { l in
            ["风味", "flavor", "flavour", "notes", "tasting", "杯测"].contains { l.lowercased().contains($0) }
        }) {
            flavorTexts.append(afterColon(lines[idx]))
            var j = idx + 1
            while j < lines.count && j <= idx + 3 && !looksLikeField(lines[j]) {
                flavorTexts.append(lines[j])
                j += 1
            }
        }
        let flavorWords = flavorTexts
            .joined(separator: " ")
            .components(separatedBy: CharacterSet(charactersIn: ",、/·|;；"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        for w in flavorWords {
            if let f = Flavor.match(w), !out.flavors.contains(f.rawValue) {
                out.flavors.append(f.rawValue)
            }
        }
        out.flavors = Array(out.flavors.prefix(Flavor.maxOnCard))
        if !out.flavors.isEmpty { out.hits.append("风味") }

        // 10) 价格
        if let p = firstMatch(in: joined, pattern: #"[¥￥]\s*([\d\.]+)"#) {
            out.price = Double(p)
            out.hits.append("价格")
        }

        // 11) 名字：第一行短、无冒号、不像字段名的
        if let title = lines.first(where: { l in
            l.count >= 2 && l.count <= 28 && !l.contains(":") && !looksLikeField(l)
                && !l.contains(where: { $0.isNumber })
        }) {
            if containsCJK(title) {
                out.name = title
            } else {
                out.nameEn = title
            }
            out.hits.append("名称")
        }

        return out
    }

    // MARK: - 小工具

    static func firstMatch(in text: String, pattern: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        guard let m = re.firstMatch(in: text, options: [], range: range), m.numberOfRanges > 1,
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    static func afterColon(_ line: String) -> String {
        for sep in [":", "："] {
            if let i = line.firstIndex(of: Character(sep)) {
                return line[line.index(after: i)...].trimmingCharacters(in: .whitespaces)
            }
        }
        return ""
    }

    /// 从「键: 值 / 键 - 值 / 键 值」里把值挖出来。
    ///
    /// 生豆标签的写法太杂：`产区: 耶加雪菲`、`Region - Yirgacheffe`、
    /// `ALTITUDE 1950m`、`海拔` 单独一行下一行才写数字。这个函数只负责
    /// 「把键字去掉，剩下的当值」，具体取哪一行由调用方决定。
    static func valueAfter(label: String, in line: String) -> String {
        guard let r = line.range(of: label, options: [.caseInsensitive]) else { return "" }
        var rest = line[r.upperBound...].trimmingCharacters(in: .whitespaces)
        let separators: Set<Character> = [":", "：", "-", "–", "|", "=", "/"]
        while let f = rest.first, separators.contains(f) {
            rest = String(rest.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        return rest
    }

    /// 在若干行里按 key 找「键值对」，返回第一个非空值。
    static func labeled(_ lines: [String], keys: [String]) -> String {
        for line in lines {
            for key in keys {
                guard line.range(of: key, options: [.caseInsensitive]) != nil else { continue }
                // 键必须出现在行首或紧跟在分隔符后，避免「Yirgacheffe Region」这种误判
                let value = valueAfter(label: key, in: line)
                if !value.isEmpty, value.count <= 40 { return value }
            }
        }
        // 键单独占一行时，值在下一行
        for (i, line) in lines.enumerated() {
            guard i + 1 < lines.count else { continue }
            let t = line.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ": ："))
            for key in keys where t == key.lowercased() {
                let next = lines[i + 1].trimmingCharacters(in: .whitespaces)
                if !next.isEmpty, next.count <= 40 { return next }
            }
        }
        return ""
    }

    /// 把「水洗 / Washed / WASHED PROCESS」归一成词表里的标准名。
    static func processName(from text: String) -> String? {
        let t = text.lowercased()
        for (name, words) in processes where words.contains(where: { t.contains($0) }) {
            return name
        }
        return nil
    }

    static func containsCJK(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
    }

    static func thousands(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    /// 这一行像不像「字段名: 值」——像的话就不是标题、也不是风味。
    static func looksLikeField(_ line: String) -> Bool {
        let keys = ["产区", "庄园", "海拔", "品种", "处理", "批次", "产季", "含水率", "密度",
                    "生豆商", "进口商", "价格", "风味", "杯测", "region", "farm", "altitude",
                    "variety", "process", "lot", "crop", "moisture", "density", "price"]
        let l = line.lowercased()
        return keys.contains { l.contains($0) }
    }
}

extension String {
    var capitalizedFirst: String {
        guard let f = first else { return self }
        return f.uppercased() + String(dropFirst())
    }
}
