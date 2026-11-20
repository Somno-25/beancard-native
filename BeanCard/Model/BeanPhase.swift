import Foundation

/// 一支熟豆现在处于什么阶段。
///
/// 这是这个 App 里唯一「有观点」的计算：给用户一个「现在喝最好」的信号。
/// 全部是纯函数，方便单测按固定日期断言。
enum BeanPhase: String, Codable {
    case resting = "养豆"     // 排气得等一等
    case peak = "赏味"        // 最好喝的时候
    case declining = "衰退"   // 还成，但香在跑掉

    var label: String { rawValue }
}

/// 阶段 + 距下一个阶段还有几天，界面上一行显示完。
struct BeanPhaseInfo: Equatable {
    var phase: BeanPhase
    var daysSinceRoast: Int
    var dayInPhase: Int          // 当前阶段第几天
    var daysToNext: Int          // 到下一阶段的天数；衰退期没有下一阶段
    var progress: Double         // 0…1，当前阶段内的进度

    /// 今天的建议：养豆期写「第 2 天」、赏味期写「还能喝 28 天」。
    var hint: String {
        switch phase {
        case .resting:
            return "第 \(dayInPhase) 天"
        case .peak:
            return "还能喝 \(daysToNext) 天"
        case .declining:
            return "已过最佳期 \(dayInPhase) 天"
        }
    }
}

enum BeanPhaseCalculator {

    /// 以「天」为单位算，不使用时分秒，避免同一天里来回跳。
    static func info(roastDate: Date,
                     level: RoastLevel,
                     now: Date = Date(),
                     calendar: Calendar = .current) -> BeanPhaseInfo {
        let start = calendar.startOfDay(for: roastDate)
        let today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: start, to: today).day ?? 0
        let d = max(0, days)

        let rest = level.restDays
        let peakEnd = level.peakDays

        if d < rest {
            return BeanPhaseInfo(phase: .resting,
                                 daysSinceRoast: d,
                                 dayInPhase: d + 1,
                                 daysToNext: rest - d,
                                 progress: ratio(d, rest))
        }
        if d <= peakEnd {
            return BeanPhaseInfo(phase: .peak,
                                 daysSinceRoast: d,
                                 dayInPhase: d - rest + 1,
                                 daysToNext: peakEnd - d,
                                 progress: ratio(d - rest, peakEnd - rest))
        }
        return BeanPhaseInfo(phase: .declining,
                             daysSinceRoast: d,
                             dayInPhase: d - peakEnd,
                             daysToNext: 0,
                             progress: 1)
    }

    private static func ratio(_ value: Int, _ total: Int) -> Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(value) / Double(total)))
    }
}
