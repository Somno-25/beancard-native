import SwiftUI

/// 生豆详情页（库存 + 极速开烘优先）：
/// 第一眼看到标签原图、剩余克数、醒目的「烘一炉」主按钮与历史烘焙炉次，点右上角「编辑」再修改进货资料。
struct GreenDetailView: View {
    @Environment(BeanStore.self) private var store

    let greenID: UUID
    /// 烘完产生新熟豆后通知上层直接跳转到新熟豆豆卡页。
    var onRoastCreated: ((UUID) -> Void)? = nil

    @State private var showEditor = false
    @State private var showRoast = false
    @State private var editingBatchID: UUID?
    @State private var showFullPhoto = false

    private var green: GreenBean? { store.green(greenID) }

    var body: some View {
        Group {
            if let green {
                content(green)
            } else {
                Text("这支生豆已被删除")
                    .font(Theme.text(13))
                    .foregroundStyle(Theme.fg3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .panelBackground()
            }
        }
        .navigationTitle(green?.displayTitle ?? "生豆")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if green != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑") { showEditor = true }
                        .font(Theme.text(13, weight: .medium))
                        .foregroundStyle(Theme.fg)
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            GreenEditor(greenID: greenID)
                .presentationBackground(Theme.bg)
        }
        .sheet(isPresented: $showRoast) {
            RoastEditor(batchID: nil, presetGreenID: greenID) { newRoastedID in
                showRoast = false
                onRoastCreated?(newRoastedID)
            }
            .presentationBackground(Theme.bg)
        }
        .sheet(item: Binding(get: { editingBatchID.map(BatchEditItem.init) }, set: { _ in editingBatchID = nil })) { item in
            RoastEditor(batchID: item.id)
                .presentationBackground(Theme.bg)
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

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 1) 头部摘要 + 标签原图
                HStack(alignment: .top, spacing: 12) {
                    Button {
                        if img != nil { showFullPhoto = true }
                    } label: {
                        PhotoThumbView(image: img, fallbackText: g.displayTitle, size: 68, cornerRadius: 10)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(g.displayTitle)
                            .font(Theme.text(17, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                        if !g.nameEn.isEmpty {
                            Text(g.nameEn)
                                .font(Theme.text(11.5))
                                .foregroundStyle(Theme.fg3)
                                .lineLimit(1)
                        }
                        let sub = [g.originLine, g.process, g.variety]
                            .filter { !$0.isEmpty }
                            .joined(separator: " · ")
                        if !sub.isEmpty {
                            Text(sub)
                                .font(Theme.text(12))
                                .foregroundStyle(Theme.fg2)
                                .padding(.top, 2)
                        }
                    }
                    Spacer(minLength: 0)
                }

                // 2) 主按钮：烘一炉
                Button {
                    showRoast = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 13))
                        Text("烘一炉 · 生成熟豆卡")
                            .font(Theme.text(13.5, weight: .semibold))
                    }
                    .foregroundStyle(Theme.bg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.fg, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)

                // 3) 库存进度卡片
                stockCard(g, remaining: remaining, roastCount: batches.count)

                // 4) 进货与风味参数
                infoCard(g)

                // 5) 标签原图预览（方便对照 OCR 核对）
                if let img {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionTitle(text: "标签原图", trailing: "点开可放大核对")
                        Button { showFullPhoto = true } label: {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 160)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: Theme.rCard))
                                .overlay(RoundedRectangle(cornerRadius: Theme.rCard).strokeBorder(Theme.line, lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 6) 历史烘焙记录（原第 3 个 Tab 收纳在这里）
                roastHistorySection(batches)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .panelBackground()
    }

