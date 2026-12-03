import SwiftUI

@main
struct BeanCardApp: App {
    /// 全 App 单一数据源，注入到环境里。
    @State private var store = BeanStore()
    @State private var sync = BrewSyncController()
    @Environment(\.scenePhase) private var phase

    init() {
        CrashLog.install()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(sync)
                .onChange(of: phase, initial: true) { _, phase in
                    if phase == .active, sync.autoRefresh, let config = sync.saved {
                        Task { await sync.refresh(config, store: store, automatic: true) }
                    }
                }
        }
    }
}
