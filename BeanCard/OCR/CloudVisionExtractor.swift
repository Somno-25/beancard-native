import Foundation
import UIKit

/// 云端视觉大模型识别器 + 零 Key JSON 解析清洗管线（借鉴 brew-guide 工程实践）。
///
/// 两个核心设计：
/// 1. 严格防编造 Prompt + `temperature: 0` + 可选关闭 `thinking`（提速 3–5 倍）+ 强制 JSON；
/// 2. 强清洗后处理：支持裸 JSON、代码块包裹、前后带解释文字的外链 AI 输出，甚至兼容 brew-guide 字段别名。
enum CloudVisionExtractor {

    // MARK: - 提示词（生豆标签专用）

    static let systemPrompt = """
    任务：从咖啡生豆袋标签图片或介绍文字中提取可见事实，只输出一个 JSON 对象，不要输出解释、markdown 或代码块。

    允许输出的字段（全部可选，只填确定可读的内容，未知或看不清的直接省略，绝不填「未知 / 未标注 / N/A」）：
    - name: 中文豆名主标题（中英都有时优先中文，不要把正文产地、处理法、风味硬拼进名称）
    - nameEn: 英文豆名（没有就省略）
    - country: 产国标准中文名（如 埃塞俄比亚、哥伦比亚、巴拿马、肯尼亚、中国云南）
    - region: 产区或大区（如 耶加雪菲、古吉、慧兰、波奎特）
    - farm: 庄园、合作社或处理站/水洗站名
    - altitude: 海拔高度，带单位（如 "1,950 m" 或 "1800-2000m"）
    - variety: 咖啡品种（保留 SL28/34、74158 等编号不拆分）
    - process: 处理法（保留完整复合写法如 水洗、日晒、蜜处理、厌氧日晒、黑蜜；不要把风味词里的蜂蜜误判成处理法）
    - importer: 生豆商、进口商或出口商名称（不是烘焙商，也不是商家联系地址）
    - batch: 批次号或 Lot 编号
    - cropYear: 产季或年份（如 "2025/26" 或 "2026"）
    - moisture: 含水率（带 %，如 "10.8%"）
    - density: 密度（如 "720 g/L" 或 "812"）
    - weightGrams: 净重换算为克的数字（例如 1kg 填 1000，仅当明确标出时填写）
    - pricePerKg: 生豆每公斤人民币单价数字（仅当明确标价时填写，绝不猜测）
    - flavors: 字符串数组，仅收标签上印出的真实风味词，最多 5 个，不要收促销/锁鲜等宣传语

    红线：只写看得见、能归属的事实；不确定就省略，绝不编造。
    """

    /// 供「零 Key 旁路」一键复制给外部 AI（豆包 / 千问 / ChatGPT / 系统视觉智能）使用。
    static let copyableUserPrompt = """
    请识别我发给你的这张咖啡生豆标签图片（或文字），严格按以下 JSON 字段提取可见信息，只输出一个 JSON 对象，未知的字段直接省略、绝不猜测：
    {
      "name": "中文豆名主标题",
      "nameEn": "英文豆名",
      "country": "国家（中文，如 埃塞俄比亚）",
      "region": "产区（如 耶加雪菲）",
      "farm": "庄园/合作社/处理站",
      "altitude": "海拔（带单位，如 1,950 m）",
      "variety": "品种（如 瑰夏 / Heirloom / SL28）",
      "process": "处理法（如 水洗 / 日晒 / 厌氧日晒）",
      "importer": "生豆商/进口商",
      "batch": "批次号/Lot",
      "cropYear": "产季（如 2025/26）",
      "moisture": "含水率（如 10.8%）",
      "density": "密度（如 720 g/L）",
      "weightGrams": 1000,
      "pricePerKg": 120,
      "flavors": ["茉莉", "白桃", "柑橘"]
    }
    要求：不要填「未知/未标注」，不要把联系地址当产地，不要把风味里的蜂蜜当处理法，只输出 JSON。
    """

    // MARK: - 错误与测试结果

    enum CloudError: LocalizedError {
        case missingConfig(String)
        case badURL
        case imageEncodeFailed
        case httpError(Int, String)
        case emptyResponse
        case invalidJSON

