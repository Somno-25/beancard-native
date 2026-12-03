import SwiftUI

/// 主界面（方案 A · 原味手账 Brew Quiet）：
/// 1) 顶部零胶囊：宽字距纯文字 Tab（熟豆 / 生豆）+ 右侧极简搜索与设置图标；
/// 2) 列表零分割线、22pt 宽松呼吸间距、56px 小圆角缩略图右下带描边状态点；
/// 3) 点击熟豆行里带虚线下划线的克数，原位弹出 brew-guide 式悬浮小浮窗（-15g / -18g / 自定义 / 喝完）；
/// 4) 底部为渐隐蒙版 + 细横线居中文字底栏（BrewBottomActionBar）。
struct LibraryView: View {
    @Environment(BeanStore.self) private var store

    enum Tab: String, CaseIterable, Identifiable {
        case roasted = "熟豆"
        case green = "生豆"
        var id: String { rawValue }
    }

    enum NavDest: Hashable {
        case roasted(UUID, justRoasted: Bool = false)
        case green(UUID)
    }

    enum SheetRoute: Identifiable {
        case newRoasted
        case newGreen
        case newRoast
        case quickRoast(UUID)
        case quickBlend(UUID)
        case settings

        var id: String {
            switch self {
            case .newRoasted: return "new-roasted"
            case .newGreen: return "new-green"
            case .newRoast: return "new-roast"
            case .quickRoast(let gid): return "roast-\(gid)"
            case .quickBlend(let gid): return "blend-\(gid)"
            case .settings: return "settings"
            }
        }
    }

    private enum PendingDelete {
        case roasted(RoastedBean)
        case green(GreenBean)

        var title: String {
            switch self {
            case .roasted(let b): return "删除熟豆「\(b.displayTitle)」？"
            case .green(let g): return "删除生豆「\(g.displayTitle)」？"
            }
        }

        var message: String {
            switch self {
            case .roasted: return "删除后无法恢复。关联生豆和烘焙记录不受影响。"
            case .green: return "已产出的熟豆和烘焙记录会保留，仅解除关联。"
            }
        }
    }

    @State private var tab: Tab = .roasted
    @State private var query = ""
    @State private var showSearch = false
    @State private var filter = "全部"
    @State private var navPath: [NavDest] = []
    @State private var sheetRoute: SheetRoute?
    @State private var pendingDelete: PendingDelete?

    /// 当前展开原位扣减浮窗的熟豆 ID（点击虚线克数呼出）
    @State private var activePopoverBeanID: UUID?
    @State private var customConsumeBeanID: UUID?
    @State private var customConsumeText = ""

    @FocusState private var searchFocused: Bool

