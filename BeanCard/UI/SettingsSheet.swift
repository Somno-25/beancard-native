import SwiftUI
import UniformTypeIdentifiers

/// 设置：导出 / 导入 / 关于。数据都在本地，这里就是唯一的搬运通道。
struct SettingsSheet: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var toast: String?
    @State private var showImport = false
    @State private var showClearConfirm = false
    @State private var exportURL: URL?
    @State private var errorText: String?
    @State private var importPicker = false
    @State private var showCrash = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(text: "数据")
                    VStack(spacing: 8) {
                        row("导出 JSON", "square.and.arrow.up", detail: sizeText) { exportJSON() }
                        row("导入 JSON", "square.and.arrow.down", detail: nil) { importPicker = true }
                    }

                    SectionTitle(text: "识别")
                    VStack(alignment: .leading, spacing: 6) {
                        row("使用系统 OCR", "text.viewfinder", detail: "离线 · 免费", action: nil)
                        Text("识别走 iOS 自带的 Vision，图片不出本机。识别不出的字段留空，不猜。")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                            .padding(.horizontal, 2)
                    }

                    SectionTitle(text: "诊断")
                    VStack(alignment: .leading, spacing: 6) {
                        row("崩溃记录", "ant", detail: crashSummary) { showCrash = true }
                        Text("闪退后在这里能看到死前最后做了什么，可以直接念给我听。")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                            .padding(.horizontal, 2)
                    }

                    SectionTitle(text: "关于")
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("豆卡 BeanCard")
                                .font(Theme.text(12))
                                .foregroundStyle(Theme.fg2)
                            Spacer()
                            Text(version)
                                .font(Theme.monoSmall)
                                .foregroundStyle(Theme.fg3)
                        }
                        Text("生豆 → 烘焙 → 熟豆 → 卡片。数据只存在这台设备上，卸载会丢，记得导出。")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                    }
                    .padding(.horizontal, 2)

                    Button {
                        showClearConfirm = true
                    } label: {
                        Text("清空全部数据")
                            .font(Theme.text(12))
                            .foregroundStyle(Theme.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Theme.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 22)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .panelBackground()
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.foregroundStyle(Theme.fg2)
                }
            }
            .sheet(isPresented: $showCrash) {
                NavigationStack {
                    ScrollView {
                        Text(CrashLog.read().isEmpty ? "没有记录。" : CrashLog.read())
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Theme.fg2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .textSelection(.enabled)
                    }
                    .panelBackground()
                    .navigationTitle("崩溃记录")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { showCrash = false }.foregroundStyle(Theme.fg2)
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("清空") { CrashLog.clear(); showCrash = false }
                                .foregroundStyle(Theme.red)
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast)
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.bg)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Theme.fg, in: Capsule())
                        .padding(.top, 50)
                }
            }
            .sheet(item: Binding(get: { exportURL.map(ShareItem.init) }, set: { _ in exportURL = nil })) { item in
                ShareSheet(url: item.url)
            }
            .fileImporter(isPresented: $importPicker, allowedContentTypes: [.json]) { result in
                handleImport(result)
            }
            .confirmationDialog("清空全部数据？", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("清空", role: .destructive) {
                    store.replaceAll(with: BeanDatabase())
                    show("已清空")
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("生豆、烘焙记录、熟豆都会删掉，不可恢复。建议先导出。")
            }
            .alert("出错了", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("好") { errorText = nil }
            } message: {
                Text(errorText ?? "")
            }
        }
    }

    private var crashSummary: String {
        CrashLog.read().isEmpty ? "无" : "有记录"
    }

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        return "\(v) (\(b))"
    }

    private var sizeText: String? {
        guard let data = try? store.exportJSON() else { return nil }
        return ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
    }

    private func row(_ title: String, _ icon: String, detail: String?, action: (() -> Void)?) -> some View {
        Button {
            action?()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.fg2)
                    .frame(width: 18)
                Text(title)
                    .font(Theme.text(13))
                    .foregroundStyle(Theme.fg)
                Spacer()
                if let detail {
                    Text(detail).font(Theme.monoSmall).foregroundStyle(Theme.fg3)
                }
                if action != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.fg3)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 11)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }

    private func exportJSON() {
        do {
            let data = try store.exportJSON()
            let name = "beancard-\(Self.stamp()).json"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            exportURL = url
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                try store.importJSON(data)
                show("已导入")
            } catch {
                errorText = "这个文件读不进来：\(error.localizedDescription)"
            }
        case .failure(let error):
            errorText = error.localizedDescription
        }
    }

    private func show(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            withAnimation { toast = nil }
        }
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmm"
        return f.string(from: Date())
    }

    private struct ShareItem: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }
}

/// 系统分享面板。导出 JSON 之后可以直接存文件、发微信。
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
