import SwiftUI
import PhotosUI
import UIKit

/// 拍照录入生豆：
/// 1) 优先用 iOS 系统文档扫描（自动框选生豆标签并做透视纠偏），也支持普通拍照、相册选图与直接粘贴文字；
/// 2) 纯离线：Vision 读字 + 苹果本机 AI（FoundationModels）归位，失败无感回落规则；
/// 3) 自动保留标签原图到生豆里，结果字段和风味当场可改，存库后直接跳到新生豆详情。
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
    @State private var engineLabel = ""
    @State private var engineNote: String?
    @State private var errorText: String?

    @State private var showDocScanner = false
    @State private var showCamera = false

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
            .panelBackground()
            .navigationTitle("扫描录入生豆")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.foregroundStyle(Theme.fg2)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if image != nil || parsed != nil {
                        Button("重拍") { reset() }
                            .foregroundStyle(Theme.fg2)
                    }
                }
            }
            .onChange(of: pickerItem) { _, item in
                Task { await loadPickedPhoto(item) }
            }
            .fullScreenCover(isPresented: $showDocScanner) {
                DocumentScannerView(
                    onScan: { scanned in
                        showDocScanner = false
                        image = scanned
                        Task { await recognizeImage(scanned) }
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
                        Task { await recognizeImage(shot) }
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
                Text("优先走文档扫描自动框选纠偏；离线调用系统 Vision + 苹果本机 AI 提取，原图自动存进生豆。")
                    .font(Theme.text(11.5))
                    .foregroundStyle(Theme.fg3)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
            .padding(.top, 28)
            .padding(.bottom, 6)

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
                        Text("引擎：\(AIStatusProbe.current().isReady ? "Vision + 苹果本机 AI 就绪" : AIStatusProbe.current().title)")
                            .font(Theme.text(10.5))
                            .opacity(0.75)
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

                secondaryCard("粘贴文字", "doc.on.clipboard") {
                    withAnimation { showPasteBox.toggle() }
                }
            }

            if showPasteBox {
                VStack(alignment: .leading, spacing: 8) {
                    Text("把生豆商的商品文案粘在这里，交给本机 AI 拆成字段：")
                        .font(Theme.text(11))
                        .foregroundStyle(Theme.fg3)
                    TextField("", text: $pasteInput,
                              prompt: Text("粘贴生豆介绍文字…").foregroundStyle(Theme.fg3.opacity(0.6)),
                              axis: .vertical)
                        .font(Theme.text(12.5))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(4...8)
                        .padding(10)
                        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line, lineWidth: 0.6))

                    Button {
                        Task { await recognizeText(pasteInput) }
                    } label: {
                        Text("识别这段文字")
                            .font(Theme.text(12.5, weight: .medium))
                            .foregroundStyle(Theme.bg)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Theme.fg, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .disabled(pasteInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.top, 6)
            }
        }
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
        HStack(spacing: 10) {
            ProgressView().controlSize(.small).tint(Theme.fg)
            Text(AIStatusProbe.current().isReady ? "正在读图并由苹果本机 AI 归位字段…" : "正在识别标签文字…")
                .font(Theme.text(12.5))
                .foregroundStyle(Theme.fg2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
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
            Text("查看原始 OCR 文字")
                .font(Theme.text(11.5))
                .foregroundStyle(Theme.fg3)
        }
        .tint(Theme.fg3)
        .padding(.top, 18)
    }

    // MARK: 逻辑

    private func reset() {
        image = nil
        parsed = nil
        rawText = ""
        engineLabel = ""
        engineNote = nil
        useFields = []
        draft = [:]
        draftFlavors = []
        weightGrams = 1000
        pricePerKg = 0
    }

    private func loadPickedPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let img = UIImage(data: data) else {
            errorText = "读不到这张照片。"
            return
        }
        image = img
        await recognizeImage(img)
    }

    private func recognizeImage(_ img: UIImage) async {
        busy = true
        parsed = nil
        engineNote = nil
        defer { busy = false }

        let result = await LabelExtractor.shared.extract(image: img)
        applyResult(result)
    }

    private func recognizeText(_ text: String) async {
        busy = true
        parsed = nil
        engineNote = nil
        defer { busy = false }

        let result = await LabelExtractor.shared.extract(text: text)
        applyResult(result)
    }

    private func applyResult(_ result: LabelDraft) {
        engineLabel = result.engine.rawValue
        engineNote = result.note
        rawText = result.parsed.raw
        let p = result.parsed
        guard p.hitCount > 0 || !rawText.isEmpty else {
            errorText = "照片里没读到清晰文字。尽量贴近标签、避开反光再试一次。"
            return
        }
        parsed = p
        var d: [String: String] = [:]
        for f in Self.fields { d[f.key] = f.value(p) }
        draft = d
        useFields = Set(Self.fields.map(\.key).filter { !(d[$0] ?? "").isEmpty })
        draftFlavors = p.flavors
        if let price = p.price, price > 0 { pricePerKg = price }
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

        var bean = GreenBean()
        LabelScanner.apply(chosen, to: &bean)
        bean.weightGrams = weightGrams
        if pricePerKg > 0 { bean.pricePerKg = pricePerKg }
        bean.source = .ocr

        // 把扫描到的原图自动存盘并关联进生豆
        if let img = image, let savedName = store.savePhoto(img) {
            bean.labelImageFile = savedName
        }

        let created = store.addGreen(bean)
        dismiss()
        if let onCreated {
            DispatchQueue.main.async { onCreated(created.id) }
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
