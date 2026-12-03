import SwiftUI

/// 生豆详情页（方案 A · 原味手账）：
/// 支持直接生成生豆电子豆卡与热敏豆签蓝牙直打，并完整展示该生豆参与过的单品与拼配炉次。
struct GreenDetailView: View {
    @Environment(BeanStore.self) private var store

    let greenID: UUID
    var onRoastCreated: ((UUID) -> Void)? = nil

    @State private var showEditor = false
    @State private var showRoast = false
    @State private var showGreenCard = false
    @State private var showThermalPrint = false
    @State private var editingBatchID: UUID?
    @State private var showFullPhoto = false

    private var green: GreenBean? { store.green(greenID) }

    var body: some View {
        Group {
            if let green {
                content(green)
                    .safeAreaInset(edge: .bottom) {
                        if let record = store.database.brewRecord(greenID) {
                            Text(record.archived ? "Brew Guide · 来源已移除" : "Brew Guide · 在来源豆库维护原料信息")
                                .font(.footnote).padding(6).background(.regularMaterial)
                        }
                    }
            } else {
                Text("这支生豆已被删除")
                    .font(Theme.text(12.5))
                    .foregroundStyle(Theme.fg3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .panelBackground()
            }
        }
        .navigationTitle(green?.displayTitle ?? "生豆")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if green != nil && store.database.brewRecord(greenID) == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑") { showEditor = true }
                        .font(Theme.text(12.5, weight: .medium))
                        .foregroundStyle(Theme.fg2)
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            GreenEditor(greenID: greenID)
                .presentationBackground(Theme.bg)
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showRoast) {
            RoastEditor(batchID: nil, presetGreenID: greenID) { newRoastedID in
                showRoast = false
                onRoastCreated?(newRoastedID)
            }
            .presentationBackground(Theme.bg)
            .presentationDetents([.medium, .large])
            .presentationCornerRadius(22)
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showGreenCard) {
            if let green {
                let spec = store.cardSpec(for: green,
                                          style: CardStyle(template: .paper, size: .portrait))
                CardPreviewView(spec: spec)
                    .presentationBackground(Theme.bg)
            }
        }
        .sheet(isPresented: $showThermalPrint) {
            if let green {
                ThermalPrintSheet(spec: store.cardSpec(for: green))
                    .presentationBackground(Theme.bg)
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(item: Binding(get: { editingBatchID.map(BatchEditItem.init) }, set: { _ in editingBatchID = nil })) { item in
            RoastEditor(batchID: item.id)
                .presentationBackground(Theme.bg)
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(22)
        }
        .sheet(isPresented: $showFullPhoto) {
            if let green, let img = store.image(named: green.labelImageFile) {
                FullImageViewer(image: img, title: "\(green.displayTitle) · 标签原图")
            }
        }
    }

    private func content(_ g: GreenBean) -> some View {
        let remaining = store.remaining(ofGreen: g.id)
        let batches = store.roasts(ofGreen: g.id)
        let img = store.image(named: g.labelImageFile)
        let ratio = g.weightGrams > 0 ? min(1, max(0, remaining / g.weightGrams)) : 0

        return ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // 1) 头部摘要（默认迷你豆卡，点封面直达生豆卡预览；切照片模式时点封面看原图）
                    HStack(alignment: .top, spacing: 14) {
                        let showingPhoto = store.settings.thumbStyle == .photo && img != nil
                        let coverSub = !g.country.isEmpty ? g.country : g.process
                        Button {
                            if showingPhoto { showFullPhoto = true } else { showGreenCard = true }
                        } label: {
                            BeanCoverThumb(photo: img,
                                           title: g.displayTitle,
                                           badge: "生豆",
                                           subline: coverSub,
                                           template: store.settings.defaultTemplate,
                                           isGreen: true,
                                           thumbStyle: store.settings.thumbStyle,
                                           size: 64,
                                           cornerRadius: 6,
                                           statusDotColor: remaining > 0 ? Theme.green : nil)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(g.displayTitle)
                                .font(Theme.text(15.5, weight: .semibold))
                                .foregroundStyle(Theme.fg)
                            if !g.nameEn.isEmpty {
                                Text(g.nameEn)
                                    .font(Theme.text(11))
                                    .foregroundStyle(Theme.fg3)
                                    .lineLimit(1)
                            }
                            HStack(spacing: 6) {
                                if g.weightGrams > 0 {
                                    Text("剩 \(Int(remaining)) / \(Int(g.weightGrams))g")
                                        .monospacedDigit()
                                        .foregroundStyle(Theme.fg)
                                } else {
                                    Text("未设买入总量").foregroundStyle(Theme.fg3)
                                }
                                if g.pricePerKg > 0 {
                                    Text("·").foregroundStyle(Theme.fg3)
                                    Text("¥\(Int(g.pricePerKg))/kg").monospacedDigit().foregroundStyle(Theme.fg2)
                                }
                            }
                            .font(Theme.text(12, weight: .medium))
                            .padding(.top, 2)

                            if g.weightGrams > 0 {
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.panel)
                                        Capsule()
                                            .fill(remaining <= 0 ? Theme.fg3 : Theme.fg)
                                            .frame(width: geo.size.width * CGFloat(ratio))
                                    }
                                }
                                .frame(height: 2.5)
                                .padding(.top, 3)
                            }
                        }
                    }
                    .padding(.top, 12)
                    .padding(.bottom, 18)

