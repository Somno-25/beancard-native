import SwiftUI

/// 主界面：抄 brew-guide 的骨架——
/// 顶部标题栏、一行视图切换、搜索、筛选、列表、底部操作栏。
/// 详情不跳页面，一律弹抽屉（sheet）。
struct LibraryView: View {
    @Environment(BeanStore.self) private var store

    enum Tab: String, CaseIterable, Identifiable {
        case roasted = "熟豆"
        case green = "生豆"
        case roast = "烘焙"
        var id: String { rawValue }
    }

    @State private var tab: Tab = .roasted
    @State private var query = ""
    @State private var filter: String = "全部"
    @State private var route: Route?

    var body: some View {
        VStack(spacing: 0) {
            header
            tabBar
            searchBar
            filterBar

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows, id: \.id) { row in
                        Button {
                            route = row.route
                        } label: {
                            BeanRow(title: row.title,
                                    meta: row.meta,
                                    badge: String(row.title.prefix(1)),
                                    phase: row.phase,
                                    note: row.note)
                        }
                        .buttonStyle(.plain)
                        hairline
                    }

                    if rows.isEmpty {
                        emptyState
                    }
                }
                .padding(.horizontal, 14)
            }
            .scrollIndicators(.hidden)

            bottomBar
        }
        .panelBackground()
        .sheet(item: $route) { item in
            sheet(for: item)
                .presentationBackground(Theme.bg)
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("豆卡")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.fg)
            Text("BEANCARD")
                .font(.system(size: 9, weight: .medium))
                .tracking(1.4)
                .foregroundStyle(Theme.fg3)
            Spacer()
            Button {
                route = .settings
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.fg2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    // MARK: 视图切换

    private var tabBar: some View {
        HStack(spacing: 2) {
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
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 9))
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    // MARK: 搜索

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(Theme.fg3)
            TextField("", text: $query,
                      prompt: Text("搜索豆名、产区、品种").foregroundStyle(Theme.fg3))
                .font(Theme.text(13))
                .foregroundStyle(Theme.fg)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.fg3)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    // MARK: 筛选

    private var filters: [String] {
        switch tab {
        case .roasted: return ["全部", "养豆", "赏味", "衰退"]
        case .green: return ["全部", "有货", "用完"]
        case .roast: return ["全部"]
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(filters, id: \.self) { f in
                    let on = filter == f
                    Button {
                        filter = f
                    } label: {
                        Text(f)
                            .font(Theme.text(11))
                            .foregroundStyle(on ? Theme.fg : Theme.fg3)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(on ? Theme.panel3 : Color.clear,
                                       in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
        }
        .scrollIndicators(.hidden)
        .padding(.bottom, 6)
    }

    // MARK: 行数据

    private struct Row: Identifiable {
        let id: UUID
        let route: Route
        let title: String
        let meta: String
        let phase: BeanPhase?
        let note: String?
    }

    private var rows: [Row] {
        switch tab {
        case .roasted:
            return store.roasted
                .filter { matches($0.displayTitle, $0.originLine, $0.variety, $0.process) }
                .filter { bean in
                    switch filter {
                    case "养豆": return store.phase(of: bean).phase == .resting
                    case "赏味": return store.phase(of: bean).phase == .peak
                    case "衰退": return store.phase(of: bean).phase == .declining
                    default: return true
                    }
                }
                .map { bean in
                    let info = store.phase(of: bean)
                    let meta = [bean.level.short, info.hint, bean.weightText]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    return Row(id: bean.id,
                               route: .roasted(bean.id),
                               title: bean.displayTitle,
                               meta: meta,
                               phase: info.phase,
                               note: bean.flavors.prefix(3).joined(separator: " · "))
                }

        case .green:
            return store.greens
                .filter { matches($0.displayTitle, $0.originLine, $0.variety, $0.process, $0.importer) }
                .filter { g in
                    let left = store.remaining(ofGreen: g.id)
                    switch filter {
                    case "有货": return left > 0
                    case "用完": return left <= 0
                    default: return true
                    }
                }
                .map { g in
                    let left = store.remaining(ofGreen: g.id)
                    let meta = [origin(g), "\(Int(left))g"]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    return Row(id: g.id,
                               route: .green(g.id),
                               title: g.displayTitle,
                               meta: meta,
                               phase: nil,
                               note: g.variety.isEmpty ? nil : g.variety)
                }

        case .roast:
            return store.roasts
                .filter { matches($0.greenName, $0.roastedName) }
                .map { b in
                    let loss = b.lossRate.map { String(format: "失重 %.0f%%", $0 * 100) } ?? ""
                    let meta = ["\(Int(b.inputGrams))g → \(Int(b.outputGrams))g", loss, shortDate(b.roastDate)]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    return Row(id: b.id,
                               route: .roast(b.id),
                               title: b.greenName.isEmpty ? b.roastedName : b.greenName,
                               meta: meta,
                               phase: nil,
                               note: b.level.short)
                }
        }
    }

    private func origin(_ g: GreenBean) -> String {
        [g.country, g.region].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func matches(_ fields: String...) -> Bool {
        guard !query.isEmpty else { return true }
        let q = query.lowercased()
        return fields.contains { $0.lowercased().contains(q) }
    }

    private func shortDate(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd"
        return f.string(from: d)
    }

    private func count(for tab: Tab) -> Int {
        switch tab {
        case .roasted: return store.roasted.count
        case .green: return store.greens.count
        case .roast: return store.roasts.count
        }
    }

    // MARK: 空态

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: tab == .green ? "leaf" : "cup.and.saucer")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Theme.fg3)
            Text(query.isEmpty ? "还没有记录" : "没找到匹配的豆子")
                .font(Theme.text(12))
                .foregroundStyle(Theme.fg3)
            Text(tab == .green ? "点下面的「新建生豆」，或者拍张标签照片" : "点下面的按钮开始")
                .font(Theme.text(11))
                .foregroundStyle(Theme.fg3.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }

    /// 生豆库底部「烘这支豆」默认拿哪支：优先最近更新、且还有库存的那支。
    /// 不弹选择器——真正常用的就是「刚买的那袋」，多点一下都是负担。
    private var selectedGreenID: UUID? {
        store.greens.first { store.remaining(ofGreen: $0.id) > 0 }?.id
    }

    // MARK: 底部操作栏（brew-guide 的 BottomActionBar）

    private var bottomBar: some View {
        HStack(spacing: 0) {
            switch tab {
            case .roasted:
                barButton("新建熟豆", "plus") { route = .newRoasted }
                barDivider
                barButton("拍照导入", "camera") { route = .scan }
            case .green:
                barButton("新建生豆", "plus") { route = .newGreen }
                barDivider
                barButton("拍照录入", "camera") { route = .scan }
                barDivider
                barButton("烘这支豆", "flame") { route = .newRoast(selectedGreenID) }
            case .roast:
                barButton("记一笔烘焙", "flame") { route = .newRoast(nil) }
            }
        }
        .frame(height: 52)
        .background(
            LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg],
                           startPoint: .top, endPoint: .center)
        )
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.line).frame(height: 0.5)
        }
    }

    private func barButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11))
                Text(title).font(Theme.text(12))
            }
            .foregroundStyle(Theme.fg2)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var barDivider: some View {
        Rectangle()
            .fill(Theme.line2)
            .frame(width: 0.5, height: 14)
    }

    private var hairline: some View {
        Rectangle().fill(Theme.line).frame(height: 0.5).padding(.leading, 54)
    }

    // MARK: 路由

    enum Route: Identifiable {
        case roasted(UUID)
        case green(UUID)
        case roast(UUID)
        case newRoasted
        case newGreen
        case newRoast(UUID?)
        case scan
        case settings

        var id: String {
            switch self {
            case .roasted(let id): return "r-\(id)"
            case .green(let id): return "g-\(id)"
            case .roast(let id): return "b-\(id)"
            case .newRoasted: return "new-r"
            case .newGreen: return "new-g"
            case .newRoast: return "new-b"
            case .scan: return "scan"
            case .settings: return "settings"
            }
        }
    }

    @ViewBuilder
    private func sheet(for item: Route) -> some View {
        switch item {
        case .roasted(let id):
            if let bean = store.roasted(id) {
                RoastedEditor(beanID: bean.id)
            } else { missing }
        case .green(let id):
            if let bean = store.green(id) {
                GreenEditor(greenID: bean.id)
            } else { missing }
        case .roast(let id):
            if let batch = store.roasts.first(where: { $0.id == id }) {
                RoastEditor(batchID: batch.id)
            } else { missing }
        case .newRoasted:
            RoastedEditor(beanID: nil)
        case .newGreen:
            GreenEditor(greenID: nil)
        case .newRoast(let greenID):
            RoastEditor(batchID: nil, presetGreenID: greenID) { newID in
                route = .roasted(newID)
            }
        case .scan:
            ScanSheet()
        case .settings:
            SettingsSheet()
        }
    }

    private var missing: some View {
        Text("这条记录已经不在了").foregroundStyle(Theme.fg3)
    }
}
