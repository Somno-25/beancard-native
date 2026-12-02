import SwiftUI

/// App 外观主题：默认跟随系统，也可在设置里手动锁定浅色或深色。
enum AppTheme: String, Codable, CaseIterable, Identifiable {
    case system = "跟随系统"
    case light = "浅色"
    case dark = "深色"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// 常用国内直连视觉大模型服务商预设（均为 OpenAI 兼容 `/chat/completions` 协议）。
enum VisionProviderPreset: String, Codable, CaseIterable, Identifiable {
    case qiniu     = "七牛 AI"
    case ark       = "火山方舟"
    case dashscope = "阿里云百炼"
    case custom    = "自定义"

    var id: String { rawValue }

    var defaultBaseURL: String {
        switch self {
        case .qiniu:     return "https://api.qnaigc.com/v1"
        case .ark:       return "https://ark.cn-beijing.volces.com/api/v3"
        case .dashscope: return "https://dashscope.aliyuncs.com/compatible-mode/v1"
        case .custom:    return ""
        }
    }

    var defaultModel: String {
        switch self {
        case .qiniu:     return "doubao-seed-2.0-mini"
        case .ark:       return "doubao-seed-2.0-mini"
        case .dashscope: return "qwen-vl-plus"
        case .custom:    return ""
        }
    }

    var defaultDisableThinking: Bool {
        switch self {
        case .qiniu, .ark: return true
        case .dashscope, .custom: return false
        }
    }

    var hint: String {
        switch self {
        case .qiniu:
            return "brew-guide 同款网关与默认模型（doubao-seed-2.0-mini），国内直连，单张约 0.1–0.3 分钱。"
        case .ark:
            return "火山方舟直连豆包视觉模型；如使用自定义推理接入点，把模型名改成 ep-xxxx 即可。"
        case .dashscope:
            return "阿里云百炼通义千问视觉（如 qwen-vl-plus / qwen2.5-vl-72b-instruct），国内直连。"
        case .custom:
            return "任意兼容 OpenAI /v1/chat/completions 多模态图片输入的接口地址与模型名。"
        }
    }

    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = VisionProviderPreset(rawValue: raw) ?? .qiniu
    }
}

/// 云端视觉识别配置（不含 API Key——Key 单独存在 iOS Keychain 中，绝不写入 JSON 备份）。
struct VisionAIConfig: Codable, Equatable {
    var enabled: Bool = false
    var preset: VisionProviderPreset = .qiniu
    var apiBaseUrl: String = VisionProviderPreset.qiniu.defaultBaseURL
    var model: String = VisionProviderPreset.qiniu.defaultModel
    var disableThinking: Bool = true

    init(enabled: Bool = false,
         preset: VisionProviderPreset = .qiniu,
         apiBaseUrl: String = VisionProviderPreset.qiniu.defaultBaseURL,
         model: String = VisionProviderPreset.qiniu.defaultModel,
         disableThinking: Bool = true) {
        self.enabled = enabled
        self.preset = preset
        self.apiBaseUrl = apiBaseUrl
        self.model = model
        self.disableThinking = disableThinking
    }

    enum CodingKeys: String, CodingKey {
        case enabled, preset, apiBaseUrl, model, disableThinking
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? false
        preset = (try? c.decodeIfPresent(VisionProviderPreset.self, forKey: .preset)) ?? .qiniu
        apiBaseUrl = (try? c.decodeIfPresent(String.self, forKey: .apiBaseUrl)) ?? preset.defaultBaseURL
        model = (try? c.decodeIfPresent(String.self, forKey: .model)) ?? preset.defaultModel
        disableThinking = (try? c.decodeIfPresent(Bool.self, forKey: .disableThinking)) ?? preset.defaultDisableThinking
    }

    mutating func applyPreset(_ next: VisionProviderPreset) {
        preset = next
        if next != .custom {
            apiBaseUrl = next.defaultBaseURL
            model = next.defaultModel
        }
        disableThinking = next.defaultDisableThinking
    }

