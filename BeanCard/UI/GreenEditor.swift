import SwiftUI
import PhotosUI

/// 生豆编辑表单：支持更换/移除标签照片、预设+自定义风味与全部进货字段。
struct GreenEditor: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let greenID: UUID?
    var onCreated: ((UUID) -> Void)? = nil

    @State private var draft = GreenBean()
    @State private var initialDraft: GreenBean?
    @State private var loaded = false
    @State private var showDeleteConfirm = false
    @State private var showDiscardConfirm = false
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var ocrPickerItem: PhotosPickerItem?

    // 融合式拍照 / AI 识图状态（无需再单独维护两套录入入口）
    @State private var showDocScanner = false
    @State private var showCamera = false
    @State private var showPasteBox = false
    @State private var pasteJSON = ""
    @State private var scanning = false
    @State private var scanTask: Task<Void, Never>?
    @State private var lastScannedImage: UIImage?
    @State private var scanBanner: String?

    private var isCloudReady: Bool {
        store.settings.visionAI.isConfigured && !KeychainSecret.loadVisionAPIKey().isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // 融合入口：拍照扫标签 / 相册识图 / 粘贴 AI JSON，自动填入下方表单
                    SectionTitle(text: "快捷识图填表",
                                 trailing: isCloudReady ? store.settings.visionAI.model : "离线 Vision")
                    quickFillBar

                    if scanning {
                        scanningBanner
                    } else if let scanBanner {
                        HStack(alignment: .top, spacing: 8) {
                            Text(scanBanner)
                                .font(Theme.text(11.5))
                                .foregroundStyle(Theme.fg2)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            if let img = lastScannedImage {
                                Button("重试") { startOCR(img) }
                                    .font(Theme.text(11.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                        .padding(.top, 8)
                    }

                    if showPasteBox {
                        pasteJSONBox
                    }

                    SectionTitle(text: "标签 / 豆袋照片")
                    photoRow

                    SectionTitle(text: "豆名")
                    VStack(spacing: 10) {
                        FieldRow(label: "中文名", text: $draft.name, placeholder: "耶加雪菲 科契尔")
                        FieldRow(label: "英文名", text: $draft.nameEn, placeholder: "YIRGACHEFFE KOCHERE")
                    }

                    SectionTitle(text: "产地")
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            FieldRow(label: "国家", text: $draft.country, placeholder: "埃塞俄比亚")
                            FieldRow(label: "产区 / 大区", text: $draft.region, placeholder: "耶加雪菲")
                        }
                        FieldRow(label: "庄园 / 合作社 / 处理站", text: $draft.farm, placeholder: "科契尔合作社")
                        HStack(spacing: 10) {
                            FieldRow(label: "海拔", text: $draft.altitude, placeholder: "1,950 m", mono: true)
                            FieldRow(label: "品种", text: $draft.variety, placeholder: "Heirloom")
                        }
                        FieldRow(label: "处理法", text: $draft.process, placeholder: "水洗 / 厌氧日晒")
                    }

                    SectionTitle(text: "进货信息")
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            NumberRow(label: "买入总量", value: $draft.weightGrams, unit: "g")
                            NumberRow(label: "单价", value: $draft.pricePerKg, unit: "¥/kg", decimal: true)
                        }
                        HStack(spacing: 10) {
                            FieldRow(label: "产季", text: $draft.cropYear, placeholder: "2025-2026", mono: true)
                            FieldRow(label: "批次", text: $draft.batch, placeholder: "Lot 12", mono: true)
                        }
                        FieldRow(label: "生豆商 / 进口商", text: $draft.importer, placeholder: "XX 生豆")
                        HStack(spacing: 10) {
                            FieldRow(label: "含水率", text: $draft.moisture, placeholder: "10.8%", mono: true)
                            FieldRow(label: "密度", text: $draft.density, placeholder: "720 g/L", mono: true)
                        }
                    }

                    SectionTitle(text: "生豆商风味描述", trailing: "最多 5 个")
                    FlavorChips(selected: $draft.flavors, maxCount: 5)

                    SectionTitle(text: "备注")
                    TextField("", text: $draft.notes,
                              prompt: Text("好不好烘、复购感受…").foregroundStyle(Theme.fg3.opacity(0.65)),
                              axis: .vertical)
                        .font(Theme.text(12.5))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(2...5)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))

                    if greenID != nil {
                        deleteRow.padding(.top, 20)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .panelBackground()
            .navigationTitle(greenID == nil ? "新建生豆" : "编辑生豆")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isDirty)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if isDirty { showDiscardConfirm = true } else { dismiss() }
                    }.foregroundStyle(Theme.fg2)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.medium)
                        .foregroundStyle(canSave ? Theme.fg : Theme.fg3)
                        .disabled(!canSave)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { hideKeyboard() }
                        .font(Theme.text(13, weight: .medium))
                        .foregroundStyle(Theme.fg)
                }
            }
            .onChange(of: photoPickerItem) { _, item in
                Task { await attachPhoto(item) }
            }
            .onChange(of: ocrPickerItem) { _, item in
                Task { await loadPhotoForOCR(item) }
            }
            .onDisappear { scanTask?.cancel() }
            .fullScreenCover(isPresented: $showDocScanner) {
                DocumentScannerView(
                    onScan: { img in
                        showDocScanner = false
                        startOCR(img)
                    },
                    onCancel: { showDocScanner = false },
                    onFailure: { err in
                        showDocScanner = false
                        scanBanner = "扫描失败：\(err.localizedDescription)"
                    }
                )
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showCamera) {
                CameraPicker(
                    onPick: { img in
                        showCamera = false
                        startOCR(img)
                    },
                    onCancel: { showCamera = false }
                )
                .ignoresSafeArea()
            }
            .confirmationDialog("放弃未保存的更改？", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
                Button("放弃更改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            } message: {
                Text("当前表单还有尚未保存的内容。")
            }
            .confirmationDialog("删除这支生豆？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    if let greenID { store.deleteGreen(greenID) }
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("已产出的熟豆和烘焙记录会保留，仅解除关联。")
            }
            .task {
                guard !loaded else { return }
                if let greenID, let bean = store.green(greenID) { draft = bean }
                initialDraft = draft
                loaded = true
            }
        }
    }

    private var isDirty: Bool {
        guard loaded, let initialDraft else { return false }
        return draft != initialDraft
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty ||
        !draft.nameEn.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var photoRow: some View {
        HStack(spacing: 12) {
            PhotoThumbView(image: store.image(named: draft.labelImageFile),
                           fallbackText: draft.displayTitle,
                           size: 52,
                           cornerRadius: 8)
            VStack(alignment: .leading, spacing: 6) {
                PhotosPicker(selection: $photoPickerItem, matching: .images) {
                    Text(draft.labelImageFile == nil ? "从相册选择照片" : "更换照片")
                        .font(Theme.text(12.5, weight: .medium))
                        .foregroundStyle(Theme.fg)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Theme.panel2, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.line2, lineWidth: 0.6))
                }
                if draft.labelImageFile != nil {
                    Button("移除照片") {
                        draft.labelImageFile = nil
                    }
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.red)
                    .buttonStyle(.plain)
                }
            }
            Spacer()
        }
    }

    private var deleteRow: some View {
        Button {
            showDeleteConfirm = true
        } label: {
            Text("删除这支生豆")
                .font(Theme.text(12.5))
                .foregroundStyle(Theme.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Theme.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private var quickFillBar: some View {
        HStack(spacing: 8) {
            Button {
                if DocumentScannerView.isSupported { showDocScanner = true } else { showCamera = true }
            } label: {
                Label("扫标签", systemImage: "doc.viewfinder")
                    .font(Theme.text(12, weight: .medium))
                    .foregroundStyle(Theme.bg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Theme.fg, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)

            PhotosPicker(selection: $ocrPickerItem, matching: .images) {
                Label("选图识字", systemImage: "photo")
                    .font(Theme.text(12, weight: .medium))
                    .foregroundStyle(Theme.fg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.easeOut(duration: 0.16)) { showPasteBox.toggle() }
            } label: {
                Label("粘贴JSON", systemImage: "doc.on.clipboard")
                    .font(Theme.text(12, weight: .medium))
                    .foregroundStyle(showPasteBox ? Theme.bg : Theme.fg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(showPasteBox ? Theme.fg : Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
            }
            .buttonStyle(.plain)
        }
    }

    private var scanningBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(Theme.fg)
                Text(isCloudReady ? "正在云端识图并自动填表…" : "正在离线识别标签文字…")
                    .font(Theme.text(12))
                    .foregroundStyle(Theme.fg2)
            }
            HStack(spacing: 8) {
                if isCloudReady, let img = lastScannedImage {
                    Button("切离线识别") { startOCR(img, forceOffline: true) }
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 5))
                        .buttonStyle(.plain)
                }
                Button("取消") {
                    scanTask?.cancel()
                    scanning = false
                    scanBanner = "已取消识图，你可以直接手动填写下方表单。"
                }
                .font(Theme.text(11.5))
                .foregroundStyle(Theme.fg3)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 5))
                .buttonStyle(.plain)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
        .padding(.top, 8)
    }

    private var pasteJSONBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("粘贴 AI 返回的 JSON 或生豆文字")
                    .font(Theme.text(11.5, weight: .medium))
                    .foregroundStyle(Theme.fg2)
                Spacer()
                Button("复制识图提示词") {
                    UIPasteboard.general.string = CloudVisionExtractor.copyableUserPrompt
                    Haptics.light()
                    scanBanner = "提示词已复制：发给豆包/千问看图后，把返回的 JSON 粘进来即可。"
                }
                .font(Theme.text(11, weight: .medium))
                .foregroundStyle(Theme.fg)
                .buttonStyle(.plain)
            }

            TextEditor(text: $pasteJSON)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Theme.fg)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 80, maxHeight: 130)
                .padding(8)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 7))

            HStack(spacing: 8) {
                Button("从剪贴板填入") {
                    if let s = UIPasteboard.general.string, !s.isEmpty {
                        pasteJSON = s
                    }
                }
                .font(Theme.text(11.5))
                .foregroundStyle(Theme.fg2)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                .buttonStyle(.plain)

                Spacer()

                Button("解析并填入表单") {
                    startTextOCR(pasteJSON)
                }
                .font(Theme.text(12, weight: .medium))
                .foregroundStyle(Theme.bg)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Theme.fg, in: RoundedRectangle(cornerRadius: 6))
                .buttonStyle(.plain)
                .disabled(pasteJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(11)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
        .padding(.top, 8)
    }

    private func loadPhotoForOCR(_ item: PhotosPickerItem?) async {
        guard let item,
              let data = try? await item.loadTransferable(type: Data.self),
              let ui = UIImage(data: data) else { return }
        startOCR(ui)
    }

    private func startOCR(_ img: UIImage, forceOffline: Bool = false) {
        scanTask?.cancel()
        lastScannedImage = img
        if let saved = store.savePhoto(img) {
            draft.labelImageFile = saved
        }
        scanning = true
        scanBanner = nil
        scanTask = Task {
            let cfg = forceOffline ? VisionAIConfig() : store.settings.visionAI
            let key = forceOffline ? "" : KeychainSecret.loadVisionAPIKey()
            let result = await LabelExtractor.shared.extract(image: img, cloudConfig: cfg, apiKey: key)
            guard !Task.isCancelled else { return }
            scanning = false
            applyExtracted(result)
        }
    }

    private func startTextOCR(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        scanTask?.cancel()
        scanning = true
        scanBanner = nil
        scanTask = Task {
            let result = await LabelExtractor.shared.extract(
                text: trimmed,
                cloudConfig: store.settings.visionAI,
                apiKey: KeychainSecret.loadVisionAPIKey()
            )
            guard !Task.isCancelled else { return }
            scanning = false
            applyExtracted(result)
            if result.parsed.hitCount > 0 {
                withAnimation(.easeOut(duration: 0.15)) { showPasteBox = false }
            }
        }
    }

    private func applyExtracted(_ result: LabelDraft) {
        let p = result.parsed
        guard p.hitCount > 0 else {
            scanBanner = result.note ?? "照片里没读到清晰字段，可以重试、切离线或直接手动填写。"
            return
        }
        LabelScanner.apply(p, to: &draft)
        if let price = p.price, price > 0 { draft.pricePerKg = price }
        if let weight = p.weightGrams, weight > 0 { draft.weightGrams = weight }
        draft.source = .ocr
        Haptics.success()
        scanBanner = "\(result.engine.rawValue) 已自动填入 \(p.hitCount) 项字段，核对后点右上角「保存」即可。"
    }

    private func attachPhoto(_ item: PhotosPickerItem?) async {
        guard let item,
              let data = try? await item.loadTransferable(type: Data.self),
              let ui = UIImage(data: data),
              let saved = store.savePhoto(ui) else { return }
        draft.labelImageFile = saved
    }

    private func save() {
        CrashLog.mark("save:green")
        guard canSave else { return }
        draft.updatedAt = Date()
        if let greenID {
            store.updateGreen(greenID) { $0 = draft }
            dismiss()
        } else {
            let created = store.addGreen(draft)
            dismiss()
            if let onCreated {
                DispatchQueue.main.async { onCreated(created.id) }
            }
        }
    }
}