    var body: some View {
        NavigationStack(path: $navPath) {
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    topNavBar

                    if showSearch || !query.isEmpty {
                        inlineSearchBar
                    }

                    if let problem = store.lastProblem {
                        problemBanner(problem)
                    }

                    filterStrip

                    ScrollView {
                        LazyVStack(spacing: 22) {
                            if tab == .roasted {
                                roastedList
                            } else {
                                greenList
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                        .padding(.bottom, 96)
                    }
                    .scrollIndicators(.hidden)
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8).onChanged { _ in
                            if activePopoverBeanID != nil {
                                withAnimation(.easeOut(duration: 0.14)) {
                                    activePopoverBeanID = nil
                                }
                            }
                        }
                    )
                    .simultaneousGesture(
                        TapGesture().onEnded {
                            if activePopoverBeanID != nil {
                                withAnimation(.easeOut(duration: 0.14)) {
                                    activePopoverBeanID = nil
                                }
                            }
                        }
                    )
                }

                // brew-guide 标志性渐隐细线底栏
                BrewBottomActionBar(actions: bottomActions)
            }
            .panelBackground()
            .navigationBarHidden(true)
            .navigationDestination(for: NavDest.self) { dest in
                switch dest {
                case .roasted(let id, let justRoasted):
                    RoastedDetailView(beanID: id, justRoasted: justRoasted) { greenID in
                        navPath.append(.green(greenID))
                    }
                case .green(let id):
                    GreenDetailView(greenID: id) { newRoastedID in
                        tab = .roasted
                        navPath = [.roasted(newRoastedID, justRoasted: true)]
                    }
                }
            }
            .sheet(item: $sheetRoute) { item in
                sheetView(for: item)
                    .presentationBackground(Theme.bg)
            }
            .alert("自定义扣减克数",
                   isPresented: Binding(get: { customConsumeBeanID != nil },
                                        set: { if !$0 { customConsumeBeanID = nil; customConsumeText = "" } })) {
                TextField("例如 15", text: $customConsumeText)
                    .keyboardType(.decimalPad)
                Button("扣减") {
                    if let id = customConsumeBeanID, let g = Double(customConsumeText), g > 0 {
                        store.consumeRoasted(id, grams: g)
                    }
                    customConsumeBeanID = nil
                    customConsumeText = ""
                }
                Button("取消", role: .cancel) {
                    customConsumeBeanID = nil
                    customConsumeText = ""
                }
            } message: {
                Text("输入本次冲煮消耗的克数")
            }
            .confirmationDialog(pendingDelete?.title ?? "",
                                isPresented: Binding(get: { pendingDelete != nil },
                                                     set: { if !$0 { pendingDelete = nil } }),
                                titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    switch pendingDelete {
                    case .roasted(let b): store.deleteRoasted(b.id)
                    case .green(let g): store.deleteGreen(g.id)
                    case nil: break
                    }
                    pendingDelete = nil
                }
                Button("取消", role: .cancel) { pendingDelete = nil }
            } message: {
                Text(pendingDelete?.message ?? "")
            }
        }
        .tint(Theme.fg)
    }

    // MARK: 顶部无框文字 Tab 栏

    private var topNavBar: some View {
        HStack(alignment: .center) {
            HStack(spacing: 24) {
                ForEach(Tab.allCases) { t in
                    let on = tab == t
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            tab = t
                            filter = "全部"
                            activePopoverBeanID = nil
                        }
                    } label: {
                        Text(t.rawValue)
                            .font(Theme.text(13, weight: .medium))
                            .tracking(1.8)
                            .foregroundStyle(on ? Theme.fg : Theme.fg3)
                            .padding(.top, 10)
                            .padding(.bottom, 12)
                            .overlay(alignment: .bottom) {
                                if on {
                                    Rectangle()
                                        .fill(Theme.fg)
                                        .frame(height: 1.5)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        showSearch.toggle()
                        if !showSearch { query = "" }
                        searchFocused = showSearch
                    }
                } label: {
                    Image(systemName: showSearch ? "xmark" : "magnifyingglass")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(showSearch ? Theme.fg : Theme.fg2)
                        .frame(width: 38, height: 38)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    sheetRoute = .settings
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(Theme.fg2)
                        .frame(width: 38, height: 38)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .hairlineBottom()
    }

    private var inlineSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(Theme.fg3)
            TextField("", text: $query,
                      prompt: Text(tab == .roasted ? "搜索豆名、产区、风味…" : "搜索生豆、产区、品种、生豆商…")
                        .foregroundStyle(Theme.fg3))
                .font(Theme.text(12.5))
                .foregroundStyle(Theme.fg)
                .focused($searchFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.fg3)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .hairlineBottom()
    }

    private func problemBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Circle().fill(Theme.amber).frame(width: 6, height: 6)
            Text(text)
                .font(Theme.text(11.5))
                .foregroundStyle(Theme.fg2)
                .lineLimit(2)
            Spacer()
            Button { store.clearProblem() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.fg3)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Theme.panel)
    }

    // MARK: 极简无框筛选条 + 右侧等宽库存摘要

    private var filters: [String] {
        switch tab {
        case .roasted: return ["全部", "在喝", "养豆", "赏味", "喝完"]
        case .green:   return ["全部", "有货", "用完"]
        }
    }

    private var summaryText: String {
        switch tab {
        case .roasted:
            let active = store.roasted.filter { !$0.isFinished }
            let grams = Int(active.reduce(0) { $0 + max(0, $1.remainingGrams) }.rounded())
            return grams > 0 ? "\(active.count) 支 · \(grams)g" : "\(store.roasted.count) 支"
        case .green:
            let total = Int(store.greens.reduce(0) { $0 + store.remaining(ofGreen: $1.id) }.rounded())
            return total > 0 ? "\(store.greens.count) 支 · \(total)g" : "\(store.greens.count) 支"
        }
    }

    private var filterStrip: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 16) {
                    ForEach(filters, id: \.self) { f in
                        let on = filter == f
                        Button {
                            withAnimation(.easeOut(duration: 0.14)) {
                                filter = f
                                activePopoverBeanID = nil
                            }
                        } label: {
                            Text(f)
                                .font(Theme.text(11.5, weight: on ? .medium : .regular))
                                .foregroundStyle(on ? Theme.fg : Theme.fg3)
                                .padding(.vertical, 9)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)

            Text(summaryText)
                .font(Theme.monoSmall)
                .foregroundStyle(Theme.fg3)
                .padding(.leading, 10)
        }
        .padding(.horizontal, 20)
        .hairlineBottom()
    }

    // MARK: 熟豆列表（brew-guide BeanListItem 原生复刻）

    private var filteredRoasted: [RoastedBean] {
        store.roasted
            .filter {
                matches($0.displayTitle, $0.nameEn, $0.originLine, $0.variety,
                        $0.process, $0.flavors.joined(separator: " "))
            }
            .filter { bean in
                switch filter {
                case "在喝": return !bean.isFinished
                case "养豆": return !bean.isFinished && store.phase(of: bean).phase == .resting
                case "赏味": return !bean.isFinished && store.phase(of: bean).phase == .peak
                case "喝完": return bean.isFinished
                default:    return true
                }
            }
    }

    @ViewBuilder
    private var roastedList: some View {
        let items = filteredRoasted
        if items.isEmpty {
            emptyState
        } else {
            ForEach(items) { bean in
                roastedRow(bean)
            }
        }
    }

    private func roastedRow(_ bean: RoastedBean) -> some View {
        let info = store.phase(of: bean)
        let thumb = store.image(named: store.effectivePhotoFile(for: bean))
        let dotColor: Color? = bean.isFinished ? nil : (info.phase == .declining ? nil : Theme.phaseColor(info.phase))
        let isPopoverOpen = activePopoverBeanID == bean.id
        let sourceRecord = store.database.brewRecord(bean.id)
        let coverSub = bean.isBlend ? "拼配" : (!bean.country.isEmpty ? bean.country : bean.process)

        return VStack(alignment: .trailing, spacing: 8) {
            HStack(alignment: .top, spacing: 13) {
                NavigationLink(value: NavDest.roasted(bean.id)) {
                    BeanCoverThumb(photo: thumb,
                                   title: bean.displayTitle,
                                   badge: bean.isBlend ? "拼配" : bean.level.short,
                                   subline: coverSub,
                                   template: bean.preferredTemplate ?? store.settings.defaultTemplate,
                                   isGreen: false,
                                   thumbStyle: store.settings.thumbStyle,
                                   size: 56,
                                   cornerRadius: Theme.rThumb,
                                   statusDotColor: dotColor)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 5) {
                    NavigationLink(value: NavDest.roasted(bean.id)) {
                        Text(bean.displayTitle)
                            .font(Theme.text(14.5, weight: .medium))
                            .foregroundStyle(Theme.fg)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)

                    // Meta 行：状态 · 可点击的虚线剩余克数 · 烘焙度
                    HStack(spacing: 6) {
                        Text(bean.isFinished ? shortDate(bean.roastDate) : shortPhaseText(info))
                            .foregroundStyle(bean.isFinished ? Theme.fg3 : Theme.fg2)

                        if bean.weightGrams > 0 {
                            Text("·").foregroundStyle(Theme.fg3.opacity(0.6))

                            Button {
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                                    activePopoverBeanID = (activePopoverBeanID == bean.id) ? nil : bean.id
                                }
                            } label: {
                                HStack(spacing: 0) {
                                    DashedValueLabel(text: "\(Int(bean.remainingGrams))",
                                                     showDash: !bean.isFinished)
                                    Text("/\(Int(bean.weightGrams))克")
                                        .monospacedDigit()
                                }
                                .foregroundStyle(bean.isFinished ? Theme.fg3 : Theme.fg2)
                                .padding(.vertical, 10)
                                .padding(.horizontal, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, -10)
                            .disabled(sourceRecord != nil)
                            .padding(.horizontal, -4)
                        }

                        Text("·").foregroundStyle(Theme.fg3.opacity(0.6))
                        Text(bean.level.short)
                            .foregroundStyle(bean.isFinished ? Theme.fg3 : Theme.fg2)
                    }
                    .font(Theme.text(11.5, weight: .medium))
                    .lineLimit(1)

                    // 风味 / 短句轻灰条（brew-guide bg-neutral-100 px-1.5 py-1 rounded）
                    let noteText = !bean.flavors.isEmpty
                        ? bean.flavors.joined(separator: "、")
                        : bean.story
                    if !noteText.isEmpty {
                        NavigationLink(value: NavDest.roasted(bean.id)) {
                            Text(noteText)
                                .font(Theme.text(11, weight: .medium))
                                .foregroundStyle(Theme.fg2.opacity(0.85))
                                .lineLimit(1)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 4))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .opacity(bean.isFinished ? 0.46 : 1)
            .contextMenu {
                if sourceRecord == nil && bean.isFinished {
                    Button { store.reopenRoasted(bean.id) } label: {
                        Label("恢复在喝", systemImage: "arrow.uturn.backward")
                    }
                } else if sourceRecord == nil {
                    Button { store.markRoastedFinished(bean.id) } label: {
                        Label("标记喝完", systemImage: "checkmark.circle")
                    }
                }
                Button(role: .destructive) {
                    pendingDelete = .roasted(bean)
                } label: {
                    Label("删除熟豆", systemImage: "trash")
                }
                .disabled(sourceRecord?.archived == false)
            }

            // 原位悬浮扣减浮窗（点击虚线克数展开）
            if isPopoverOpen {
                inlineConsumePopover(for: bean)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
            }
        }
    }

    private func inlineConsumePopover(for bean: RoastedBean) -> some View {
        let g1 = Int(store.settings.defaultBrewGrams)
        let g2 = g1 == 18 ? 15 : 18

        return HStack(spacing: 6) {
            if !bean.isFinished {
                popChip("-\(g1)g") {
                    store.consumeRoasted(bean.id, grams: Double(g1))
                    Haptics.light()
                    withAnimation { activePopoverBeanID = nil }
                }
                popChip("-\(g2)g") {
                    store.consumeRoasted(bean.id, grams: Double(g2))
                    Haptics.light()
                    withAnimation { activePopoverBeanID = nil }
                }
                popChip("自定义") {
                    activePopoverBeanID = nil
                    customConsumeBeanID = bean.id
                }
                popChip("喝完", accent: true) {
                    store.markRoastedFinished(bean.id)
                    Haptics.light()
                    withAnimation { activePopoverBeanID = nil }
                }
            } else {
                popChip("恢复在喝", accent: true) {
                    store.reopenRoasted(bean.id)
                    Haptics.light()
                    withAnimation { activePopoverBeanID = nil }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line2, lineWidth: 0.6))
        .shadow(color: .black.opacity(0.11), radius: 14, y: 5)
    }

    private func popChip(_ title: String, accent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.monoSmall)
                .foregroundStyle(accent ? Theme.bg : Theme.fg)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(accent ? Theme.fg : Theme.panel, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }

    // MARK: 生豆列表

    private var filteredGreens: [GreenBean] {
        store.greens
            .filter {
                matches($0.displayTitle, $0.nameEn, $0.originLine, $0.variety,
                        $0.process, $0.importer, $0.batch)
            }
            .filter { g in
                let left = store.remaining(ofGreen: g.id)
                switch filter {
                case "有货": return left > 0 || g.weightGrams <= 0
                case "用完": return g.weightGrams > 0 && left <= 0
                default:    return true
                }
            }
    }

    @ViewBuilder
    private var greenList: some View {
        let items = filteredGreens
        if items.isEmpty {
            emptyState
        } else {
            ForEach(items) { g in
                greenRow(g)
            }
        }
    }

    private func greenRow(_ g: GreenBean) -> some View {
        let left = store.remaining(ofGreen: g.id)
        let depleted = g.weightGrams > 0 && left <= 0
        let thumb = store.image(named: g.labelImageFile)
        let origin = [g.country, g.region].filter { !$0.isEmpty }.joined(separator: " ")
        let subLine = [g.variety, g.altitude, g.importer].filter { !$0.isEmpty }.joined(separator: " · ")
        let coverSub = !g.country.isEmpty ? g.country : g.process

        return HStack(alignment: .top, spacing: 13) {
            NavigationLink(value: NavDest.green(g.id)) {
                BeanCoverThumb(photo: thumb,
                               title: g.displayTitle,
                               badge: "生豆",
                               subline: coverSub,
                               template: store.settings.defaultTemplate,
                               isGreen: true,
                               thumbStyle: store.settings.thumbStyle,
                               size: 56,
                               cornerRadius: Theme.rThumb,
                               statusDotColor: depleted ? nil : Theme.green)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    NavigationLink(value: NavDest.green(g.id)) {
                        Text(g.displayTitle)
                            .font(Theme.text(14.5, weight: .medium))
                            .foregroundStyle(Theme.fg)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)

                    // 克制的文字触发器，点开底部半高轻抽屉烘一炉
                    Button {
                        sheetRoute = .quickRoast(g.id)
                    } label: {
                        Text("烘一炉")
                            .font(Theme.text(11, weight: .medium))
                            .foregroundStyle(Theme.fg2)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 6) {
                    if !origin.isEmpty {
                        Text(origin)
                        Text("·").foregroundStyle(Theme.fg3.opacity(0.6))
                    }
                    if g.weightGrams > 0 {
                        Text("剩 \(Int(left))/\(Int(g.weightGrams))克")
                            .monospacedDigit()
                            .foregroundStyle(Theme.fg3)
                    }
                    if g.pricePerKg > 0 {
                        Text("·").foregroundStyle(Theme.fg3.opacity(0.6))
                        Text("¥\(Int(g.pricePerKg))/kg").monospacedDigit()
                    }
                }
                .font(Theme.text(11.5, weight: .medium))
                .foregroundStyle(depleted ? Theme.fg3 : Theme.fg2)
                .lineLimit(1)

                if !subLine.isEmpty {
                    NavigationLink(value: NavDest.green(g.id)) {
                        Text(subLine)
                            .font(Theme.text(11, weight: .medium))
                            .foregroundStyle(Theme.fg2.opacity(0.85))
                            .lineLimit(1)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .opacity(depleted ? 0.46 : 1)
        .contextMenu {
            if store.greens.count >= 2 {
                Button { sheetRoute = .quickBlend(g.id) } label: {
                    Label("拼配这支豆", systemImage: "square.stack.3d.up")
                }
            }
            Button(role: .destructive) { pendingDelete = .green(g) } label: {
                Label("删除生豆", systemImage: "trash")
            }
            .disabled(store.database.brewRecord(g.id)?.archived == false)
        }
    }

    // MARK: 底栏与空态

    private var bottomActions: [BrewBottomAction] {
        switch tab {
        case .roasted:
            return [
                BrewBottomAction(title: "录入熟豆", icon: "plus", emphasized: true) { sheetRoute = .newRoasted },
            ]
        case .green:
            if store.greens.isEmpty {
                return [
                    BrewBottomAction(title: "录入生豆", icon: "plus", emphasized: true) { sheetRoute = .newGreen },
                ]
            }
            return [
                BrewBottomAction(title: "烘一炉", icon: "flame") { sheetRoute = .newRoast },
                BrewBottomAction(title: "录入生豆", icon: "plus", emphasized: true) { sheetRoute = .newGreen },
            ]
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Text(query.isEmpty ? (tab == .green ? "生豆库还是空的" : "还没有熟豆记录") : "没有匹配的豆子")
                .font(Theme.text(13, weight: .medium))
                .foregroundStyle(Theme.fg2)
            Text(tab == .green
                 ? "点下方「录入生豆」，支持扫标签自动识别或手动填写"
                 : "切到生豆页点「烘一炉」，或直接点下方「录入熟豆」")
                .font(Theme.text(11.5))
                .foregroundStyle(Theme.fg3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 96)
    }

    // MARK: 辅助

    private func shortPhaseText(_ info: BeanPhaseInfo) -> String {
        switch info.phase {
        case .resting:   return "养豆第\(info.dayInPhase)天"
        case .peak:      return "赏味 · 剩\(info.daysToNext)天"
        case .declining: return "过赏味\(info.dayInPhase)天"
        }
    }

    private func shortDate(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd"
        return f.string(from: d)
    }

    private func matches(_ fields: String...) -> Bool {
        guard !query.isEmpty else { return true }
        let q = query.lowercased()
        return fields.contains { $0.lowercased().contains(q) }
    }

    @ViewBuilder
    private func sheetView(for item: SheetRoute) -> some View {
        switch item {
        case .newRoasted:
            BeanEntryDrawer(kind: .roasted) { _ in } onCreatedRoasted: { newID in
                tab = .roasted
                navPath.append(.roasted(newID))
            }
        case .newGreen:
            BeanEntryDrawer(kind: .green) { newID in
                tab = .green
                navPath.append(.green(newID))
            } onCreatedRoasted: { _ in }
        case .newRoast:
            RoastEditor(batchID: nil, presetGreenID: nil) { newRoastedID in
                tab = .roasted
                navPath.append(.roasted(newRoastedID, justRoasted: true))
            }
            .presentationDetents([.medium, .large])
            .presentationBackground(Theme.bg)
        case .quickRoast(let greenID):
            RoastEditor(batchID: nil, presetGreenID: greenID, initialMode: .single) { newRoastedID in
                tab = .roasted
                navPath = [.roasted(newRoastedID, justRoasted: true)]
            }
            .presentationDetents([.medium, .large])
            .presentationCornerRadius(22)
            .presentationDragIndicator(.hidden)
        case .quickBlend(let greenID):
            RoastEditor(batchID: nil, presetGreenID: greenID, initialMode: .blend) { newRoastedID in
                tab = .roasted
                navPath = [.roasted(newRoastedID, justRoasted: true)]
            }
            .presentationDetents([.medium, .large])
            .presentationCornerRadius(22)
            .presentationDragIndicator(.hidden)
        case .settings:
            SettingsSheet()
                .presentationDragIndicator(.visible)
        }
    }
}
