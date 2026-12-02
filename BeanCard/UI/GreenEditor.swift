import SwiftUI
import PhotosUI

/// 生豆 3 步纯底线呼吸感表单（复刻 `brew-guide` `Form/index.tsx`）：
/// - 第 1 步（基础 1/3）：64×64 拍照/相册格 + 豆名 + 生豆商 + 买入克数与单价 + 英文名；
/// - 第 2 步（产地与理化 2/3）：国家/产区/庄园/处理法/品种/海拔/产季/批次/含水率/密度 + 备注；
/// - 第 3 步（风味 3/3）：风味胶囊 + 底线输入添加 + 常用风味速选；
/// - 底部双圆胶囊：填完豆名即可在任意步骤一键点「✓ 完成」保存。
struct GreenEditor: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let greenID: UUID?
    var prefilled: GreenBean? = nil
    var prefillNotice: String? = nil
    var onCreated: ((UUID) -> Void)? = nil

    @State private var step = 1
    @State private var draft = GreenBean()
    @State private var initialDraft: GreenBean?
    @State private var loaded = false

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
                onPick: { img in
                    showCamera = false
                    if let saved = store.savePhoto(img) {
                        draft.labelImageFile = saved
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
        .confirmationDialog("删除这支生豆？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let greenID { store.deleteGreen(greenID) }
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("已产出的熟豆和烘焙记录会保留，仅解除关联。")
        }
        .task {
            guard !loaded else { return }
            if let greenID, let bean = store.green(greenID) {
                draft = bean
            } else if let prefilled {
                draft = prefilled
            }
            initialDraft = draft
            loaded = true
        }
    }

    // MARK: - Step 1：基础信息（brew-guide BasicInfo 呼吸感）

    private var basicStep: some View {
        VStack(alignment: .leading, spacing: 26) {
            // 64×64 极简拍照 / 相册方格
            VStack(alignment: .leading, spacing: 8) {
                Text("生豆标签照片")
                    .font(Theme.text(11.5, weight: .medium))
                    .foregroundStyle(Theme.fg3)

                HStack(spacing: 10) {
                    if let img = store.image(named: draft.labelImageFile) {
                        ZStack(alignment: .topTrailing) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 64, height: 64)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))

                            Button {
                                draft.labelImageFile = nil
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

            HStack(spacing: 16) {
                BrewUnderlineField(label: "生豆名称",
                                   text: $draft.name,
                                   placeholder: "耶加雪菲 科契尔",
                                   required: true)
                BrewUnderlineField(label: "生豆商",
                                   text: $draft.importer,
                                   placeholder: "选填")
            }

            HStack(spacing: 16) {
                BrewUnderlineNumberField(label: "买入总量",
                                         value: $draft.weightGrams,
                                         unit: "g",
                                         placeholder: "1000")
                BrewUnderlineNumberField(label: "生豆单价",
                                         value: $draft.pricePerKg,
                                         unit: "¥/kg",
                                         decimal: true,
                                         placeholder: "120")
            }

            BrewUnderlineField(label: "英文名（豆卡副标题，选填）",
                               text: $draft.nameEn,
                               placeholder: "YIRGACHEFFE KOCHERE")
        }
    }

    // MARK: - Step 2：产地与理化

    private var detailStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 16) {
                BrewUnderlineField(label: "产国", text: $draft.country, placeholder: "埃塞俄比亚")
                BrewUnderlineField(label: "产区", text: $draft.region, placeholder: "耶加雪菲")
            }

            BrewUnderlineField(label: "庄园 / 合作社 / 处理站",
                               text: $draft.farm,
                               placeholder: "科契尔合作社")

            HStack(spacing: 16) {
                BrewUnderlineField(label: "处理法", text: $draft.process, placeholder: "水洗 / 厌氧日晒")
                BrewUnderlineField(label: "品种", text: $draft.variety, placeholder: "Heirloom")
            }

            HStack(spacing: 16) {
                BrewUnderlineField(label: "海拔", text: $draft.altitude, placeholder: "1,950 m", mono: true)
                BrewUnderlineField(label: "产季", text: $draft.cropYear, placeholder: "2026", mono: true)
            }

            HStack(spacing: 16) {
                BrewUnderlineField(label: "含水率", text: $draft.moisture, placeholder: "10.8%", mono: true)
                BrewUnderlineField(label: "密度", text: $draft.density, placeholder: "715 g/L", mono: true)
            }

            BrewUnderlineField(label: "批次 / 编号", text: $draft.batch, placeholder: "LOT-2601", mono: true)

            BrewUnderlineTextArea(label: "备注",
                                  text: $draft.notes,
                                  placeholder: "含水目测、豆貌、烘焙建议…")
        }
    }

    // MARK: - Step 3：风味词

    private var flavorStep: some View {
        VStack(alignment: .leading, spacing: 28) {
            BrewUnderlineFlavorStep(selected: $draft.flavors, maxCount: 5)

            if greenID != nil {
                Button {
                    showDeleteConfirm = true
                } label: {
                    Text("删除这支生豆")
                        .font(Theme.text(12.5))
                        .foregroundStyle(Theme.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Theme.red.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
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

    private func attachPhoto(_ item: PhotosPickerItem?) async {
        guard let item,
              let data = try? await item.loadTransferable(type: Data.self),
              let ui = UIImage(data: data),
              let saved = store.savePhoto(ui) else { return }
        draft.labelImageFile = saved
    }

    private func save() {
        CrashLog.mark("save:green")
        guard canSave else { return }
        draft.updatedAt = Date()
        Haptics.success()
        if let greenID {
            store.updateGreen(greenID) { $0 = draft }
            dismiss()
        } else {
            let created = store.addGreen(draft)
            dismiss()
            if let onCreated {
                DispatchQueue.main.async { onCreated(created.id) }
            }
        }
    }
}
