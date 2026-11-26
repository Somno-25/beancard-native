import SwiftUI

/// 全屏沉浸式卡片预览（纯 SwiftUI，零 WKWebView）。
struct CardPreviewView: View {
    let spec: CardSpec
    var onStyleChange: ((CardTemplate, CardSize) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var template: CardTemplate
    @State private var size: CardSize
    @State private var busy = false
    @State private var toast: String?
    @State private var errorText: String?
    @State private var shareURL: URL?

    init(spec: CardSpec,
         initialTemplate: CardTemplate? = nil,
         initialSize: CardSize? = nil,
         onStyleChange: ((CardTemplate, CardSize) -> Void)? = nil) {
        self.spec = spec
        self.onStyleChange = onStyleChange
        _template = State(initialValue: initialTemplate ?? spec.style.template)
        _size = State(initialValue: initialSize ?? spec.style.size)
    }

    private var activeSpec: CardSpec {
        var s = spec
        s.style = CardStyle(template: template, size: size)
        return s
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            sizeBar

            ScaledCardView(spec: activeSpec)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            actionBar
        }
        .panelBackground()
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(Theme.text(12, weight: .medium))
                    .foregroundStyle(Theme.bg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Theme.fg, in: Capsule())
                    .padding(.top, 56)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .sheet(item: Binding(get: { shareURL.map(ShareItem.init) }, set: { _ in shareURL = nil })) { item in
            ShareActivitySheet(items: [item.url])
        }
        .alert("出错了", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("好") { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            SegmentedPicker(items: CardTemplate.allCases,
                            title: { $0.rawValue },
                            selection: Binding(
                                get: { template },
                                set: { next in
                                    template = next
                                    if next == .thermal && !size.isThermal { size = .thermal50x70 }
                                    else if next != .thermal && size.isThermal { size = .portrait }
                                    onStyleChange?(template, size)
                                }
                            ))

            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.fg2)
                    .padding(8)
                    .background(Theme.panel, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var sizeBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(CardSize.allCases) { sz in
                    let on = size == sz
                    Button {
                        size = sz
                        onStyleChange?(template, size)
                    } label: {
                        Text(sz.rawValue)
                            .font(Theme.monoSmall)
                            .foregroundStyle(on ? Theme.bg : Theme.fg2)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(on ? Theme.fg : Theme.panel2, in: Capsule())
                            .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.line, lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
        }
        .scrollIndicators(.hidden)
    }

    @MainActor
    private var actionBar: some View {
        HStack(spacing: 8) {
            barBtn("存相册", "square.and.arrow.down", primary: true) {
                Task { await savePNG() }
            }
            barBtn("分享", "square.and.arrow.up") {
                do { shareURL = try CardExporter.writeTempPNG(spec: activeSpec) }
                catch { errorText = error.localizedDescription }
            }
            barBtn("打印 PDF", "printer") {
                do { try CardExporter.presentAirPrint(spec: activeSpec) }
                catch { errorText = error.localizedDescription }
            }
            barBtn("文案", "doc.on.doc") {
                UIPasteboard.general.string = activeSpec.caption
                show("文案已复制")
            }
        }
        .disabled(busy)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.line).frame(height: 0.5)
        }
    }

    private func barBtn(_ title: String, _ icon: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 13))
                Text(title).font(Theme.text(10.5, weight: primary ? .medium : .regular))
            }
            .foregroundStyle(primary ? Theme.bg : Theme.fg)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(primary ? Theme.fg : Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(primary ? Color.clear : Theme.line, lineWidth: 0.6))
        }
        .buttonStyle(.plain)
    }

    @MainActor
    private func savePNG() async {
        CrashLog.mark("preview:export-png")
        busy = true
        defer { busy = false }
        guard let img = CardExporter.renderPNG(spec: activeSpec) else {
            errorText = "图片渲染失败。"
            return
        }
        do {
            try await PhotoSaver.save(img)
            show("已存到相册")
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func show(_ text: String) {
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }

    private struct ShareItem: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }
}
