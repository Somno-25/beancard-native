import SwiftUI

/// 熟豆详情页（方案 A · 与生豆详情页完全统一的 brew-guide 原味手账骨架）：
/// - 顶部：60px 缩略图 + 豆名 + 赏味微环 + 可点虚线余量与进度条（彻底砍掉与预览页重复的大豆卡展台）；
/// - 中段：左 60pt 灰标签平铺拼配构成、本炉失重/成本、产地规格、评分、风味、五维与备注；
/// - 底部：极简 2 键「豆卡」（换模板/存相册/分享/文案）+「蓝牙打印」（一步直打热敏签）。
struct RoastedDetailView: View {
    @Environment(BeanStore.self) private var store

    let beanID: UUID
    var justRoasted: Bool = false
    var onOpenGreen: ((UUID) -> Void)? = nil

    private enum ActiveSheet: Identifiable {
        case editor
        case cardPreview
        case thermalPrint
        case fullPhoto

        var id: String {
            switch self {
            case .editor: return "editor"
            case .cardPreview: return "cardPreview"
            case .thermalPrint: return "thermalPrint"
            case .fullPhoto: return "fullPhoto"
            }
        }
    }

    @State private var activeSheet: ActiveSheet?
    @State private var showConsumeInline = false
    @State private var showCustomConsume = false
    @State private var customConsumeText = ""
    @State private var shownRoastHint = false
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    private var bean: RoastedBean? { store.roasted(beanID) }

    private func cardSpec(for bean: RoastedBean, thermal: Bool = false) -> CardSpec {
        if thermal {
            return store.cardSpec(for: bean,
                                  style: CardStyle(template: .thermal,
                                                   size: store.settings.thermalPrint.defaultLabelSize))
        }
        let tpl = bean.preferredTemplate ?? store.settings.defaultTemplate
        let sz = bean.preferredSize ?? store.settings.defaultSize
        return store.cardSpec(for: bean, style: CardStyle(template: tpl, size: sz))
    }

