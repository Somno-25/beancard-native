import SwiftUI
import UIKit

// MARK: - brew-guide 标志性缩略图（56px 小圆角 + 右下角带底色描边状态点）

struct PhotoThumbView: View {
    let image: UIImage?
    let fallbackText: String
    var size: CGFloat = 56
    var cornerRadius: CGFloat = Theme.rThumb
    var statusDotColor: Color? = nil

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Theme.panel)
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipped()
                } else {
                    Text(String(fallbackText.prefix(1)))
                        .font(.system(size: max(12, size * 0.25), weight: .medium))
                        .foregroundStyle(Theme.fg3)
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Theme.line, lineWidth: 0.6)
            )

            if let dot = statusDotColor {
                Circle()
                    .fill(dot)
                    .frame(width: 9, height: 9)
                    .overlay(
                        Circle().stroke(Theme.bg, lineWidth: 2)
                    )
                    .offset(x: 2, y: 2)
            }
        }
    }
}

// MARK: - 迷你豆卡封面（专为 56–64pt 小缩略图设计的纯 SwiftUI 轻量豆卡，60fps 零离屏渲染开销）

struct MiniBeanCardThumb: View {
    let title: String
    let badge: String
    let subline: String
    var template: CardTemplate = .paper
    var isGreen: Bool = false
    var size: CGFloat = 56
    var cornerRadius: CGFloat = Theme.rThumb
    var statusDotColor: Color? = nil

    private var cardBg: Color {
        switch template {
        case .paper:   return Color(hex: 0xF7F3EB)
        case .archive: return Color(hex: 0x181614)
        case .thermal: return Color.white
        }
    }

    private var primaryInk: Color {
        switch template {
        case .paper:   return Color(hex: 0x1C1917)
        case .archive: return Color(hex: 0xEFE8DC)
        case .thermal: return Color.black
        }
    }

    private var secondaryInk: Color {
        switch template {
        case .paper:   return Color(hex: 0x7A7268)
        case .archive: return Color(hex: 0xC6A468)
        case .thermal: return Color.black
        }
    }

