import Foundation
import UIKit

/// 识别管线的统一出口：扫描页只认 `LabelDraft`。
struct LabelDraft {
    var parsed: ParsedLabel
    var engine: Engine
    /// 如果 AI 回落到了规则，记录简短原因方便排查。
    var note: String? = nil

    enum Engine: String {
        case rule = "规则解析"
        case aiText = "苹果本机 AI"
        case aiVision = "苹果本机 AI 读图"
    }
}

/// 苹果本机 AI 的可用性探针。设置页直接读它，比文档准确。
enum AIStatus: Equatable {
    case ready
    case needNewerOS
    case deviceNotEligible
    case notEnabled
    case modelNotReady
    case notBuiltIn

    var title: String {
        switch self {
        case .ready: return "可用（Foundation Models）"
        case .needNewerOS: return "系统版本不够（需 iOS 26+）"
        case .deviceNotEligible: return "当前设备不支持"
        case .notEnabled: return "Apple Intelligence 未开启"
        case .modelNotReady: return "端侧模型仍在准备中"
        case .notBuiltIn: return "当前包不含 AI（编译 SDK 太旧）"
        }
    }

    var isReady: Bool { self == .ready }
}

protocol LabelExtracting {
    func extract(text: String) async -> LabelDraft?
    func extract(image: UIImage) async -> LabelDraft?
}

// MARK: - 规则（永远兜底）

struct RuleExtractor: LabelExtracting {
    func extract(text: String) async -> LabelDraft? {
        LabelDraft(parsed: LabelParser.parse(text), engine: .rule)
    }

    func extract(image: UIImage) async -> LabelDraft? {
        let text = try? await VisionOCR.recognize(image)
        guard let text, !text.isEmpty else { return nil }
        return LabelDraft(parsed: LabelParser.parse(text), engine: .rule)
    }
}

/// 识别统一入口：Vision 读字 → 优先交给苹果本机 AI 归位 → 不可用/异常则无感回落规则。
struct LabelExtractor {
    static let shared = LabelExtractor()

    var rule = RuleExtractor()

    func extract(image: UIImage) async -> LabelDraft {
        CrashLog.mark("ocr:image")
        let visionText = (try? await VisionOCR.recognize(image)) ?? ""

        #if canImport(FoundationModels)
        if #available(iOS 26, *) {
            let ai = FoundationModelExtractor()
            let st = ai.status()
            if st.isReady {
                #if BEANCARD_AI_IMAGE
                if #available(iOS 27, *),
                   let draft = await ai.extract(image: image, fallbackRaw: visionText) {
                    return draft
                }
                #endif
                if !visionText.isEmpty {
                    let result = await ai.extract(text: visionText)
                    if let draft = result.draft {
                        return draft
                    }
                    let fallback = LabelParser.parse(visionText)
                    return LabelDraft(parsed: fallback, engine: .rule, note: result.reason)
                }
            } else if !visionText.isEmpty {
                let fallback = LabelParser.parse(visionText)
                return LabelDraft(parsed: fallback, engine: .rule, note: st.title)
            }
        }
        #endif

        guard !visionText.isEmpty else {
            return LabelDraft(parsed: ParsedLabel(), engine: .rule, note: "未识别到清晰文字")
        }
        return LabelDraft(parsed: LabelParser.parse(visionText), engine: .rule)
    }

    /// 兼容旧签名（直接传 JPEG Data）。
    func extract(image data: Data) async -> LabelDraft {
        guard let ui = UIImage(data: data) else {
            return LabelDraft(parsed: ParsedLabel(), engine: .rule, note: "图片无法读取")
        }
        return await extract(image: ui)
    }

    /// 手动粘贴一段文字（例如淘宝/微信生豆商介绍）时走这条。
    func extract(text: String) async -> LabelDraft {
        CrashLog.mark("ocr:text")
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return LabelDraft(parsed: ParsedLabel(), engine: .rule) }

        #if canImport(FoundationModels)
        if #available(iOS 26, *) {
            let ai = FoundationModelExtractor()
            if ai.status().isReady {
                let result = await ai.extract(text: trimmed)
                if let draft = result.draft { return draft }
                return LabelDraft(parsed: LabelParser.parse(trimmed), engine: .rule, note: result.reason)
            }
        }
        #endif
        return LabelDraft(parsed: LabelParser.parse(trimmed), engine: .rule)
    }
}

