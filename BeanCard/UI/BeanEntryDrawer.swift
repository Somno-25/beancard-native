import SwiftUI
import PhotosUI
import UIKit

/// 复刻 `brew-guide` 的轻盈底部录入抽屉（同时支持「录入生豆」和「录入熟豆」）：
/// 1) 入口半高抽屉：安静提示（点下划线「提示词」一键复制）+ 4 个全宽大圆角胶囊按钮
///    （拍照识别 / 相册图片识别 / 粘贴 JSON / 手动录入）；
/// 2) 识别中：展示所拍豆袋大图 + 简洁扫描态 + 随时可取消或改用离线 Vision OCR；
/// 3) 识别完成或选手动录入：在同一个 Sheet 内丝滑展开为 3 步纯底线呼吸感表单，零弹窗闪烁。
struct BeanEntryDrawer: View {
    enum Kind {
        case green
        case roasted

        var title: String { self == .green ? "生豆" : "熟豆" }
    }

    private enum Phase {
        case choose
        case recognizing
        case jsonInput
        case failed(String)
        case form
    }

    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let kind: Kind
    var onCreatedGreen: ((UUID) -> Void)? = nil
    var onCreatedRoasted: ((UUID) -> Void)? = nil

    @State private var phase: Phase = .choose
    @State private var detent: PresentationDetent = .medium

    @State private var showDocScanner = false
    @State private var showCamera = false
    @State private var photoPickerItem: PhotosPickerItem?

    @State private var sourceImage: UIImage?
    @State private var jsonText = ""
    @State private var scanTask: Task<Void, Never>?

    @State private var prefilledGreen: GreenBean?
    @State private var prefilledRoasted: RoastedBean?
    @State private var prefillNotice: String?

    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    private var isCloudReady: Bool {
        store.settings.visionAI.isConfigured && !KeychainSecret.loadVisionAPIKey().isEmpty
    }

    var body: some View {
        Group {
            switch phase {
            case .form:
                if kind == .green {
                    GreenEditor(greenID: nil,
                                prefilled: prefilledGreen,
                                prefillNotice: prefillNotice,
                                onCreated: onCreatedGreen)
                } else {
                    RoastedEditor(beanID: nil,
                                  prefilled: prefilledRoasted,
                                  prefillNotice: prefillNotice,
                                  onCreated: onCreatedRoasted)
                }
            default:
                drawerBody
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationCornerRadius(24)
        .presentationDragIndicator(isForm ? .hidden : .visible)
        .presentationBackground(Theme.bg)
        .onChange(of: photoPickerItem) { _, item in
            Task { await handlePickedPhoto(item) }
        }
        .onDisappear { scanTask?.cancel() }
        .fullScreenCover(isPresented: $showDocScanner) {
            DocumentScannerView(
                onScan: { img in
                    showDocScanner = false
                    startImageRecognition(img)
                },
                onCancel: { showDocScanner = false },
                onFailure: { err in
                    showDocScanner = false
                    phase = .failed("扫描失败：\(err.localizedDescription)")
                }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker(
                onPick: { img in
                    showCamera = false
                    startImageRecognition(img)
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
    }

    private var isForm: Bool {
        if case .form = phase { return true }
        return false
    }

    // MARK: - 轻盈底部抽屉主容器

    private var drawerBody: some View {
        ZStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                switch phase {
                case .choose:
                    chooseContent
                case .recognizing:
                    recognizingContent
                case .jsonInput:
                    jsonInputContent
                case .failed(let message):
                    failedContent(message)
                case .form:
                    EmptyView()
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 26)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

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
        .panelBackground()
    }

    // MARK: - 1. 入口选择（复刻 brew-guide BeanImportModal）

    private var chooseContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(Theme.fg)
                    Text("录入\(kind.title)")
                        .font(Theme.text(17, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                }

                // 静谧引导句 + 内联「复制提示词」下划线触发
                HStack(spacing: 0) {
                    Text("推荐使用 ")
                        .foregroundStyle(Theme.fg3)
                    Text("图片识别")
                        .foregroundStyle(Theme.fg)
                    Text(" 添加\(kind.title)，也可复制 ")
                        .foregroundStyle(Theme.fg3)
                    Button {
                        UIPasteboard.general.string = CloudVisionExtractor.copyableUserPrompt
                        Haptics.light()
                        showToast("识图提示词已复制，发给 AI 后粘回 JSON 即可")
                    } label: {
                        Text("提示词")
                            .foregroundStyle(Theme.fg)
                            .underline()
                    }
                    .buttonStyle(.plain)
                    Text(" 粘贴 JSON。")
                        .foregroundStyle(Theme.fg3)
                }
                .font(Theme.text(12.5))
                .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 9) {
                pillAction("拍照识别\(kind.title)", icon: "doc.viewfinder") {
                    if DocumentScannerView.isSupported { showDocScanner = true } else { showCamera = true }
                }

                PhotosPicker(selection: $photoPickerItem, matching: .images) {
                    HStack(spacing: 10) {
                        Image(systemName: "photo")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Theme.fg2)
                            .frame(width: 20)
                        Text("相册图片识别")
                            .font(Theme.text(14, weight: .medium))
                            .foregroundStyle(Theme.fg)
                        Spacer()
                        Text(isCloudReady ? store.settings.visionAI.model : "离线 Vision")
                            .font(Theme.monoSmall)
                            .foregroundStyle(Theme.fg3)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Theme.panel2, in: Capsule())
                }
                .buttonStyle(.plain)

                pillAction("粘贴 AI JSON", icon: "doc.on.clipboard") {
                    withAnimation(.easeOut(duration: 0.16)) {
                        phase = .jsonInput
                    }
                }

                pillAction("手动录入", icon: "square.and.pencil") {
                    openForm(notice: nil)
                }
            }
        }
    }

    // MARK: - 2. 识别中状态

    private var recognizingContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let sourceImage {
                ZStack {
                    Image(uiImage: sourceImage)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 168)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Theme.line, lineWidth: 0.6)
                        )
                    ProgressView()
                        .tint(.white)
                        .padding(12)
                        .background(.black.opacity(0.48), in: Circle())
                }
            }