    private var borderColor: Color {
        switch template {
        case .paper:   return Color(hex: 0x1C1917).opacity(0.16)
        case .archive: return Color(hex: 0xC6A468).opacity(0.45)
        case .thermal: return Color.black.opacity(0.85)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack(alignment: .bottomTrailing) {
            VStack(alignment: .leading, spacing: 0) {
                if template == .thermal {
                    Text(badge.isEmpty ? (isGreen ? "生豆" : "豆卡") : badge)
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 2.5)
                        .background(Color.black)
                } else {
                    HStack(spacing: 2) {
                        Text(badge.isEmpty ? (isGreen ? "生豆" : "豆卡") : badge)
                            .font(.system(size: 7.5, weight: .semibold))
                            .foregroundStyle(secondaryInk)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if isGreen {
                            Circle()
                                .fill(Color(hex: 0x4A7C59))
                                .frame(width: 4, height: 4)
                        }
                    }
                    .padding(.horizontal, 5)
                    .padding(.top, 4.5)
                    .padding(.bottom, 2)
                }

                Text(shortTitle)
                    .font(.system(size: size >= 60 ? 10.5 : 9.8,
                                  weight: .semibold,
                                  design: template == .thermal ? .default : .serif))
                    .foregroundStyle(primaryInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.78)
                    .lineSpacing(0.8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .padding(.horizontal, 5)

                if !shortSubline.isEmpty {
                    Rectangle()
                        .fill(borderColor)
                        .frame(height: 0.5)
                        .padding(.horizontal, 5)
                    Text(shortSubline)
                        .font(.system(size: 7, weight: .medium))
                        .foregroundStyle(secondaryInk.opacity(0.9))
                        .lineLimit(1)
                        .padding(.horizontal, 5)
                        .padding(.top, 2)
                        .padding(.bottom, 3.5)
                }
            }
            .frame(width: size, height: size)
            .background(cardBg)
            .clipShape(shape)
            .overlay(shape.strokeBorder(borderColor, lineWidth: template == .thermal ? 1.0 : 0.7))

            if let dot = statusDotColor {
                Circle()
                    .fill(dot)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Theme.bg, lineWidth: 1.6))
                    .offset(x: 2.5, y: 2.5)
            }
        }
        .frame(width: size, height: size)
    }

    private var shortTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "未命名" : t
    }

    private var shortSubline: String {
        subline.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// 统一豆子封面：按用户设置（默认「迷你豆卡」，可选「实拍照片」）渲染，无图时始终回退到迷你豆卡。
struct BeanCoverThumb: View {
    let photo: UIImage?
    let title: String
    let badge: String
    let subline: String
    var template: CardTemplate = .paper
    var isGreen: Bool = false
    var thumbStyle: ThumbStyle = .card
    var size: CGFloat = 56
    var cornerRadius: CGFloat = Theme.rThumb
    var statusDotColor: Color? = nil

    var body: some View {
        if thumbStyle == .photo, let photo {
            PhotoThumbView(image: photo,
                           fallbackText: title,
                           size: size,
                           cornerRadius: cornerRadius,
                           statusDotColor: statusDotColor)
        } else {
            MiniBeanCardThumb(title: title,
                              badge: badge,
                              subline: subline,
                              template: template,
                              isGreen: isGreen,
                              size: size,
                              cornerRadius: cornerRadius,
                              statusDotColor: statusDotColor)
        }
    }
}

// MARK: - brew-guide 1em 赏味期微环（FlavorStatusRing 原生复刻）

struct FlavorStatusRing: View {
    let info: BeanPhaseInfo
    var isFinished: Bool = false
    var size: CGFloat = 13

    var body: some View {
        ZStack {
            if isFinished {
                Circle()
                    .stroke(Theme.fg3.opacity(0.35), lineWidth: 1.4)
                Path { p in
                    p.move(to: CGPoint(x: size * 0.32, y: size * 0.68))
                    p.addLine(to: CGPoint(x: size * 0.68, y: size * 0.32))
                }
                .stroke(Theme.fg3.opacity(0.35), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            } else if info.phase == .declining {
                Circle()
                    .stroke(Theme.fg3.opacity(0.45),
                            style: StrokeStyle(lineWidth: 1.4, dash: [2.2, 2.2]))
            } else {
                let color = Theme.phaseColor(info.phase)
                // 养豆顺时针进满，赏味显示剩余比例
                let arc: CGFloat = info.phase == .resting
                    ? CGFloat(max(0.12, info.progress))
                    : CGFloat(max(0.08, 1.0 - info.progress))

                Circle()
                    .stroke(color.opacity(0.22), lineWidth: 1.6)
                Circle()
                    .trim(from: 0, to: arc)
                    .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - brew-guide 标志性渐隐细线底栏（BottomActionBar）

struct BrewBottomAction: Identifiable {
    let id = UUID()
    let title: String
    var icon: String? = nil
    var emphasized: Bool = false
    let action: () -> Void
}

/// 顶部柔和渐隐蒙版 + 贯穿左右极细横线中间嵌纯文字操作（方案 A 的核心空气感来源）。
struct BrewBottomActionBar: View {
    let actions: [BrewBottomAction]

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg],
                           startPoint: .top,
                           endPoint: .bottom)
                .frame(height: 28)
                .allowsHitTesting(false)

            HStack(spacing: 0) {
                Rectangle().fill(Theme.line).frame(height: 0.6)

                HStack(spacing: 0) {
                    ForEach(Array(actions.enumerated()), id: \.element.id) { idx, item in
                        if idx > 0 {
                            Rectangle()
                                .fill(Theme.line)
                                .frame(width: 14, height: 0.6)
                                .padding(.horizontal, 10)
                        }
                        Button(action: item.action) {
                            HStack(spacing: 4) {
                                if let icon = item.icon {
                                    Image(systemName: icon)
                                        .font(.system(size: 11, weight: .medium))
                                }
                                Text(item.title)
                                    .font(Theme.text(12.5, weight: .medium))
                                    .fixedSize()
                            }
                            .foregroundStyle(item.emphasized ? Theme.fg : Theme.fg2)
                            .padding(.horizontal, 6)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)

                Rectangle().fill(Theme.line).frame(height: 0.6)
            }
            .padding(.bottom, 2)
            .background(Theme.bg)
        }
    }
}

// MARK: - 克制的触觉确认反馈（仅用于关键状态变化）

enum Haptics {
    static func light() {
        let g = UIImpactFeedbackGenerator(style: .light)
        g.impactOccurred()
    }

    static func success() {
        let g = UINotificationFeedbackGenerator()
        g.notificationOccurred(.success)
    }
}

// MARK: - 虚线下划线可点数值（brew-guide RemainingEdit 灵魂）

struct DashedValueLabel: View {
    let text: String
    var showDash: Bool = true

    var body: some View {
        Text(text)
            .monospacedDigit()
            .overlay(alignment: .bottom) {
                if showDash {
                    DashedLine()
                        .stroke(Theme.fg3.opacity(0.75), style: StrokeStyle(lineWidth: 0.9, dash: [2.5, 2]))
                        .frame(height: 1)
                        .offset(y: 1)
                }
            }
    }
}

private struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.width, y: rect.midY))
        return p
    }
}

