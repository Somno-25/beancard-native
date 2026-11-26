import SwiftUI

/// 首页直接进入豆库，外观随偏好在浅色 / 深色 / 跟随系统之间平滑切换。
struct RootView: View {
    @Environment(BeanStore.self) private var store

    var body: some View {
        LibraryView()
            .preferredColorScheme(store.settings.theme.colorScheme)
    }
}
