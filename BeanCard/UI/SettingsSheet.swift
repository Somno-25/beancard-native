import SwiftUI
import UniformTypeIdentifiers

/// 设置主页（方案 A · brew-guide 分级分类结构）：
/// 首页只展示 4 个清爽的分类入口与当前状态摘要，点击推入各自二级子页，彻底告别一页到底的长表单。
struct SettingsSheet: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var printer = SupvanBLEPrinter.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(spacing: 0) {
                        categoryLink(title: "外观与习惯",
                                     icon: "paintbrush",
                                     summary: appearanceSummary) {
                            AppearanceSettingsView()
                        }
                        hairline
                        categoryLink(title: "识图与 AI",
                                     icon: "sparkles",
                                     summary: aiSummary) {
                            AISettingsView()
                        }
                        hairline
                        categoryLink(title: "蓝牙打印（硕方）",
                                     icon: "printer",
                                     summary: printerSummary) {
                            PrinterSettingsView()
                        }
                        hairline
                        categoryLink(title: "Brew Guide 同步", icon: "arrow.triangle.2.circlepath",
                                     summary: "WebDAV 豆库") { BrewSettings() }
                        hairline
                        categoryLink(title: "数据与诊断",
                                     icon: "archivebox",
                                     summary: dataSummary) {
                            DataSettingsView()
                        }
                    }
                    .padding(.top, 8)

                    Rectangle().fill(Theme.line).frame(height: 0.6)
                        .padding(.top, 16)

                    // 极简关于脚标
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("豆卡 BeanCard")
                                .font(Theme.text(12, weight: .medium))
                                .foregroundStyle(Theme.fg2)
                            Spacer()
                            Text(version)
                                .font(Theme.monoSmall)
                                .foregroundStyle(Theme.fg3)
                        }
                        Text("生豆 → 单品/拼配烘焙 → 熟豆 → 豆卡与硕方热敏豆签。")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                    }
                    .padding(.top, 14)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .panelBackground()
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                        .font(Theme.text(13, weight: .medium))
                        .foregroundStyle(Theme.fg)
                }
            }
        }
        .tint(Theme.fg)
    }

    private func categoryLink<Dest: View>(title: String,
                                          icon: String,
                                          summary: String,
                                          @ViewBuilder destination: () -> Dest) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(Theme.fg2)
                    .frame(width: 20)
                Text(title)
                    .font(Theme.text(13.5, weight: .medium))
                    .foregroundStyle(Theme.fg)
                Spacer(minLength: 8)
                Text(summary)
                    .font(Theme.text(11.5))
                    .foregroundStyle(Theme.fg3)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.fg3.opacity(0.7))
            }
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var hairline: some View {
        Rectangle().fill(Theme.line).frame(height: 0.5).padding(.leading, 31)
    }

    private var appearanceSummary: String {
        let sig = store.settings.roasterSignature.trimmingCharacters(in: .whitespaces)
        return sig.isEmpty ? store.settings.theme.rawValue : "\(store.settings.theme.rawValue) · \(sig)"
    }

    private var aiSummary: String {
        if store.settings.visionAI.isConfigured && !KeychainSecret.loadVisionAPIKey().isEmpty {
            return "云端 · \(store.settings.visionAI.preset.rawValue)"
        }
        return AIStatusProbe.current().isReady ? "苹果本机 AI" : "离线规则"
    }

    private var printerSummary: String {
        let sz = store.settings.thermalPrint.defaultLabelSize.shortLabel
        return printer.state.isConnected ? "已连 · \(sz)" : sz
    }

    private var dataSummary: String {
        "\(store.roasted.count) 熟 / \(store.greens.count) 生"
    }

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        return "v\(v) (\(b))"
    }
}

// MARK: - 子页 1：外观与习惯

private struct AppearanceSettingsView: View {
    @Environment(BeanStore.self) private var store
    @State private var signatureDraft = ""
    @State private var loaded = false

