import Foundation
import CoreGraphics

/// 卡片模板。和网页 v2 的 `TEMPLATES` 一一对应。
enum CardTemplate: String, Codable, CaseIterable, Identifiable {
    case paper    = "纸感极简"
    case chroma   = "情绪色块"
    case archive  = "档案标签"

    var id: String { rawValue }

    /// 传给 JS 模板函数的名字（就是 `buildBody()` 的 tpl 参数）。
    var key: String {
        switch self {
        case .paper: return "paper"
        case .chroma: return "chroma"
        case .archive: return "archive"
        }
    }

    /// 导出 PNG 时的底色，避免透明底存进相册变成黑块。
    var backgroundHex: String {
        switch self {
        case .paper: return "F2EDE3"
        case .chroma: return "2A1230"
        case .archive: return "131110"
        }
    }
}

/// 输出尺寸。像素值和网页 v2 完全相同，这样同一套模板在两边看起来一致。
enum CardSize: String, Codable, CaseIterable, Identifiable {
    case portrait = "3:4"
    case square   = "1:1"
    case story    = "9:16"

    var id: String { rawValue }

    var pixels: CGSize {
        switch self {
        case .portrait: return CGSize(width: 600, height: 800)
        case .square:   return CGSize(width: 760, height: 760)
        case .story:    return CGSize(width: 540, height: 960)
        }
    }

    var title: String { rawValue }
}

/// 一张卡要用的全部「样式」信息。数据（豆子本身）不在这里。
struct CardStyle: Hashable {
    var template: CardTemplate = .paper
    var size: CardSize = .portrait

    /// 导出时的倍率：2x 够看，3x 打印才需要。
    static let exportScale: CGFloat = 2
}