    var isConfigured: Bool {
        enabled && !apiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// 硕方热敏打印默认偏好（持久化，避免每次打开打印面板重复调浓度和纸型）。
struct ThermalPrintSettings: Codable, Equatable {
    var defaultLabelSize: CardSize = .thermal40x30
    var density: Int = 8
    var paperTypeRaw: UInt8 = 1     // 1=间隙纸, 0=连续纸, 2=黑标纸
    var ignoreNoChip: Bool = true
    var mirrorHead: Bool = true
    var offsetXmm: Double = -2.0    // 负值向左移，正值向右移（默认 -2mm 修正 T50/T56 Pro 常见偏右）
    var offsetYmm: Double = 1.0     // 负值向上移，正值向下移（默认 +1mm 居中修正偏上）

    init(defaultLabelSize: CardSize = .thermal40x30,
         density: Int = 8,
         paperTypeRaw: UInt8 = 1,
         ignoreNoChip: Bool = true,
         mirrorHead: Bool = true,
         offsetXmm: Double = -2.0,
         offsetYmm: Double = 1.0) {
        self.defaultLabelSize = defaultLabelSize
        self.density = density
        self.paperTypeRaw = paperTypeRaw
        self.ignoreNoChip = ignoreNoChip
        self.mirrorHead = mirrorHead
        self.offsetXmm = offsetXmm
        self.offsetYmm = offsetYmm
    }

    enum CodingKeys: String, CodingKey {
        case defaultLabelSize, density, paperTypeRaw, ignoreNoChip, mirrorHead, offsetXmm, offsetYmm
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let sz = (try? c.decodeIfPresent(CardSize.self, forKey: .defaultLabelSize)) ?? .thermal40x30
        defaultLabelSize = sz.isThermal ? sz : .thermal40x30
        density = min(15, max(1, (try? c.decodeIfPresent(Int.self, forKey: .density)) ?? 8))
        paperTypeRaw = (try? c.decodeIfPresent(UInt8.self, forKey: .paperTypeRaw)) ?? 1
        ignoreNoChip = (try? c.decodeIfPresent(Bool.self, forKey: .ignoreNoChip)) ?? true
        mirrorHead = (try? c.decodeIfPresent(Bool.self, forKey: .mirrorHead)) ?? true
        offsetXmm = min(8, max(-8, (try? c.decodeIfPresent(Double.self, forKey: .offsetXmm)) ?? -2.0))
        offsetYmm = min(5, max(-5, (try? c.decodeIfPresent(Double.self, forKey: .offsetYmm)) ?? 1.0))
    }

    var paperType: SupvanProtocol.PaperType {
        get { SupvanProtocol.PaperType(rawValue: paperTypeRaw) ?? .gap }
        set { paperTypeRaw = newValue.rawValue }
    }
}

/// 列表与详情头部的封面展示样式（默认策略 B：统一迷你豆卡封面，也可切回实拍照片优先）。
enum ThumbStyle: String, Codable, CaseIterable, Identifiable {
    case card  = "迷你豆卡"
    case photo = "实拍照片"

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = ThumbStyle(rawValue: raw) ?? .card
    }
}

/// 个人偏好设置：随数据库一起本地落盘，导出备份时一并带走（不含 Keychain 里的 API Key）。
struct AppSettings: Codable, Equatable {
    var theme: AppTheme = .system
    var thumbStyle: ThumbStyle = .card
    var roasterSignature: String = ""
    var defaultTemplate: CardTemplate = .paper
    var defaultSize: CardSize = .portrait
    var defaultBrewGrams: Double = 15
    var visionAI: VisionAIConfig = VisionAIConfig()
    var thermalPrint: ThermalPrintSettings = ThermalPrintSettings()

    init(theme: AppTheme = .system,
         thumbStyle: ThumbStyle = .card,
         roasterSignature: String = "",
         defaultTemplate: CardTemplate = .paper,
         defaultSize: CardSize = .portrait,
         defaultBrewGrams: Double = 15,
         visionAI: VisionAIConfig = VisionAIConfig(),
         thermalPrint: ThermalPrintSettings = ThermalPrintSettings()) {
        self.theme = theme
        self.thumbStyle = thumbStyle
        self.roasterSignature = roasterSignature
        self.defaultTemplate = defaultTemplate
        self.defaultSize = defaultSize
        self.defaultBrewGrams = defaultBrewGrams
        self.visionAI = visionAI
        self.thermalPrint = thermalPrint
    }

    enum CodingKeys: String, CodingKey {
        case theme, thumbStyle, roasterSignature, defaultTemplate, defaultSize, defaultBrewGrams, visionAI, thermalPrint
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = (try? c.decodeIfPresent(AppTheme.self, forKey: .theme)) ?? .system
        thumbStyle = (try? c.decodeIfPresent(ThumbStyle.self, forKey: .thumbStyle)) ?? .card
        roasterSignature = (try? c.decodeIfPresent(String.self, forKey: .roasterSignature)) ?? ""
        defaultTemplate = (try? c.decodeIfPresent(CardTemplate.self, forKey: .defaultTemplate)) ?? .paper
        defaultSize = (try? c.decodeIfPresent(CardSize.self, forKey: .defaultSize)) ?? .portrait
        defaultBrewGrams = (try? c.decodeIfPresent(Double.self, forKey: .defaultBrewGrams)) ?? 15
        visionAI = (try? c.decodeIfPresent(VisionAIConfig.self, forKey: .visionAI)) ?? VisionAIConfig()
        thermalPrint = (try? c.decodeIfPresent(ThermalPrintSettings.self, forKey: .thermalPrint)) ?? ThermalPrintSettings()
    }
}
