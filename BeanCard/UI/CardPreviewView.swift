import SwiftUI

/// 全屏沉浸式豆卡预览（方案 A 统一风格：纯文字切换条 + 渐隐细线底栏）。
struct CardPreviewView: View {
    let spec: CardSpec
    var onStyleChange: ((CardTemplate, CardSize) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    private enum PreviewSheet: Identifiable {
        case share(URL)
        case thermalPrint

        var id: String {
            switch self {
            case .share(let u): return "share-\(u.absoluteString)"
            case .thermalPrint: return "thermalPrint"
            }
        }
    }

    @State private var template: CardTemplate
    @State private var size: CardSize
    @State private var busy = false
    @State private var toast: String?
    @State private var errorText: String?
    @State private var activeSheet: PreviewSheet?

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
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.fg2)
                            .frame(width: 30, height: 30)
                            .background(Theme.panel, in: Circle())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Text(activeSpec.displayTitle)
                        .font(Theme.text(12.5, weight: .medium))
                        .foregroundStyle(Theme.fg2)
                        .lineLimit(1)

                    Spacer()
                    Color.clear.frame(width: 30, height: 30)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ScaledCardView(spec: activeSpec)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                styleStrip
                    .padding(.bottom, 74)
            }

            BrewBottomActionBar(actions: [
                BrewBottomAction(title: "存相册", emphasized: true) {
                    Task { await savePNG() }
                },
                BrewBottomAction(title: "分享") {
                    Task { @MainActor in share() }
                },
                BrewBottomAction(title: "蓝牙打印") {
                    activeSheet = .thermalPrint
                },
                BrewBottomAction(title: "文案") {
                    UIPasteboard.general.string = activeSpec.caption
                    show("文案已复制")
                },
            ])
            .disabled(busy)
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
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .share(let url):
                ShareActivitySheet(items: [url])
            case .thermalPrint:
                ThermalPrintSheet(spec: activeSpec)
                    .presentationBackground(Theme.bg)
                    .presentationDragIndicator(.visible)
            }
        }
        .alert("出错了", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("好") { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
    }

    private var styleStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(CardTemplate.allCases) { tpl in
                    let on = template == tpl
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            template = tpl
                            if tpl == .thermal && !size.isThermal { size = .thermal50x70 }
                            else if tpl != .thermal && size.isThermal { size = .portrait }
                        }
                        onStyleChange?(template, size)
                    } label: {
                        Text(tpl.shortTitle)
                            .font(Theme.text(12, weight: on ? .semibold : .regular))
                            .foregroundStyle(on ? Theme.fg : Theme.fg3)
                            .padding(.bottom, 3)
                            .overlay(alignment: .bottom) {
                                if on { Rectangle().fill(Theme.fg).frame(height: 1.5) }
                            }
                    }
                    .buttonStyle(.plain)
                }

                Rectangle().fill(Theme.line2).frame(width: 1, height: 11)

                ForEach(CardSize.allCases) { sz in
                    let on = size == sz
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) { size = sz }
                        onStyleChange?(template, size)
                    } label: {
                        Text(sz.shortLabel)
                            .font(Theme.monoSmall)
                            .foregroundStyle(on ? Theme.fg : Theme.fg3)
                            .padding(.bottom, 3)
                            .overlay(alignment: .bottom) {
                                if on { Rectangle().fill(Theme.fg).frame(height: 1.5) }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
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

    @MainActor
    private func share() {
        do { activeSheet = .share(try CardExporter.writeTempPNG(spec: activeSpec)) }
        catch { errorText = error.localizedDescription }
    }

    @MainActor
    private func printPDF() {
        do { try CardExporter.presentAirPrint(spec: activeSpec) }
        catch { errorText = error.localizedDescription }
    }

    private func show(_ text: String) {
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }
}
