import SwiftUI

/// 首页就是豆库本身——没有欢迎页、没有仪表盘。
/// 打开 App 第一眼应该看到自己有哪些豆子，而不是一组统计数字。
struct RootView: View {
    var body: some View {
        LibraryView()
            .preferredColorScheme(.dark)
    }
}