        var errorDescription: String? {
            switch self {
            case .missingConfig(let m): return m
            case .badURL: return "API 地址格式不正确，请以 https:// 开头。"
            case .imageEncodeFailed: return "图片编码失败。"
            case .httpError(let code, let detail):
                return detail.isEmpty ? "接口请求失败（HTTP \(code)）" : "接口请求失败（HTTP \(code)）：\(detail)"
            case .emptyResponse: return "模型返回了空内容，请重试。"
            case .invalidJSON: return "模型返回的不是有效 JSON，请更换支持视觉与 JSON 输出的模型。"
            }
        }
    }

    struct ConnectionTestResult {
        var model: String
        var durationMs: Int
    }

    // MARK: - 调用云端 VLM（看图直接出字段）

    static func extract(image: UIImage,
                        config: VisionAIConfig,
                        apiKey: String) async throws -> ParsedLabel {
        let baseURL = normalizedBaseURL(config.apiBaseUrl)
        let model = config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !baseURL.isEmpty, !model.isEmpty else {
            throw CloudError.missingConfig("请先在设置里填写 API 地址和模型名称。")
        }
        guard !key.isEmpty else {
            throw CloudError.missingConfig("请先在设置里填写 API Key。")
        }
        guard let dataURL = encodeImageDataURL(image) else {
            throw CloudError.imageEncodeFailed
        }

        let messages: [[String: Any]] = [
            ["role": "system", "content": systemPrompt],
            [
                "role": "user",
                "content": [
                    ["type": "text", "text": "请识别这张咖啡生豆标签，严格按规则输出 JSON。"],
                    ["type": "image_url", "image_url": ["url": dataURL]],
                ],
            ],
        ]

        let rawContent = try await requestChatCompletion(baseURL: baseURL,
                                                         apiKey: key,
                                                         model: model,
                                                         messages: messages,
                                                         maxTokens: 1000,
                                                         disableThinking: config.disableThinking,
                                                         enforceJSON: true,
                                                         timeout: 55)
        guard var parsed = parseJSON(rawContent) else {
            throw CloudError.invalidJSON
        }
        parsed.raw = rawContent
        return parsed
    }

    /// 把用户粘贴的纯文本商品文案交给已配置的云端模型结构化拆分。
    static func extract(text: String,
                        config: VisionAIConfig,
                        apiKey: String) async throws -> ParsedLabel {
        let baseURL = normalizedBaseURL(config.apiBaseUrl)
        let model = config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !baseURL.isEmpty, !model.isEmpty, !key.isEmpty else {
            throw CloudError.missingConfig("云端识别未配置完整。")
        }

        let messages: [[String: Any]] = [
            ["role": "system", "content": systemPrompt],
            ["role": "user", "content": "请从以下咖啡生豆介绍文字中提取字段，严格输出 JSON：\n\n\(text)"],
        ]

        let rawContent = try await requestChatCompletion(baseURL: baseURL,
                                                         apiKey: key,
                                                         model: model,
                                                         messages: messages,
                                                         maxTokens: 900,
                                                         disableThinking: config.disableThinking,
                                                         enforceJSON: true,
                                                         timeout: 35)
        guard var parsed = parseJSON(rawContent) else {
            throw CloudError.invalidJSON
        }
        parsed.raw = text
        return parsed
    }

    /// 设置页「测试连接」：极简文本探测，验证鉴权、模型名与延迟。
    static func testConnection(config: VisionAIConfig, apiKey: String) async throws -> ConnectionTestResult {
        let baseURL = normalizedBaseURL(config.apiBaseUrl)
        let model = config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !baseURL.isEmpty else { throw CloudError.missingConfig("请先填写 API Base URL。") }
        guard !model.isEmpty else { throw CloudError.missingConfig("请先填写模型名称。") }
        guard !key.isEmpty else { throw CloudError.missingConfig("请先填写 API Key。") }

        let start = Date()
        let messages: [[String: Any]] = [
            ["role": "user", "content": "ok"],
        ]
        _ = try await requestChatCompletion(baseURL: baseURL,
                                            apiKey: key,
                                            model: model,
                                            messages: messages,
                                            maxTokens: 8,
                                            disableThinking: config.disableThinking,
                                            enforceJSON: false,
                                            timeout: 25)
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        return ConnectionTestResult(model: model, durationMs: ms)
    }

    // MARK: - 网络底层（带可选参数 400 自动降级重试）

