import SwiftUI

/// 极速「烘一炉」弹层：
/// 对着具体那支生豆点进来，只需选烘焙度 + 确认出豆量（入豆与日期给默认值，机台/备注/改名全折叠），
/// 一键「烘完入库并出卡」原子扣减生豆库存并直跳新熟豆豆卡页。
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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(text: "生豆")
                    greenSelector

                    SectionTitle(text: "烘焙度")
                    roastLevelGrid

                    SectionTitle(text: "重量", trailing: "改入豆会自动按 15% 预估出豆")
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("入豆").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                            gramField($inputText) { newInput in
                                guard !outputEditedManually, let val = Double(newInput), val > 0 else { return }
                                outputText = String(Int((val * 0.85).rounded()))
                            }
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text("出豆（熟豆净重）").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                            gramField($outputText) { _ in
                                outputEditedManually = true
                            }
                        }
                    }

                    lossCard.padding(.top, 12)

                    DisclosureGroup(isExpanded: $showMore) {
                        VStack(alignment: .leading, spacing: 10) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("烘焙日期").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                                DatePicker("", selection: $roastDate, displayedComponents: .date)
                                    .labelsHidden()
                                    .tint(Theme.fg)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
                            }

                            if batchID == nil {
                                FieldRow(label: "熟豆名（留空默认用生豆名）",
                                         text: $roastedName,
                                         placeholder: green?.displayTitle ?? "")
                            }

                            FieldRow(label: "烘焙机", text: $machine, placeholder: "例如 KALEIDO M10 / 桑莱特")

                            VStack(alignment: .leading, spacing: 5) {
                                Text("曲线与备注").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                                TextField("", text: $notes,
                                          prompt: Text("火力、风门、一爆时间、发展率…").foregroundStyle(Theme.fg3.opacity(0.65)),
                                          axis: .vertical)
                                    .font(Theme.text(12.5))
                                    .foregroundStyle(Theme.fg)
                                    .lineLimit(2...5)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
                            }
                        }
                        .padding(.top, 8)
                    } label: {
                        SectionTitle(text: "更多（日期、改名、机台备注）",
                                     trailing: showMore ? "" : CardSpec.dayFormatter.string(from: roastDate))
                    }
                    .tint(Theme.fg2)

                    // 醒目底部主按钮
                    Button {
                        save()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: batchID == nil ? "flame.fill" : "checkmark")
                                .font(.system(size: 12))
                            Text(batchID == nil ? "烘完入库并出豆卡" : "保存修改")
                                .font(Theme.text(13.5, weight: .semibold))
                        }
                        .foregroundStyle(canSave ? Theme.bg : Theme.fg3)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(canSave ? Theme.fg : Theme.panel3, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSave)
                    .padding(.top, 20)

                    if batchID != nil {
                        deleteRow.padding(.top, 12)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .panelBackground()
            .navigationTitle(batchID == nil ? "烘一炉" : "编辑烘焙记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.foregroundStyle(Theme.fg2)
                }
            }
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

    // MARK: 生豆选择

    private var greenSelector: some View {
        VStack(alignment: .leading, spacing: 6) {
            Menu {
                ForEach(store.greens) { g in
                    Button("\(g.displayTitle) · 剩 \(Int(store.remaining(ofGreen: g.id)))g") {
                        greenID = g.id
                        applySuggestedWeights(for: g.id)
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    if let g = green {
                        PhotoThumbView(image: store.image(named: g.labelImageFile),
                                       fallbackText: g.displayTitle,
                                       size: 34,
                                       cornerRadius: 6)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(green?.displayTitle ?? "选择生豆")
                            .font(Theme.text(13, weight: .medium))
                            .foregroundStyle(green == nil ? Theme.fg3 : Theme.fg)
                            .lineLimit(1)
                        if let g = green {
                            let remain = Int(store.remaining(ofGreen: g.id))
                            Text([g.originLine, "剩 \(remain)g"].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(Theme.text(11))
                                .foregroundStyle(Theme.fg3)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line, lineWidth: 0.6))
            }
        }
    }

    // MARK: 一键烘焙度胶囊

    private var roastLevelGrid: some View {
        FlowLayout(spacing: 7) {
            ForEach(RoastLevel.allCases) { item in
                let on = level == item
                Button {
                    level = item
                } label: {
                    Text(item.rawValue)
                        .font(Theme.text(12.5, weight: on ? .medium : .regular))
                        .foregroundStyle(on ? Theme.bg : Theme.fg2)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(on ? Theme.fg : Theme.panel2, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.line, lineWidth: 0.6))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: 失重与成本卡

    private var lossCard: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(loss.map { String(format: "%.1f%%", $0 * 100) } ?? "—")
                        .font(.system(size: 20, weight: .semibold).monospacedDigit())
                        .foregroundStyle(lossColor)
                    Text("失重率")
                        .font(Theme.text(11))
                        .foregroundStyle(Theme.fg3)
                }
                Text(lossHint)
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.fg3)
            }
            Spacer()
            if let g = green, g.pricePerKg > 0, outputGrams > 0 {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("¥\(Int(g.pricePerKg * inputGrams / outputGrams))/kg")
                        .font(Theme.mono)
                        .foregroundStyle(Theme.fg)
                    Text("熟豆折算成本")
                        .font(Theme.text(10))
                        .foregroundStyle(Theme.fg3)
                }
            }
        }
        .padding(11)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line, lineWidth: 0.6))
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

    private var lossHint: String {
        guard let loss else { return "填入豆和出豆自动计算" }
        switch loss {
        case ..<0.10: return "偏低（<10%），确认是否称重误差"
        case 0.10..<0.18: return "正常烘焙失重区间"
        case 0.18..<0.22: return "偏深烘焙（18–22%）"
        default: return "偏高（>22%），请核对出豆克数"
        }
    }

    private func gramField(_ text: Binding<String>, onEdit: @escaping (String) -> Void) -> some View {
        HStack(spacing: 4) {
            TextField("0", text: text)
                .font(.system(size: 16, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.fg)
                .keyboardType(.numberPad)
                .onChange(of: text.wrappedValue) { _, newValue in
                    let cleaned = newValue.filter { $0.isNumber }
                    if cleaned != newValue { text.wrappedValue = cleaned }
                    onEdit(cleaned)
                }
            Text("g").font(Theme.text(12)).foregroundStyle(Theme.fg3)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
    }

    private var deleteRow: some View {
        Button {
            showDeleteConfirm = true
        } label: {
            Text("删除这条烘焙记录")
                .font(Theme.text(12))
                .foregroundStyle(Theme.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Theme.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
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