    var body: some View {
        Group {
            if let bean {
                content(bean)
                    .safeAreaInset(edge: .bottom) {
                        if let record = store.database.brewRecord(beanID) {
                            Text(record.archived ? "Brew Guide · 来源已移除" : "Brew Guide · 在来源豆库维护原料信息")
                                .font(.footnote).padding(6).background(.regularMaterial)
                        }
                    }
            } else {
                Text("这支熟豆已被删除")
                    .font(Theme.text(12.5))
                    .foregroundStyle(Theme.fg3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .panelBackground()
            }
        }
        .navigationTitle(bean?.displayTitle ?? "熟豆")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if bean != nil && store.database.brewRecord(beanID) == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑") { activeSheet = .editor }
                        .font(Theme.text(12.5, weight: .medium))
                        .foregroundStyle(Theme.fg2)
                }
            }
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(Theme.text(12, weight: .medium))
                    .foregroundStyle(Theme.bg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Theme.fg, in: Capsule())
                    .padding(.top, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .editor:
                RoastedEditor(beanID: beanID)
                    .presentationBackground(Theme.bg)
                    .presentationDragIndicator(.visible)
            case .cardPreview:
                if let bean {
                    let tpl = bean.preferredTemplate ?? store.settings.defaultTemplate
                    let sz = bean.preferredSize ?? store.settings.defaultSize
                    CardPreviewView(
                        spec: cardSpec(for: bean),
                        initialTemplate: tpl,
                        initialSize: sz
                    ) { nextTpl, nextSize in
                        store.updateRoasted(beanID) {
                            $0.preferredTemplate = nextTpl
                            $0.preferredSize = nextSize
                        }
                    }
                }
            case .thermalPrint:
                if let bean {
                    ThermalPrintSheet(spec: cardSpec(for: bean, thermal: true))
                        .presentationBackground(Theme.bg)
                        .presentationDragIndicator(.visible)
                }
            case .fullPhoto:
                if let bean, let img = store.image(named: store.effectivePhotoFile(for: bean)) {
                    FullImageViewer(image: img, title: "\(bean.displayTitle) · 照片")
                }
            }
        }
        .alert("自定义扣减克数", isPresented: $showCustomConsume) {
            TextField("例如 15", text: $customConsumeText)
                .keyboardType(.decimalPad)
            Button("扣减") {
                if let g = Double(customConsumeText), g > 0 {
                    store.consumeRoasted(beanID, grams: g)
                    Haptics.light()
                    showToast("已扣减 \(Int(g.rounded()))g")
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("输入本次冲煮消耗的克数")
        }
        .onAppear {
            if justRoasted && !shownRoastHint {
                shownRoastHint = true
                showToast("烘焙已入库，可点下方豆卡或蓝牙打印")
            }
        }
    }

    private func content(_ bean: RoastedBean) -> some View {
        let info = store.phase(of: bean)
        let linkedGreen = store.green(bean.greenID)
        let batch = store.roastBatch(forRoasted: bean.id)
        let photo = store.image(named: store.effectivePhotoFile(for: bean))
        let ratio = bean.weightGrams > 0 ? min(1, max(0, bean.remainingGrams / bean.weightGrams)) : 0
        let dotColor: Color? = bean.isFinished ? nil : (info.phase == .declining ? nil : Theme.phaseColor(info.phase))

        return ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // 1) 与生豆详情页统一的顶部摘要头（默认迷你豆卡，点封面直达豆卡预览）
                    HStack(alignment: .top, spacing: 14) {
                        let showingPhoto = store.settings.thumbStyle == .photo && photo != nil
                        let coverSub = bean.isBlend ? "拼配" : (!bean.country.isEmpty ? bean.country : bean.process)
                        Button {
                            activeSheet = showingPhoto ? .fullPhoto : .cardPreview
                        } label: {
                            BeanCoverThumb(photo: photo,
                                           title: bean.displayTitle,
                                           badge: bean.isBlend ? "拼配" : bean.level.short,
                                           subline: coverSub,
                                           template: bean.preferredTemplate ?? store.settings.defaultTemplate,
                                           isGreen: false,
                                           thumbStyle: store.settings.thumbStyle,
                                           size: 62,
                                           cornerRadius: Theme.rThumb,
                                           statusDotColor: dotColor)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(bean.displayTitle)
                                .font(Theme.text(17.5, weight: .semibold))
                                .foregroundStyle(Theme.fg)
                                .lineLimit(2)

                            if !bean.nameEn.isEmpty {
                                Text(bean.nameEn)
                                    .font(Theme.text(11.5))
                                    .foregroundStyle(Theme.fg3)
                                    .lineLimit(1)
                            }

                            HStack(spacing: 6) {
                                FlavorStatusRing(info: info, isFinished: bean.isFinished)
                                Text(bean.isFinished ? "已喝完" : "\(info.phase.label) · 烘后第 \(info.daysSinceRoast) 天")
                                    .font(Theme.text(12, weight: .medium))
                                    .foregroundStyle(Theme.fg2)
                                Text("·").foregroundStyle(Theme.fg3.opacity(0.6))
                                Text(bean.level.rawValue)
                                    .font(Theme.text(12))
                                    .foregroundStyle(Theme.fg3)
                            }
                            .padding(.top, 1)

                            if bean.weightGrams > 0 {
                                Button {
                                    withAnimation(.easeOut(duration: 0.16)) { showConsumeInline.toggle() }
                                } label: {
                                    HStack(spacing: 4) {
                                        HStack(spacing: 0) {
                                            Text("剩余 ")
                                            DashedValueLabel(text: "\(Int(bean.remainingGrams))", showDash: !bean.isFinished)
                                            Text(" / \(Int(bean.weightGrams))g").monospacedDigit()
                                        }
                                        Image(systemName: showConsumeInline ? "chevron.up" : "chevron.down")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundStyle(Theme.fg3)
                                    }
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                                    .padding(.vertical, 8)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .padding(.vertical, -6)
                                .disabled(store.database.brewRecord(bean.id) != nil)
                                .padding(.top, 2)

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.panel)
                                        Capsule()
                                            .fill(bean.isFinished ? Theme.fg3 : Theme.fg)
                                            .frame(width: geo.size.width * CGFloat(ratio))
                                    }
                                }
                                .frame(height: 2.5)
                                .padding(.top, 2)
                            }
                        }
                    }
                    .padding(.top, 12)
                    .padding(.bottom, showConsumeInline ? 12 : 18)

                    if showConsumeInline {
                        inlineConsumeBar(for: bean)
                            .padding(.bottom, 16)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    Rectangle().fill(Theme.line).frame(height: 0.6)

                    // 2) brew-guide 左 60pt 标签平铺区
                    VStack(alignment: .leading, spacing: 14) {
                        BrewKVRow(label: "烘焙") {
                            let parts = [
                                CardSpec.dayFormatter.string(from: bean.roastDate),
                                bean.level.rawValue,
                                bean.isFinished ? "已喝完" : info.hint,
                            ].filter { !$0.isEmpty }
                            Text(parts.joined(separator: " · "))
                                .font(Theme.text(12.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(Theme.fg)
                        }

                        if let batch {
                            BrewKVRow(label: "本炉") {
                                let loss = batch.lossRate.map { String(format: "失重 %.1f%%", $0 * 100) } ?? ""
                                let cost = batch.costPerKgRoasted.map { "¥\(Int($0))/kg" } ?? ""
                                let text = ["\(Int(batch.inputGrams))g → \(Int(batch.outputGrams))g", loss, cost]
                                    .filter { !$0.isEmpty }
                                    .joined(separator: " · ")
                                Text(text)
                                    .font(Theme.text(12.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(Theme.fg)
                            }
                        }

                        if bean.isBlend && !bean.components.isEmpty {
                            BrewKVRow(label: "拼配") {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(bean.components) { comp in
                                        HStack(alignment: .top, spacing: 8) {
                                            Text(comp.displayLabel)
                                                .font(Theme.text(12.5, weight: .medium))
                                                .foregroundStyle(Theme.fg)
                                                .lineLimit(2)
                                                .fixedSize(horizontal: false, vertical: true)
                                            Spacer(minLength: 6)
                                            HStack(spacing: 6) {
                                                if comp.grams > 0 {
                                                    Text("\(Int(comp.grams))g")
                                                        .font(Theme.monoSmall)
                                                        .foregroundStyle(Theme.fg3)
                                                }
                                                if let gid = comp.greenID, store.green(gid) != nil {
                                                    Button {
                                                        onOpenGreen?(gid)
                                                    } label: {
                                                        Text("生豆 ›")
                                                            .font(Theme.text(11.5))
                                                            .foregroundStyle(Theme.fg2)
                                                    }
                                                    .buttonStyle(.plain)
                                                }
                                            }
                                            .fixedSize()
                                        }
                                    }
                                }
                            }
                        } else if let linkedGreen {
                            BrewKVRow(label: "生豆") {
                                Button {
                                    onOpenGreen?(linkedGreen.id)
                                } label: {
                                    HStack(spacing: 4) {
                                        Text("\(linkedGreen.displayTitle) · 剩 \(Int(store.remaining(ofGreen: linkedGreen.id)))g")
                                            .font(Theme.text(12.5, weight: .medium))
                                            .foregroundStyle(Theme.fg)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        Spacer(minLength: 4)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(Theme.fg3)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        let origin = bean.originLine.isEmpty ? (linkedGreen?.originLine ?? "") : bean.originLine
                        if !origin.isEmpty && !bean.isBlend {
                            BrewKVRow(label: "产地") {
                                Text(origin)
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                            }
                        }

                        let specs = [
                            bean.process.isEmpty ? (linkedGreen?.process ?? "") : bean.process,
                            bean.variety.isEmpty ? (linkedGreen?.variety ?? "") : bean.variety,
                            bean.altitude.isEmpty ? (linkedGreen?.altitude ?? "") : bean.altitude,
                        ].filter { !$0.isEmpty }
                        if !specs.isEmpty {
                            BrewKVRow(label: "规格") {
                                Text(specs.joined(separator: " · "))
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                            }
                        }

                        if bean.price > 0 || bean.score > 0 {
                            BrewKVRow(label: "参考") {
                                let parts = [
                                    bean.price > 0 ? "¥\(Int(bean.price))" : "",
                                    bean.score > 0 ? "SCA \(String(format: "%.1f", bean.score))" : "",
                                ].filter { !$0.isEmpty }
                                Text(parts.joined(separator: " · "))
                                    .font(Theme.mono)
                                    .foregroundStyle(Theme.fg)
                            }
                        }

                        if !bean.flavors.isEmpty {
                            BrewKVRow(label: "风味") {
                                FlowLayout(spacing: 6) {
                                    ForEach(bean.flavors, id: \.self) { f in
                                        Text(f)
                                            .font(Theme.text(11.5, weight: .medium))
                                            .foregroundStyle(Theme.fg2)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3.5)
                                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 4))
                                    }
                                }
                            }
                        }

                        if !bean.dims.isEmpty {
                            BrewKVRow(label: "五维") {
                                VStack(spacing: 6) {
                                    let vals = bean.dims.values
                                    ForEach(0..<min(5, vals.count), id: \.self) { i in
                                        HStack(spacing: 8) {
                                            Text(BeanDims.labels[i])
                                                .font(Theme.text(11))
                                                .foregroundStyle(Theme.fg3)
                                                .frame(width: 34, alignment: .leading)
                                            GeometryReader { g in
                                                ZStack(alignment: .leading) {
                                                    Capsule().fill(Theme.panel)
                                                    Capsule()
                                                        .fill(Theme.fg)
                                                        .frame(width: g.size.width * CGFloat(min(1, max(0, vals[i] / 10.0))))
                                                }
                                            }
                                            .frame(height: 3)
                                            Text(String(format: "%.1f", vals[i]))
                                                .font(Theme.monoSmall)
                                                .foregroundStyle(Theme.fg2)
                                                .frame(width: 24, alignment: .trailing)
                                        }
                                    }
                                }
                            }
                        }

                        if !bean.story.isEmpty {
                            BrewKVRow(label: "短句") {
                                Text(bean.story)
                                    .font(Theme.text(12.5))
                                    .foregroundStyle(Theme.fg2)
                                    .lineSpacing(3)
                            }
                        }

                        if !bean.notes.isEmpty {
                            BrewKVRow(label: "备注") {
                                Text(bean.notes)
                                    .font(Theme.text(12.5))
                                    .foregroundStyle(Theme.fg2)
                                    .lineSpacing(3)
                            }
                        }

                        if let photo, store.settings.thumbStyle == .card {
                            BrewKVRow(label: "照片") {
                                Button { activeSheet = .fullPhoto } label: {
                                    Image(uiImage: photo)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 68, height: 68)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: Theme.rThumb))
                                        .overlay(RoundedRectangle(cornerRadius: Theme.rThumb).strokeBorder(Theme.line, lineWidth: 0.6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 16)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 96)
            }
            .scrollIndicators(.hidden)

            // 极简统一底栏：豆卡（换模板/存图/分享/文案）+ 蓝牙打印（一步直打）
            BrewBottomActionBar(actions: [
                BrewBottomAction(title: "豆卡", icon: "rectangle.portrait") {
                    activeSheet = .cardPreview
                },
                BrewBottomAction(title: "蓝牙打印", icon: "printer", emphasized: true) {
                    activeSheet = .thermalPrint
                },
            ])
        }
        .panelBackground()
    }

    private func inlineConsumeBar(for bean: RoastedBean) -> some View {
        let g1 = Int(store.settings.defaultBrewGrams)
        let g2 = g1 == 18 ? 15 : 18
        return FlowLayout(spacing: 6) {
            if !bean.isFinished && bean.weightGrams > 0 {
                smallChip("-\(g1)g") {
                    store.consumeRoasted(bean.id, grams: Double(g1))
                    Haptics.light()
                    showToast("已扣减 \(g1)g")
                }
                smallChip("-\(g2)g") {
                    store.consumeRoasted(bean.id, grams: Double(g2))
                    Haptics.light()
                    showToast("已扣减 \(g2)g")
                }
                smallChip("自定义") {
                    customConsumeText = ""
                    showCustomConsume = true
                }
            }
            if bean.isFinished {
                smallChip("恢复在喝", emphasized: true) {
                    store.reopenRoasted(bean.id)
                    Haptics.light()
                    showToast("已恢复在喝")
                }
            } else {
                smallChip("标记喝完", emphasized: true) {
                    store.markRoastedFinished(bean.id)
                    Haptics.light()
                    showToast("已标记喝完")
                }
            }
        }
    }

    private func smallChip(_ title: String, emphasized: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.monoSmall)
                .foregroundStyle(emphasized ? Theme.bg : Theme.fg)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(emphasized ? Theme.fg : Theme.panel, in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }
}