    private static func requestChatCompletion(baseURL: String,
                                              apiKey: String,
                                              model: String,
                                              messages: [[String: Any]],
                                              maxTokens: Int,
                                              disableThinking: Bool,
                                              enforceJSON: Bool,
                                              timeout: TimeInterval) async throws -> String {
        do {
            return try await sendOnce(baseURL: baseURL,
                                      apiKey: apiKey,
                                      model: model,
                                      messages: messages,
                                      maxTokens: maxTokens,
                                      includeThinking: disableThinking,
                                      includeResponseFormat: enforceJSON,
                                      timeout: timeout)
        } catch let CloudError.httpError(code, detail) where code == 400 && (disableThinking || enforceJSON) {
            // 部分 OpenAI 兼容服务商不认 `thinking` 或 `response_format`，自动去掉扩展字段重试一次
            let lower = detail.lowercased()
            let retryable = lower.contains("thinking") || lower.contains("response_format") || lower.contains("unknown") || lower.contains("invalid") || detail.isEmpty
            guard retryable else { throw CloudError.httpError(code, detail) }
            return try await sendOnce(baseURL: baseURL,
                                      apiKey: apiKey,
                                      model: model,
                                      messages: messages,
                                      maxTokens: maxTokens,
                                      includeThinking: false,
                                      includeResponseFormat: false,
                                      timeout: timeout)
        }
    }

    private static func sendOnce(baseURL: String,
                                 apiKey: String,
                                 model: String,
                                 messages: [[String: Any]],
                                 maxTokens: Int,
                                 includeThinking: Bool,
                                 includeResponseFormat: Bool,
                                 timeout: TimeInterval) async throws -> String {
        let endpointString = baseURL.hasSuffix("/chat/completions")
            ? baseURL
            : "\(baseURL)/chat/completions"
        guard let url = URL(string: endpointString),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            throw CloudError.badURL
        }

