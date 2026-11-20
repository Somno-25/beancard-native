import SwiftUI

/// 生豆详情。真正的「进货单」：批次、含水率、密度、单价，
/// 这些字段熟豆卡上看不见，但决定了你下次还买不买这支。
struct GreenEditor: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let greenID: UUID?

    @State private var draft = GreenBean()
    @State private var loaded = false
    @State private var showDeleteConfirm = false
    @State private var showScan = false
    @State private var showRoast = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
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

                    SectionTitle(text: "进货")
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            FieldRow(label: "产季", text: $draft.cropYear, placeholder: "2025-2026", mono: true)
                            FieldRow(label: "批次", text: $draft.batch, placeholder: "Lot 12", mono: true)
                        }
                        FieldRow(label: "生豆商 / 进口商", text: $draft.importer, placeholder: "XX 生豆")
                        HStack(spacing: 10) {
                            NumberRow(label: "总量", value: $draft.weightGrams, unit: "g")
                            NumberRow(label: "单价", value: $draft.pricePerKg, unit: "¥/kg", decimal: true)
                        }
                        HStack(spacing: 10) {
                            FieldRow(label: "含水率", text: $draft.moisture, placeholder: "10.8 %", mono: true)
                            FieldRow(label: "密度", text: $draft.density, placeholder: "720 g/L", mono: true)
                        }
                    }

                    SectionTitle(text: "剩余", trailing: "按烘焙记录自动扣减")
                    HStack {
                        Text("还剩 \(Int(store.remaining(ofGreen: draft.id))) g")
                            .font(Theme.mono)
                            .foregroundStyle(Theme.fg)
                        Spacer()
                        Text("已烘 \(store.roasts.filter { $0.greenID == draft.id }.count) 次")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))

                    SectionTitle(text: "生豆商写的风味", trailing: "最多 5 个")
                    FlavorChips(selected: $draft.flavors, maxCount: 5)

                    SectionTitle(text: "备注")
                    TextField("", text: $draft.notes,
                              prompt: Text("买过几次、好不好烘…").foregroundStyle(Theme.fg3),
                              axis: .vertical)
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(2...5)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .background(Theme.panel3, in: RoundedRectangle(cornerRadius: 7))

                    if greenID != nil {
                        roastButton
                            .padding(.top, 16)
                    }

                    deleteRow.padding(.top, 12)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .panelBackground()
            .navigationTitle(greenID == nil ? "新建生豆" : "生豆")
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
            }
            .confirmationDialog("删除这支生豆？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    if let greenID { store.deleteGreen(greenID) }
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("已有的烘焙记录和熟豆会保留，只是解绑。")
            }
            .sheet(isPresented: $showRoast) {
                if let greenID {
                    RoastEditor(batchID: nil, presetGreenID: greenID)
                        .presentationBackground(Theme.bg)
                }
            }
            .task {
                guard !loaded else { return }
                if let greenID, let bean = store.green(greenID) { draft = bean }
                loaded = true
            }
        }
    }

    private var roastButton: some View {
        Button {
            save(keepOpen: true)
            showRoast = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "flame")
                Text("烘焙这支豆")
            }
            .font(Theme.text(13, weight: .medium))
            .foregroundStyle(Theme.bg)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(Theme.fg, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private var deleteRow: some View {
        Group {
            if greenID != nil {
                Button {
                    showDeleteConfirm = true
                } label: {
                    Text("删除这支生豆")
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

    private func save(keepOpen: Bool = false) {
        CrashLog.mark("save:green")
        guard !draft.name.isEmpty else { return }
        draft.updatedAt = Date()
        if let greenID {
            store.updateGreen(greenID) { $0 = draft }
        } else {
            _ = store.addGreen(draft)
        }
        if !keepOpen { dismiss() }
    }
}
