import SwiftUI
import UniformTypeIdentifiers

/// 设置页：外观主题、个人烘焙署名、云端视觉识别（自带 Key + 连接测试）、苹果本机 AI 探针、含照片完整备份与诊断日志。
struct SettingsSheet: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var signatureDraft = ""
    @State private var apiBaseURLDraft = ""
    @State private var apiKeyDraft = ""
    @State private var showAPIKey = false
    @State private var modelDraft = ""
    @State private var loaded = false

    @State private var testingCloud = false
    @State private var testStatusOK: Bool? = nil
    @State private var testStatusMessage: String? = nil

    @State private var toast: String?
    @State private var showClearConfirm = false
    @State private var exportURL: URL?
    @State private var errorText: String?
    @State private var importPicker = false
    @State private var showCrash = false

    private let brewChoices: [Double] = [15, 18, 20]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(text: "外观与个人署名")
                    appearanceSection

                    SectionTitle(text: "云端视觉识别（自带 Key）",
                                 trailing: store.settings.visionAI.enabled ? store.settings.visionAI.preset.rawValue : "未开启")
                    cloudVisionSection

                    SectionTitle(text: "离线与苹果本机 AI")
                    offlineAISection

                    SectionTitle(text: "数据与备份")
                    backupSection

                    SectionTitle(text: "诊断")
                    VStack(alignment: .leading, spacing: 6) {
                        row("运行与崩溃记录", "ant", detail: crashSummary) { showCrash = true }
                    }

                    SectionTitle(text: "关于")
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("豆卡 BeanCard")
                                .font(Theme.text(12.5, weight: .medium))
                                .foregroundStyle(Theme.fg)
                            Spacer()
                            Text(version)
                                .font(Theme.monoSmall)
                                .foregroundStyle(Theme.fg3)
                        }
                        Text("纯原生 SwiftUI · 生豆 → 烘一炉 → 熟豆 → 豆卡与热敏豆签。")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                    }
                    .padding(.horizontal, 2)

                    Button {
                        showClearConfirm = true
                    } label: {
                        Text("清空全部数据")
                            .font(Theme.text(12.5))
                            .foregroundStyle(Theme.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Theme.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }.foregroundStyle(Theme.fg)
                }
            }
            .onAppear {
                guard !loaded else { return }
                signatureDraft = store.settings.roasterSignature
                apiBaseURLDraft = store.settings.visionAI.apiBaseUrl
                modelDraft = store.settings.visionAI.model
                apiKeyDraft = KeychainSecret.loadVisionAPIKey()
                loaded = true
            }
            .sheet(isPresented: $showCrash) {
                NavigationStack {
                    ScrollView {
                        Text(CrashLog.read().isEmpty ? "没有异常记录。" : CrashLog.read())
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Theme.fg2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .textSelection(.enabled)
                    }
                    .panelBackground()
                    .navigationTitle("运行与崩溃记录")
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
                        .font(Theme.text(12, weight: .medium))
                        .foregroundStyle(Theme.bg)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Theme.fg, in: Capsule())
                        .padding(.top, 52)
                }
            }
            .sheet(item: Binding(get: { exportURL.map(ShareItem.init) }, set: { _ in exportURL = nil })) { item in
                ShareActivitySheet(items: [item.url])
            }
            .fileImporter(isPresented: $importPicker, allowedContentTypes: [.json]) { result in
                handleImport(result)
            }
            .confirmationDialog("清空全部数据？", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("清空", role: .destructive) {
                    let preservedSettings = store.settings
                    var empty = BeanDatabase()
                    empty.settings = preservedSettings
                    store.replaceAll(with: empty)
                    show("已清空豆库数据")
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("生豆、烘焙记录与熟豆都会删除，不可恢复（个人设置与 API Key 会保留）。")
            }
            .alert("出错了", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("好") { errorText = nil }
            } message: {
                Text(errorText ?? "")
            }
        }
    }

    // MARK: 外观与署名

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("界面主题")
                    .font(Theme.text(11.5))
                    .foregroundStyle(Theme.fg3)
                SegmentedPicker(items: AppTheme.allCases,
                                title: { $0.rawValue },
                                selection: Binding(
                                    get: { store.settings.theme },
                                    set: { next in store.updateSettings { $0.theme = next } }
                                ))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("个人烘焙署名（印在豆卡与热敏豆签上）")
                    .font(Theme.text(11.5))
                    .foregroundStyle(Theme.fg3)
                TextField("", text: $signatureDraft,
                          prompt: Text("例如 自烘 / HOME ROAST，留空不显示")
                            .foregroundStyle(Theme.fg3.opacity(0.6)))
                    .font(Theme.text(13))
                    .foregroundStyle(Theme.fg)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
                    .onChange(of: signatureDraft) { _, newValue in
                        store.updateSettings { $0.roasterSignature = newValue }
                    }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("熟豆默认单次快捷扣减")
                    .font(Theme.text(11.5))
                    .foregroundStyle(Theme.fg3)
                SegmentedPicker(items: brewChoices,
                                title: { "\(Int($0))g" },
                                selection: Binding(
                                    get: {
                                        brewChoices.contains(store.settings.defaultBrewGrams)
                                            ? store.settings.defaultBrewGrams : 15
                                    },
                                    set: { next in store.updateSettings { $0.defaultBrewGrams = next } }
                                ))
            }
        }
    }

    // MARK: 云端视觉大模型配置（照搬 brew-guide 双通道）

    private var cloudVisionSection: some View {
        let aiCfg = store.settings.visionAI

        return VStack(alignment: .leading, spacing: 11) {
            Toggle(isOn: Binding(
                get: { aiCfg.enabled },
                set: { next in
                    store.updateSettings { $0.visionAI.enabled = next }
                    testStatusMessage = nil
                    testStatusOK = nil
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("启用云端视觉识别")
                        .font(Theme.text(13, weight: .medium))
                        .foregroundStyle(Theme.fg)
                    Text("拍生豆袋贴纸时直连你自己的视觉大模型，识别更准；未开启时纯离线。")
                        .font(Theme.text(11))
                        .foregroundStyle(Theme.fg3)
                }
            }
            .tint(Theme.fg)

            if aiCfg.enabled {
                Rectangle().fill(Theme.line).frame(height: 0.5)

                VStack(alignment: .leading, spacing: 6) {
                    Text("服务商预设（点击自动填充）")
                        .font(Theme.text(11))
                        .foregroundStyle(Theme.fg3)
                    FlowLayout(spacing: 6) {
                        ForEach(VisionProviderPreset.allCases) { p in
                            let on = aiCfg.preset == p
                            Button {
                                store.updateSettings { $0.visionAI.applyPreset(p) }
                                apiBaseURLDraft = store.settings.visionAI.apiBaseUrl
                                modelDraft = store.settings.visionAI.model
                                testStatusMessage = nil
                                testStatusOK = nil
                            } label: {
                                Text(p.rawValue)
                                    .font(Theme.text(11.5, weight: on ? .medium : .regular))
                                    .foregroundStyle(on ? Theme.bg : Theme.fg2)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(on ? Theme.fg : Theme.panel3, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text(aiCfg.preset.hint)
                        .font(Theme.text(10.5))
                        .foregroundStyle(Theme.fg3)
                }

                FieldRow(label: "API Base URL",
                         text: $apiBaseURLDraft,
                         placeholder: "https://api.qnaigc.com/v1",
                         keyboard: .URL,
                         mono: true)
                    .onChange(of: apiBaseURLDraft) { _, newValue in
                        store.updateSettings { $0.visionAI.apiBaseUrl = newValue.trimmingCharacters(in: .whitespacesAndNewlines) }
                    }

                VStack(alignment: .leading, spacing: 5) {
                    Text("API Key（存本机钥匙串，不随备份导出）")
                        .font(Theme.text(11))
                        .foregroundStyle(Theme.fg3)
                    HStack(spacing: 8) {
                        Group {
                            if showAPIKey {
                                TextField("", text: $apiKeyDraft,
                                          prompt: Text("sk-...").foregroundStyle(Theme.fg3.opacity(0.6)))
                            } else {
                                SecureField("", text: $apiKeyDraft,
                                            prompt: Text("sk-...").foregroundStyle(Theme.fg3.opacity(0.6)))
                            }
                        }
                        .font(Theme.mono)
                        .foregroundStyle(Theme.fg)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: apiKeyDraft) { _, newValue in
                            KeychainSecret.saveVisionAPIKey(newValue)
                        }

                        Button { showAPIKey.toggle() } label: {
                            Image(systemName: showAPIKey ? "eye.slash" : "eye")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.fg3)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(Theme.bg, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
                }

                FieldRow(label: "模型名称",
                         text: $modelDraft,
                         placeholder: "doubao-seed-2.0-mini",
                         mono: true)
                    .onChange(of: modelDraft) { _, newValue in
                        store.updateSettings { $0.visionAI.model = newValue.trimmingCharacters(in: .whitespacesAndNewlines) }
                    }

                Toggle(isOn: Binding(
                    get: { aiCfg.disableThinking },
                    set: { next in store.updateSettings { $0.visionAI.disableThinking = next } }
                )) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("关闭思考链（提速省钱）")
                            .font(Theme.text(12))
                            .foregroundStyle(Theme.fg)
                        Text("豆包系强烈建议开启；若接口报错会自动降级重试。")
                            .font(Theme.text(10.5))
                            .foregroundStyle(Theme.fg3)
                    }
                }
                .tint(Theme.fg)

                Button {
                    Task { await runCloudTest() }
                } label: {
                    HStack(spacing: 6) {
                        if testingCloud {
                            ProgressView().controlSize(.mini).tint(Theme.bg)
                        } else {
                            Image(systemName: "bolt.horizontal")
                                .font(.system(size: 11.5))
                        }
                        Text(testingCloud ? "正在测试连通性…" : "测试连接")
                            .font(Theme.text(12.5, weight: .medium))
                    }
                    .foregroundStyle(Theme.bg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Theme.fg, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .disabled(testingCloud)

                if let msg = testStatusMessage {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: testStatusOK == true ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(testStatusOK == true ? Theme.green : Theme.red)
                        Text(msg)
                            .font(Theme.text(11.5))
                            .foregroundStyle(testStatusOK == true ? Theme.fg : Theme.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background((testStatusOK == true ? Theme.green : Theme.red).opacity(0.09),
                                in: RoundedRectangle(cornerRadius: 7))
                }
            }
        }
        .padding(13)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: Theme.rCard))
        .overlay(RoundedRectangle(cornerRadius: Theme.rCard).strokeBorder(Theme.line, lineWidth: 0.6))
    }

    // MARK: 离线与本机 AI

    private var offlineAISection: some View {
        VStack(alignment: .leading, spacing: 8) {
            row("文档扫描 + Vision OCR", "doc.viewfinder", detail: "离线 · 免费", action: nil)
            row("Apple Intelligence", "sparkles", detail: AIStatusProbe.current().title, action: nil)
            Text(AIStatusProbe.sdkCapability + "；未配置云端 Key 或无网络时自动走离线识别，也可在扫描页一键复制提示词走零 Key JSON 导入。")
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg3)
                .padding(.horizontal, 2)
        }
    }

    // MARK: 备份

    private var backupSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            row("导出完整备份（含照片）", "archivebox", detail: "推荐", action: { exportData(includeImages: true) })
            row("导出纯文本 JSON", "square.and.arrow.up", detail: sizeText, action: { exportData(includeImages: false) })
            row("导入备份 / JSON", "square.and.arrow.down", detail: nil, action: { importPicker = true })
            Text("自签版卸载会清掉本机沙盒数据，建议偶尔导出一份完整备份到「文件 / iCloud 云盘」（备份文件不包含 API Key）。")
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg3)
                .padding(.horizontal, 2)
        }
    }

    // MARK: 动作

    private func runCloudTest() async {
        testingCloud = true
        testStatusMessage = nil
        testStatusOK = nil
        defer { testingCloud = false }

        do {
            let res = try await CloudVisionExtractor.testConnection(config: store.settings.visionAI,
                                                                    apiKey: apiKeyDraft)
            testStatusOK = true
            testStatusMessage = "连接成功 · \(res.model) · 耗时 \(res.durationMs) ms"
        } catch {
            testStatusOK = false
            testStatusMessage = error.localizedDescription
        }
    }

    private var crashSummary: String {
        CrashLog.read().isEmpty ? "无" : "有记录"
    }

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        return "v\(v) (\(b))"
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
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.fg2)
                    .frame(width: 18)
                Text(title)
                    .font(Theme.text(13))
                    .foregroundStyle(Theme.fg)
                Spacer()
                if let detail {
                    Text(detail)
                        .font(Theme.monoSmall)
                        .foregroundStyle(Theme.fg3)
                        .lineLimit(1)
                }
                if action != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.fg3)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line, lineWidth: 0.6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }

    private func exportData(includeImages: Bool) {
        do {
            let data = try store.exportBackup(includeImages: includeImages)
            let prefix = includeImages ? "beancard-full" : "beancard"
            let name = "\(prefix)-\(Self.stamp()).json"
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
                let imagesRestored = try store.importBackup(data)
                show(imagesRestored > 0 ? "已导入（恢复 \(imagesRestored) 张照片）" : "已导入数据")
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
            try? await Task.sleep(nanoseconds: 1_800_000_000)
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