// MARK: - 探针

enum AIStatusProbe {
    static func current() -> AIStatus {
        #if canImport(FoundationModels)
        if #available(iOS 26, *) { return FoundationModelExtractor().status() }
        return .needNewerOS
        #else
        return .notBuiltIn
        #endif
    }

    static var sdkCapability: String {
        #if canImport(FoundationModels)
            #if BEANCARD_AI_IMAGE
            return "已编入 FoundationModels + iOS 27 读图"
            #else
            return "已编入 FoundationModels（Vision + 本机 AI 归位）"
            #endif
        #else
        return "仅规则模式（未使用 Xcode 26+ SDK 编译）"
        #endif
    }
}

// MARK: - Apple FoundationModels 实现

#if canImport(FoundationModels)
import FoundationModels
import Vision

@available(iOS 26, *)
@Generable(description: "咖啡生豆标签的结构化信息")
struct LabelFields {
    @Guide(description: "豆名主标题（中文优先），去掉产地前缀或冗余修饰，没有就留空")
    var name: String
    @Guide(description: "英文豆名，标签上有就保留，没有就留空")
    var nameEn: String
    @Guide(description: "产国中文名，如 埃塞俄比亚、哥伦比亚、巴拿马、肯尼亚、中国云南")
    var country: String
    @Guide(description: "产区或大区，如 耶加雪菲、古吉、慧兰、波奎特")
    var region: String
    @Guide(description: "庄园、合作社或水洗处理站名")
    var farm: String
    @Guide(description: "海拔高度，带单位，如 1,950 m 或 1800-2000m")
    var altitude: String
    @Guide(description: "咖啡豆种/品种，如 瑰夏、Heirloom、粉红波旁、卡杜拉、SL28")
    var variety: String
    @Guide(description: "处理法，如 水洗、日晒、蜜处理、厌氧日晒、厌氧水洗、湿刨、酒桶；没有就留空")
    var process: String
    @Guide(description: "生豆商、进口商或出口商名称（不是烘焙商）；不确定就留空")
    var importer: String
    @Guide(description: "批次号、Lot 号或批号")
    var batch: String
    @Guide(description: "产季或年份，如 2025/26、2025-2026、2026")
    var cropYear: String
    @Guide(description: "含水率，带百分号，如 10.8%")
    var moisture: String
    @Guide(description: "密度，如 720 g/L 或 812")
    var density: String
    @Guide(description: "标签上明确写出的风味描述词，最多 5 个，不要自己联想补充")
    var flavors: [String]
}

@available(iOS 26, *)
extension LabelFields {
    private static let emptyPlaceholders: Set<String> = [
        "无", "未知", "未标注", "未提供", "暂无", "空", "null", "nil", "none", "n/a", "-", "—"
    ]

    func toParsed(raw: String, ruleFallback: ParsedLabel? = nil) -> ParsedLabel {
        var p = ParsedLabel()
        func put(_ v: String, _ keyPath: WritableKeyPath<ParsedLabel, String>, _ label: String) {
            let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, !Self.emptyPlaceholders.contains(t.lowercased()) else { return }
            p[keyPath: keyPath] = t
            p.hits.append(label)
        }
        put(name, \.name, "豆名")
        put(nameEn, \.nameEn, "英文名")
        put(country, \.country, "国家")
        put(region, \.region, "产区")
        put(farm, \.farm, "庄园")
        put(altitude, \.altitude, "海拔")
        put(variety, \.variety, "品种")
        put(process, \.process, "处理法")
        put(importer, \.importer, "生豆商")
        put(batch, \.batch, "批次")
        put(cropYear, \.cropYear, "产季")
        put(moisture, \.moisture, "含水率")
        put(density, \.density, "密度")

        var seen = Set<String>()
        var cleaned: [String] = []
        for item in flavors {
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, t.count <= 10,
                  !Self.emptyPlaceholders.contains(t.lowercased()),
                  !seen.contains(t) else { continue }
            seen.insert(t)
            cleaned.append(t)
        }
        if !cleaned.isEmpty {
            p.flavors = Array(cleaned.prefix(Flavor.maxOnCard))
            p.hits.append("风味")
        }

        // 如果规则在原文里精确抓到了人民币价格，顺手带过来
        if let price = ruleFallback?.price {
            p.price = price
        }
        p.raw = raw
        return p
    }
}

