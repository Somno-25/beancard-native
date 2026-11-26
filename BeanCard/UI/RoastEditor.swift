import SwiftUI

/// 极速「烘一炉」半高抽屉（方案 A 第三屏）：
/// 直接在生豆列表上轻盈滑出——选烘焙度 + 底线数字填出入豆重 → 失重与成本实时计算 → 底部柔和胶囊确认并直跳豆卡。
struct RoastEditor: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let batchID: UUID?
    var presetGreenID: UUID?
    var onCreated: ((UUID) -> Void)? = nil

    @State private var greenID: UUID?
    @State private var roastDate = Date()
    @State private var level: RoastLevel = .light
    @State private var inputText = "200"
    @State private var outputText = "170"
    @State private var outputEditedManually = false
    @State private var machine = ""
    @State private var notes = ""
    @State private var roastedName = ""
    @State private var loaded = false
    @State private var showDeleteConfirm = false
    @State private var showMore = false

    private var inputGrams: Double { Double(inputText) ?? 0 }
    private var outputGrams: Double { Double(outputText) ?? 0 }
    private var loss: Double? {
        guard inputGrams > 0, outputGrams > 0 else { return nil }
        return (inputGrams - outputGrams) / inputGrams
    }

    private var green: GreenBean? { store.green(greenID) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // 顶部极轻拖拽条
                Capsule()
                    .fill(Theme.line2)
                    .frame(width: 34, height: 4)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)

                // 标题与「更多设置」轻切换
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(batchID == nil
                             ? "烘一炉 · \(green?.displayTitle ?? "选择生豆")"
                             : "编辑烘焙记录")
                            .font(Theme.text(14.5, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                            .lineLimit(1)
                        if let g = green {
                            Text("生豆余量 \(Int(store.remaining(ofGreen: g.id)))g · \(CardSpec.dayFormatter.string(from: roastDate))")
                                .font(Theme.monoSmall)
                                .foregroundStyle(Theme.fg3)
                        }
                    }
                    Spacer()
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { showMore.toggle() }
                    } label: {
                        Text(showMore ? "收起" : "更多设置 ›")
                            .font(Theme.text(11.5))
                            .foregroundStyle(Theme.fg3)
                    }
                    .buttonStyle(.plain)
                }

                // 烘焙度小圆角平铺按钮（方案 A 风格）
                VStack(alignment: .leading, spacing: 7) {
                    Text("烘焙度")
                        .font(Theme.text(11, weight: .medium))
                        .foregroundStyle(Theme.fg3)
                    FlowLayout(spacing: 7) {
                        ForEach(RoastLevel.allCases) { item in
                            let on = level == item
                            Button { level = item } label: {
                                Text(item.short)
                                    .font(Theme.text(12, weight: on ? .medium : .regular))
                                    .foregroundStyle(on ? Theme.bg : Theme.fg2)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(on ? Theme.fg : Theme.panel,
                                                in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 底线数字输入：入豆生重 / 出豆熟重
                HStack(spacing: 16) {
                    underlineGramField(label: "入豆生重", text: $inputText, highlighted: false) { newInput in
                        guard !outputEditedManually, let val = Double(newInput), val > 0 else { return }
                        outputText = String(Int((val * 0.85).rounded()))
                    }
                    underlineGramField(label: "出豆熟重", text: $outputText, highlighted: true) { _ in
                        outputEditedManually = true
                    }
                }

                // 轻灰单行失重与成本条
                HStack {
                    HStack(spacing: 4) {
                        Text("失重")
                            .foregroundStyle(Theme.fg2)
                        Text(loss.map { String(format: "%.1f%%", $0 * 100) } ?? "—")
                            .fontWeight(.semibold)
                            .foregroundStyle(lossColor)
                        Text("· \(lossShortHint)")
                            .foregroundStyle(Theme.fg3)
                    }
                    Spacer()
                    if let g = green, g.pricePerKg > 0, outputGrams > 0 {
                        Text("熟豆 ¥\(Int(g.pricePerKg * inputGrams / outputGrams))/kg")
                            .foregroundStyle(Theme.fg2)
                    }
                }
                .font(Theme.text(11.5).monospacedDigit())
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))

                // 展开更多（换生豆 / 日期 / 改名 / 机台备注）
                if showMore {
                    VStack(alignment: .leading, spacing: 12) {
                        if store.greens.count > 1 && batchID == nil {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("切换生豆").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                                Menu {
                                    ForEach(store.greens) { g in
                                        Button("\(g.displayTitle) · 剩 \(Int(store.remaining(ofGreen: g.id)))g") {
                                            greenID = g.id
                                            applySuggestedWeights(for: g.id)
                                        }
                                    }
                                } label: {
                                    HStack {
                                        Text(green?.displayTitle ?? "选择生豆")
                                            .font(Theme.text(12.5))
                                            .foregroundStyle(Theme.fg)
                                        Spacer()
                                        Image(systemName: "chevron.up.chevron.down")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Theme.fg3)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 9)
                                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("烘焙日期").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                            DatePicker("", selection: $roastDate, displayedComponents: .date)
                                .labelsHidden()
                                .tint(Theme.fg)
                        }

                        if batchID == nil {
                            FieldRow(label: "熟豆名（留空默认用生豆名）",
                                     text: $roastedName,
                                     placeholder: green?.displayTitle ?? "")
                        }
                        FieldRow(label: "烘焙机", text: $machine, placeholder: "例如 KALEIDO M10")
                        FieldRow(label: "曲线备注", text: $notes, placeholder: "一爆时间、发展率…")
                    }
                    .padding(.top, 2)
                }

                // 底部按钮对（取消 / 入库并生成豆卡）
                HStack(spacing: 10) {
                    Button { dismiss() } label: {
                        Text("取消")
                            .font(Theme.text(12.5, weight: .medium))
                            .foregroundStyle(Theme.fg2)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Theme.panel, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: 112)

                    Button { save() } label: {
                        Text(batchID == nil ? "入库并生成豆卡" : "保存修改")
                            .font(Theme.text(12.5, weight: .medium))
                            .foregroundStyle(canSave ? Theme.bg : Theme.fg3)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(canSave ? Theme.fg : Theme.panel, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSave)
                }
                .padding(.top, 4)

                if batchID != nil {
                    Button { showDeleteConfirm = true } label: {
                        Text("删除这条烘焙记录")
                            .font(Theme.text(12))
                            .foregroundStyle(Theme.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 26)
        }
        .scrollIndicators(.hidden)
        .panelBackground()
        .confirmationDialog("删除这条烘焙记录？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let batchID { store.deleteRoast(batchID) }
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("产出的熟豆会保留，生豆余量会随之恢复。")
        }
        .task {
            guard !loaded else { return }
            if let batchID, let b = store.roasts.first(where: { $0.id == batchID }) {
                greenID = b.greenID
                roastDate = b.roastDate
                level = b.level
                inputText = String(Int(b.inputGrams))
                outputText = String(Int(b.outputGrams))
                outputEditedManually = true
                machine = b.machine
                notes = b.notes
                roastedName = b.roastedName
                showMore = !b.machine.isEmpty || !b.notes.isEmpty
            } else if let gid = presetGreenID ?? store.greens.first?.id {
                greenID = gid
                applySuggestedWeights(for: gid)
            }
            loaded = true
        }
    }

    private var canSave: Bool {
        batchID != nil || (green != nil && inputGrams > 0 && outputGrams > 0)
    }

    private func applySuggestedWeights(for gid: UUID) {
        let remain = store.remaining(ofGreen: gid)
        let suggest: Double = remain > 0 ? min(200, max(50, remain)) : 200
        inputText = String(Int(suggest.rounded()))
        outputText = String(Int((suggest * 0.85).rounded()))
        outputEditedManually = false
    }

    private func underlineGramField(label: String,
                                    text: Binding<String>,
                                    highlighted: Bool,
                                    onEdit: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg3)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField("0", text: text)
                    .font(.system(size: 20, weight: highlighted ? .semibold : .medium).monospacedDigit())
                    .foregroundStyle(Theme.fg)
                    .keyboardType(.numberPad)
                    .onChange(of: text.wrappedValue) { _, newValue in
                        let cleaned = newValue.filter { $0.isNumber }
                        if cleaned != newValue { text.wrappedValue = cleaned }
                        onEdit(cleaned)
                    }
                Text("g")
                    .font(Theme.text(12))
                    .foregroundStyle(Theme.fg3)
            }
            .padding(.bottom, 6)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(highlighted ? Theme.fg : Theme.line2)
                    .frame(height: highlighted ? 1.2 : 0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var lossColor: Color {
        guard let loss else { return Theme.fg3 }
        switch loss {
        case ..<0.10: return Theme.blue
        case 0.10..<0.18: return Theme.fg
        case 0.18..<0.22: return Theme.amber
        default: return Theme.red
        }
    }

    private var lossShortHint: String {
        guard let loss else { return "待计算" }
        switch loss {
        case ..<0.10: return "偏低"
        case 0.10..<0.18: return "正常区间"
        case 0.18..<0.22: return "偏深"
        default: return "偏高"
        }
    }

    private func save() {
        CrashLog.mark("save:roast")
        if let batchID {
            store.updateRoast(batchID) { b in
                b.roastDate = roastDate
                b.level = level
                b.inputGrams = inputGrams
                b.outputGrams = outputGrams
                b.machine = machine
                b.notes = notes
            }
            dismiss()
            return
        }

        guard let green else { return }
        let bean = store.commitRoast(green: green,
                                     roastDate: roastDate,
                                     level: level,
                                     inputGrams: inputGrams,
                                     outputGrams: outputGrams,
                                     roastedName: roastedName,
                                     machine: machine,
                                     notes: notes)
        dismiss()
        if let onCreated {
            DispatchQueue.main.async { onCreated(bean.id) }
        }
    }
}
