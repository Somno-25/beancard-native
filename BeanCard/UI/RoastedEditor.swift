import SwiftUI
import PhotosUI

/// 熟豆 3 步纯底线呼吸感表单（复刻 `brew-guide` `Form/index.tsx`）：
/// - 第 1 步（基础 1/3）：64×64 拍照/相册格 + 豆名 + 烘焙日期/烘焙度 + 净重/剩余 + 价格/评分；
/// - 第 2 步（产地与规格 2/3）：关联生豆 + 产国/产区/庄园/处理法/品种/海拔 + 备注；
/// - 第 3 步（风味与卡面 3/3）：风味胶囊添加 + 可折叠五维结构 + 豆卡短句；
/// - 底部双圆胶囊：填完豆名即可在任意步骤一键点「✓ 完成」保存。
struct RoastedEditor: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let beanID: UUID?
    var prefilled: RoastedBean? = nil
    var prefillNotice: String? = nil
    var onCreated: ((UUID) -> Void)? = nil

    @State private var step = 1
    @State private var draft = RoastedBean()
    @State private var initialDraft: RoastedBean?
    @State private var loaded = false

    @State private var showDims = false
    @State private var showDeleteConfirm = false
    @State private var showDiscardConfirm = false
    @State private var showCamera = false
    @State private var photoPickerItem: PhotosPickerItem?

    private let totalSteps = 3

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
            BrewStepHeader(step: step, total: totalSteps) {
                if step > 1 {
                    withAnimation(.easeInOut(duration: 0.2)) { step -= 1 }
                } else if isDirty {
                    showDiscardConfirm = true
                } else {
                    dismiss()
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if step == 1, let prefillNotice, !prefillNotice.isEmpty {
                        Text(prefillNotice)
                            .font(Theme.text(12))
                            .foregroundStyle(Theme.fg2)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
                    }

                    Group {
                        switch step {
                        case 1: basicStep
                        case 2: detailStep
                        default: flavorStep
                        }
                    }
                    .transition(.opacity)
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            BrewStepFooter(step: step,
                           total: totalSteps,
                           canSave: canSave,
                           onSave: save,
                           onNext: {
                               hideKeyboard()
                               withAnimation(.easeInOut(duration: 0.2)) {
                                   step = min(totalSteps, step + 1)
                               }
                           })
        }
        .panelBackground()
        .toolbar(.hidden, for: .navigationBar)
        .interactiveDismissDisabled(isDirty)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { hideKeyboard() }
                    .font(Theme.text(13, weight: .medium))
                    .foregroundStyle(Theme.fg)
            }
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
        .confirmationDialog("当前内容尚未保存", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
            Button("放弃并离开", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        } message: {
            Text("离开将丢弃刚才填写的内容。")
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
            } else if let prefilled {
                draft = prefilled
            }
            showDims = !draft.dims.isEmpty
            initialDraft = draft
            loaded = true
        }
    }

    // MARK: - Step 1：基础信息

    private var basicStep: some View {
        let previewFile = draft.photoFile ?? store.green(draft.greenID)?.labelImageFile
        return VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 8) {
                Text("熟豆照片（留空则沿用关联生豆图）")
                    .font(Theme.text(11.5, weight: .medium))
                    .foregroundStyle(Theme.fg3)

                HStack(spacing: 10) {
                    if let img = store.image(named: previewFile) {
                        ZStack(alignment: .topTrailing) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 64, height: 64)
                                .clipped()
                                .opacity(draft.photoFile == nil ? 0.55 : 1)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))

                            if draft.photoFile != nil {
                                Button {
                                    draft.photoFile = nil
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 20, height: 20)
                                        .background(Color.black.opacity(0.72), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .offset(x: 4, y: -4)
                            }
                        }
                    }

                    Button { showCamera = true } label: {
                        Image(systemName: "camera")
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(Theme.fg3)
                            .frame(width: 64, height: 64)
                            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)

                    PhotosPicker(selection: $photoPickerItem, matching: .images) {
                        Image(systemName: "photo")
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(Theme.fg3)
                            .frame(width: 64, height: 64)
                            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
            }

            BrewUnderlineField(label: "咖啡豆名称",
                               text: $draft.name,
                               placeholder: "耶加雪菲 科契尔",
                               required: true)

            // 烘焙度（纯底线分段选择，复刻 brew-guide DetailInfo）
            VStack(alignment: .leading, spacing: 8) {
                Text("烘焙度")
                    .font(Theme.text(11.5, weight: .medium))
                    .foregroundStyle(Theme.fg3)

                HStack(spacing: 0) {
                    ForEach(RoastLevel.allCases) { lv in
                        let on = draft.level == lv
                        Button {
                            withAnimation(.easeOut(duration: 0.14)) { draft.level = lv }
                        } label: {
                            Text(lv.short)
                                .font(Theme.text(13, weight: on ? .semibold : .regular))
                                .foregroundStyle(on ? Theme.fg : Theme.fg3)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .overlay(alignment: .bottom) {
                                    Rectangle()
                                        .fill(on ? Theme.fg : Theme.line2)
                                        .frame(height: on ? 1.5 : 0.7)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 16) {
                BrewUnderlineNumberField(label: "净含量",
                                         value: $draft.weightGrams,
                                         unit: "g",
                                         placeholder: "200")
                BrewUnderlineNumberField(label: "当前剩余",
                                         value: $draft.remainingGrams,
                                         unit: "g",
                                         placeholder: "200")
            }

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("烘焙日期")
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)
                    DatePicker("", selection: $draft.roastDate, displayedComponents: .date)
                        .labelsHidden()
                        .tint(Theme.fg)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 2)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Theme.line2).frame(height: 0.7)
                        }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                BrewUnderlineNumberField(label: "价格",
                                         value: $draft.price,
                                         unit: "¥",
                                         decimal: true,
                                         placeholder: "68")
            }
        }
    }

    // MARK: - Step 2：产地与规格

    private var detailStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            if !store.greens.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("关联生豆（选填）")
                        .font(Theme.text(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)
                    Menu {
                        Button("不关联") {
                            draft.greenID = nil
                            draft.greenName = ""
                        }
                        ForEach(store.greens) { g in
                            Button(g.displayTitle) {
                                draft.greenID = g.id
                                draft.greenName = g.displayTitle
                                inheritFromGreen(g)
                            }
                        }
                    } label: {
                        HStack {
                            Text(draft.greenName.isEmpty ? "不关联生豆" : draft.greenName)
                                .font(Theme.text(14.5))
                                .foregroundStyle(draft.greenName.isEmpty ? Theme.fg3.opacity(0.7) : Theme.fg)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.fg3)
                        }
                        .padding(.vertical, 6)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Theme.line2).frame(height: 0.7)
                        }
                    }
                }
            }

            HStack(spacing: 16) {
                BrewUnderlineField(label: "产国", text: $draft.country, placeholder: "埃塞俄比亚")
                BrewUnderlineField(label: "产区", text: $draft.region, placeholder: "耶加雪菲")
            }

            BrewUnderlineField(label: "庄园 / 合作社", text: $draft.farm, placeholder: "科契尔合作社")

            HStack(spacing: 16) {
                BrewUnderlineField(label: "处理法", text: $draft.process, placeholder: "水洗")
                BrewUnderlineField(label: "品种", text: $draft.variety, placeholder: "Heirloom")
            }

            HStack(spacing: 16) {
                BrewUnderlineField(label: "海拔", text: $draft.altitude, placeholder: "1,950 m", mono: true)
                BrewUnderlineNumberField(label: "SCA 评分", value: $draft.score, decimal: true, placeholder: "88.5")
            }

            BrewUnderlineField(label: "英文名（豆卡副标题）", text: $draft.nameEn, placeholder: "YIRGACHEFFE KOCHERE")

            BrewUnderlineTextArea(label: "备注",
                                  text: $draft.notes,
                                  placeholder: "手冲水温、研磨度、风味变化…")
        }
    }

    // MARK: - Step 3：风味与卡面

    private var flavorStep: some View {
        VStack(alignment: .leading, spacing: 26) {
            BrewUnderlineFlavorStep(selected: $draft.flavors, maxCount: 5)

            DisclosureGroup(isExpanded: $showDims) {
                VStack(spacing: 4) {
                    DimSlider(label: "酸质", value: $draft.dims.acidity)
                    DimSlider(label: "甜感", value: $draft.dims.sweetness)
                    DimSlider(label: "醇厚度", value: $draft.dims.body)
                    DimSlider(label: "余韵", value: $draft.dims.aftertaste)
                    DimSlider(label: "干净度", value: $draft.dims.clean)
                }
                .padding(.top, 8)
            } label: {
                HStack {
                    Text("五维风味结构")
                        .font(Theme.text(12, weight: .medium))
                        .foregroundStyle(Theme.fg2)
                    Spacer()
                    Text(draft.dims.isEmpty ? "选填，全 0 则卡面隐藏" : "已填")
                        .font(Theme.monoSmall)
                        .foregroundStyle(Theme.fg3)
                }
            }
            .tint(Theme.fg3)

            BrewUnderlineTextArea(label: "豆卡短句",
                                  text: $draft.story,
                                  placeholder: "印在电子豆卡上的简短描述（可选）",
                                  trailing: draft.story.isEmpty ? nil : "\(draft.story.count) 字")

            if beanID != nil {
                Button {
                    showDeleteConfirm = true
                } label: {
                    Text("删除这支熟豆")
                        .font(Theme.text(12.5))
                        .foregroundStyle(Theme.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Theme.red.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
        }
    }

    // MARK: - 状态与保存

    private var isDirty: Bool {
        guard loaded, let initialDraft else { return false }
        return draft != initialDraft
    }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty ||
        !draft.nameEn.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func inheritFromGreen(_ g: GreenBean) {
        if draft.name.isEmpty { draft.name = g.name }
        if draft.nameEn.isEmpty { draft.nameEn = g.nameEn }
        if draft.country.isEmpty { draft.country = g.country }
        if draft.region.isEmpty { draft.region = g.region }
        if draft.farm.isEmpty { draft.farm = g.farm }
        if draft.altitude.isEmpty { draft.altitude = g.altitude }
        if draft.variety.isEmpty { draft.variety = g.variety }
        if draft.process.isEmpty { draft.process = g.process }
        if draft.flavors.isEmpty { draft.flavors = Array(g.flavors.prefix(Flavor.maxOnCard)) }
    }

    private func attachPhoto(_ item: PhotosPickerItem?) async {
        guard let item,
              let data = try? await item.loadTransferable(type: Data.self),
              let ui = UIImage(data: data),
              let saved = store.savePhoto(ui) else { return }
        draft.photoFile = saved
    }

    private func save() {
        CrashLog.mark("save:roasted")
        guard canSave else { return }
        if draft.weightGrams > 0 && draft.remainingGrams == 0 && beanID == nil {
            draft.remainingGrams = draft.weightGrams
        }
        if draft.weightGrams > 0 && draft.remainingGrams > draft.weightGrams {
            draft.remainingGrams = draft.weightGrams
        }
        draft.isFinished = (draft.weightGrams > 0 && draft.remainingGrams <= 0)
        draft.updatedAt = Date()
        Haptics.success()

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
