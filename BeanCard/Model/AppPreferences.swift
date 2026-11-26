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

/// 个人偏好设置：随数据库一起本地落盘，导出备份时一并带走。
struct AppSettings: Codable, Equatable {
    var theme: AppTheme = .system
    /// 个人烘焙署名（印在豆卡和热敏豆签上，留空则不显示）。
    var roasterSignature: String = ""
    /// 默认豆卡模板与尺寸。
    var defaultTemplate: CardTemplate = .paper
    var defaultSize: CardSize = .portrait
    /// 熟豆详情页一键扣减的默认单次手冲克数。
    var defaultBrewGrams: Double = 15

    init(theme: AppTheme = .system,
         roasterSignature: String = "",
         defaultTemplate: CardTemplate = .paper,
         defaultSize: CardSize = .portrait,
         defaultBrewGrams: Double = 15) {
        self.theme = theme
        self.roasterSignature = roasterSignature
        self.defaultTemplate = defaultTemplate
        self.defaultSize = defaultSize
        self.defaultBrewGrams = defaultBrewGrams
    }

    enum CodingKeys: String, CodingKey {
        case theme, roasterSignature, defaultTemplate, defaultSize, defaultBrewGrams
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = (try? c.decodeIfPresent(AppTheme.self, forKey: .theme)) ?? .system
        roasterSignature = (try? c.decodeIfPresent(String.self, forKey: .roasterSignature)) ?? ""
        defaultTemplate = (try? c.decodeIfPresent(CardTemplate.self, forKey: .defaultTemplate)) ?? .paper
        defaultSize = (try? c.decodeIfPresent(CardSize.self, forKey: .defaultSize)) ?? .portrait
        defaultBrewGrams = (try? c.decodeIfPresent(Double.self, forKey: .defaultBrewGrams)) ?? 15
    }
}