        var body: [String: Any] = [
            "model": model,
            "messages": messages,
            "temperature": 0,
            "max_tokens": maxTokens,
        ]
        if includeThinking {
            body["thinking"] = ["type": "disabled"]
        }
        if includeResponseFormat {
            body["response_format"] = ["type": "json_object"]
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0

        let jsonObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard (200..<300).contains(status) else {
            let errDict = jsonObj?["error"] as? [String: Any]
            let msg = (errDict?["message"] as? String)
                ?? (jsonObj?["message"] as? String)
                ?? String(data: data, encoding: .utf8)?.prefix(140).description
                ?? ""
            throw CloudError.httpError(status, msg.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        guard let content = extractAssistantText(from: jsonObj), !content.isEmpty else {
            throw CloudError.emptyResponse
        }
        return content
    }

    private static func extractAssistantText(from json: [String: Any]?) -> String? {
        guard let choices = json?["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any] else {
            return nil
        }
        if let text = message["content"] as? String {
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let parts = message["content"] as? [[String: Any]] {
            let joined = parts.compactMap { $0["text"] as? String }.joined()
            return joined.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    // MARK: - 强清洗 JSON 解析（云端 VLM 返回 & 零 Key 粘贴共用）

    private static let emptyPlaceholders: Set<String> = [
        "无", "未知", "未标注", "未注明", "未提供", "不详", "暂无", "无法确定", "空",
        "null", "nil", "none", "n/a", "na", "unknown", "not specified", "not provided", "not visible", "-", "—"
    ]

    /// 尝试把任意模型回复或外部 AI 复制的文本解析成 `ParsedLabel`。
    /// 不是 JSON 时返回 `nil`（调用方可继续走纯文本识别）。
    static func parseJSON(_ rawText: String) -> ParsedLabel? {
        guard let jsonString = extractJSONSubstring(from: rawText),
              let data = jsonString.data(using: .utf8),
              let rawObj = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }

        var dict: [String: Any]?
        if let obj = rawObj as? [String: Any] {
            dict = unwrapNestedBeanObject(obj)
        } else if let arr = rawObj as? [[String: Any]], let first = arr.first {
            dict = first
        }
        guard let root = dict else { return nil }

        // 兼容 brew-guide 的 blendComponents[0] 形状
        let comp: [String: Any] = {
            if let list = root["blendComponents"] as? [[String: Any]], let first = list.first {
                return first
            }
            return [:]
        }()

        var out = ParsedLabel()

        func cleanString(_ value: Any?) -> String {
            if let s = value as? String {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty, !emptyPlaceholders.contains(t.lowercased()) else { return "" }
                return t
            }
            if let arr = value as? [String] {
                let items = arr.map { cleanString($0) }.filter { !$0.isEmpty }
                return items.joined(separator: " / ")
            }
            if let n = value as? NSNumber {
                // 避免 Bool 被当成 0/1
                if CFGetTypeID(n) == CFBooleanGetTypeID() { return "" }
                return n.stringValue
            }
            return ""
        }

        func pick(_ keys: [String], alsoCheckComp: Bool = true) -> String {
            for k in keys {
                let v = cleanString(root[k])
                if !v.isEmpty { return v }
            }
            if alsoCheckComp {
                for k in keys {
                    let v = cleanString(comp[k])
                    if !v.isEmpty { return v }
                }
            }
            return ""
        }

        func assign(_ value: String, _ keyPath: WritableKeyPath<ParsedLabel, String>, _ label: String) {
            guard !value.isEmpty else { return }
            out[keyPath: keyPath] = value
            out.hits.append(label)
        }

        assign(pick(["name", "bean_name", "beanName", "豆名"], alsoCheckComp: false), \.name, "豆名")
        assign(pick(["nameEn", "name_en", "en", "englishName"], alsoCheckComp: false), \.nameEn, "英文名")

        let countryRaw = pick(["country", "originCountry", "产国", "国家"])
        let originFallback = pick(["origin", "产地"])
        if !countryRaw.isEmpty {
            assign(normalizeCountry(countryRaw), \.country, "国家")
        } else if !originFallback.isEmpty {
            let parts = originFallback.components(separatedBy: CharacterSet(charactersIn: " /·,，"))
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if let first = parts.first {
                assign(normalizeCountry(first), \.country, "国家")
                if parts.count >= 2 && pick(["region", "产区"]).isEmpty {
                    assign(parts.dropFirst().joined(separator: " "), \.region, "产区")
                }
            }
        }

        if out.region.isEmpty {
            assign(pick(["region", "subregion", "area", "产区", "大区"]), \.region, "产区")
        }

        let farmVal = [
            pick(["farm", "estate", "coop", "cooperative", "庄园", "合作社"]),
            pick(["processingStation", "station", "washingStation", "处理站", "水洗站"]),
        ]
            .filter { !$0.isEmpty }
            .reduce(into: [String]()) { acc, item in
                if !acc.contains(item) { acc.append(item) }
            }
            .joined(separator: " · ")
        assign(farmVal, \.farm, "庄园")

        let rawAlt = pick(["altitude", "elevation", "海拔"])
        if !rawAlt.isEmpty {
            assign(normalizeAltitude(rawAlt), \.altitude, "海拔")
        }

        assign(pick(["variety", "varietal", "cultivar", "品种"]), \.variety, "品种")
        assign(pick(["process", "processing", "method", "处理法"]), \.process, "处理法")
        assign(pick(["importer", "supplier", "exporter", "merchant", "生豆商", "进口商"], alsoCheckComp: false), \.importer, "生豆商")
        assign(pick(["batch", "lot", "lotNo", "batchNo", "批次", "批号"]), \.batch, "批次")
        assign(pick(["cropYear", "crop_year", "harvest", "crop", "year", "产季"], alsoCheckComp: false), \.cropYear, "产季")

        let rawMoisture = pick(["moisture", "含水率"], alsoCheckComp: false)
        if !rawMoisture.isEmpty {
            let m = rawMoisture.hasSuffix("%") ? rawMoisture : "\(rawMoisture)%"
            assign(m, \.moisture, "含水率")
        }

        assign(pick(["density", "密度"], alsoCheckComp: false), \.density, "密度")

        // 风味数组或分隔字符串
        let rawFlavors = root["flavors"] ?? root["flavor"] ?? root["flavor_notes"] ?? root["tastingNotes"] ?? root["notes_flavor"]
        var flavorList: [String] = []
        if let arr = rawFlavors as? [Any] {
            flavorList = arr.map { cleanString($0) }.filter { !$0.isEmpty }
        } else if let str = rawFlavors as? String {
            flavorList = str
                .components(separatedBy: CharacterSet(charactersIn: ",，、/·|;；"))
                .map { cleanString($0) }
                .filter { !$0.isEmpty }
        }
        var uniqueFlavors: [String] = []
        for f in flavorList {
            guard f.count <= 10, !isAdNoise(f), !uniqueFlavors.contains(f) else { continue }
            uniqueFlavors.append(f)
            if uniqueFlavors.count >= Flavor.maxOnCard { break }
        }
        if !uniqueFlavors.isEmpty {
            out.flavors = uniqueFlavors
            out.hits.append("风味")
        }

        // 单价与重量（可选数字）
        if let p = extractPositiveNumber(root["pricePerKg"] ?? root["price_per_kg"] ?? root["price"]) {
            out.price = p
            out.hits.append("价格")
        }
        if let w = extractPositiveNumber(root["weightGrams"] ?? root["weight_grams"] ?? root["weight"] ?? root["capacity"]) {
            out.weightGrams = w
        }

        out.raw = rawText
        return out.hitCount > 0 ? out : nil
    }

    // MARK: - 辅助工具

    private static func normalizedBaseURL(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    private static func encodeImageDataURL(_ image: UIImage) -> String? {
        let maxSide: CGFloat = 1280
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let ratio = max(size.width, size.height) > maxSide ? (maxSide / max(size.width, size.height)) : 1.0
        let target = CGSize(width: max(1, (size.width * ratio).rounded()),
                            height: max(1, (size.height * ratio).rounded()))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        let upright = renderer.image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let jpeg = upright.jpegData(compressionQuality: 0.80) else { return nil }
        return "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
    }

    private static func unwrapNestedBeanObject(_ obj: [String: Any]) -> [String: Any] {
        for key in ["bean", "data", "单豆", "咖啡豆"] {
            if let inner = obj[key] as? [String: Any] { return inner }
        }
        for key in ["beans", "多豆", "candidates"] {
            if let arr = obj[key] as? [[String: Any]], let first = arr.first {
                if let nested = first["bean"] as? [String: Any] { return nested }
                return first
            }
        }
        return obj
    }

    /// 剥掉 markdown 代码块和前后废话，提取最外层 `{...}` 或 `[...]`。
    private static func extractJSONSubstring(from text: String) -> String? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        if let range = s.range(of: "```json", options: [.caseInsensitive]) {
            s = String(s[range.upperBound...])
            if let end = s.range(of: "```") { s = String(s[..<end.lowerBound]) }
            s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if s.hasPrefix("```") {
            s = String(s.dropFirst(3))
            if let end = s.range(of: "```") { s = String(s[..<end.lowerBound]) }
            s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if s.first == "{" || s.first == "[" { return s }

        if let start = s.firstIndex(of: "{"), let end = s.lastIndex(of: "}"), start < end {
            return String(s[start...end])
        }
        if let start = s.firstIndex(of: "["), let end = s.lastIndex(of: "]"), start < end {
            return String(s[start...end])
        }
        return nil
    }

    private static func normalizeCountry(_ raw: String) -> String {
        let lower = raw.lowercased()
        for (canonical, aliases) in LabelParser.origins {
            if aliases.contains(where: { lower == $0 || lower.contains($0) }) {
                return canonical
            }
        }
        return raw
    }

    private static func normalizeAltitude(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: #"(?i)\s*m\.?a\.?s\.?l\.?"#, with: " m", options: .regularExpression)
            .replacingOccurrences(of: "米", with: " m")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.range(of: #"^\d{3,4}(?:-\d{3,4})?$"#, options: .regularExpression) != nil {
            return "\(cleaned) m"
        }
        return cleaned
    }

    private static func isAdNoise(_ text: String) -> Bool {
        let pattern = #"^(?:(?:\d+天)?锁鲜(?:装|包装|技术)?|(?:全国)?包邮|免运费|(?:618|双11)?促销(?:活动)?|新鲜烘焙|现烘)$"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func extractPositiveNumber(_ value: Any?) -> Double? {
        if let n = value as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return nil }
            let d = n.doubleValue
            return d > 0 ? d : nil
        }
        if let s = value as? String {
            let cleaned = s.replacingOccurrences(of: #"[^\d.]"#, with: "", options: .regularExpression)
            if let d = Double(cleaned), d > 0 { return d }
        }
        return nil
    }
}
