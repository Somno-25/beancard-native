import SwiftUI

/// 烘焙记录：一次烘焙就是「生豆 → 熟豆」的那一下。
/// 这个界面唯一必须做对的事是把失重率算出来并显示——
/// 那是判断烘焙曲线有没有跑偏的第一个信号。
struct RoastEditor: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let batchID: UUID?
    var presetGreenID: UUID?
    /// 烘完把新熟豆交给上层，让它直接跳到那支豆的详情（少走一步「去熟豆库找它」）
    var onCreated: ((UUID) -> Void)? = nil

    @State private var greenID: UUID?
    @State private var roastDate = Date()
    @State private var level: RoastLevel = .medium
    @State private var inputText = "500"
    @State private var outputText = "420"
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
                    greenPicker

                    SectionTitle(text: "这一炉")
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("烘焙日期").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                                DatePicker("", selection: $roastDate, displayedComponents: .date)
                                    .labelsHidden()
                                    .tint(Theme.fg)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                Text("烘焙度").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                                Menu {
                                    ForEach(RoastLevel.allCases, id: \.self) { l in
                                        Button(l.rawValue) { level = l }
                                    }
                                } label: {
                                    HStack {
                                        Text(level.rawValue).font(Theme.text(13)).foregroundStyle(Theme.fg)
                                        Spacer()
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 9)).foregroundStyle(Theme.fg3)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 10)
                                    .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("入豆").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                                gramField($inputText)
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                Text("出豆").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                                gramField($outputText)
                            }
                        }

                        lossCard
                    }

                    DisclosureGroup(isExpanded: $showMore) {
                        VStack(spacing: 10) {
                            FieldRow(label: "烘焙机", text: $machine, placeholder: "例如 KALEIDO M10")
                            TextField("", text: $notes,
                                      prompt: Text("火力、风门、一爆时间…").foregroundStyle(Theme.fg3),
                                      axis: .vertical)
                                .font(Theme.text(12))
                                .foregroundStyle(Theme.fg)
                                .lineLimit(2...5)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 8)
                                .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))
                        }
                        .padding(.top, 8)
                    } label: {
                        SectionTitle(text: "机器与备注", trailing: showMore ? "" : "可不填")
                    }
                    .tint(Theme.fg2)

                    if batchID == nil {
                        SectionTitle(text: "新建熟豆的名字", trailing: "可空，默认用生豆名")
                        FieldRow(label: "熟豆名", text: $roastedName, placeholder: green?.displayTitle ?? "")
                    }

                    if batchID != nil {
                        deleteRow.padding(.top, 18)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .panelBackground()
            .navigationTitle(batchID == nil ? "记一笔烘焙" : "烘焙记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.foregroundStyle(Theme.fg2)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(batchID == nil ? "烘完入库" : "保存") { save() }
                        .fontWeight(.medium)
                        .foregroundStyle(canSave ? Theme.fg : Theme.fg3)
                        .disabled(!canSave)
                }
            }
            .confirmationDialog("删除这条烘焙记录？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    if let batchID { store.deleteRoast(batchID) }
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("产出的熟豆会保留，只是解绑。")
            }
            .task {
                guard !loaded else { return }
                if let batchID, let b = store.roasts.first(where: { $0.id == batchID }) {
                    greenID = b.greenID
                    roastDate = b.roastDate
                    level = b.level
                    inputText = String(Int(b.inputGrams))
                    outputText = String(Int(b.outputGrams))
                    machine = b.machine
                    notes = b.notes
                    roastedName = b.roastedName
                } else if let presetGreenID {
                    greenID = presetGreenID
                    if let g = store.green(presetGreenID) {
                        let remain = store.remaining(ofGreen: g.id)
                        let suggest = remain > 0 ? min(200, max(50, remain)) : 200
                        inputText = String(Int(suggest))
                        outputText = String(Int((suggest * 0.85).rounded()))
                    }
                } else {
                    greenID = store.greens.first?.id
                }
                loaded = true
            }
        }
    }

    private var canSave: Bool {
        batchID != nil || (green != nil && inputGrams > 0 && outputGrams > 0)
    }

    // MARK: 生豆选择

    private var greenPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Menu {
                ForEach(store.greens) { g in
                    Button("\(g.displayTitle) · 剩 \(Int(store.remaining(ofGreen: g.id)))g") {
                        greenID = g.id
                    }
                }
            } label: {
                HStack {
                    Text(green?.displayTitle ?? "选择生豆")
                        .font(Theme.text(13))
                        .foregroundStyle(green == nil ? Theme.fg3 : Theme.fg)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9)).foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 10)
                .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))
            }

            if let g = green {
                HStack(spacing: 6) {
                    Text(g.originLine.isEmpty ? "—" : g.originLine)
                    Text("·")
                    Text("剩 \(Int(store.remaining(ofGreen: g.id)))g")
                    if g.pricePerKg > 0 {
                        Text("·")
                        Text("¥\(Int(g.pricePerKg))/kg")
                    }
                }
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg3)
            }
        }
    }

    // MARK: 失重

    private var lossCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(loss.map { String(format: "%.1f%%", $0 * 100) } ?? "—")
                    .font(.system(size: 26, weight: .medium).monospacedDigit())
                    .foregroundStyle(lossColor)
                Text("失重率")
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.fg3)
                Spacer()
                if let g = green, g.pricePerKg > 0, outputGrams > 0 {
                    Text("熟豆成本 ¥\(Int(g.pricePerKg * inputGrams / 1000 / outputGrams * 1000))/kg")
                        .font(Theme.monoSmall)
                        .foregroundStyle(Theme.fg3)
                }
            }
            Text(lossHint)
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg3)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
    }

    private var lossColor: Color {
        guard let loss else { return Theme.fg3 }
        switch loss {
        case ..<0.10: return Theme.blue     // 太浅，可能没烘透
        case 0.10..<0.18: return Theme.fg   // 正常区间
        case 0.18..<0.22: return Theme.amber
        default: return Theme.red           // 过深或称错了
        }
    }

    private var lossHint: String {
        guard let loss else { return "填上入豆和出豆，自动算失重。" }
        switch loss {
        case ..<0.10: return "低于 10%：多半没烘透，或者入豆量记错了。"
        case 0.10..<0.18: return "10–18%：正常范围。"
        case 0.18..<0.22: return "18–22%：偏深，注意一爆后的发展时间。"
        default: return "超过 22%：要么烘太深，要么出豆重量称错了。"
        }
    }

    private func gramField(_ text: Binding<String>) -> some View {
        HStack(spacing: 4) {
            TextField("0", text: text)
                .font(Theme.mono)
                .foregroundStyle(Theme.fg)
                .keyboardType(.numberPad)
                .onChange(of: text.wrappedValue) { _, newValue in
                    let cleaned = newValue.filter { $0.isNumber }
                    if cleaned != newValue { text.wrappedValue = cleaned }
                }
            Text("g").font(Theme.text(11)).foregroundStyle(Theme.fg3)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))
    }

    private var deleteRow: some View {
        Button {
            showDeleteConfirm = true
        } label: {
            Text("删除这条记录")
                .font(Theme.text(12))
                .foregroundStyle(Theme.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Theme.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }

    // MARK: 保存

    private func save() {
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
        if let onCreated {
            onCreated(bean.id)          // 上层把 sheet 换成新熟豆的详情
        } else {
            dismiss()
        }
    }
}
