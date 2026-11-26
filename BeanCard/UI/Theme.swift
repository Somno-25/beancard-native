import SwiftUI
import UIKit

/// 设计 Token（方案 A · 原味手账 Brew Quiet）：
/// 深度对齐 brew-guide 的极简手账色阶——浅色为润泽中性纸白 #FAFAFA，深色为静谧深炭 #141414；
/// 抛弃厚重圆角白盒与纯黑砸块，依靠留白、12pt 柔墨层级、极细发丝线和极克制的语义状态点建立秩序。
enum Theme {

    // MARK: 底色层级

    /// 主画布底色：neutral-50 / neutral-900
    static let bg     = Color.adaptive(light: 0xFAFAFA, dark: 0x141414)
    /// 极轻柔和灰块（风味条、标签底、未选中轻量底）：neutral-100 / neutral-800@40%
    static let panel  = Color.adaptive(light: 0xF2F2F2, dark: 0x1F1F1F)
    /// 浮层与抽屉表面（原位扣减浮窗、输入底）：white / neutral-900+
    static let panel2 = Color.adaptive(light: 0xFFFFFF, dark: 0x1E1E1E)
    /// 轻按压态 / 次级柔和底
    static let panel3 = Color.adaptive(light: 0xEFEFEF, dark: 0x262626)

    // 发丝线：极克制的 6%~12% 分隔与描边
    static let line   = Color.adaptive(light: 0x000000, lightAlpha: 0.065,
                                       dark: 0xFFFFFF, darkAlpha: 0.075)
    static let line2  = Color.adaptive(light: 0x000000, lightAlpha: 0.13,
                                       dark: 0xFFFFFF, darkAlpha: 0.14)

    // 柔墨文字三级（不用死黑 #000，更耐看）
    static let fg     = Color.adaptive(light: 0x1F1F1F, dark: 0xF2F2F2)
    static let fg2    = Color.adaptive(light: 0x575757, dark: 0xA3A3A3)
    static let fg3    = Color.adaptive(light: 0x8F8F8F, dark: 0x6E6E6E)

    // 语义色：仅在赏味期圆点、微环与危险删除处极克制使用
    static let amber  = Color.adaptive(light: 0xF59E0B, dark: 0xFBBF24)   // 养豆
    static let green  = Color.adaptive(light: 0x22C55E, dark: 0x4ADE80)   // 赏味
    static let red    = Color.adaptive(light: 0xDC2626, dark: 0xF87171)   // 衰退 / 删除
    static let blue   = Color.adaptive(light: 0x2563EB, dark: 0x60A5FA)
    static let accent = Color.adaptive(light: 0x8C5A2B, dark: 0xD4A26A)

    // 字号：主正文偏 12–13pt，数字全部 tabular 对齐
    static func text(_ size: CGFloat = 12.5, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    static let mono = Font.system(size: 12, weight: .medium).monospacedDigit()
    static let monoSmall = Font.system(size: 11, weight: .medium).monospacedDigit()

    // 圆角：极克制小圆角（brew-guide 缩略图 4–5pt，标签 3–4pt）
    static let rThumb: CGFloat = 5
    static let rCard: CGFloat = 8

    static func phaseColor(_ phase: BeanPhase) -> Color {
        switch phase {
        case .resting: return amber
        case .peak: return green
        case .declining: return fg3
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
