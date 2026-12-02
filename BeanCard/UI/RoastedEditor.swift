import SwiftUI
import PhotosUI

/// 熟豆编辑表单：配图、来源关联、产地、烘焙参数、自定义风味与五维结构。
struct RoastedEditor: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let beanID: UUID?
    var onCreated: ((UUID) -> Void)? = nil

    @State private var draft = RoastedBean()
    @State private var initialDraft: RoastedBean?
    @State private var loaded = false
    @State private var showDeleteConfirm = false
    @State private var showDiscardConfirm = false
    @State private var showCamera = false
    @State private var photoPickerItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(text: "豆子配图", trailing: "留空则沿用关联生豆图")
                    photoRow

                    SectionTitle(text: "关联生豆")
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
                            FieldRow(label: "产区 / 大区", text: $draft.region, placeholder: "耶加雪菲")
                        }
                        FieldRow(label: "庄园 / 合作社", text: $draft.farm, placeholder: "科契尔合作社")
                        HStack(spacing: 10) {
                            FieldRow(label: "海拔", text: $draft.altitude, placeholder: "1,950 m", mono: true)
                            FieldRow(label: "品种", text: $draft.variety, placeholder: "Heirloom")
                        }
                        FieldRow(label: "处理法", text: $draft.process, placeholder: "水洗")
                    }

                    SectionTitle(text: "烘焙与规格")
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("烘焙日期").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                                DatePicker("", selection: $draft.roastDate, displayedComponents: .date)
                                    .labelsHidden()
                                    .tint(Theme.fg)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                Text("烘焙度").font(Theme.text(11)).foregroundStyle(Theme.fg3)
                                Menu {
                                    ForEach(RoastLevel.allCases) { l in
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
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 10)
                                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
                                }
                            }
                        }
                        HStack(spacing: 10) {
                            NumberRow(label: "净含量", value: $draft.weightGrams, unit: "g")
                            NumberRow(label: "当前剩余", value: $draft.remainingGrams, unit: "g")
                        }
                        HStack(spacing: 10) {
                            NumberRow(label: "价格", value: $draft.price, unit: "¥", decimal: true)
                            NumberRow(label: "SCA 评分", value: $draft.score, decimal: true)
                        }
                    }

                    SectionTitle(text: "风味词", trailing: "最多 5 个 · 已选 \(draft.flavors.count)")
                    FlavorChips(selected: $draft.flavors, maxCount: 5)

                    SectionTitle(text: "风味结构", trailing: "全为 0 则卡面隐藏")
                    VStack(spacing: 4) {
                        DimSlider(label: "酸质", value: $draft.dims.acidity)
                        DimSlider(label: "甜感", value: $draft.dims.sweetness)
                        DimSlider(label: "醇厚度", value: $draft.dims.body)
                        DimSlider(label: "余韵", value: $draft.dims.aftertaste)
                        DimSlider(label: "干净度", value: $draft.dims.clean)
                    }
                    .padding(.top, 2)

                    SectionTitle(text: "豆卡短句", trailing: "\(draft.story.count) 字")
                    TextField("", text: $draft.story,
                              prompt: Text("印在豆卡上的简短描述（可选）").foregroundStyle(Theme.fg3.opacity(0.65)),
                              axis: .vertical)
                        .font(Theme.text(13))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(2...4)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))

                    SectionTitle(text: "备注")
                    TextField("", text: $draft.notes,
                              prompt: Text("手冲水温、研磨度、风味变化…").foregroundStyle(Theme.fg3.opacity(0.65)),
                              axis: .vertical)
                        .font(Theme.text(12.5))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(2...5)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))

                    if beanID != nil {
                        deleteRow.padding(.top, 20)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .panelBackground()
            .navigationTitle(beanID == nil ? "新建熟豆" : "编辑熟豆")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isDirty)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if isDirty { showDiscardConfirm = true } else { dismiss() }
                    }.foregroundStyle(Theme.fg2)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.medium)
                        .foregroundStyle(canSave ? Theme.fg : Theme.fg3)
                        .disabled(!canSave)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { hideKeyboard() }
                        .font(Theme.text(13, weight: .medium))
                        .foregroundStyle(Theme.fg)
                }
            }
            .onChange(of: photoPickerItem) { _, item in
                Task { await attachPhoto(item) }
            }
            .sheet(isPresented: $showCamera) {
                CameraPicker(
                    onPick: { shot in
                        showCamera = false
                        if let saved = store.savePhoto(shot) {
                            draft.photoFile = saved
                        }
                    },
                    onCancel: { showCamera = false }
                )
                .ignoresSafeArea()
            }
            .confirmationDialog("放弃未保存的更改？", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
                Button("放弃更改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            } message: {
                Text("当前表单还有尚未保存的内容。")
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
                }
                initialDraft = draft
                loaded = true
            }
        }
    }

    private var isDirty: Bool {
        guard loaded, let initialDraft else { return false }
        return draft != initialDraft
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty ||
        !draft.nameEn.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var photoRow: some View {
        let previewFile = draft.photoFile ?? store.green(draft.greenID)?.labelImageFile
        return HStack(spacing: 12) {
            PhotoThumbView(image: store.image(named: previewFile),
                           fallbackText: draft.displayTitle,
                           size: 52,
                           cornerRadius: 8)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Button {
                        showCamera = true
                    } label: {
                        Label("拍照", systemImage: "camera")
                            .font(Theme.text(12, weight: .medium))
                            .foregroundStyle(Theme.fg)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Theme.panel2, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.line2, lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)

                    PhotosPicker(selection: $photoPickerItem, matching: .images) {
                        Text(draft.photoFile == nil ? "从相册选" : "更换相册图")
                            .font(Theme.text(12, weight: .medium))
                            .foregroundStyle(Theme.fg)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Theme.panel2, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.line2, lineWidth: 0.6))
                    }
                }
                if draft.photoFile != nil {
                    Button("恢复沿用生豆图 / 清除") {
                        draft.photoFile = nil
                    }
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.red)
                    .buttonStyle(.plain)
                }
            }
            Spacer()
        }
    }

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
                    Text(draft.greenName.isEmpty ? "选择关联生豆（可选）" : draft.greenName)
                        .font(Theme.text(13))
                        .foregroundStyle(draft.greenName.isEmpty ? Theme.fg3 : Theme.fg)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))
            }

            if let gid = draft.greenID, let g = store.green(gid) {
                Text("已继承产地：\(g.originLine.isEmpty ? "—" : g.originLine)")
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.fg3)
            }
        }
    }

    private var deleteRow: some View {
        Button {
            showDeleteConfirm = true
        } label: {
            Text("删除这支熟豆")
                .font(Theme.text(12.5))
                .foregroundStyle(Theme.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Theme.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private func attachPhoto(_ item: PhotosPickerItem?) async {
        guard let item,
              let data = try? await item.loadTransferable(type: Data.self),
              let ui = UIImage(data: data),
              let saved = store.savePhoto(ui) else { return }
        draft.photoFile = saved
    }

    private func save() {
        CrashLog.mark("save:roasted \(beanID == nil ? "new" : "edit")")
        guard canSave else { return }
        if beanID == nil && draft.weightGrams > 0 && draft.remainingGrams == 0 && !draft.isFinished {
            draft.remainingGrams = draft.weightGrams
        }
        draft.updatedAt = Date()
        if let beanID {
            store.updateRoasted(beanID) { $0 = draft }
            dismiss()
        } else {
            let created = store.addRoasted(draft)
            dismiss()
            if let onCreated {
                DispatchQueue.main.async { onCreated(created.id) }
            }
        }
    }
}

extension RoastedBean {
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
