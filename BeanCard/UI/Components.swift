import SwiftUI
import UIKit

// MARK: - 缩略图

/// brew-guide 风格缩略块：有照片显照片，无照片显克制的文字首字块。
struct PhotoThumbView: View {
    let image: UIImage?
    let fallbackText: String
    var size: CGFloat = 46
    var cornerRadius: CGFloat = Theme.rThumb

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(Theme.panel3)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipped()
            } else {
                Text(String(fallbackText.prefix(1)))
                    .font(.system(size: size * 0.34, weight: .medium, design: .serif))
                    .foregroundStyle(Theme.fg2)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(Theme.line, lineWidth: 0.5)
        )
    }
}

// MARK: - 列表行

/// brew-guide 风格列表行：左圆角缩略图、中间标题+meta+风味、右侧状态点或快捷操作。
struct BeanRow<Trailing: View>: View {
    let title: String
    let meta: String
    let thumbnail: UIImage?
    let phase: BeanPhase?
    var note: String? = nil
    var dimmed: Bool = false
    @ViewBuilder var trailing: () -> Trailing

    init(title: String,
         meta: String,
         thumbnail: UIImage? = nil,
         phase: BeanPhase? = nil,
         note: String? = nil,
         dimmed: Bool = false,
         @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.meta = meta
        self.thumbnail = thumbnail
        self.phase = phase
        self.note = note
        self.dimmed = dimmed
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: 11) {
            PhotoThumbView(image: thumbnail, fallbackText: title, size: 46)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(Theme.text(13.5, weight: .medium))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(1)
                    if let phase {
                        Circle()
                            .fill(Theme.phaseColor(phase))
                            .frame(width: 6, height: 6)
                    }
                }

                if !meta.isEmpty {
                    Text(meta)
                        .font(Theme.text(11.5))
                        .foregroundStyle(Theme.fg3)
                        .lineLimit(1)
                }

                if let note, !note.isEmpty {
                    Text(note)
                        .font(Theme.text(11))
                        .foregroundStyle(Theme.fg2)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            trailing()
        }
        .padding(.vertical, 10)
        .opacity(dimmed ? 0.52 : 1)
        .contentShape(Rectangle())
    }
}

// MARK: - 表单控件

struct FieldRow: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var keyboard: UIKeyboardType = .default
    var mono: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg3)
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.fg3.opacity(0.6)))
                .font(mono ? Theme.mono : Theme.text(13))
                .foregroundStyle(Theme.fg)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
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
            Text(label).font(Theme.text(11)).foregroundStyle(Theme.fg3)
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
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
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

/// 分段控件（模板、尺寸、主题共用）。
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
                        .foregroundStyle(on ? Theme.bg : Theme.fg2)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(on ? Theme.fg : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line, lineWidth: 0.5))
    }
}

/// 风味选择器：常用预设 + 自定义输入（解决 AI 识别出的新风味无法展示和修改的问题）。
struct FlavorChips: View {
    @Binding var selected: [String]
    let maxCount: Int

    @State private var customInput = ""

    private var customSelected: [String] {
        let presetSet = Set(Flavor.allCases.map(\.rawValue))
        return selected.filter { !presetSet.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 已选自定义风味（点一下移除）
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
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Theme.fg, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 12 个常用风味预设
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
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(on ? Theme.fg : Theme.panel2, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.line, lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                    .opacity(!on && selected.count >= maxCount ? 0.38 : 1)
                }
            }

            // 添加自定义风味词
            if selected.count < maxCount {
                HStack(spacing: 8) {
                    TextField("", text: $customInput,
                              prompt: Text("添加自定义风味（如 白桃、佛手柑、红茶）").foregroundStyle(Theme.fg3.opacity(0.65)))
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.fg)
                        .submitLabel(.done)
                        .onSubmit { addCustom() }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))

                    Button("添加") { addCustom() }
                        .font(Theme.text(12, weight: .medium))
                        .foregroundStyle(canAddCustom ? Theme.bg : Theme.fg3)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(canAddCustom ? Theme.fg : Theme.panel3, in: RoundedRectangle(cornerRadius: 8))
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
                .font(.system(size: 11, weight: .medium))
                .tracking(0.8)
                .foregroundStyle(Theme.fg3)
            Spacer()
            if let trailing, !trailing.isEmpty {
                Text(trailing).font(Theme.monoSmall).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.top, 16)
        .padding(.bottom, 7)
    }
}

// MARK: - 通用弹窗工具（系统分享 / 全屏看原图）

struct ShareActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// 全屏查看生豆标签原图或豆袋照片。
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
