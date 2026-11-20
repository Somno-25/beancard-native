import Foundation

/// 烘焙度。rawValue 直接用中文，方便存 JSON 和直接显示。
enum RoastLevel: String, Codable, CaseIterable, Identifiable {
    case light = "浅烘"
    case mediumLight = "中浅烘"
    case medium = "中烘"
    case mediumDark = "中深烘"
    case dark = "深烘"
    case espresso = "意式"

    var id: String { rawValue }

    /// 界面上的短标签（卡片底栏那种宽度只放得下两个字）。
    var short: String {
        switch self {
        case .light: return "浅烘"
        case .mediumLight: return "中浅"
        case .medium: return "中烘"
        case .mediumDark: return "中深"
        case .dark: return "深烘"
        case .espresso: return "意式"
        }
    }

    /// 养豆天数 / 赏味期天数：经验值，浅烘排气慢所以窗口更长。
    var restDays: Int {
        switch self {
        case .light, .mediumLight: return 7
        case .medium: return 5
        case .mediumDark, .dark, .espresso: return 3
        }
    }

    var peakDays: Int {
        switch self {
        case .light: return 45
        case .mediumLight: return 40
        case .medium: return 35
        case .mediumDark: return 30
        case .dark: return 25
        case .espresso: return 20
        }
    }
}

/// 处理法。做成枚举方便表单下拉，但**允许自定义文本**：
/// 标签上常印「厌氧日晒」「红酒处理」这类组合词，硬枚举会逼人改字。
enum ProcessKind: String, Codable, CaseIterable, Identifiable {
    case washed = "水洗"
    case natural = "日晒"
    case honey = "蜜处理"
    case anaerobic = "厌氧"
    case wetHulled = "湿刨"
    case other = "其他"

    var id: String { rawValue }
}
