import SwiftUI

struct BrewSettings: View {
    @Environment(BeanStore.self) private var store
    @Environment(BrewSyncController.self) private var sync
    @State private var draft = BrewConnection()
    @State private var links: [String: UUID] = [:]

    var body: some View {
        @Bindable var sync = sync
        Form {
            Section("Brew Guide 的 WebDAV 设置") {
                TextField("HTTPS 服务器地址", text: $draft.address).keyboardType(.URL)
                TextField("远程目录", text: $draft.folder)
                TextField("用户名", text: $draft.username)
                SecureField("应用密码", text: $draft.password)
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .disabled(sync.busy || sync.pending != nil)

            if let snapshot = sync.pending?.snapshot {
                Section("确认来源") {
                    let greens = snapshot.rows.filter(\.green).count
                    Text("生豆 \(greens) 支 · 熟豆 \(snapshot.rows.count - greens) 支")
                    if snapshot.rows.isEmpty { Text("来源豆库为空。确认后，此来源已有的豆子会标记为已移除。") }
                    ForEach(snapshot.rows, id: \.key) { row in
                        let matches = candidates(row)
                        if !matches.isEmpty {
                            Picker("关联「\(row.name)」", selection: Binding<UUID?>(
                                get: { links[row.key] }, set: { links[row.key] = $0 })) {
                                Text("新建独立记录").tag(nil as UUID?)
                                ForEach(matches, id: \.self) { id in
                                    Text("本机记录 · \(id.uuidString.prefix(8))").tag(Optional(id))
                                }
                            }
                        }
                    }
                    Button("确认同步") { sync.confirm(store: store, links: links); links = [:] }
                    Button("取消", role: .cancel) { sync.cancel(); links = [:] }
                }
            } else {
                Button(sync.busy ? "正在读取…" : "读取并同步豆库") {
                    Task { await sync.refresh(draft, store: store) }
                }.disabled(sync.busy || draft.address.isEmpty)
            }
            if let saved = sync.saved {
                Section {
                    Toggle("回到豆卡时自动刷新", isOn: $sync.autoRefresh)
                    if let key = try? saved.sourceKey(), let state = store.database.brewSources[key] {
                        Text("最近同步 \(state.checked.formatted())")
                        Text(state.summary)
                    }
                    Button("断开连接", role: .destructive) { sync.disconnect(); draft = BrewConnection(); links = [:] }
                        .disabled(sync.busy)
                }
            }
            if !sync.message.isEmpty { Text(sync.message) }
        }
        .navigationTitle("Brew Guide 同步")
        .onAppear { draft = sync.pendingConfig ?? sync.saved ?? BrewConnection() }
    }

    private func candidates(_ row: BrewSnapshot.Row) -> [UUID] {
        let ids = row.green
            ? store.greens.filter { $0.name == row.name }.map(\.id)
            : store.roasted.filter { $0.name == row.name }.map(\.id)
        return ids.filter { id in
            store.database.brewRecord(id) == nil && !links.contains { $0.key != row.key && $0.value == id }
        }
    }
}