    private func stockCard(_ g: GreenBean, remaining: Double, roastCount: Int) -> some View {
        let ratio = g.weightGrams > 0 ? min(1, max(0, remaining / g.weightGrams)) : 0

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(g.weightGrams > 0 ? "还剩 \(Int(remaining))g" : "未设买入总量")
                    .font(.system(size: 18, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.fg)
                if g.weightGrams > 0 {
                    Text("/ \(Int(g.weightGrams))g")
                        .font(Theme.monoSmall)
                        .foregroundStyle(Theme.fg3)
                }
                Spacer()
                Text("已烘 \(roastCount) 炉")
                    .font(Theme.monoSmall)
                    .foregroundStyle(Theme.fg2)
            }

            if g.weightGrams > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.panel3)
                        Capsule()
                            .fill(remaining <= 0 ? Theme.fg3 : Theme.fg)
                            .frame(width: geo.size.width * CGFloat(ratio))
                    }
                }
                .frame(height: 5)
            }

            if g.pricePerKg > 0 {
                Text("生豆单价 ¥\(Int(g.pricePerKg))/kg")
                    .font(Theme.monoSmall)
                    .foregroundStyle(Theme.fg3)
            }
        }
        .padding(13)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: Theme.rCard))
        .overlay(RoundedRectangle(cornerRadius: Theme.rCard).strokeBorder(Theme.line, lineWidth: 0.6))
    }

    private func infoCard(_ g: GreenBean) -> some View {
        var pairs: [(String, String)] = []
        if !g.altitude.isEmpty { pairs.append(("海拔", g.altitude)) }
        if !g.importer.isEmpty { pairs.append(("生豆商", g.importer)) }
        if !g.cropYear.isEmpty { pairs.append(("产季", g.cropYear)) }
        if !g.batch.isEmpty { pairs.append(("批次", g.batch)) }
        if !g.moisture.isEmpty || !g.density.isEmpty {
            let md = [g.moisture.isEmpty ? "" : "含水 \(g.moisture)",
                      g.density.isEmpty ? "" : "密度 \(g.density)"]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            pairs.append(("理化", md))
        }
        if !g.flavors.isEmpty {
            pairs.append(("期待风味", g.flavors.joined(separator: " · ")))
        }
        if !g.notes.isEmpty {
            pairs.append(("备注", g.notes))
        }

        return Group {
            if !pairs.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(pairs.enumerated()), id: \.offset) { idx, pair in
                        HStack(alignment: .top, spacing: 10) {
                            Text(pair.0)
                                .font(Theme.text(11.5))
                                .foregroundStyle(Theme.fg3)
                                .frame(width: 58, alignment: .leading)
                            Text(pair.1)
                                .font(Theme.text(12.5))
                                .foregroundStyle(Theme.fg)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 8)
                        if idx < pairs.count - 1 {
                            Rectangle().fill(Theme.line).frame(height: 0.5)
                        }
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 4)
                .background(Theme.panel2, in: RoundedRectangle(cornerRadius: Theme.rCard))
                .overlay(RoundedRectangle(cornerRadius: Theme.rCard).strokeBorder(Theme.line, lineWidth: 0.6))
            }
        }
    }

    private func roastHistorySection(_ batches: [RoastBatch]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "历史烘焙记录", trailing: batches.isEmpty ? "暂无" : "共 \(batches.count) 炉")

            if batches.isEmpty {
                Text("还没烘过这支生豆，点上方「烘一炉」就能直接记一笔并出熟豆卡。")
                    .font(Theme.text(12))
                    .foregroundStyle(Theme.fg3)
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: Theme.rCard))
                    .overlay(RoundedRectangle(cornerRadius: Theme.rCard).strokeBorder(Theme.line, lineWidth: 0.6))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(batches.enumerated()), id: \.element.id) { idx, b in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(CardSpec.dayFormatter.string(from: b.roastDate))
                                        .font(Theme.mono)
                                        .foregroundStyle(Theme.fg)
                                    Text(b.level.rawValue)
                                        .font(Theme.text(11))
                                        .foregroundStyle(Theme.fg2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Theme.panel3, in: Capsule())
                                }
                                let loss = b.lossRate.map { String(format: "失重 %.1f%%", $0 * 100) } ?? ""
                                let cost = b.costPerKgRoasted.map { "熟豆 ¥\(Int($0))/kg" } ?? ""
                                let line = ["\(Int(b.inputGrams))g → \(Int(b.outputGrams))g", loss, cost]
                                    .filter { !$0.isEmpty }
                                    .joined(separator: " · ")
                                Text(line)
                                    .font(Theme.text(11.5))
                                    .foregroundStyle(Theme.fg3)
                            }
                            Spacer()
                            if let rid = b.roastedID, store.roasted(rid) != nil {
                                NavigationLink(value: LibraryView.NavDest.roasted(rid)) {
                                    Text("看豆卡")
                                        .font(Theme.text(11, weight: .medium))
                                        .foregroundStyle(Theme.fg)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(Theme.panel3, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            Button {
                                editingBatchID = b.id
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.fg3)
                                    .padding(6)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 10)

                        if idx < batches.count - 1 {
                            Rectangle().fill(Theme.line).frame(height: 0.5).padding(.leading, 13)
                        }
                    }
                }
                .background(Theme.panel2, in: RoundedRectangle(cornerRadius: Theme.rCard))
                .overlay(RoundedRectangle(cornerRadius: Theme.rCard).strokeBorder(Theme.line, lineWidth: 0.6))
            }
        }
    }

    private struct BatchEditItem: Identifiable {
        let id: UUID
    }
}