    private let brewChoices: [Double] = [15, 18, 20]
    private let thermalSizes: [CardSize] = [.thermal40x30, .thermal50x70, .thermal40x60]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("界面主题")
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)
                    SegmentedPicker(items: AppTheme.allCases,
                                    title: { $0.rawValue },
                                    selection: Binding(
                                        get: { store.settings.theme },
                                        set: { next in store.updateSettings { $0.theme = next } }
                                    ))
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text("列表与详情封面")
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)
                    SegmentedPicker(items: ThumbStyle.allCases,
                                    title: { $0.rawValue },
                                    selection: Binding(
                                        get: { store.settings.thumbStyle },
                                        set: { next in store.updateSettings { $0.thumbStyle = next } }
                                    ))
                    Text("默认以迷你豆卡作为缩略图封面，拍过的实拍原图仍保留在详情页中可随时放大查看。")
                        .font(Theme.text(11))
                        .foregroundStyle(Theme.fg3)
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text("个人烘焙署名（印在豆卡与热敏豆签上）")
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)
                    TextField("", text: $signatureDraft,
                              prompt: Text("例如 自烘 / HOME ROAST，留空不显示").foregroundStyle(Theme.fg3.opacity(0.55)))
                        .font(Theme.text(13))
                        .foregroundStyle(Theme.fg)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                        .onChange(of: signatureDraft) { _, newValue in
                            store.updateSettings { $0.roasterSignature = newValue }
                        }
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text("熟豆默认单次快捷扣减")
                        .font(Theme.text(11.5, weight: .medium))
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

                VStack(alignment: .leading, spacing: 7) {
                    Text("默认热敏贴纸尺寸")
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)
                    SegmentedPicker(items: thermalSizes,
                                    title: { $0.shortLabel },
                                    selection: Binding(
                                        get: { store.settings.thermalPrint.defaultLabelSize },
                                        set: { next in store.updateSettings { $0.thermalPrint.defaultLabelSize = next } }
                                    ))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .panelBackground()
        .navigationTitle("外观与习惯")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }
            signatureDraft = store.settings.roasterSignature
            loaded = true
        }
    }
}

// MARK: - 子页 2：识图与 AI

private struct AISettingsView: View {
    @Environment(BeanStore.self) private var store

    @State private var apiBaseURLDraft = ""
    @State private var apiKeyDraft = ""
    @State private var showAPIKey = false
    @State private var modelDraft = ""
    @State private var loaded = false

    @State private var testingCloud = false
    @State private var testStatusOK: Bool? = nil
    @State private var testStatusMessage: String? = nil

    var body: some View {
        let aiCfg = store.settings.visionAI

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Toggle(isOn: Binding(
                    get: { aiCfg.enabled },
                    set: { next in
                        store.updateSettings { $0.visionAI.enabled = next }
                        testStatusMessage = nil
                        testStatusOK = nil
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("启用云端视觉识别（自带 Key）")
                            .font(Theme.text(13, weight: .medium))
                            .foregroundStyle(Theme.fg)
                        Text("拍生豆袋贴纸直连你自己的视觉大模型；关闭时纯离线。")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                    }
                }
                .tint(Theme.fg)

                if aiCfg.enabled {
                    Rectangle().fill(Theme.line).frame(height: 0.5)

                    VStack(alignment: .leading, spacing: 7) {
                        Text("服务商预设")
                            .font(Theme.text(11, weight: .medium))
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
                                        .background(on ? Theme.fg : Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Text(aiCfg.preset.hint)
                            .font(Theme.text(11))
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
                            .font(Theme.text(11, weight: .medium))
                            .foregroundStyle(Theme.fg3)
                        HStack(spacing: 8) {
                            Group {
                                if showAPIKey {
                                    TextField("", text: $apiKeyDraft,
                                              prompt: Text("sk-...").foregroundStyle(Theme.fg3.opacity(0.55)))
                                } else {
                                    SecureField("", text: $apiKeyDraft,
                                                prompt: Text("sk-...").foregroundStyle(Theme.fg3.opacity(0.55)))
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
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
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
                            Text("关闭思考链（豆包提速省钱）")
                                .font(Theme.text(12.5))
                                .foregroundStyle(Theme.fg)
                            Text("如接口不支持该字段会自动降级重试。")
                                .font(Theme.text(11))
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
                            }
                            Text(testingCloud ? "正在测试连通性…" : "测试连接")
                                .font(Theme.text(12.5, weight: .medium))
                        }
                        .foregroundStyle(Theme.bg)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.fg, in: Capsule())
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
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background((testStatusOK == true ? Theme.green : Theme.red).opacity(0.09),
                                    in: RoundedRectangle(cornerRadius: 6))
                    }
                }

                Rectangle().fill(Theme.line).frame(height: 0.6)
                    .padding(.top, 4)

                VStack(alignment: .leading, spacing: 12) {
                    Text("离线与苹果本机 AI 探针")
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)

                    BrewKVRow(label: "系统 OCR") {
                        Text("文档扫描 + Vision（离线 · 免费）")
                            .font(Theme.text(12.5))
                            .foregroundStyle(Theme.fg)
                    }
                    BrewKVRow(label: "本机 AI") {
                        Text(AIStatusProbe.current().title)
                            .font(Theme.text(12.5))
                            .foregroundStyle(Theme.fg)
                    }
                    BrewKVRow(label: "构建能力") {
                        Text(AIStatusProbe.sdkCapability)
                            .font(Theme.text(11.5))
                            .foregroundStyle(Theme.fg2)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .panelBackground()
        .navigationTitle("识图与 AI")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }
            apiBaseURLDraft = store.settings.visionAI.apiBaseUrl
            modelDraft = store.settings.visionAI.model
            apiKeyDraft = KeychainSecret.loadVisionAPIKey()
            loaded = true
        }
    }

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
}

// MARK: - 子页 3：蓝牙打印（硕方）

private struct PrinterSettingsView: View {
    @Environment(BeanStore.self) private var store
    @State private var printer = SupvanBLEPrinter.shared
    @State private var toast: String?