// MARK: - brew-guide 左 64px 灰标签平铺详情行（无卡片套娃）

struct BrewKVRow<Content: View>: View {
    let label: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(Theme.text(12, weight: .medium))
                .foregroundStyle(Theme.fg3)
                .frame(width: 60, alignment: .leading)
                .padding(.top, 1)

            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 表单控件（克制无硬描边风）

struct FieldRow: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var keyboard: UIKeyboardType = .default
    var mono: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(Theme.text(11, weight: .medium))
                .foregroundStyle(Theme.fg3)
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.fg3.opacity(0.55)))
                .font(mono ? Theme.mono : Theme.text(13))
                .foregroundStyle(Theme.fg)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
        }
    }
}

/// 数值输入：双向同步 `Double` 与输入文本，清空时正确归零。
struct NumberRow: View {
    let label: String
    @Binding var value: Double
    var unit: String = ""
    var decimal: Bool = false

    @State private var text: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(Theme.text(11, weight: .medium))
                .foregroundStyle(Theme.fg3)
            HStack(spacing: 4) {
                TextField("0", text: $text)
                    .font(Theme.mono)
                    .foregroundStyle(Theme.fg)
                    .keyboardType(decimal ? .decimalPad : .numberPad)
                    .focused($focused)
                    .onChange(of: text) { _, newValue in
                        let cleaned = newValue.filter { decimal ? "0123456789.".contains($0) : $0.isNumber }
                        if cleaned != newValue { text = cleaned }
                        if cleaned.isEmpty {
                            value = 0
                        } else if let d = Double(cleaned) {
                            value = d
                        }
                    }
                if !unit.isEmpty {
                    Text(unit).font(Theme.text(11)).foregroundStyle(Theme.fg3)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
        }
        .onAppear { syncFromValue() }
        .onChange(of: value) { _, _ in
            if !focused { syncFromValue() }
        }
    }

    private func syncFromValue() {
        if value <= 0 {
            text = ""
        } else {
            text = decimal ? String(format: "%.1f", value) : String(Int(value.rounded()))
        }
    }
}

