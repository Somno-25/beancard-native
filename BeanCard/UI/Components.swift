import SwiftUI

// MARK: - 列表行

/// brew-guide 的列表行：左边 44pt 缩略块、中间两行、右下角语义色点。
struct BeanRow: View {
    let title: String
    let meta: String
    let badge: String?          // 左缩略块里的字（通常是名字首字）
    let phase: BeanPhase?
    var note: String? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.rThumb)
                    .fill(Theme.panel3)
                Text(badge ?? String(title.prefix(1)))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.fg2)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Theme.text(13, weight: .medium))
                    .foregroundStyle(Theme.fg)
                    .lineLimit(1)

                Text(meta)
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.fg3)
                    .lineLimit(1)

                if let note, !note.isEmpty {
                    Text(note)
                        .font(Theme.text(11))
                        .foregroundStyle(Theme.fg2)
                        .lineLimit(1)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Theme.panel3.opacity(0.6), in: RoundedRectangle(cornerRadius: 3))
                }
            }

            Spacer(minLength: 4)

            if let phase {
                Circle()
                    .fill(Theme.phaseColor(phase))
                    .frame(width: 7, height: 7)
                    .padding(.top, 5)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

// MARK: - 表单控件

/// 「标签 + 输入框」两行式，和网页版 v2 的 .f 一致。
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
            TextField(placeholder, text: $text)
                .font(mono ? Theme.mono : Theme.text(13))
                .foregroundStyle(Theme.fg)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))
        }
    }
}

/// 数值输入（海拔、克数、价格），带单位说明。
struct NumberRow: View {
    let label: String
    @Binding var value: Double
    var unit: String = ""
    var decimal: Bool = false

    @State private var text: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(Theme.text(11)).foregroundStyle(Theme.fg3)
            HStack(spacing: 4) {
                TextField("0", text: $text)
                    .font(Theme.mono)
                    .foregroundStyle(Theme.fg)
                    .keyboardType(decimal ? .decimalPad : .numberPad)
                    .onChange(of: text) { _, newValue in
                        let cleaned = newValue.filter { "0123456789.".contains($0) }
                        if let d = Double(cleaned) { value = d }
                    }
                if !unit.isEmpty {
                    Text(unit).font(Theme.text(11)).foregroundStyle(Theme.fg3)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))
        }
        .onAppear {
            if text.isEmpty && value > 0 {
                text = decimal ? String(format: "%.1f", value) : String(Int(value))
            }
        }
    }
}

/// 分段控件（模板、尺寸、烘焙度共用）。
struct SegmentedPicker<T: Hashable>: View {
    let items: [T]
    let title: (T) -> String
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                Button {
                    selection = item
                } label: {
                    Text(title(item))
                        .font(Theme.text(12, weight: selection == item ? .medium : .regular))
                        .foregroundStyle(selection == item ? Theme.bg : Theme.fg2)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(selection == item ? Theme.fg : Color.clear,
                                   in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// 风味胶囊：选中就是实心白底黑字，最多 5 个。
struct FlavorChips: View {
    @Binding var selected: [String]
    let maxCount: Int

    var body: some View {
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
                        Circle().fill(Color(hex: UInt32(f.hex, radix: 16) ?? 0)).frame(width: 5, height: 5)
                        Text(f.rawValue).font(Theme.text(12))
                    }
                    .foregroundStyle(on ? Theme.bg : Theme.fg2)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(on ? Theme.fg : Theme.panel3, in: Capsule())
                }
                .buttonStyle(.plain)
                .opacity(!on && selected.count >= maxCount ? 0.4 : 1)
            }
        }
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
                .frame(width: 56, alignment: .leading)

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

// MARK: - 布局

/// 自动换行的流式布局，风味胶囊用它。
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

// MARK: - 区块标题

struct SectionTitle: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack {
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .tracking(1.2)
                .foregroundStyle(Theme.fg3)
            Spacer()
            if let trailing {
                Text(trailing).font(Theme.monoSmall).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 6)
    }
}
