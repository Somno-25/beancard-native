import SwiftUI

/// 极速「烘一炉」半高抽屉（支持单品 & 拼配双模式）：
/// - 单品：选烘焙度 + 底线数字填出入豆重 → 一键入库出豆卡；
/// - 拼配：选 2–4 支生豆各自填克数，实时算出配比 %、总入豆、预估出豆、失重率与加权成本，提交原子扣减所有生豆余量。
struct RoastEditor: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let batchID: UUID?
    var presetGreenID: UUID?
    var initialMode: Mode = .single
    var onCreated: ((UUID) -> Void)? = nil

    enum Mode: String, CaseIterable, Identifiable {
        case single = "单品"
        case blend  = "拼配"
        var id: String { rawValue }
    }

    struct BlendRowDraft: Identifiable {
        let id = UUID()
        var greenID: UUID?
        var gramsText: String
    }

    @State private var mode: Mode = .single
    @State private var greenID: UUID?
    @State private var blendRows: [BlendRowDraft] = []
    @State private var roastDate = Date()
    @State private var level: RoastLevel = .light
    @State private var inputText = "200"
    @State private var outputText = "170"
    @State private var blendOutputText = "170"
    @State private var outputEditedManually = false
    @State private var blendOutputEditedManually = false
    @State private var machine = ""
    @State private var notes = ""
    @State private var roastedName = ""
    @State private var loaded = false
    @State private var editingBlendSummary: [RoastInput] = []
    @State private var showDeleteConfirm = false
    @State private var showMore = false

    private var green: GreenBean? { store.green(greenID) }
    private var isEditingBlend: Bool { batchID != nil && !editingBlendSummary.isEmpty }

    private var inventoryWarning: String? {
        guard batchID == nil else { return nil }
        if mode == .blend {
            for item in resolvedBlendItems where item.green.weightGrams > 0 {
                let rem = store.remaining(ofGreen: item.green.id)
                if rem <= 0.01 {
                    return "「\(item.green.displayTitle)」已用完，无法继续投料。"
                }
                if item.grams > rem + 0.01 {
                    return "「\(item.green.displayTitle)」投料 \(Int(item.grams))g 超出余量 \(Int(rem))g。"
                }
            }
            return nil
        }
        guard let g = green, g.weightGrams > 0 else { return nil }
        let rem = store.remaining(ofGreen: g.id)
        if rem <= 0.01 {
            return "「\(g.displayTitle)」已用完，请切换其他生豆。"
        }
        if inputGrams > rem + 0.01 {
            return "投料 \(Int(inputGrams))g 超出当前生豆余量 \(Int(rem))g。"
        }
        return nil
    }

    private var inputGrams: Double {
        if mode == .blend && batchID == nil {
            return blendRows.reduce(0) { $0 + (Double($1.gramsText) ?? 0) }
        }
        return Double(inputText) ?? 0
    }

    private var outputGrams: Double {
        Double((mode == .blend && batchID == nil) ? blendOutputText : outputText) ?? 0
    }

    private var loss: Double? {
        guard inputGrams > 0, outputGrams > 0 else { return nil }
        return (inputGrams - outputGrams) / inputGrams
    }

    /// 熟豆每公斤折算成本（拼配自动按各支生豆单价加权）。
    private var roastedCostPerKg: Double? {
        guard outputGrams > 0 else { return nil }
        if mode == .blend && batchID == nil {
            let valid = resolvedBlendItems
            let priced = valid.filter { $0.green.pricePerKg > 0 && $0.grams > 0 }
            guard !priced.isEmpty else { return nil }
            let totalCost = priced.reduce(0.0) { $0 + $1.green.pricePerKg * $1.grams / 1000.0 }
            return totalCost / (outputGrams / 1000.0)
        }
        guard let g = green, g.pricePerKg > 0, inputGrams > 0 else { return nil }
        return g.pricePerKg * inputGrams / outputGrams
    }

    private var resolvedBlendItems: [(green: GreenBean, grams: Double)] {
        // 兜底合并同一支生豆，确保不会重复扣减或生成重复配比行
        var order: [UUID] = []
        var byID: [UUID: (green: GreenBean, grams: Double)] = [:]
        for row in blendRows {
            guard let g = store.green(row.greenID), let grams = Double(row.gramsText), grams > 0 else { continue }
            if var existing = byID[g.id] {
                existing.grams += grams
                byID[g.id] = existing
            } else {
                order.append(g.id)
                byID[g.id] = (g, grams)
            }
        }
        return order.compactMap { byID[$0] }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Capsule()
                    .fill(Theme.line2)
                    .frame(width: 34, height: 4)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)

                // 顶部：标题 + 单品/拼配轻切换 + 更多设置
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        if batchID != nil {
                            Text("编辑烘焙记录")
                                .font(Theme.text(14.5, weight: .semibold))
                                .foregroundStyle(Theme.fg)
                        } else if mode == .blend {
                            Text("拼配烘焙")
                                .font(Theme.text(14.5, weight: .semibold))
                                .foregroundStyle(Theme.fg)
                            Text("总入豆 \(Int(inputGrams))g · \(CardSpec.dayFormatter.string(from: roastDate))")
                                .font(Theme.monoSmall)
                                .foregroundStyle(Theme.fg3)
                        } else {
                            Text("烘一炉 · \(green?.displayTitle ?? "选择生豆")")
                                .font(Theme.text(14.5, weight: .semibold))
                                .foregroundStyle(Theme.fg)
                                .lineLimit(1)
                            if let g = green {
                                Text("生豆余量 \(Int(store.remaining(ofGreen: g.id)))g · \(CardSpec.dayFormatter.string(from: roastDate))")
                                    .font(Theme.monoSmall)
                                    .foregroundStyle(Theme.fg3)
                            }
                        }
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { showMore.toggle() }
                    } label: {
                        Text(showMore ? "收起" : "更多 ›")
                            .font(Theme.text(11.5))
                            .foregroundStyle(Theme.fg3)
                    }
                    .buttonStyle(.plain)
                }

                // 单品 | 拼配 轻切换（仅新建时显示）
                if batchID == nil {
                    HStack(spacing: 18) {
                        ForEach(Mode.allCases) { m in
                            let on = mode == m
                            Button {
                                switchMode(to: m)
                            } label: {
                                Text(m.rawValue)
                                    .font(Theme.text(12.5, weight: on ? .semibold : .regular))
                                    .foregroundStyle(on ? Theme.fg : Theme.fg3)
                                    .padding(.bottom, 4)
                                    .overlay(alignment: .bottom) {
                                        if on { Rectangle().fill(Theme.fg).frame(height: 1.5) }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        if mode == .blend {
                            Text("多支生豆同步扣库存")
                                .font(Theme.text(11))
                                .foregroundStyle(Theme.fg3)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Theme.line).frame(height: 0.5)
                    }
                }

                // 单品生豆选择器：放在主流程最顶部（不再隐藏进「更多」里！）
                if batchID == nil && mode == .single {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("选择生豆")
                            .font(Theme.text(11, weight: .medium))
                            .foregroundStyle(Theme.fg3)
                        Menu {
                            ForEach(store.greens) { g in
                                let rem = store.remaining(ofGreen: g.id)
                                let suffix = g.weightGrams > 0 ? (rem <= 0 ? "（已用完）" : " · 剩 \(Int(rem))g") : ""
                                Button("\(g.displayTitle)\(suffix)") {
                                    greenID = g.id
                                    applySuggestedWeights(for: g.id)
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(green?.displayTitle ?? "请选择要烘焙的生豆")
                                    .font(Theme.text(13.5, weight: .medium))
                                    .foregroundStyle(green == nil ? Theme.fg3 : Theme.fg)
                                    .lineLimit(1)
                                Spacer()
                                if let g = green, g.weightGrams > 0 {
                                    let rem = store.remaining(ofGreen: g.id)
                                    Text(rem <= 0 ? "已用完" : "剩 \(Int(rem))g")
                                        .font(Theme.monoSmall)
                                        .foregroundStyle(rem <= 0 ? Theme.red : Theme.fg3)
                                }
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.fg3)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 10)
                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 7))
                        }
                    }
                }

                // 编辑历史拼配炉次时，清晰展示拼配构成快照
                if isEditingBlend {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("拼配投料明细（只读）")
                            .font(Theme.text(11, weight: .medium))
                            .foregroundStyle(Theme.fg3)
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(editingBlendSummary) { item in
                                HStack {
                                    Text(item.greenName)
                                        .font(Theme.text(12.5, weight: .medium))
                                        .foregroundStyle(Theme.fg)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(Int(item.inputGrams))g")
                                        .font(Theme.monoSmall)
                                        .foregroundStyle(Theme.fg2)
                                }
                            }
                        }
                        .padding(10)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 7))
                    }
                }

                // 烘焙度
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

                // 投料与出豆（单品 vs 拼配）
                if mode == .blend && batchID == nil {
                    blendSection
                } else if isEditingBlend {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("总入豆生重").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text("\(Int(inputGrams))")
                                    .font(.system(size: 20, weight: .medium).monospacedDigit())
                                    .foregroundStyle(Theme.fg2)
                                Text("g").font(Theme.text(12)).foregroundStyle(Theme.fg3)
                            }
                            .padding(.bottom, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.8) }
                        }
                        underlineGramField(label: "出豆熟重", text: $outputText, highlighted: true) { _ in
                            outputEditedManually = true
                        }
                    }
                } else {
                    HStack(spacing: 16) {
                        underlineGramField(label: "入豆生重", text: $inputText, highlighted: false) { newInput in
                            guard !outputEditedManually, let val = Double(newInput), val > 0 else { return }
                            outputText = String(Int((val * 0.85).rounded()))
                        }
                        underlineGramField(label: "出豆熟重", text: $outputText, highlighted: true) { _ in
                            outputEditedManually = true
                        }
                    }
                }

                if let warning = inventoryWarning {
                    Text(warning)
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.red)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                }

                // 失重与成本条
                HStack {
                    HStack(spacing: 4) {
                        Text("失重").foregroundStyle(Theme.fg2)
                        Text(loss.map { String(format: "%.1f%%", $0 * 100) } ?? "—")
                            .fontWeight(.semibold)
                            .foregroundStyle(lossColor)
                        Text("· \(lossShortHint)").foregroundStyle(Theme.fg3)
                    }
                    Spacer()
                    if let costKg = roastedCostPerKg {
                        Text("熟豆 ¥\(Int(costKg))/kg")
                            .foregroundStyle(Theme.fg2)
                    }
                }
                .font(Theme.text(11.5).monospacedDigit())
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))

                // 更多设置（日期、自定义熟豆名、烘焙机、备注）
                if showMore {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("烘焙日期").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                            DatePicker("", selection: $roastDate, displayedComponents: .date)
                                .labelsHidden()
                                .tint(Theme.fg)
                        }

                        if batchID == nil {
                            FieldRow(label: mode == .blend ? "拼配熟豆名（可空，默认自动命名）" : "熟豆名（留空默认用生豆名）",
                                     text: $roastedName,
                                     placeholder: mode == .blend ? "例如 意式均衡拼配" : (green?.displayTitle ?? ""))
                        }
                        FieldRow(label: "烘焙机", text: $machine, placeholder: "例如 KALEIDO M10")
                        FieldRow(label: "曲线备注", text: $notes, placeholder: "一爆时间、发展率…")
                    }
                    .padding(.top, 2)
                }

                // 底部按钮对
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
                    .frame(maxWidth: 106)

                    Button { save() } label: {
                        Text(batchID == nil ? (mode == .blend ? "拼配入库并出豆卡" : "入库并生成豆卡") : "保存修改")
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
                    Text("保存修改将同步更新关联熟豆的烘焙日期、烘焙度与净重。")
                        .font(Theme.text(11))
                        .foregroundStyle(Theme.fg3)
                        .frame(maxWidth: .infinity, alignment: .center)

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
        .scrollDismissesKeyboard(.interactively)
        .panelBackground()
        .confirmationDialog("删除这条烘焙记录？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let batchID { store.deleteRoast(batchID) }
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("产出的熟豆会保留，相关生豆余量会随之恢复。")
        }
        .task {
            guard !loaded else { return }
            if let batchID, let b = store.roasts.first(where: { $0.id == batchID }) {
                greenID = b.greenID
                editingBlendSummary = b.isBlend ? b.inputs : []
                mode = b.isBlend ? .blend : .single
                roastDate = b.roastDate
                level = b.level
                inputText = String(Int(b.inputGrams))
                outputText = String(Int(b.outputGrams))
                outputEditedManually = true
                machine = b.machine
                notes = b.notes
                roastedName = b.roastedName
                showMore = !b.machine.isEmpty || !b.notes.isEmpty
            } else {
                if let gid = presetGreenID {
                    greenID = gid
                    applySuggestedWeights(for: gid)
                } else {
                    greenID = nil
                    inputText = ""
                    outputText = ""
                    outputEditedManually = false
                }
                if initialMode == .blend && store.greens.count >= 2 {
                    switchMode(to: .blend)
                }
            }
            loaded = true
        }
    }

    // MARK: 拼配投料区

    private var blendSection: some View {
        let total = max(1, inputGrams)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("拼配生豆投料")
                    .font(Theme.text(11, weight: .medium))
                    .foregroundStyle(Theme.fg3)
                Spacer()
                if blendRows.count < 4 && store.greens.count > blendRows.count {
                    Button {
                        addBlendRow()
                    } label: {
                        Text("＋ 添加生豆")
                            .font(Theme.text(11.5, weight: .medium))
                            .foregroundStyle(Theme.fg2)
                    }
                    .buttonStyle(.plain)
                }
            }

            if store.greens.count < 2 {
                Text("生豆库里目前不足 2 支生豆，请先多录入一支生豆后再拼配。")
                    .font(Theme.text(11.5))
                    .foregroundStyle(Theme.amber)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
            } else {
                ForEach($blendRows) { $row in
                    let g = store.green(row.greenID)
                    let val = Double(row.gramsText) ?? 0
                    let pct = inputGrams > 0 ? Int((val / total * 100).rounded()) : 0
                    let otherUsedIDs = Set(blendRows.filter { $0.id != row.id }.compactMap(\.greenID))
                    let candidates = store.greens.filter { !otherUsedIDs.contains($0.id) || $0.id == row.greenID }

                    HStack(spacing: 8) {
                        Menu {
                            ForEach(candidates) { candidate in
                                Button("\(candidate.displayTitle) · 剩 \(Int(store.remaining(ofGreen: candidate.id)))g") {
                                    row.greenID = candidate.id
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(g?.displayTitle ?? "选生豆")
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                                    .lineLimit(1)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(Theme.fg3)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 8)
                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                        }

                        HStack(spacing: 2) {
                            TextField("0", text: $row.gramsText)
                                .font(Theme.mono)
                                .foregroundStyle(Theme.fg)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 46)
                                .onChange(of: row.gramsText) { _, newValue in
                                    let cleaned = newValue.filter { $0.isNumber }
                                    if cleaned != newValue { row.gramsText = cleaned }
                                    syncBlendOutputEstimate()
                                }
                            Text("g").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))

                        Text("\(pct)%")
                            .font(Theme.monoSmall)
                            .foregroundStyle(Theme.fg3)
                            .frame(width: 34, alignment: .trailing)

                        if blendRows.count > 2 {
                            Button {
                                blendRows.removeAll { $0.id == row.id }
                                syncBlendOutputEstimate()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.fg3)
                                    .padding(4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 拼配总入豆 + 出豆熟重
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("总入豆生重")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(Int(inputGrams))")
                                .font(.system(size: 20, weight: .medium).monospacedDigit())
                                .foregroundStyle(Theme.fg2)
                            Text("g").font(Theme.text(12)).foregroundStyle(Theme.fg3)
                        }
                        .padding(.bottom, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Theme.line).frame(height: 0.8)
                        }
                    }

                    underlineGramField(label: "出豆熟重", text: $blendOutputText, highlighted: true) { _ in
                        blendOutputEditedManually = true
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private var canSave: Bool {
        if batchID != nil {
            return outputGrams > 0 && (isEditingBlend || inputGrams > 0)
        }
        if inventoryWarning != nil { return false }
        if mode == .blend {
            return resolvedBlendItems.count >= 2 && inputGrams > 0 && outputGrams > 0
        }
        return green != nil && inputGrams > 0 && outputGrams > 0
    }

    private func switchMode(to next: Mode) {
        withAnimation(.easeOut(duration: 0.14)) {
            mode = next
            if next == .blend && blendRows.isEmpty {
                let firstID = greenID ?? store.greens.first?.id
                let secondID = store.greens.first(where: { $0.id != firstID })?.id
                blendRows = [
                    BlendRowDraft(greenID: firstID, gramsText: "120"),
                    BlendRowDraft(greenID: secondID, gramsText: "80"),
                ]
                blendOutputEditedManually = false
                syncBlendOutputEstimate()
            }
        }
    }

    private func addBlendRow() {
        let usedIDs = Set(blendRows.compactMap(\.greenID))
        guard let nextGreen = store.greens.first(where: { !usedIDs.contains($0.id) }) else { return }
        blendRows.append(BlendRowDraft(greenID: nextGreen.id, gramsText: "50"))
        syncBlendOutputEstimate()
    }

    private func syncBlendOutputEstimate() {
        guard !blendOutputEditedManually else { return }
        let total = blendRows.reduce(0.0) { $0 + (Double($1.gramsText) ?? 0) }
        if total > 0 {
            blendOutputText = String(Int((total * 0.85).rounded()))
        }
    }

    private func applySuggestedWeights(for gid: UUID) {
        guard let g = store.green(gid) else { return }
        let remain = store.remaining(ofGreen: gid)
        if g.weightGrams > 0 && remain <= 0.01 {
            inputText = ""
            outputText = ""
            outputEditedManually = false
            return
        }
        let suggest: Double = g.weightGrams > 0 ? min(200, remain) : 200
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
        CrashLog.mark("save:roast \(mode.rawValue)")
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

        let created: RoastedBean
        if mode == .blend {
            let items = resolvedBlendItems
            guard items.count >= 2 else { return }
            created = store.commitBlendRoast(items: items,
                                             roastDate: roastDate,
                                             level: level,
                                             outputGrams: outputGrams,
                                             roastedName: roastedName,
                                             machine: machine,
                                             notes: notes)
        } else {
            guard let green else { return }
            created = store.commitRoast(green: green,
                                        roastDate: roastDate,
                                        level: level,
                                        inputGrams: inputGrams,
                                        outputGrams: outputGrams,
                                        roastedName: roastedName,
                                        machine: machine,
                                        notes: notes)
        }
        Haptics.success()
        dismiss()
        if let onCreated {
            DispatchQueue.main.async { onCreated(created.id) }
        }
    }
}