/// 极轻分段选择器（设置页 / 抽屉用）。
struct SegmentedPicker<T: Hashable>: View {
    let items: [T]
    let title: (T) -> String
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.self) { item in
                let on = selection == item
                Button {
                    withAnimation(.easeOut(duration: 0.14)) {
                        selection = item
                    }
                } label: {
                    Text(title(item))
                        .font(Theme.text(12, weight: on ? .medium : .regular))
                        .foregroundStyle(on ? Theme.fg : Theme.fg3)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(on ? Theme.panel2 : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6))
                        .shadow(color: on ? Color.black.opacity(0.05) : .clear, radius: 2, y: 1)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// 风味选择器（brew-guide 小圆角轻灰标签 + 自定义风味输入）。
struct FlavorChips: View {
    @Binding var selected: [String]
    let maxCount: Int

    @State private var customInput = ""

    private var customSelected: [String] {
        let presetSet = Set(Flavor.allCases.map(\.rawValue))
        return selected.filter { !presetSet.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if !customSelected.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(customSelected, id: \.self) { word in
                        Button {
                            selected.removeAll { $0 == word }
                        } label: {
                            HStack(spacing: 4) {
                                Text(word).font(Theme.text(12, weight: .medium))
                                Image(systemName: "xmark").font(.system(size: 8.5, weight: .semibold))
                            }
                            .foregroundStyle(Theme.bg)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(Theme.fg, in: RoundedRectangle(cornerRadius: 4))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            FlowLayout(spacing: 6) {
                ForEach(Flavor.allCases) { f in
                    let on = selected.contains(f.rawValue)
                    Button {
                        if on {
                            selected.removeAll { $0 == f.rawValue }
                        } else if selected.count < maxCount {
                            selected.append(f.rawValue)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color(hex: UInt32(f.hex, radix: 16) ?? 0))
                                .frame(width: 5, height: 5)
                            Text(f.rawValue).font(Theme.text(12))
                        }
                        .foregroundStyle(on ? Theme.bg : Theme.fg2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(on ? Theme.fg : Theme.panel, in: RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                    .opacity(!on && selected.count >= maxCount ? 0.36 : 1)
                }
            }

            if selected.count < maxCount {
                HStack(spacing: 8) {
                    TextField("", text: $customInput,
                              prompt: Text("输入自定义风味，逗号分隔（如 白桃、佛手柑）").foregroundStyle(Theme.fg3.opacity(0.6)))
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.fg)
                        .submitLabel(.done)
                        .onSubmit { addCustom() }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))

                    Button("添加") { addCustom() }
                        .font(Theme.text(12, weight: .medium))
                        .foregroundStyle(canAddCustom ? Theme.fg : Theme.fg3)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                        .buttonStyle(.plain)
                        .disabled(!canAddCustom)
                }
            }
        }
    }

    private var canAddCustom: Bool {
        let t = customInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.isEmpty && selected.count < maxCount && !selected.contains(t)
    }

    private func addCustom() {
        let parts = customInput
            .components(separatedBy: CharacterSet(charactersIn: ",，、/· "))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        for word in parts {
            guard selected.count < maxCount else { break }
            if !selected.contains(word) {
                selected.append(String(word.prefix(10)))
            }
        }
        customInput = ""
    }
}

/// 五维滑块。
struct DimSlider: View {
    let label: String
    @Binding var value: Double

    var body: some View {
        HStack(spacing: 10) {
            Text(label)
                .font(Theme.text(12))
                .foregroundStyle(Theme.fg2)
                .frame(width: 52, alignment: .leading)

            Slider(value: $value, in: 0...10, step: 0.2)
                .tint(Theme.fg)

            Text(String(format: "%.1f", value))
                .font(Theme.monoSmall)
                .foregroundStyle(Theme.fg3)
                .frame(width: 30, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - 布局与标题

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack {
            Text(text)
                .font(Theme.text(11.5, weight: .medium))
                .foregroundStyle(Theme.fg3)
            Spacer()
            if let trailing, !trailing.isEmpty {
                Text(trailing).font(Theme.monoSmall).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.top, 18)
        .padding(.bottom, 7)
    }
}

// MARK: - 通用弹窗工具

struct ShareActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct FullImageViewer: View {
    let image: UIImage
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(12)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(.white)
                }
            }
        }
    }
}

// MARK: - brew-guide 3 步纯底线呼吸感表单组件

/// 顶部进度条：左返回箭头（44pt 热区） + 4pt 圆角极细进度条 + 右侧 `1/3` 步数指示。
struct BrewStepHeader: View {
    let step: Int
    let total: Int
    var onBack: () -> Void

    private var progress: CGFloat {
        guard total > 0 else { return 0 }
        return min(1, max(0, CGFloat(step) / CGFloat(total)))
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "arrow.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.fg)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, -10)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.panel)
                    Capsule()
                        .fill(Theme.fg)
                        .frame(width: geo.size.width * progress)
                        .animation(.easeInOut(duration: 0.25), value: step)
                }
            }
            .frame(height: 4)

            Text("\(step)/\(total)")
                .font(Theme.monoSmall)
                .foregroundStyle(Theme.fg2)
                .frame(width: 28, alignment: .trailing)
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

/// 底部双圆胶囊：`[✓ 完成]`（随时可快速保存）+ `[→]`（下一步），到最后一步合二为一。
struct BrewStepFooter: View {
    let step: Int
    let total: Int
    let canSave: Bool
    var onSave: () -> Void
    var onNext: () -> Void

    private var isLast: Bool { step >= total }

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg],
                           startPoint: .top,
                           endPoint: .bottom)
                .frame(height: 22)
                .allowsHitTesting(false)

            HStack(spacing: 10) {
                if !isLast {
                    Button(action: onSave) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                            Text("完成")
                                .font(Theme.text(13.5, weight: .medium))
                        }
                        .foregroundStyle(canSave ? Theme.fg : Theme.fg3)
                        .padding(.horizontal, 18)
                        .frame(height: 46)
                        .background(Theme.panel2, in: Capsule())
                        .opacity(canSave ? 1 : 0.5)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSave)

                    Button(action: onNext) {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.bg)
                            .frame(width: 46, height: 46)
                            .background(Theme.fg, in: Circle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(action: onSave) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                            Text("完成")
                                .font(Theme.text(14, weight: .medium))
                        }
                        .foregroundStyle(canSave ? Theme.bg : Theme.fg3)
                        .padding(.horizontal, 30)
                        .frame(height: 46)
                        .background(canSave ? Theme.fg : Theme.panel2, in: Capsule())
                        .opacity(canSave ? 1 : 0.55)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSave)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
            .padding(.bottom, 12)
            .background(Theme.bg)
        }
    }
}