@available(iOS 26, *)
struct FoundationModelExtractor {

    static let instructions = """
    你是一位精品咖啡生豆资料整理助手。输入来自生豆袋贴纸的 OCR 原文（可能有轻微乱序或错字）。
    严格遵守：
    1. 只填写原文中明确出现的信息；任何字段不确定或没写，必须返回空字符串 ""，绝不猜测或编造。
    2. 中英文都有时，name 放中文豆名，nameEn 放英文豆名；若只有英文则填在 nameEn，name 可留空或保留原名。
    3. 国家统一为常见中文名（例如 Ethiopia -> 埃塞俄比亚，Colombia -> 哥伦比亚，Panama -> 巴拿马）。
    4. 处理法保留真实复合写法（如 厌氧日晒、水洗、日晒、黑蜜），不要把风味词里的「蜂蜜」误判成处理法。
    5. flavors 只提取原文写明的风味词，最多 5 个，保留原词（如 白桃、佛手柑、乌龙茶），绝不杜撰。
    """

    func status() -> AIStatus {
        switch SystemLanguageModel.default.availability {
        case .available:
            return .ready
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return .deviceNotEligible
            case .appleIntelligenceNotEnabled: return .notEnabled
            case .modelNotReady: return .modelNotReady
            @unknown default: return .notEnabled
            }
        @unknown default:
            return .needNewerOS
        }
    }

    func extract(text: String) async -> (draft: LabelDraft?, reason: String?) {
        let st = status()
        guard st.isReady else { return (nil, st.title) }

        let session = LanguageModelSession(instructions: Self.instructions)
        let prompt = "请从以下咖啡生豆标签 OCR 原文中提取结构化字段：\n\n\(text)"
        do {
            let response = try await session.respond(to: prompt, generating: LabelFields.self)
            let ruleHint = LabelParser.parse(text)
            let parsed = response.content.toParsed(raw: text, ruleFallback: ruleHint)
            guard parsed.hitCount > 0 else {
                return (nil, "本机 AI 未提取出有效字段，已改用规则")
            }
            return (LabelDraft(parsed: parsed, engine: .aiText), nil)
        } catch {
            CrashLog.mark("ai:error \(error.localizedDescription)")
            return (nil, "本机 AI 暂时不可用，已改用规则")
        }
    }

    #if BEANCARD_AI_IMAGE
    @available(iOS 27, *)
    func extract(image: UIImage, fallbackRaw: String) async -> LabelDraft? {
        guard status().isReady else { return nil }
        let tool = OCRTool(
            name: "readLabel",
            description: "读取咖啡生豆标签上印刷的所有文字。"
        )
        let session = LanguageModelSession(
            model: SystemLanguageModel.default,
            tools: [tool],
            instructions: Self.instructions
        )
        do {
            let response = try await session.respond(generating: LabelFields.self) {
                "请先用 readLabel 读取标签上的文字，再严格按规则填入字段。不确定的全部留空。"
                Attachment(image).label("coffee green bean label")
            }
            let ruleHint = fallbackRaw.isEmpty ? nil : LabelParser.parse(fallbackRaw)
            let parsed = response.content.toParsed(raw: fallbackRaw, ruleFallback: ruleHint)
            return parsed.hitCount == 0 ? nil : LabelDraft(parsed: parsed, engine: .aiVision)
        } catch {
            CrashLog.mark("ai:vision-error \(error.localizedDescription)")
            return nil
        }
    }
    #endif
}
#endif
