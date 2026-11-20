import SwiftUI

/// 设计 token：抄的是 brew-guide 的调子——深灰近黑、发丝线、12px 小字、等宽数字。
/// 全部集中在这里，改风格只动这一个文件。
enum Theme {

    // 底色层级：卡片列表用 bg，面板用 panel，输入框用 panel3
    static let bg     = Color(hex: 0x171717)
    static let panel  = Color(hex: 0x1B1B1B)
    static let panel2 = Color(hex: 0x202020)
    static let panel3 = Color(hex: 0x262626)

    // 发丝线：7% 和 13% 白，对应 brew-guide 的 neutral-800/50 与 neutral-700
    static let line   = Color.white.opacity(0.07)
    static let line2  = Color.white.opacity(0.13)

    // 文字三级
    static let fg     = Color(hex: 0xF5F5F5)
    static let fg2    = Color(hex: 0xA3A3A3)
    static let fg3    = Color(hex: 0x6F6F6F)

    // 语义色点：只在状态上出现，绝不拿来大面积涂
    static let amber  = Color(hex: 0xFBBF24)   // 养豆
    static let green  = Color(hex: 0x4ADE80)   // 赏味
    static let red    = Color(hex: 0xF87171)   // 衰退
    static let blue   = Color(hex: 0x60A5FA)   // 生豆 / 在途
    static let cyan   = Color(hex: 0x22D3EE)   // 冷冻

    static let accent = Color(hex: 0xECBA3D)

    // 字号：几乎全用 12/13，标题才 15
    static func text(_ size: CGFloat = 13, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    static let mono = Font.system(size: 12, weight: .medium).monospacedDigit()
    static let monoSmall = Font.system(size: 11, weight: .medium).monospacedDigit()

    // 圆角：缩略图 4（brew 用的是小圆角），卡片 12
    static let rThumb: CGFloat = 5
    static let rCard: CGFloat = 12

    static func phaseColor(_ phase: BeanPhase) -> Color {
        switch phase {
        case .resting: return amber
        case .peak: return green
        case .declining: return red
        }
    }
}

extension Color {
    /// 0xRRGGBB
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

extension View {
    /// 一行发丝线，比 Divider() 更细更暗。
    func hairlineBottom() -> some View {
        overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 0.5)
        }
    }

    /// 让内容在深色底上不透明，避免 sheet 背景透出来。
    func panelBackground(_ color: Color = Theme.bg) -> some View {
        background(color.ignoresSafeArea())
    }
}
