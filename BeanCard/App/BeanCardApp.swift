import SwiftUI

@main
struct BeanCardApp: App {
    /// 全 App 单一数据源，注入到环境里。
    @State private var store = BeanStore()

    init() {
        CrashLog.install()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }
}
