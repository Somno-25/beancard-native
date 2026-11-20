import SwiftUI

/// 熟豆详情：左表单、右预览这件事在手机上做不了，
/// 所以拆成「编辑」和「预览」两个 sheet，预览里能切模板和尺寸。
struct RoastedEditor: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let beanID: UUID?

    @State private var draft = RoastedBean()
    @State private var loaded = false
    @State private var showPreview = false
    @State private var showDeleteConfirm = false
    @State private var pickGreen: UUID?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(text: "来源")
                    greenLink

                    SectionTitle(text: "豆名")
                    VStack(spacing: 10) {
                        FieldRow(label: "中文名", text: $draft.name, placeholder: "耶加雪菲 科契尔")
                        FieldRow(label: "英文名", text: $draft.nameEn, placeholder: "YIRGACHEFFE KOCHERE")
                    }

                    SectionTitle(text: "产地")
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            FieldRow(label: "国家", text: $draft.country, placeholder: "埃塞俄比亚")
                            FieldRow(label: "大区", text: $draft.region, placeholder: "耶加雪菲")
                        }
                        FieldRow(label: "庄园 / 合作社", text: $draft.farm, placeholder: "科契尔合作社")
                        HStack(spacing: 10) {
                            FieldRow(label: "海拔", text: $draft.altitude, placeholder: "1,950 m", mono: true)
                            FieldRow(label: "品种", text: $draft.variety, placeholder: "Heirloom")
                        }
                        FieldRow(label: "处理法", text: $draft.process, placeholder: "水洗")
                    }

                    SectionTitle(text: "烘焙")
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("烘焙日期").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                                DatePicker("", selection: $draft.roastDate, displayedComponents: .date)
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
                                        Button(l.rawValue) { draft.level = l }
                                    }
                                } label: {
                                    HStack {
                                        Text(draft.level.rawValue).font(Theme.text(13)).foregroundStyle(Theme.fg)
                                        Spacer()
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 9))
                                            .foregroundStyle(Theme.fg3)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 10)
                                    .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))
                                }
                            }
                        }
                        HStack(spacing: 10) {
                            NumberRow(label: "净含量", value: $draft.weightGrams, unit: "g")
                            NumberRow(label: "剩余", value: $draft.remainingGrams, unit: "g")
                        }
                        HStack(spacing: 10) {
                            NumberRow(label: "价格", value: $draft.price, unit: "¥", decimal: true)
                            NumberRow(label: "SCA 分数", value: $draft.score, decimal: true)
                        }
                    }

                    SectionTitle(text: "风味", trailing: "最多 5 个 · 已选 \(draft.flavors.count)")
                    FlavorChips(selected: $draft.flavors, maxCount: 5)

                    SectionTitle(text: "风味结构", trailing: "0 – 10")
                    VStack(spacing: 4) {
                        DimSlider(label: "酸质", value: $draft.dims.acidity)
                        DimSlider(label: "甜感", value: $draft.dims.sweetness)
                        DimSlider(label: "醇厚度", value: $draft.dims.body)
                        DimSlider(label: "余韵", value: $draft.dims.aftertaste)
                        DimSlider(label: "干净度", value: $draft.dims.clean)
                    }
                    .padding(.top, 2)
                    if draft.dims.isEmpty {
                        Text("五根条全为 0 时卡面不画结构块——没打分就不编。")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                            .padding(.top, 4)
                    }

                    SectionTitle(text: "卡片故事", trailing: "\(draft.story.count) 字")
                    TextField("", text: $draft.story,
                              prompt: Text("一两句话，印在卡面上").foregroundStyle(Theme.fg3),
                              axis: .vertical)
                        .font(Theme.text(13))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(2...4)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))

                    SectionTitle(text: "备注")
                    TextField("", text: $draft.notes,
                              prompt: Text("烘焙记录、冲煮建议…").foregroundStyle(Theme.fg3),
                              axis: .vertical)
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(2...5)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))

                    deleteRow
                        .padding(.top, 18)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .panelBackground()
            .navigationTitle(beanID == nil ? "新建熟豆" : "熟豆")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.foregroundStyle(Theme.fg2)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.medium)
                        .foregroundStyle(draft.name.isEmpty ? Theme.fg3 : Theme.fg)
                        .disabled(draft.name.isEmpty)
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        save(keepOpen: true)
                        showPreview = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "rectangle.portrait")
                            Text("预览卡片")
                        }
                        .font(Theme.text(13))
                        .foregroundStyle(draft.name.isEmpty ? Theme.fg3 : Theme.fg)
                    }
                    .disabled(draft.name.isEmpty)
                }
            }
            .sheet(isPresented: $showPreview) {
                CardPreviewView(spec: spec)
                    .presentationBackground(Theme.bg)
            }
            .confirmationDialog("删除这支熟豆？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    if let beanID { store.deleteRoasted(beanID) }
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后无法恢复。生豆和烘焙记录不受影响。")
            }
            .task {
                guard !loaded else { return }
                if let beanID, let bean = store.roasted(beanID) {
                    draft = bean
                } else if let greenID = pickGreen, let g = store.green(greenID) {
                    draft.applyGreen(g)
                }
                loaded = true
            }
        }
    }

    // MARK: 生豆关联

    private var greenLink: some View {
        VStack(alignment: .leading, spacing: 6) {
            Menu {
                Button("不关联") {
                    draft.greenID = nil
                    draft.greenName = ""
                }
                ForEach(store.greens) { g in
                    Button(g.displayTitle) {
                        draft.greenID = g.id
                        draft.greenName = g.displayTitle
                        draft.applyGreen(g)
                    }
                }
            } label: {
                HStack {
                    Text(draft.greenName.isEmpty ? "选择生豆（可空）" : draft.greenName)
                        .font(Theme.text(13))
                        .foregroundStyle(draft.greenName.isEmpty ? Theme.fg3 : Theme.fg)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 10)
                .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))
            }

            if let gid = draft.greenID, let g = store.green(gid) {
                Text("产地信息继承自生豆：\(g.originLine)，剩余 \(Int(store.remaining(ofGreen: g.id)))g")
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.fg3)
            }
        }
    }

    // MARK: 删除

    private var deleteRow: some View {
        Group {
            if beanID != nil {
                Button {
                    showDeleteConfirm = true
                } label: {
                    Text("删除这支熟豆")
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: 保存

    private var spec: CardSpec {
        CardSpec(roasted: draft, green: draft.greenID.flatMap { store.green($0) })
    }

    private func save(keepOpen: Bool = false) {
        CrashLog.mark("save:roasted \(beanID == nil ? "new" : "edit")")
        guard !draft.name.isEmpty else { return }
        draft.updatedAt = Date()
        if let beanID {
            store.updateRoasted(beanID) { $0 = draft }
        } else {
            _ = store.addRoasted(draft)
        }
        if !keepOpen { dismiss() }
    }
}

extension RoastedBean {
    /// 关联生豆时把产地信息带过来，但**不覆盖已经手填的内容**。
    mutating func applyGreen(_ g: GreenBean) {
        if country.isEmpty { country = g.country }
        if region.isEmpty { region = g.region }
        if farm.isEmpty { farm = g.farm }
        if altitude.isEmpty { altitude = g.altitude }
        if variety.isEmpty { variety = g.variety }
        if process.isEmpty { process = g.process }
        if name.isEmpty { name = g.name }
        if nameEn.isEmpty { nameEn = g.nameEn }
        if flavors.isEmpty { flavors = Array(g.flavors.prefix(5)) }
    }
}