                    Rectangle().fill(Theme.line).frame(height: 0.6)

                    // 2) brew-guide 左 60pt 标签平铺
                    VStack(alignment: .leading, spacing: 13) {
                        if !g.originLine.isEmpty {
                            BrewKVRow(label: "产地") {
                                Text(g.originLine)
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                            }
                        }

                        let specLine = [g.process, g.variety, g.altitude]
                            .filter { !$0.isEmpty }
                            .joined(separator: " · ")
                        if !specLine.isEmpty {
                            BrewKVRow(label: "规格") {
                                Text(specLine)
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                            }
                        }

                        let buyLine = [g.importer, g.cropYear, g.batch]
                            .filter { !$0.isEmpty }
                            .joined(separator: " · ")
                        if !buyLine.isEmpty {
                            BrewKVRow(label: "进货") {
                                Text(buyLine)
                                    .font(Theme.text(12.5))
                                    .foregroundStyle(Theme.fg2)
                            }
                        }

                        let physLine = [
                            g.moisture.isEmpty ? "" : "含水 \(g.moisture)",
                            g.density.isEmpty ? "" : "密度 \(g.density)",
                        ].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !physLine.isEmpty {
                            BrewKVRow(label: "理化") {
                                Text(physLine)
                                    .font(Theme.mono)
                                    .foregroundStyle(Theme.fg2)
                            }
                        }

                        if !g.flavors.isEmpty {
                            BrewKVRow(label: "期待风味") {
                                FlowLayout(spacing: 6) {
                                    ForEach(g.flavors, id: \.self) { f in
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

                        if !g.notes.isEmpty {
                            BrewKVRow(label: "备注") {
                                Text(g.notes)
                                    .font(Theme.text(12.5))
                                    .foregroundStyle(Theme.fg2)
                                    .lineSpacing(3)
                            }
                        }

                        if let img, store.settings.thumbStyle == .card {
                            BrewKVRow(label: "标签原图") {
                                Button { showFullPhoto = true } label: {
                                    Image(uiImage: img)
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
                    .padding(.vertical, 16)

                    Rectangle().fill(Theme.line).frame(height: 0.6)

                    // 3) 历史烘焙炉次（含单品与拼配）
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("烘焙炉次记录")
                                .font(Theme.text(11.5, weight: .medium))
                                .foregroundStyle(Theme.fg3)
                            Spacer()
                            Text(batches.isEmpty ? "暂无" : "共 \(batches.count) 炉")
                                .font(Theme.monoSmall)
                                .foregroundStyle(Theme.fg3)
                        }

                        if batches.isEmpty {
                            Text("还没烘过这支生豆，点下方「烘一炉」可单品或拼配出卡。")
                                .font(Theme.text(12))
                                .foregroundStyle(Theme.fg3)
                                .padding(.vertical, 4)
                        } else {
                            ForEach(batches) { b in
                                HStack(alignment: .center, spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        let prefix = b.isBlend ? "拼配 · " : ""
                                        Text("\(CardSpec.dayFormatter.string(from: b.roastDate)) · \(prefix)\(b.level.rawValue)")
                                            .font(Theme.text(12.5, weight: .medium).monospacedDigit())
                                            .foregroundStyle(Theme.fg)

                                        let used = Int(b.gramsUsed(ofGreen: g.id))
                                        let weightPart = b.isBlend
                                            ? "本豆 \(used)g / 总 \(Int(b.inputGrams))g → \(Int(b.outputGrams))g"
                                            : "\(Int(b.inputGrams))g → \(Int(b.outputGrams))g"
                                        let loss = b.lossRate.map { String(format: "失重 %.1f%%", $0 * 100) } ?? ""
                                        let cost = b.costPerKgRoasted.map { "¥\(Int($0))/kg" } ?? ""
                                        let meta = [weightPart, loss, cost]
                                            .filter { !$0.isEmpty }
                                            .joined(separator: " · ")
                                        Text(meta)
                                            .font(Theme.text(11.5).monospacedDigit())
                                            .foregroundStyle(Theme.fg3)
                                    }
                                    Spacer()
                                    if let rid = b.roastedID, store.roasted(rid) != nil {
                                        NavigationLink(value: LibraryView.NavDest.roasted(rid)) {
                                            Text("豆卡 ›")
                                                .font(Theme.text(12, weight: .medium))
                                                .foregroundStyle(Theme.fg2)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    Button {
                                        editingBatchID = b.id
                                    } label: {
                                        Image(systemName: "pencil")
                                            .font(.system(size: 11))
                                            .foregroundStyle(Theme.fg3)
                                            .padding(4)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                    .padding(.top, 16)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 96)
            }
            .scrollIndicators(.hidden)

            BrewBottomActionBar(actions: [
                BrewBottomAction(title: "烘一炉", icon: "flame", emphasized: true) {
                    showRoast = true
                },
                BrewBottomAction(title: "生豆卡") {
                    showGreenCard = true
                },
                BrewBottomAction(title: "蓝牙打印") {
                    showThermalPrint = true
                },
            ])
        }
        .panelBackground()
    }

    private struct BatchEditItem: Identifiable {
        let id: UUID
    }
}
