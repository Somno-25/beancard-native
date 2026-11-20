import SwiftUI
import PhotosUI
import UIKit

/// 拍照录入：相机 / 相册 → 系统 OCR → 本地解析 → 勾选后新建生豆。
///
/// 这里**不联网**。识别用 iOS 自带的 Vision（离线、免费、隐私不进第三方）。
/// 解析走本地词表；识别不出来的字段留空，绝不猜——猜错一个海拔比留空麻烦得多。
struct ScanSheet: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var pickerItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var rawText = ""
    @State private var parsed: ParsedLabel?
    @State private var busy = false
    @State private var errorText: String?
    @State private var showCamera = false
    @State private var useFields: Set<String> = []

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
                    if image == nil {
                        captureChooser
                    } else {
                        preview
                        if let parsed {
                            resultSection(parsed)
                        } else if busy {
                            scanning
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
            .navigationTitle("拍照录入生豆")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.foregroundStyle(Theme.fg2)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if image != nil {
                        Button("重拍") {
                            image = nil; parsed = nil; rawText = ""; useFields = []
                        }
                        .foregroundStyle(Theme.fg2)
                    }
                }
            }
            .onChange(of: pickerItem) { _, item in
                Task { await load(item) }
            }
            .sheet(isPresented: $showCamera) {
                CameraPicker(
                    onPick: { shot in
                        showCamera = false
                        image = shot
                        Task { await recognize(shot) }
                    },
                    onCancel: { showCamera = false }
                )
                .ignoresSafeArea()
            }
            .alert("没识别出来", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("好") { errorText = nil }
            } message: {
                Text(errorText ?? "")
            }
        }
    }

    // MARK: 选图

    private var captureChooser: some View {
        VStack(spacing: 14) {
            Text("拍生豆袋上的标签")
                .font(Theme.text(13, weight: .medium))
                .foregroundStyle(Theme.fg)
                .padding(.top, 40)

            Text("标签尽量占满画面、别反光、别折。识别在本机完成，照片不上传。")
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg3)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)

            HStack(spacing: 10) {
                bigButton("拍照", "camera") { showCamera = true }
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    VStack(spacing: 6) {
                        Image(systemName: "photo").font(.system(size: 18, weight: .light))
                        Text("从相册选").font(Theme.text(12))
                    }
                    .foregroundStyle(Theme.fg2)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.top, 8)
            .padding(.horizontal, 8)
        }
        .frame(maxWidth: .infinity)
    }

    private func bigButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 18, weight: .light))
                Text(title).font(Theme.text(12))
            }
            .foregroundStyle(Theme.fg2)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private var preview: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.top, 12)
            }
        }
    }

    private var scanning: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small).tint(Theme.fg2)
            Text("正在识别…").font(Theme.text(12)).foregroundStyle(Theme.fg2)
        }
        .padding(.top, 20)
    }

    // MARK: 结果

    private func resultSection(_ p: ParsedLabel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "识别结果", trailing: "命中 \(p.hitCount) 项")

            VStack(spacing: 0) {
                ForEach(Self.fields, id: \.key) { field in
                    let value = field.value(p)
                    if !value.isEmpty {
                        HStack(spacing: 8) {
                            Button {
                                if useFields.contains(field.key) { useFields.remove(field.key) }
                                else { useFields.insert(field.key) }
                            } label: {
                                Image(systemName: useFields.contains(field.key) ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 13))
                                    .foregroundStyle(useFields.contains(field.key) ? Theme.fg : Theme.fg3)
                            }
                            .buttonStyle(.plain)

                            Text(field.label)
                                .font(Theme.text(11))
                                .foregroundStyle(Theme.fg3)
                                .frame(width: 74, alignment: .leading)

                            Text(value)
                                .font(Theme.text(12))
                                .foregroundStyle(Theme.fg)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 7)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Theme.line).frame(height: 0.5)
                        }
                    }
                }
            }

            if p.flavors.isEmpty && useFields.isEmpty {
                Text("什么都没识别到。换一张更清楚的照片，或者手动新建。")
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.fg3)
                    .padding(.top, 12)
            }

            Button {
                createGreen(from: p)
            } label: {
                Text("新建生豆并填入")
                    .font(Theme.text(13, weight: .medium))
                    .foregroundStyle(Theme.bg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Theme.fg, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .padding(.top, 16)
        }
    }

    private var rawSection: some View {
        DisclosureGroup {
            Text(rawText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.fg2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
        } label: {
            Text("原始识别文字")
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg3)
        }
        .tint(Theme.fg3)
        .padding(.top, 18)
    }

    // MARK: 流程

    private func load(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let img = UIImage(data: data) else {
            errorText = "读不到这张照片。"
            return
        }
        image = img
        await recognize(img)
    }

    private func recognize(_ img: UIImage) async {
        busy = true
        parsed = nil
        defer { busy = false }

        guard let data = img.jpegData(compressionQuality: 0.9) else {
            errorText = "照片处理失败。"
            return
        }

        do {
            let text = try await VisionOCR.recognize(data)
            rawText = text
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorText = "照片里没找到文字。靠近一点、对准标签再试。"
                return
            }
            let p = LabelParser.parse(text)
            parsed = p
            // 默认全选识别到的字段，用户取消勾选即可
            useFields = Set(Self.fields.map(\.key).filter { !fieldValue($0, p).isEmpty })
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func fieldValue(_ key: String, _ p: ParsedLabel) -> String {
        Self.fields.first { $0.key == key }?.value(p) ?? ""
    }

    private func createGreen(from p: ParsedLabel) {
        var bean = GreenBean()
        let chosen = useFields.isEmpty ? p : p.filtered(to: useFields)
        LabelScanner.apply(chosen, to: &bean)
        bean.source = .ocr
        _ = store.addGreen(bean)
        dismiss()
    }
}

extension ParsedLabel {
    /// 只保留用户勾选的字段。
    func filtered(to keys: Set<String>) -> ParsedLabel {
        var out = ParsedLabel()
        out.name = keys.contains("name") ? name : ""
        out.nameEn = keys.contains("nameEn") ? nameEn : ""
        out.country = keys.contains("country") ? country : ""
        out.region = keys.contains("region") ? region : ""
        out.farm = keys.contains("farm") ? farm : ""
        out.altitude = keys.contains("altitude") ? altitude : ""
        out.variety = keys.contains("variety") ? variety : ""
        out.process = keys.contains("process") ? process : ""
        out.importer = keys.contains("importer") ? importer : ""
        out.batch = keys.contains("batch") ? batch : ""
        out.cropYear = keys.contains("cropYear") ? cropYear : ""
        out.moisture = keys.contains("moisture") ? moisture : ""
        out.density = keys.contains("density") ? density : ""
        out.flavors = flavors
        out.price = price
        out.hits = hits
        out.raw = raw
        return out
    }
}

/// 相机：UIKit 的 UIImagePickerController 包一层。SwiftUI 自带的
/// 拍照入口在 iOS 17 上还没有，不用第三方库的话这是最短路径。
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