    private let thermalSizes: [CardSize] = [.thermal40x30, .thermal50x70, .thermal40x60]

    var body: some View {
        let tp = store.settings.thermalPrint

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(printer.state.isConnected ? Theme.green : Theme.fg3.opacity(0.45))
                        .frame(width: 7, height: 7)
                    Text(printer.state.title)
                        .font(Theme.text(13, weight: .medium))
                        .foregroundStyle(Theme.fg)
                    Spacer()
                    if printer.state.isConnected {
                        Button("断开") { printer.disconnect() }
                            .font(Theme.text(12))
                            .foregroundStyle(Theme.fg3)
                            .buttonStyle(.plain)
                    }
                }

                Rectangle().fill(Theme.line).frame(height: 0.5)

                VStack(alignment: .leading, spacing: 7) {
                    Text("默认贴纸尺寸")
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)
                    SegmentedPicker(items: thermalSizes,
                                    title: { $0.rawValue },
                                    selection: Binding(
                                        get: { tp.defaultLabelSize },
                                        set: { next in store.updateSettings { $0.thermalPrint.defaultLabelSize = next } }
                                    ))
                }

                BrewKVRow(label: "默认浓度") {
                    HStack(spacing: 10) {
                        Slider(value: Binding(
                            get: { Double(tp.density) },
                            set: { v in store.updateSettings { $0.thermalPrint.density = Int(v) } }
                        ), in: 1...15, step: 1)
                        .tint(Theme.fg)
                        Text("\(tp.density)")
                            .font(Theme.mono)
                            .foregroundStyle(Theme.fg)
                            .frame(width: 24, alignment: .trailing)
                    }
                }

