import SwiftUI

/// 主界面（brew-guide 骨架）：
/// 顶部只留「熟豆 / 生豆」两个主视图；点击进入「浏览/操作优先」的详情页，
/// 生豆行右侧直接放一枚「烘」按钮，一键开始烘一炉并直跳新熟豆的豆卡。
struct LibraryView: View {
    @Environment(BeanStore.self) private var store

    enum Tab: String, CaseIterable, Identifiable {
        case roasted = "熟豆"
        case green = "生豆"
        var id: String { rawValue }
    }

    enum NavDest: Hashable {
        case roasted(UUID)
        case green(UUID)
    }

    enum SheetRoute: Identifiable {
        case newRoasted
        case newGreen
        case quickRoast(UUID)
        case scan
        case settings

        var id: String {
            switch self {
            case .newRoasted: return "new-roasted"
            case .newGreen: return "new-green"
            case .quickRoast(let gid): return "roast-\(gid)"
            case .scan: return "scan"
            case .settings: return "settings"
            }
        }
    }

    @State private var tab: Tab = .roasted
    @State private var query = ""
    @State private var filter = "全部"
    @State private var navPath: [NavDest] = []
    @State private var sheetRoute: SheetRoute?

    var body: some View {
        NavigationStack(path: $navPath) {
            VStack(spacing: 0) {
                header
                if let problem = store.lastProblem {
                    problemBanner(problem)
                }
                tabBar
                searchBar
                filterBar

                ScrollView {
                    LazyVStack(spacing: 0) {
                        if tab == .roasted {
                            roastedList
                        } else {
                            greenList
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)

                bottomBar
            }
            .panelBackground()
            .navigationBarHidden(true)
            .navigationDestination(for: NavDest.self) { dest in
                switch dest {
                case .roasted(let id):
                    RoastedDetailView(beanID: id)
                case .green(let id):
                    GreenDetailView(greenID: id) { newRoastedID in
                        tab = .roasted
                        navPath = [.roasted(newRoastedID)]
                    }
                }
            }
            .sheet(item: $sheetRoute) { item in
                sheetView(for: item)
                    .presentationBackground(Theme.bg)
                    .presentationDragIndicator(.visible)
            }
        }
        .tint(Theme.fg)
    }

    // MARK: 头部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("豆卡")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.fg)
            Text("BEANCARD")
                .font(.system(size: 9.5, weight: .medium))
                .tracking(1.6)
                .foregroundStyle(Theme.fg3)
            Spacer()
            Button {
                sheetRoute = .settings
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.fg2)
                    .padding(6)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private func problemBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 11))
                .foregroundStyle(Theme.amber)
            Text(text)
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg2)
                .lineLimit(2)
            Spacer()
            Button {
                store.clearProblem()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.fg3)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.amber.opacity(0.35), lineWidth: 0.6))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    // MARK: 视图切换（熟豆 / 生豆）

    private var tabBar: some View {
        HStack(spacing: 3) {
            ForEach(Tab.allCases) { t in
                let on = tab == t
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        tab = t
                        filter = "全部"
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(t.rawValue)
                            .font(Theme.text(13, weight: on ? .medium : .regular))
                            .foregroundStyle(on ? Theme.fg : Theme.fg3)
                        Text("\(count(for: t))")
                            .font(Theme.monoSmall)
                            .foregroundStyle(on ? Theme.fg2 : Theme.fg3)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(on ? Theme.panel2 : Color.clear,
                                in: RoundedRectangle(cornerRadius: 7))
                    .shadow(color: on ? Color.black.opacity(0.06) : .clear, radius: 2, y: 1)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    // MARK: 搜索与筛选

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(Theme.fg3)
            TextField("", text: $query,
                      prompt: Text(tab == .roasted ? "搜索熟豆、产区、风味" : "搜索生豆、产区、品种、生豆商")
                        .foregroundStyle(Theme.fg3))
                .font(Theme.text(13))
                .foregroundStyle(Theme.fg)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.fg3)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 9))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var filters: [String] {
        switch tab {
        case .roasted: return ["全部", "在喝", "养豆", "赏味", "衰退", "已喝完"]
        case .green:   return ["全部", "有货", "用完"]
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(filters, id: \.self) { f in
                    let on = filter == f
                    Button { filter = f } label: {
                        Text(f)
                            .font(Theme.text(11.5, weight: on ? .medium : .regular))
                            .foregroundStyle(on ? Theme.bg : Theme.fg3)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(on ? Theme.fg : Theme.panel, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.bottom, 6)
    }

    // MARK: 熟豆列表

    private var filteredRoasted: [RoastedBean] {
        store.roasted
            .filter {
                matches($0.displayTitle, $0.nameEn, $0.originLine, $0.variety,
                        $0.process, $0.flavors.joined(separator: " "))
            }
            .filter { bean in
                switch filter {
                case "在喝":   return !bean.isFinished
                case "养豆":   return !bean.isFinished && store.phase(of: bean).phase == .resting
                case "赏味":   return !bean.isFinished && store.phase(of: bean).phase == .peak
                case "衰退":   return !bean.isFinished && store.phase(of: bean).phase == .declining
                case "已喝完": return bean.isFinished
                default:      return true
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
                let info = store.phase(of: bean)
                let thumb = store.image(named: store.effectivePhotoFile(for: bean))
                let statusText = bean.isFinished ? "已喝完" : info.hint
                let meta = [bean.level.short, statusText, bean.weightText]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")

                NavigationLink(value: NavDest.roasted(bean.id)) {
                    BeanRow(title: bean.displayTitle,
                            meta: meta,
                            thumbnail: thumb,
                            phase: bean.isFinished ? nil : info.phase,
                            note: bean.flavors.prefix(3).joined(separator: " · "),
                            dimmed: bean.isFinished) {
                        if bean.isFinished {
                            Text("喝完")
                                .font(Theme.text(10))
                                .foregroundStyle(Theme.fg3)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(Theme.panel3, in: Capsule())
                        } else {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Theme.fg3.opacity(0.6))
                        }
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if !bean.isFinished && bean.weightGrams > 0 {
                        let g = Int(store.settings.defaultBrewGrams)
                        Button {
                            store.consumeRoasted(bean.id, grams: store.settings.defaultBrewGrams)
                        } label: {
                            Label("扣减 \(g)g", systemImage: "minus.circle")
                        }
                    }
                    if bean.isFinished {
                        Button {
                            store.reopenRoasted(bean.id)
                        } label: {
                            Label("恢复在喝", systemImage: "arrow.uturn.backward")
                        }
                    } else {
                        Button {
                            store.markRoastedFinished(bean.id)
                        } label: {
                            Label("标记喝完", systemImage: "checkmark.circle")
                        }
                    }
                    Button(role: .destructive) {
                        store.deleteRoasted(bean.id)
                    } label: {
                        Label("删除熟豆", systemImage: "trash")
                    }
                }
                hairline
            }
        }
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
                let left = store.remaining(ofGreen: g.id)
                let depleted = g.weightGrams > 0 && left <= 0
                let thumb = store.image(named: g.labelImageFile)
                let origin = [g.country, g.region].filter { !$0.isEmpty }.joined(separator: " ")
                let stockText = g.weightGrams > 0 ? "剩 \(Int(left))g" : ""
                let meta = [origin, g.process, stockText]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")

                HStack(spacing: 8) {
                    NavigationLink(value: NavDest.green(g.id)) {
                        BeanRow(title: g.displayTitle,
                                meta: meta,
                                thumbnail: thumb,
                                phase: nil,
                                note: [g.variety, g.importer].filter { !$0.isEmpty }.joined(separator: " · "),
                                dimmed: depleted)
                    }
                    .buttonStyle(.plain)

                    // 极速「烘一炉」快捷入口：不用先点进详情页，对着这支生豆一步开烘
                    Button {
                        sheetRoute = .quickRoast(g.id)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 9.5))
                            Text("烘")
                                .font(Theme.text(11.5, weight: .medium))
                        }
                        .foregroundStyle(Theme.bg)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.fg, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .contextMenu {
                    Button {
                        sheetRoute = .quickRoast(g.id)
                    } label: {
                        Label("烘一炉", systemImage: "flame")
                    }
                    Button(role: .destructive) {
                        store.deleteGreen(g.id)
                    } label: {
                        Label("删除生豆", systemImage: "trash")
                    }
                }
                hairline
            }
        }
    }

    // MARK: 底部操作栏

    private var bottomBar: some View {
        HStack(spacing: 0) {
            switch tab {
            case .roasted:
                barButton("新建熟豆", "plus") { sheetRoute = .newRoasted }
                barDivider
                barButton("拍照录生豆", "doc.viewfinder") { sheetRoute = .scan }
            case .green:
                barButton("拍照录生豆", "doc.viewfinder", emphasized: true) { sheetRoute = .scan }
                barDivider
                barButton("手动建生豆", "plus") { sheetRoute = .newGreen }
            }
        }
        .frame(height: 52)
        .background(Theme.bg)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.line).frame(height: 0.5)
        }
    }

    private func barButton(_ title: String,
                           _ icon: String,
                           emphasized: Bool = false,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12))
                Text(title).font(Theme.text(12.5, weight: emphasized ? .medium : .regular))
            }
            .foregroundStyle(emphasized ? Theme.fg : Theme.fg2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var barDivider: some View {
        Rectangle().fill(Theme.line2).frame(width: 0.5, height: 15)
    }

    private var hairline: some View {
        Rectangle().fill(Theme.line).frame(height: 0.5).padding(.leading, 57)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: tab == .green ? "leaf" : "cup.and.saucer")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(Theme.fg3)
            Text(query.isEmpty ? (tab == .green ? "生豆库还是空的" : "还没有熟豆") : "没找到匹配的豆子")
                .font(Theme.text(13, weight: .medium))
                .foregroundStyle(Theme.fg2)
            Text(tab == .green
                 ? "点下方「拍照录生豆」，自动纠偏并由苹果本机 AI 提取信息"
                 : "去生豆库点一下「烘」，或直接新建一支熟豆生成豆卡")
                .font(Theme.text(11.5))
                .foregroundStyle(Theme.fg3)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 72)
    }

    // MARK: 辅助

    private func matches(_ fields: String...) -> Bool {
        guard !query.isEmpty else { return true }
        let q = query.lowercased()
        return fields.contains { $0.lowercased().contains(q) }
    }

    private func count(for tab: Tab) -> Int {
        switch tab {
        case .roasted: return store.roasted.count
        case .green:   return store.greens.count
        }
    }

    @ViewBuilder
    private func sheetView(for item: SheetRoute) -> some View {
        switch item {
        case .newRoasted:
            RoastedEditor(beanID: nil) { newID in
                tab = .roasted
                navPath.append(.roasted(newID))
            }
        case .newGreen:
            GreenEditor(greenID: nil) { newID in
                tab = .green
                navPath.append(.green(newID))
            }
        case .quickRoast(let greenID):
            RoastEditor(batchID: nil, presetGreenID: greenID) { newRoastedID in
                tab = .roasted
                navPath = [.roasted(newRoastedID)]
            }
        case .scan:
            ScanSheet { newGreenID in
                tab = .green
                navPath = [.green(newGreenID)]
            }
        case .settings:
            SettingsSheet()
        }
    }
}
