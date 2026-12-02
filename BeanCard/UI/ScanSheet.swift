import SwiftUI
import PhotosUI
import UIKit

/// 双通道生豆录入：
/// 1) 扫描标签（iOS 文档扫描自动去歪）/ 普通拍照 / 相册选图：
///    若在设置里开启了自带 Key 云端 VLM，直接看图出 JSON；否则自动走离线（苹果本机 AI / Vision + 规则）；
/// 2) 零 Key 旁路：一键复制生豆识别提示词 → 发给豆包/千问/视觉智能 → 粘回 JSON 秒级入库；
/// 3) 拍照原图自动存盘并附在生豆里，结果字段和风味当场可改。
struct ScanSheet: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var onCreated: ((UUID) -> Void)? = nil

    @State private var pickerItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var rawText = ""
    @State private var pasteInput = ""
    @State private var showPasteBox = false
    @State private var parsed: ParsedLabel?
    @State private var busy = false
    @State private var scanTask: Task<Void, Never>?
    @State private var lastFailureMessage: String?
    @State private var engineLabel = ""
    @State private var engineNote: String?
    @State private var errorText: String?
    @State private var toast: String?

    @State private var showDocScanner = false
    @State private var showCamera = false
    @State private var showSettings = false

    @State private var useFields: Set<String> = []
    @State private var draft: [String: String] = [:]
    @State private var draftFlavors: [String] = []
    @State private var weightGrams: Double = 1000
    @State private var pricePerKg: Double = 0

    private static let fields: [(key: String, label: String, value: (ParsedLabel) -> String)] = [
        ("name", "豆名", { $0.name }),
        ("nameEn", "英文名", { $0.nameEn }),
        ("country", "国家", { $0.country }),
        ("region", "产区", { $0.region }),
        ("farm", "庄园/处理站", { $0.farm }),
        ("altitude", "海拔", { $0.altitude }),
        ("variety", "品种", { $0.variety }),
        ("process", "处理法", { $0.process }),
        ("importer", "生豆商", { $0.importer }),
        ("batch", "批次", { $0.batch }),
        ("cropYear", "产季", { $0.cropYear }),
        ("moisture", "含水率", { $0.moisture }),
        ("density", "密度", { $0.density }),
    ]

    private var isCloudReady: Bool {
        store.settings.visionAI.isConfigured && !KeychainSecret.loadVisionAPIKey().isEmpty
    }

    private var activeEngineSubtitle: String {
        if isCloudReady {
            return "当前引擎：云端视觉 AI（\(store.settings.visionAI.model)）"
        }
        if AIStatusProbe.current().isReady {
            return "当前引擎：离线 Vision + 苹果本机 AI"
        }
        return "当前引擎：离线 Vision + 规则（点右上角可配云端 AI）"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if image == nil && parsed == nil && !busy {
                        captureChooser
                    } else {
                        if let image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity)
                                .frame(maxHeight: 190)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 0.6))
                                .padding(.top, 10)
                        }

                        if busy {
                            scanningState
                        } else if let parsed {
                            resultSection(parsed)
                        } else if image != nil {
                            recoverySection
                        }
                    }

                    if !rawText.isEmpty {
                        rawSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .panelBackground()
            .navigationTitle("扫描录入生豆")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        cancelRecognition()
                        dismiss()
                    }.foregroundStyle(Theme.fg2)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if image != nil || parsed != nil {
                        Button("重拍") { reset() }
                            .foregroundStyle(Theme.fg2)
                    } else {
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.fg2)
                        }
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .font(Theme.text(13, weight: .medium))
                    .foregroundStyle(Theme.fg)
                }
            }
            .onDisappear { cancelRecognition() }
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast)
                        .font(Theme.text(12, weight: .medium))
                        .foregroundStyle(Theme.bg)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Theme.fg, in: Capsule())
                        .padding(.top, 12)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .onChange(of: pickerItem) { _, item in
                Task { await loadPickedPhoto(item) }
            }
            .sheet(isPresented: $showSettings) {
                SettingsSheet()
                    .presentationBackground(Theme.bg)
            }
            .fullScreenCover(isPresented: $showDocScanner) {
                DocumentScannerView(
                    onScan: { scanned in
                        showDocScanner = false
                        image = scanned
                        startImageRecognition(scanned)
                    },
                    onCancel: { showDocScanner = false },
                    onFailure: { err in
                        showDocScanner = false
                        errorText = err.localizedDescription
                    }
                )
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showCamera) {
                CameraPicker(
                    onPick: { shot in
                        showCamera = false
                        image = shot
                        startImageRecognition(shot)
                    },
                    onCancel: { showCamera = false }
                )
                .ignoresSafeArea()
            }
            .alert("识别提示", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("好") { errorText = nil }
            } message: {
                Text(errorText ?? "")
            }
        }
    }

    // MARK: 入口选择

    private var captureChooser: some View {
        VStack(spacing: 12) {
            VStack(spacing: 5) {
                Text("扫描生豆袋标签")
                    .font(Theme.text(15, weight: .semibold))
                    .foregroundStyle(Theme.fg)
                Text("文档扫描会自动框选标签并去歪；原图自动存进生豆。")
                    .font(Theme.text(11.5))
                    .foregroundStyle(Theme.fg3)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
            .padding(.top, 24)
            .padding(.bottom, 4)

            // 主推：自动框选纠偏文档扫描
            Button {
                if DocumentScannerView.isSupported {
                    showDocScanner = true
                } else {
                    showCamera = true
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "doc.viewfinder")
                        .font(.system(size: 18, weight: .medium))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("文档扫描标签（推荐 · 自动去歪裁剪）")
                            .font(Theme.text(13, weight: .semibold))
                        Text(activeEngineSubtitle)
                            .font(Theme.text(10.5))
                            .opacity(0.78)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 11))
                }
                .foregroundStyle(Theme.bg)
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .background(Theme.fg, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                secondaryCard("普通拍照", "camera") { showCamera = true }

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    VStack(spacing: 6) {
                        Image(systemName: "photo").font(.system(size: 17, weight: .light))
                        Text("从相册选").font(Theme.text(12))
                    }
                    .foregroundStyle(Theme.fg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 0.6))
                }

                secondaryCard("AI JSON / 文字", "sparkles") {
                    withAnimation(.easeOut(duration: 0.16)) { showPasteBox.toggle() }
                }
            }

            // 零 Key 旁路（照搬 brew-guide：一键复制提示词 → 去豆包/千问识图 → 粘回 JSON 秒入库）
            zeroKeyCard
        }
    }

    private var zeroKeyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("零 Key 旁路 · 外部 AI / 文本导入")
                    .font(Theme.text(12, weight: .medium))
                    .foregroundStyle(Theme.fg)
                Spacer()
                Text("免费")
                    .font(Theme.monoSmall)
                    .foregroundStyle(Theme.fg3)
            }

            Text("不想配 API Key？复制提示词发给豆包、千问 App 或系统视觉智能识图，再点「从剪贴板导入」即可。")
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg3)

            HStack(spacing: 8) {
                Button {
                    UIPasteboard.general.string = CloudVisionExtractor.copyableUserPrompt
                    showToast("提示词已复制，去豆包/千问识图后粘回 JSON")
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.doc").font(.system(size: 11))
                        Text("复制识图提示词").font(Theme.text(12, weight: .medium))
                    }
                    .foregroundStyle(Theme.fg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                Button {
                    let clip = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    if clip.isEmpty {
                        showToast("剪贴板里还没有文字")
                    } else {
                        pasteInput = clip
                        showPasteBox = true
                        Task { await recognizeText(clip) }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "clipboard").font(.system(size: 11))
                        Text("从剪贴板导入").font(Theme.text(12, weight: .medium))
                    }
                    .foregroundStyle(Theme.bg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Theme.fg, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }

            if showPasteBox {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("", text: $pasteInput,
                              prompt: Text("粘贴 AI 返回的 JSON，或直接粘贴生豆商商品介绍…").foregroundStyle(Theme.fg3.opacity(0.6)),
                              axis: .vertical)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(4...8)
                        .padding(10)
                        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))

                    Button {
                        Task { await recognizeText(pasteInput) }
                    } label: {
                        Text("解析这段内容")
                            .font(Theme.text(12.5, weight: .medium))
                            .foregroundStyle(Theme.bg)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Theme.fg, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .disabled(pasteInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(13)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: Theme.rCard))
        .overlay(RoundedRectangle(cornerRadius: Theme.rCard).strokeBorder(Theme.line, lineWidth: 0.6))
        .padding(.top, 2)
    }

    private func secondaryCard(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 17, weight: .light))
                Text(title).font(Theme.text(12))
            }
            .foregroundStyle(Theme.fg)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 0.6))
        }
        .buttonStyle(.plain)
    }

    private var scanningState: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small).tint(Theme.fg)
                Text(isCloudReady
                     ? "正在发往 \(store.settings.visionAI.model) 识别标签…"
                     : (AIStatusProbe.current().isReady ? "正在读图并由苹果本机 AI 归位字段…" : "正在离线识别标签文字…"))
                    .font(Theme.text(12.5))
                    .foregroundStyle(Theme.fg2)
            }
            HStack(spacing: 10) {
                if isCloudReady, let img = image {
                    Button {
                        startImageRecognition(img, forceOffline: true)
                    } label: {
                        Text("改用离线识别")
                            .font(Theme.text(11.5, weight: .medium))
                            .foregroundStyle(Theme.fg)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    cancelRecognition(message: "已取消识别，你可以随时重新识别或换一张图。")
                } label: {
                    Text("取消")
                        .font(Theme.text(11.5))
                        .foregroundStyle(Theme.fg3)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
        .padding(.top, 14)
    }

    /// 识别失败或主动取消后，在照片下方就地提供恢复操作（保留原图不丢状态）。
    private var recoverySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(lastFailureMessage ?? "没能从照片里提取到有效字段。可以重试、切换离线识别，或重新拍摄更清晰的标签。")
                .font(Theme.text(12))
                .foregroundStyle(Theme.fg2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                if let img = image {
                    Button {
                        startImageRecognition(img)
                    } label: {
                        Label("重新识别", systemImage: "arrow.clockwise")
                            .font(Theme.text(12, weight: .medium))
                            .foregroundStyle(Theme.bg)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Theme.fg, in: RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)

                    if isCloudReady {
                        Button {
                            startImageRecognition(img, forceOffline: true)
                        } label: {
                            Text("离线识别")
                                .font(Theme.text(12, weight: .medium))
                                .foregroundStyle(Theme.fg)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    if DocumentScannerView.isSupported { showDocScanner = true } else { showCamera = true }
                } label: {
                    Text("重拍")
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.fg2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text("相册")
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.fg2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 0.6))
        .padding(.top, 14)
    }

    // MARK: 识别草稿

    private func resultSection(_ p: ParsedLabel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "识别草稿", trailing: "\(engineLabel) · 命中 \(p.hitCount) 项")

            if let engineNote, !engineNote.isEmpty {
                Text(engineNote)
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.amber)
                    .padding(.bottom, 8)
            }

            VStack(spacing: 0) {
                ForEach(Self.fields, id: \.key) { field in
                    fieldRow(field)
                }
            }
            .padding(.horizontal, 12)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: Theme.rCard))
            .overlay(RoundedRectangle(cornerRadius: Theme.rCard).strokeBorder(Theme.line, lineWidth: 0.6))

            SectionTitle(text: "识别到的风味", trailing: "可自由增删 · 最多 5 个")
            FlavorChips(selected: $draftFlavors, maxCount: 5)

            SectionTitle(text: "入库重量与单价", trailing: "选填，方便烘豆自动扣减")
            HStack(spacing: 10) {
                NumberRow(label: "买入总量", value: $weightGrams, unit: "g")
                NumberRow(label: "单价", value: $pricePerKg, unit: "¥/kg", decimal: true)
            }

            Button {
                createGreen()
            } label: {
                Text("存入生豆库")
                    .font(Theme.text(13.5, weight: .semibold))
                    .foregroundStyle(Theme.bg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.fg, in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .padding(.top, 18)
        }
    }

    private func fieldRow(_ field: (key: String, label: String, value: (ParsedLabel) -> String)) -> some View {
        let on = useFields.contains(field.key)

        return HStack(spacing: 8) {
            Button {
                if on { useFields.remove(field.key) } else { useFields.insert(field.key) }
            } label: {
                Image(systemName: on ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13.5))
                    .foregroundStyle(on ? Theme.fg : Theme.fg3)
            }
            .buttonStyle(.plain)

            Text(field.label)
                .font(Theme.text(11.5))
                .foregroundStyle(Theme.fg3)
                .frame(width: 72, alignment: .leading)

            TextField("", text: Binding(
                get: { draft[field.key] ?? "" },
                set: { newValue in
                    draft[field.key] = newValue
                    if !newValue.trimmingCharacters(in: .whitespaces).isEmpty {
                        useFields.insert(field.key)
                    }
                }
            ), prompt: Text("未识别").foregroundStyle(Theme.fg3.opacity(0.5)))
                .font(field.key == "altitude" || field.key == "batch" ? Theme.mono : Theme.text(12.5))
                .foregroundStyle(Theme.fg)
                .autocorrectionDisabled()
                .textInputAutocapitalization(field.key == "nameEn" ? .characters : .never)
                .lineLimit(1)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 0.5)
        }
    }

    private var rawSection: some View {
        DisclosureGroup {
            Text(rawText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.fg2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
                .textSelection(.enabled)
        } label: {
            Text("查看原始返回 / OCR 文字")
                .font(Theme.text(11.5))
                .foregroundStyle(Theme.fg3)
        }
        .tint(Theme.fg3)
        .padding(.top, 18)
    }

    // MARK: 逻辑

    private func reset() {
        cancelRecognition()
        image = nil
        parsed = nil
        lastFailureMessage = nil
        rawText = ""
        engineLabel = ""
        engineNote = nil
        useFields = []
        draft = [:]
        draftFlavors = []
        weightGrams = 1000
        pricePerKg = 0
    }

    private func cancelRecognition(message: String? = nil) {
        scanTask?.cancel()
        scanTask = nil
        busy = false
        if let message { lastFailureMessage = message }
    }

    private func loadPickedPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let img = UIImage(data: data) else {
            errorText = "读不到这张照片。"
            return
        }
        image = img
        startImageRecognition(img)
    }

    private func startImageRecognition(_ img: UIImage, forceOffline: Bool = false) {
        scanTask?.cancel()
        lastFailureMessage = nil
        scanTask = Task {
            await recognizeImage(img, forceOffline: forceOffline)
        }
    }

    private func recognizeImage(_ img: UIImage, forceOffline: Bool = false) async {
        busy = true
        parsed = nil
        engineNote = nil
        defer {
            if !Task.isCancelled { busy = false }
        }

        let cfg = forceOffline ? VisionAIConfig() : store.settings.visionAI
        let key = forceOffline ? "" : KeychainSecret.loadVisionAPIKey()
        let result = await LabelExtractor.shared.extract(
            image: img,
            cloudConfig: cfg,
            apiKey: key
        )
        guard !Task.isCancelled else { return }
        applyResult(result)
    }

    private func recognizeText(_ text: String) async {
        busy = true
        parsed = nil
        engineNote = nil
        defer { busy = false }

        let result = await LabelExtractor.shared.extract(
            text: text,
            cloudConfig: store.settings.visionAI,
            apiKey: KeychainSecret.loadVisionAPIKey()
        )
        applyResult(result)
    }

    private func applyResult(_ result: LabelDraft) {
        engineLabel = result.engine.rawValue
        engineNote = result.note
        rawText = result.parsed.raw
        let p = result.parsed
        guard p.hitCount > 0 || !rawText.isEmpty else {
            lastFailureMessage = result.note ?? "照片里没读到清晰文字。可以点下方「重新识别」或靠近标签重拍一张。"
            return
        }
        lastFailureMessage = nil
        parsed = p
        var d: [String: String] = [:]
        for f in Self.fields { d[f.key] = f.value(p) }
        draft = d
        useFields = Set(Self.fields.map(\.key).filter { !(d[$0] ?? "").isEmpty })
        draftFlavors = p.flavors
        if let price = p.price, price > 0 { pricePerKg = price }
        if let weight = p.weightGrams, weight > 0 { weightGrams = weight }
    }

    private func createGreen() {
        CrashLog.mark("scan:create-green")
        var chosen = ParsedLabel()
        let v: (String) -> String = { key in
            guard useFields.contains(key) else { return "" }
            return (draft[key] ?? "").trimmingCharacters(in: .whitespaces)
        }
        chosen.name = v("name")
        chosen.nameEn = v("nameEn")
        chosen.country = v("country")
        chosen.region = v("region")
        chosen.farm = v("farm")
        chosen.altitude = v("altitude")
        chosen.variety = v("variety")
        chosen.process = v("process")
        chosen.importer = v("importer")
        chosen.batch = v("batch")
        chosen.cropYear = v("cropYear")
        chosen.moisture = v("moisture")
        chosen.density = v("density")
        chosen.flavors = Array(draftFlavors.prefix(Flavor.maxOnCard))
        if pricePerKg > 0 { chosen.price = pricePerKg }
        if weightGrams > 0 { chosen.weightGrams = weightGrams }

        var bean = GreenBean()
        LabelScanner.apply(chosen, to: &bean)
        bean.weightGrams = weightGrams
        if pricePerKg > 0 { bean.pricePerKg = pricePerKg }
        bean.source = .ocr

        if let img = image, let savedName = store.savePhoto(img) {
            bean.labelImageFile = savedName
        }

        let created = store.addGreen(bean)
        dismiss()
        if let onCreated {
            DispatchQueue.main.async { onCreated(created.id) }
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }
}

/// 普通拍照回退（当设备不支持文档扫描或用户手动选择普通拍照时使用）。
struct CameraPicker: UIViewControllerRepresentable {
    var onPick: (UIImage) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onPick(image)
            } else {
                parent.onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }
    }
}
