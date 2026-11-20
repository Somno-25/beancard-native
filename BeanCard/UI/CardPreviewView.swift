import SwiftUI
import Photos

/// 卡片预览：唯一带 WebView 的地方，其余全是原生。
/// 上面切模板和尺寸，下面两个按钮——导出到相册、复制文案。
struct CardPreviewView: View {
    let spec: CardSpec

    @Environment(\.dismiss) private var dismiss
    @State private var template: CardTemplate
    @State private var size: CardSize
    @State private var renderer = CardRenderer()
    @State private var busy = false
    @State private var toast: String?
    @State private var errorText: String?

    init(spec: CardSpec) {
        self.spec = spec
        _template = State(initialValue: spec.style.template)
        _size = State(initialValue: spec.style.size)
    }

    private var request: CardRequest {
        var style = spec.style
        style.template = template
        style.size = size
        var s = spec
        s.style = style
        return CardRequest(spec: s)
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            stage
            actionBar
        }
        .panelBackground()
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(Theme.text(12))
                    .foregroundStyle(Theme.bg)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Theme.fg, in: Capsule())
                    .padding(.top, 54)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .alert("出错了", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("好") { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
        .task(id: request) {
            await render()
        }
    }

    // MARK: 顶部

    private var toolbar: some View {
        HStack(spacing: 8) {
            SegmentedPicker(items: CardTemplate.allCases,
                            title: { $0.rawValue.prefix(2).description },
                            selection: $template)
                .frame(maxWidth: .infinity)

            SegmentedPicker(items: CardSize.allCases,
                            title: { $0.rawValue },
                            selection: $size)
                .frame(width: 132)

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.fg2)
                    .padding(6)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    // MARK: 画布

    private var stage: some View {
        GeometryReader { geo in
            let ratio = size.pixels.width / size.pixels.height
            let maxW = geo.size.width - 40
            let maxH = geo.size.height - 24
            let w = min(maxW, maxH * ratio)
            let h = w / ratio

            VStack {
                Spacer(minLength: 0)
                CardWebView(renderer: renderer)
                    .frame(width: w, height: h)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: 底部

    private var actionBar: some View {
        HStack(spacing: 0) {
            Button {
                copyCaption()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.doc")
                    Text("复制文案")
                }
                .font(Theme.text(12))
                .foregroundStyle(Theme.fg2)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            Rectangle().fill(Theme.line2).frame(width: 0.5, height: 14)

            Button {
                Task { await exportPNG() }
            } label: {
                HStack(spacing: 5) {
                    if busy {
                        ProgressView().controlSize(.mini).tint(Theme.bg)
                    } else {
                        Image(systemName: "square.and.arrow.down")
                    }
                    Text(busy ? "导出中" : "存到相册")
                }
                .font(Theme.text(12, weight: .medium))
                .foregroundStyle(Theme.bg)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Theme.fg, in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .padding(.leading, 10)
            .frame(maxWidth: .infinity)
        }
        .frame(height: 52)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.line).frame(height: 0.5)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    // MARK: 动作

    private func render() async {
        do {
            _ = try await renderer.render(request)
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func exportPNG() async {
        CrashLog.mark("export:png")
        busy = true
        defer { busy = false }
        do {
            _ = try await renderer.render(request)
            let image = try await renderer.snapshot(size: size, scale: CardStyle.exportScale)
            try await PhotoSaver.save(image)
            show("已存到相册")
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func copyCaption() {
        UIPasteboard.general.string = spec.caption
        show("文案已复制")
    }

    private func show(_ text: String) {
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }
}

/// 存相册：只用「添加」权限，不要相册全读权限。
enum PhotoSaver {
    static func save(_ image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw SaverError.denied
        }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAsset(from: image)
        }
    }

    enum SaverError: LocalizedError {
        case denied
        var errorDescription: String? {
            switch self {
            case .denied: return "没有相册写入权限。去「设置 → 豆卡 → 照片」里打开。"
            }
        }
    }
}
