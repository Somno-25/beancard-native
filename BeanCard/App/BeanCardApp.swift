import SwiftUI

@main
struct BeanCardApp: App {
    /// 全 App 一个 store，注入到环境里；视图用 `@Environment(BeanStore.self)` 取。
    @State private var store = BeanStore()

    init() {
        CrashLog.install()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
        }
    }
}