                BrewKVRow(label: "默认纸型") {
                    HStack(spacing: 8) {
                        ForEach(SupvanProtocol.PaperType.allCases) { pt in
                            let on = tp.paperType == pt
                            Button {
                                store.updateSettings { $0.thermalPrint.paperType = pt }
                            } label: {
                                Text(pt.title)
                                    .font(Theme.text(11.5, weight: on ? .medium : .regular))
                                    .foregroundStyle(on ? Theme.bg : Theme.fg2)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(on ? Theme.fg : Theme.panel, in: RoundedRectangle(cornerRadius: 5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Toggle(isOn: Binding(
                    get: { tp.ignoreNoChip },
                    set: { v in store.updateSettings { $0.thermalPrint.ignoreNoChip = v } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("第三方无芯片纸模式")
                            .font(Theme.text(13))
                            .foregroundStyle(Theme.fg)
                        Text("忽略 RFID 未识别警告，使用便宜通用三防热敏纸时保持开启。")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                    }
                }
                .tint(Theme.fg)

                Toggle(isOn: Binding(
                    get: { tp.mirrorHead },
                    set: { v in store.updateSettings { $0.thermalPrint.mirrorHead = v } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("打印头水平镜像")
                            .font(Theme.text(13))
                            .foregroundStyle(Theme.fg)
                        Text("硕方 T50/T56 Pro 默认开启；如果实测出纸左右反字请关闭。")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                    }
                }
                .tint(Theme.fg)

                BrewKVRow(label: "左右微调") {
                    HStack(spacing: 10) {
                        Slider(value: Binding(
                            get: { tp.offsetXmm },
                            set: { v in store.updateSettings { $0.thermalPrint.offsetXmm = v } }
                        ), in: -8...8, step: 0.5)
                        .tint(Theme.fg)
                        Text(String(format: "%+.1fmm", tp.offsetXmm))
                            .font(Theme.monoSmall)
                            .foregroundStyle(Theme.fg)
                            .frame(width: 54, alignment: .trailing)
                    }
                }

                BrewKVRow(label: "上下微调") {
                    HStack(spacing: 10) {
                        Slider(value: Binding(
                            get: { tp.offsetYmm },
                            set: { v in store.updateSettings { $0.thermalPrint.offsetYmm = v } }
                        ), in: -5...5, step: 0.5)
                        .tint(Theme.fg)
                        Text(String(format: "%+.1fmm", tp.offsetYmm))
                            .font(Theme.monoSmall)
                            .foregroundStyle(Theme.fg)
                            .frame(width: 54, alignment: .trailing)
                    }
                }

                Rectangle().fill(Theme.line).frame(height: 0.5)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("最近蓝牙通信日志（\(printer.debugLines.count) 条）")
                            .font(Theme.text(11.5, weight: .medium))
                            .foregroundStyle(Theme.fg3)
                        Spacer()
                        Button("复制") {
                            UIPasteboard.general.string = printer.debugLines.joined(separator: "\n")
                            toast = "已复制蓝牙日志"
                            Task {
                                try? await Task.sleep(nanoseconds: 1_500_000_000)
                                toast = nil
                            }
                        }
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg2)
                        .buttonStyle(.plain)

                        Button("清空") { printer.clearLogs() }
                            .font(Theme.text(11.5))
                            .foregroundStyle(Theme.fg3)
                            .buttonStyle(.plain)
                            .padding(.leading, 10)
                    }

                    Text(printer.debugLines.isEmpty ? "暂无日志。在任意豆子点「蓝牙打印」后可在此查看。" : printer.debugLines.joined(separator: "\n"))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Theme.fg2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .panelBackground()
        .navigationTitle("蓝牙打印（硕方）")
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(Theme.text(12, weight: .medium))
                    .foregroundStyle(Theme.bg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Theme.fg, in: Capsule())
                    .padding(.top, 12)
            }
        }
    }
}

// MARK: - 子页 4：数据与诊断

private struct DataSettingsView: View {
    @Environment(BeanStore.self) private var store

    private enum ActiveSheet: Identifiable {
        case export(URL)
        case importFile
        case crash

        var id: String {
            switch self {
            case .export(let u): return "export-\(u.absoluteString)"
            case .importFile: return "importFile"
            case .crash: return "crash"
            }
        }
    }

    @State private var activeSheet: ActiveSheet?
    @State private var showClearConfirm = false
    @State private var importNotice: String?
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var errorText: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let importNotice {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.green)
                            .padding(.top, 1)
                        Text(importNotice)
                            .font(Theme.text(12))
                            .foregroundStyle(Theme.fg)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) { self.importNotice = nil }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.fg3)
                                .padding(4)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
                    .padding(.vertical, 10)
                }

                actionRow("导出完整备份（含照片）", "archivebox", detail: "推荐") {
                    exportData(includeImages: true)
                }
                hairline
                actionRow("导出纯文本 JSON", "square.and.arrow.up", detail: sizeText) {
                    exportData(includeImages: false)
                }
                hairline
                actionRow("导入备份（豆卡 / Brew Guide）", "square.and.arrow.down", detail: "选文件") {
                    activeSheet = .importFile
                }
                hairline
                actionRow("从剪贴板粘贴 JSON 导入", "doc.on.clipboard", detail: "粘文本") {
                    importFromClipboard()
                }
                hairline
                actionRow("运行与崩溃记录", "ant", detail: CrashLog.read().isEmpty ? "无" : "有记录") {
                    activeSheet = .crash
                }