/// 纯透明底线输入框（复刻 brew-guide `AutocompleteInput` 无灰框手账视觉）。
struct BrewUnderlineField: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var required: Bool = false
    var mono: Bool = false

    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 3) {
                Text(label)
                    .font(Theme.text(11.5, weight: .medium))
                    .foregroundStyle(Theme.fg3)
                if required {
                    Text("*")
                        .font(Theme.text(11.5, weight: .bold))
                        .foregroundStyle(Theme.red)
                }
            }

            HStack(spacing: 6) {
                TextField("", text: $text,
                          prompt: Text(placeholder).foregroundStyle(Theme.fg3.opacity(0.55)))
                    .font(mono ? Theme.mono : Theme.text(14.5))
                    .foregroundStyle(Theme.fg)
                    .focused($focused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                if !text.isEmpty && focused {
                    Button { text = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.fg3.opacity(0.65))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 6)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(focused ? Theme.fg : Theme.line2)
                    .frame(height: focused ? 1.1 : 0.7)
                    .animation(.easeOut(duration: 0.14), value: focused)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 纯透明底线数值输入框（克数 / 价格 / 评分）。
struct BrewUnderlineNumberField: View {
    let label: String
    @Binding var value: Double
    var unit: String = ""
    var decimal: Bool = false
    var placeholder: String = "0"

    @State private var raw: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(Theme.text(11.5, weight: .medium))
                .foregroundStyle(Theme.fg3)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField("", text: $raw,
                          prompt: Text(placeholder).foregroundStyle(Theme.fg3.opacity(0.55)))
                    .font(Theme.text(14.5).monospacedDigit())
                    .foregroundStyle(Theme.fg)
                    .keyboardType(decimal ? .decimalPad : .numberPad)
                    .focused($focused)
                    .onChange(of: raw) { _, s in
                        let cleaned = s.filter { $0.isNumber || (decimal && $0 == ".") }
                        if cleaned != s { raw = cleaned }
                        value = Double(cleaned) ?? 0
                    }
                if !unit.isEmpty {
                    Text(unit)
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.fg3)
                }
            }
            .padding(.vertical, 6)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(focused ? Theme.fg : Theme.line2)
                    .frame(height: focused ? 1.1 : 0.7)
                    .animation(.easeOut(duration: 0.14), value: focused)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { syncRaw(value) }
        .onChange(of: value) { _, newVal in
            if !focused { syncRaw(newVal) }
        }
    }

    private func syncRaw(_ v: Double) {
        if v == 0 { raw = "" }
        else if decimal { raw = v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v) }
        else { raw = String(Int(v.rounded())) }
    }
}

