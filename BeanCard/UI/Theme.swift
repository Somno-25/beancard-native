import SwiftUI
import UIKit

/// 设计 Token：延续 brew-guide 的极简克制中性色阶，原生自适应浅色 / 深色模式。
/// 彩色只保留在赏味期状态点与危险动作上，其余保持干净黑白灰与等宽数字。
enum Theme {

    // MARK: 底色层级（浅色为暖中性白/灰，深色为 #171717 工作台）

    static let bg     = Color.adaptive(light: 0xFAFAFA, dark: 0x171717)
    static let panel  = Color.adaptive(light: 0xF2F2F0, dark: 0x1D1D1D)
    static let panel2 = Color.adaptive(light: 0xFFFFFF, dark: 0x222222)
    static let panel3 = Color.adaptive(light: 0xECECE9, dark: 0x292929)

    // 发丝线：极细分隔线与控件描边
    static let line   = Color.adaptive(light: 0x000000, lightAlpha: 0.07,
                                       dark: 0xFFFFFF, darkAlpha: 0.08)
    static let line2  = Color.adaptive(light: 0x000000, lightAlpha: 0.14,
                                       dark: 0xFFFFFF, darkAlpha: 0.15)

    // 文字三级
    static let fg     = Color.adaptive(light: 0x171717, dark: 0xF5F5F5)
    static let fg2    = Color.adaptive(light: 0x525252, dark: 0xA3A3A3)
    static let fg3    = Color.adaptive(light: 0x8A8A8A, dark: 0x737373)

    // 语义色点：仅在赏味状态和警示处使用
    static let amber  = Color.adaptive(light: 0xD97706, dark: 0xFBBF24)   // 养豆
    static let green  = Color.adaptive(light: 0x16A34A, dark: 0x4ADE80)   // 赏味
    static let red    = Color.adaptive(light: 0xDC2626, dark: 0xF87171)   // 衰退 / 删除
    static let blue   = Color.adaptive(light: 0x2563EB, dark: 0x60A5FA)   // 提示
    static let accent = Color.adaptive(light: 0xC48A1C, dark: 0xECBA3D)

    // 字号与排版
    static func text(_ size: CGFloat = 13, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    static let mono = Font.system(size: 12, weight: .medium).monospacedDigit()
    static let monoSmall = Font.system(size: 11, weight: .medium).monospacedDigit()

    // 圆角
    static let rThumb: CGFloat = 6
    static let rCard: CGFloat = 10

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
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }

    static func adaptive(light: UInt32,
                         lightAlpha: CGFloat = 1.0,
                         dark: UInt32,
                         darkAlpha: CGFloat = 1.0) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            let alpha = traits.userInterfaceStyle == .dark ? darkAlpha : lightAlpha
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255,
                           alpha: alpha)
        })
    }
}

extension View {
    func hairlineBottom() -> some View {
        overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 0.5)
        }
    }

    func panelBackground(_ color: Color = Theme.bg) -> some View {
        background(color.ignoresSafeArea())
    }
}