            HStack(spacing: 4) {
                Text("正在").foregroundStyle(Theme.fg3)
                Text(isCloudReady ? "通过 \(store.settings.visionAI.model) 识别\(kind.title)信息" : "离线识别标签文字")
                    .foregroundStyle(Theme.fg)
                Text("，请稍候…").foregroundStyle(Theme.fg3)
            }
            .font(Theme.text(13))

            HStack(spacing: 10) {
                Button {
                    scanTask?.cancel()
                    withAnimation(.easeOut(duration: 0.16)) { phase = .choose }
                } label: {
                    Text("取消")
                        .font(Theme.text(13.5, weight: .medium))
                        .foregroundStyle(Theme.fg2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Theme.panel2, in: Capsule())
                }
                .buttonStyle(.plain)

                if isCloudReady, let img = sourceImage {
                    Button {
                        startImageRecognition(img, forceOffline: true)
                    } label: {
                        Text("改用离线识别")
                            .font(Theme.text(13.5, weight: .medium))
                            .foregroundStyle(Theme.fg)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(Theme.panel2, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 3. 粘贴 JSON 状态

    private var jsonInputContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("输入或粘贴 AI 生成的\(kind.title) JSON")
                .font(Theme.text(14, weight: .medium))
                .foregroundStyle(Theme.fg)

            TextEditor(text: $jsonText)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(Theme.fg)
                .scrollContentBackground(.hidden)
                .frame(height: 112)
                .padding(12)
                .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            HStack(spacing: 8) {
                Button("从剪贴板填入") {
                    if let s = UIPasteboard.general.string, !s.isEmpty {
                        jsonText = s
                    } else {
                        showToast("剪贴板为空")
                    }
                }
                .font(Theme.text(12))
                .foregroundStyle(Theme.fg2)
                .buttonStyle(.plain)

                Spacer()

                Button("复制提示词") {
                    UIPasteboard.general.string = CloudVisionExtractor.copyableUserPrompt
                    Haptics.light()
                    showToast("提示词已复制")
                }
                .font(Theme.text(12))
                .foregroundStyle(Theme.fg2)
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { phase = .choose }
                } label: {
                    Text("返回")
                        .font(Theme.text(13.5, weight: .medium))
                        .foregroundStyle(Theme.fg2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Theme.panel2, in: Capsule())
                }
                .buttonStyle(.plain)

                let canParse = !jsonText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button {
                    startTextRecognition(jsonText)
                } label: {
                    Text("解析并填表")
                        .font(Theme.text(13.5, weight: .medium))
                        .foregroundStyle(canParse ? Theme.bg : Theme.fg3)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(canParse ? Theme.fg : Theme.panel2, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canParse)
            }
        }
    }

    // MARK: - 4. 失败就地恢复

    private func failedContent(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let sourceImage {
                Image(uiImage: sourceImage)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 130)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            Text(message)
                .font(Theme.text(13))
                .foregroundStyle(Theme.fg2)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 9) {
                if let img = sourceImage {
                    HStack(spacing: 9) {
                        Button { startImageRecognition(img) } label: {
                            Text("重新识别")
                                .font(Theme.text(13.5, weight: .medium))
                                .foregroundStyle(Theme.bg)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(Theme.fg, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        if isCloudReady {
                            Button { startImageRecognition(img, forceOffline: true) } label: {
                                Text("离线识别")
                                    .font(Theme.text(13.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(Theme.panel2, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    attachPhotoToDraftIfNeeded()
                    openForm(notice: "已附带刚才的照片，请手动补充字段。")
                } label: {
                    Text("直接带图手动填表")
                        .font(Theme.text(13.5, weight: .medium))
                        .foregroundStyle(Theme.fg)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Theme.panel2, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func pillAction(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.fg2)
                    .frame(width: 20)
                Text(title)
                    .font(Theme.text(14, weight: .medium))
                    .foregroundStyle(Theme.fg)
                Spacer()
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(Theme.panel2, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 识别与流转逻辑

    private func handlePickedPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let img = UIImage(data: data) else {
            showToast("读不到这张照片")
            return
        }
        startImageRecognition(img)
    }

    private func startImageRecognition(_ img: UIImage, forceOffline: Bool = false) {
        scanTask?.cancel()
        sourceImage = img
        withAnimation(.easeOut(duration: 0.16)) { phase = .recognizing }

        scanTask = Task {
            let cfg = forceOffline ? VisionAIConfig() : store.settings.visionAI
            let key = forceOffline ? "" : KeychainSecret.loadVisionAPIKey()
            let result = await LabelExtractor.shared.extract(image: img, cloudConfig: cfg, apiKey: key)
            guard !Task.isCancelled else { return }
            handleDraftResult(result)
        }
    }

    private func startTextRecognition(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        scanTask?.cancel()
        withAnimation(.easeOut(duration: 0.16)) { phase = .recognizing }

        scanTask = Task {
            let result = await LabelExtractor.shared.extract(
                text: trimmed,
                cloudConfig: store.settings.visionAI,
                apiKey: KeychainSecret.loadVisionAPIKey()
            )
            guard !Task.isCancelled else { return }
            handleDraftResult(result)
        }
    }

    private func handleDraftResult(_ result: LabelDraft) {
        let p = result.parsed
        guard p.hitCount > 0 else {
            withAnimation(.easeOut(duration: 0.16)) {
                phase = .failed(result.note ?? "照片里没读到清晰字段，可重试或直接带图手动填表。")
            }
            return
        }

        let savedFile = sourceImage.flatMap { store.savePhoto($0) }
        if kind == .green {
            var g = GreenBean()
            LabelScanner.apply(p, to: &g, overwrite: true)
            if let savedFile { g.labelImageFile = savedFile }
            prefilledGreen = g
        } else {
            var r = RoastedBean()
            LabelScanner.apply(p, to: &r, overwrite: true)
            if let savedFile { r.photoFile = savedFile }
            prefilledRoasted = r
        }

        Haptics.success()
        openForm(notice: "\(result.engine.rawValue) 已识别 \(p.hitCount) 项字段，核对后随时点「✓ 完成」入库。")
    }

    private func attachPhotoToDraftIfNeeded() {
        guard let img = sourceImage, let saved = store.savePhoto(img) else { return }
        if kind == .green {
            var g = prefilledGreen ?? GreenBean()
            g.labelImageFile = saved
            prefilledGreen = g
        } else {
            var r = prefilledRoasted ?? RoastedBean()
            r.photoFile = saved
            prefilledRoasted = r
        }
    }

    private func openForm(notice: String?) {
        prefillNotice = notice
        withAnimation(.easeOut(duration: 0.2)) {
            detent = .large
            phase = .form
        }
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }
}