/// 纯透明底线多行输入框（备注 / 豆卡短句）。
struct BrewUnderlineTextArea: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var trailing: String? = nil

    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(Theme.text(11.5, weight: .medium))
                    .foregroundStyle(Theme.fg3)
                Spacer()
                if let trailing {
                    Text(trailing)
                        .font(Theme.monoSmall)
                        .foregroundStyle(Theme.fg3)
                }
            }

            TextField("", text: $text,
                      prompt: Text(placeholder).foregroundStyle(Theme.fg3.opacity(0.55)),
                      axis: .vertical)
                .font(Theme.text(13.5))
                .foregroundStyle(Theme.fg)
                .lineLimit(2...6)
                .focused($focused)
                .padding(.vertical, 6)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(focused ? Theme.fg : Theme.line2)
                        .frame(height: focused ? 1.1 : 0.7)
                        .animation(.easeOut(duration: 0.14), value: focused)
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// brew-guide `FlavorInfo.tsx` 原生复刻：已选胶囊（点 × 删除）+ 底线输入 + 圆形黑底「添加」+ 常用风味速选。
struct BrewUnderlineFlavorStep: View {
    @Binding var selected: [String]
    var maxCount: Int = 5

    @State private var input = ""
    @FocusState private var focused: Bool

    private var suggestions: [String] {
        Flavor.allCases.map(\.rawValue).filter { !selected.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("已选风味标签")
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)
                    Spacer()
                    Text("\(selected.count)/\(maxCount)")
                        .font(Theme.monoSmall)
                        .foregroundStyle(Theme.fg3)
                }

                if selected.isEmpty {
                    Text("尚未添加风味标签")
                        .font(Theme.text(13.5))
                        .foregroundStyle(Theme.fg3.opacity(0.7))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Theme.line2).frame(height: 0.7)
                        }
                } else {
                    FlowLayout(spacing: 8) {
                        ForEach(selected, id: \.self) { tag in
                            HStack(spacing: 6) {
                                Text(tag)
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                                Button {
                                    withAnimation(.easeOut(duration: 0.14)) {
                                        selected.removeAll { $0 == tag }
                                    }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(Theme.fg3)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Theme.panel2, in: Capsule())
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("添加风味标签")
                    .font(Theme.text(11.5, weight: .medium))
                    .foregroundStyle(Theme.fg3)

                HStack(spacing: 12) {
                    TextField("", text: $input,
                              prompt: Text("例如：柑橘、白桃、茉莉").foregroundStyle(Theme.fg3.opacity(0.55)))
                        .font(Theme.text(14.5))
                        .foregroundStyle(Theme.fg)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { commitInput() }
                        .padding(.vertical, 6)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(focused ? Theme.fg : Theme.line2)
                                .frame(height: focused ? 1.1 : 0.7)
                        }

                    Button {
                        commitInput()
                    } label: {
                        Text("添加")
                            .font(Theme.text(12.5, weight: .medium))
                            .foregroundStyle(Theme.bg)
                            .padding(.horizontal, 16)
                            .frame(height: 36)
                            .background(Theme.fg, in: Capsule())
                            .opacity(input.trimmingCharacters(in: .whitespaces).isEmpty || selected.count >= maxCount ? 0.35 : 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || selected.count >= maxCount)
                }
            }

            if !suggestions.isEmpty && selected.count < maxCount {
                VStack(alignment: .leading, spacing: 10) {
                    Text("常用风味速选")
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)

                    FlowLayout(spacing: 7) {
                        ForEach(suggestions.prefix(24), id: \.self) { tag in
                            Button {
                                addTag(tag)
                            } label: {
                                Text(tag)
                                    .font(Theme.text(12))
                                    .foregroundStyle(Theme.fg2)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(Theme.panel, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func commitInput() {
        let parts = input
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: "、", with: ",")
            .replacingOccurrences(of: "/", with: ",")
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        for p in parts { addTag(p) }
        input = ""
    }

    private func addTag(_ tag: String) {
        guard !tag.isEmpty, !selected.contains(tag), selected.count < maxCount else { return }
        Haptics.light()
        withAnimation(.easeOut(duration: 0.14)) {
            selected.append(tag)
        }
    }
}