                Text("支持直接导入 Brew Guide 导出的 JSON 备份（自动合并生熟豆、拼配与豆袋照片，不覆盖已有记录）。自签版卸载会清空沙盒，建议偶尔导出完整备份到「文件 / iCloud 云盘」（备份不含 API Key）。")
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.fg3)
                    .padding(.top, 14)

                Button {
                    showClearConfirm = true
                } label: {
                    Text("清空全部豆库数据")
                        .font(Theme.text(12.5))
                        .foregroundStyle(Theme.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.red.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .padding(.top, 26)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .panelBackground()
        .navigationTitle("数据与诊断")
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(Theme.text(12, weight: .medium))
                    .foregroundStyle(Theme.bg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Theme.fg, in: Capsule())
                    .padding(.top, 12)
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .export(let url):
                ShareActivitySheet(items: [url])
            case .importFile:
                NativeFilePicker { result in
                    activeSheet = nil
                    handleImport(result)
                } onCancel: {
                    activeSheet = nil
                }
                .ignoresSafeArea()
            case .crash:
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
                            Button("关闭") { activeSheet = nil }.foregroundStyle(Theme.fg2)
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("清空") { CrashLog.clear(); activeSheet = nil }
                                .foregroundStyle(Theme.red)
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
        }
        .confirmationDialog("清空全部豆库数据？", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("清空", role: .destructive) {
                let preserved = store.settings
                var empty = BeanDatabase()
                empty.settings = preserved
                store.replaceAll(with: empty)
                showToast("已清空豆库数据")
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

    private func actionRow(_ title: String, _ icon: String, detail: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.fg2)
                    .frame(width: 20)
                Text(title)
                    .font(Theme.text(13))
                    .foregroundStyle(Theme.fg)
                Spacer()
                if let detail {
                    Text(detail).font(Theme.monoSmall).foregroundStyle(Theme.fg3)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.fg3.opacity(0.7))
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var hairline: some View {
        Rectangle().fill(Theme.line).frame(height: 0.5).padding(.leading, 31)
    }

    private var sizeText: String? {
        guard let data = try? store.exportJSON() else { return nil }
        return ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
    }

    private func exportData(includeImages: Bool) {
        do {
            let data = try store.exportBackup(includeImages: includeImages)
            let prefix = includeImages ? "beancard-full" : "beancard"
            let name = "\(prefix)-\(Self.stamp()).json"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            activeSheet = .export(url)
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
                try importDataPayload(data)
            } catch {
                errorText = "这个文件读不进来：\(error.localizedDescription)"
            }
        case .failure(let error):
            errorText = error.localizedDescription
        }
    }

    private func importFromClipboard() {
        guard let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty,
              let data = text.data(using: .utf8) else {
            errorText = "剪贴板里没有 JSON 文本。请先复制 Brew Guide 或豆卡导出的 JSON 内容。"
            return
        }
        do {
            try importDataPayload(data)
        } catch {
            errorText = "剪贴板内容无法识别为豆卡或 Brew Guide JSON：\(error.localizedDescription)"
        }
    }

    private func importDataPayload(_ data: Data) throws {
        if BrewGuideImport.isBrewGuideJSON(data) {
            let summary = try store.mergeBrewGuideBackup(data)
            withAnimation(.easeOut(duration: 0.16)) { importNotice = summary.message }
            Haptics.success()
            showToast("Brew Guide 导入完成")
        } else {
            let imagesRestored = try store.importBackup(data)
            let msg = imagesRestored > 0 ? "已恢复豆卡备份（含 \(imagesRestored) 张照片）" : "已恢复豆卡备份数据"
            withAnimation(.easeOut(duration: 0.16)) { importNotice = msg }
            Haptics.success()
            showToast("导入完成")
        }
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation { toast = text }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation { toast = nil }
        }
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmm"
        return f.string(from: Date())
    }
}

/// 原生 UIKit 文件选择器封装：`[.item]` 放行全部文件类型（避免 iOS 把第三方导出的 `.json`/`.txt` 置灰），
/// 且 `asCopy: true` 自动拷贝到沙盒临时目录，避免权限报错。
private struct NativeFilePicker: UIViewControllerRepresentable {
    var onPick: (Result<URL, Error>) -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (Result<URL, Error>) -> Void
        let onCancel: () -> Void

        init(onPick: @escaping (Result<URL, Error>) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let first = urls.first {
                onPick(.success(first))
            } else {
                onCancel()
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}
