import SwiftUI
import PhotosUI

/// 生豆编辑表单：支持更换/移除标签照片、预设+自定义风味与全部进货字段。
struct GreenEditor: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let greenID: UUID?
    var onCreated: ((UUID) -> Void)? = nil

    @State private var draft = GreenBean()
    @State private var initialDraft: GreenBean?
    @State private var loaded = false
    @State private var showDeleteConfirm = false
    @State private var showDiscardConfirm = false
    @State private var photoPickerItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(text: "标签 / 豆袋照片")
                    photoRow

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
                        FieldRow(label: "庄园 / 合作社 / 处理站", text: $draft.farm, placeholder: "科契尔合作社")
                        HStack(spacing: 10) {
                            FieldRow(label: "海拔", text: $draft.altitude, placeholder: "1,950 m", mono: true)
                            FieldRow(label: "品种", text: $draft.variety, placeholder: "Heirloom")
                        }
                        FieldRow(label: "处理法", text: $draft.process, placeholder: "水洗 / 厌氧日晒")
                    }

                    SectionTitle(text: "进货信息")
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            NumberRow(label: "买入总量", value: $draft.weightGrams, unit: "g")
                            NumberRow(label: "单价", value: $draft.pricePerKg, unit: "¥/kg", decimal: true)
                        }
                        HStack(spacing: 10) {
                            FieldRow(label: "产季", text: $draft.cropYear, placeholder: "2025-2026", mono: true)
                            FieldRow(label: "批次", text: $draft.batch, placeholder: "Lot 12", mono: true)
                        }
                        FieldRow(label: "生豆商 / 进口商", text: $draft.importer, placeholder: "XX 生豆")
                        HStack(spacing: 10) {
                            FieldRow(label: "含水率", text: $draft.moisture, placeholder: "10.8%", mono: true)
                            FieldRow(label: "密度", text: $draft.density, placeholder: "720 g/L", mono: true)
                        }
                    }

                    SectionTitle(text: "生豆商风味描述", trailing: "最多 5 个")
                    FlavorChips(selected: $draft.flavors, maxCount: 5)

                    SectionTitle(text: "备注")
                    TextField("", text: $draft.notes,
                              prompt: Text("好不好烘、复购感受…").foregroundStyle(Theme.fg3.opacity(0.65)),
                              axis: .vertical)
                        .font(Theme.text(12.5))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(2...5)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 0.6))

                    if greenID != nil {
                        deleteRow.padding(.top, 20)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .panelBackground()
            .navigationTitle(greenID == nil ? "新建生豆" : "编辑生豆")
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
            .confirmationDialog("放弃未保存的更改？", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
                Button("放弃更改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            } message: {
                Text("当前表单还有尚未保存的内容。")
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
                if let greenID, let bean = store.green(greenID) { draft = bean }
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
        HStack(spacing: 12) {
            PhotoThumbView(image: store.image(named: draft.labelImageFile),
                           fallbackText: draft.displayTitle,
                           size: 52,
                           cornerRadius: 8)
            VStack(alignment: .leading, spacing: 6) {
                PhotosPicker(selection: $photoPickerItem, matching: .images) {
                    Text(draft.labelImageFile == nil ? "从相册选择照片" : "更换照片")
                        .font(Theme.text(12.5, weight: .medium))
                        .foregroundStyle(Theme.fg)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Theme.panel2, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.line2, lineWidth: 0.6))
                }
                if draft.labelImageFile != nil {
                    Button("移除照片") {
                        draft.labelImageFile = nil
                    }
                    .font(Theme.text(11))
                    .foregroundStyle(Theme.red)
                    .buttonStyle(.plain)
                }
            }
            Spacer()
        }
    }

    private var deleteRow: some View {
        Button {
            showDeleteConfirm = true
        } label: {
            Text("删除这支生豆")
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
        draft.labelImageFile = saved
    }

    private func save() {
        CrashLog.mark("save:green")
        guard canSave else { return }
        draft.updatedAt = Date()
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
