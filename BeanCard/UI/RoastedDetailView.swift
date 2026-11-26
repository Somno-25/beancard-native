import SwiftUI

/// 熟豆详情页（卡片优先）：
/// 点进来第一眼就是实时渲染的纯 SwiftUI 豆卡，直接切换模板/尺寸、存相册、分享给热敏打印机 App、AirPrint 打印；
/// 下方紧跟 brew-guide 风格的赏味期进度、一键扣减克数与产地档案，点右上角「编辑」再修改字段。
struct RoastedDetailView: View {
    @Environment(BeanStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let beanID: UUID

    @State private var template: CardTemplate = .paper
    @State private var size: CardSize = .portrait
    @State private var styleInitialized = false

    @State private var showEditor = false
    @State private var showFullCard = false
    @State private var showFullPhoto = false
    @State private var showCustomConsume = false
    @State private var customConsumeText = ""
    @State private var shareURL: URL?
    @State private var busyExport = false
    @State private var toast: String?
    @State private var errorText: String?

    private var bean: RoastedBean? { store.roasted(beanID) }

    private func currentSpec(for bean: RoastedBean) -> CardSpec {
        store.cardSpec(for: bean, style: CardStyle(template: template, size: size))
    }

    var body: some View {
        Group {
            if let bean {
                content(bean)
            } else {
                VStack(spacing: 8) {
                    Text("这支熟豆已被删除")
                        .font(Theme.text(13))
                        .foregroundStyle(Theme.fg3)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .panelBackground()
            }
        }
        .navigationTitle(bean?.displayTitle ?? "熟豆")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if bean != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑") { showEditor = true }
                        .font(Theme.text(13, weight: .medium))
                        .foregroundStyle(Theme.fg)
                }
            }
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(Theme.text(12, weight: .medium))
                    .foregroundStyle(Theme.bg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Theme.fg, in: Capsule())
                    .padding(.top, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .sheet(isPresented: $showEditor) {
            RoastedEditor(beanID: beanID)
                .presentationBackground(Theme.bg)
        }
        .sheet(isPresented: $showFullCard) {
            if let bean {
                CardPreviewView(spec: currentSpec(for: bean),
                                initialTemplate: template,
                                initialSize: size) { newTpl, newSize in
                    applyStyle(template: newTpl, size: newSize)
                }
                .presentationBackground(Theme.bg)
            }
        }
        .sheet(isPresented: $showFullPhoto) {
            if let bean, let img = store.image(named: store.effectivePhotoFile(for: bean)) {
                FullImageViewer(image: img, title: bean.displayTitle)
            }
        }
        .sheet(item: Binding(get: { shareURL.map(SharePayload.init) }, set: { _ in shareURL = nil })) { item in
            ShareActivitySheet(items: [item.url])
        }
        .alert("自定义扣减克数", isPresented: $showCustomConsume) {
            TextField("例如 15", text: $customConsumeText)
                .keyboardType(.decimalPad)
            Button("扣减") {
                if let g = Double(customConsumeText), g > 0 {
                    store.consumeRoasted(beanID, grams: g)
                    showToast("已扣减 \(Int(g.rounded()))g")
                }
                customConsumeText = ""
            }
            Button("取消", role: .cancel) { customConsumeText = "" }
        } message: {
            Text("输入本次冲煮消耗的克数")
        }
        .alert("出错了", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("好") { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
        .onAppear {
            guard !styleInitialized, let bean else { return }
            template = bean.preferredTemplate ?? store.settings.defaultTemplate
            size = bean.preferredSize ?? store.settings.defaultSize
            styleInitialized = true
        }
    }

    private func content(_ bean: RoastedBean) -> some View {
        let spec = currentSpec(for: bean)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 1) 实时豆卡画布（点一下可全屏看）
                VStack(spacing: 12) {
                    Button {
                        showFullCard = true
                    } label: {
                        ScaledCardView(spec: spec)
                            .frame(maxWidth: .infinity)
                            .frame(height: stageHeight)
                    }
                    .buttonStyle(.plain)

                    // 模板切换
                    SegmentedPicker(items: CardTemplate.allCases,
                                    title: { $0.rawValue },
                                    selection: Binding(
                                        get: { template },
                                        set: { next in
                                            var nextSize = size
                                            // 切到热敏豆签时，自动贴合到 50×70mm 贴纸比例；切回电子卡时恢复 3:4
                                            if next == .thermal && !size.isThermal {
                                                nextSize = .thermal50x70
                                            } else if next != .thermal && size.isThermal {
                                                nextSize = .portrait
                                            }
                                            applyStyle(template: next, size: nextSize)
                                        }
                                    ))

                    // 尺寸胶囊（电子比例 + 热敏毫米尺寸）
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(CardSize.allCases) { sz in
                                let on = size == sz
                                Button {
                                    applyStyle(template: template, size: sz)
                                } label: {
                                    HStack(spacing: 4) {
                                        if sz.isThermal {
                                            Image(systemName: "printer")
                                                .font(.system(size: 9))
                                        }
                                        Text(sz.rawValue)
                                            .font(Theme.monoSmall)
                                    }
                                    .foregroundStyle(on ? Theme.bg : Theme.fg2)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(on ? Theme.fg : Theme.panel2, in: Capsule())
                                    .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.line, lineWidth: 0.6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)

                    // 四连导出动作条
                    exportBar(spec)
                }

                // 2) 赏味期 + 剩余克数消耗（brew-guide 节奏）
                consumptionCard(bean)

                // 3) 详细信息摘要与来源关联
                infoCard(bean)

                // 4) 配图（若有）
                if let img = store.image(named: store.effectivePhotoFile(for: bean)) {
                    photoSection(img, inherited: bean.photoFile == nil)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .panelBackground()
    }

    private var stageHeight: CGFloat {
        switch size {
        case .square:       return 310
        case .story:        return 390
        case .portrait:     return 360
        case .thermal50x70: return 330
        case .thermal40x60: return 340
        }
    }

    // MARK: 导出动作条

    @MainActor
    private func exportBar(_ spec: CardSpec) -> some View {
        HStack(spacing: 8) {
            actionPill("存相册", "square.and.arrow.down", primary: true) {
                Task { await saveToPhotos(spec) }
            }
            actionPill("分享", "square.and.arrow.up") {
                sharePNG(spec)
            }
            actionPill("打印", "printer") {
                printPDF(spec)
            }
            actionPill("文案", "doc.on.doc") {
                UIPasteboard.general.string = spec.caption
                showToast("文案已复制")
            }
        }
        .disabled(busyExport)
    }

    private func actionPill(_ title: String,
                            _ icon: String,
                            primary: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                Text(title)
                    .font(Theme.text(11, weight: primary ? .medium : .regular))
            }
            .foregroundStyle(primary ? Theme.bg : Theme.fg)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(primary ? Theme.fg : Theme.panel2, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(primary ? Color.clear : Theme.line, lineWidth: 0.6))
        }
        .buttonStyle(.plain)
    }

    // MARK: 赏味期 & 快捷扣减

    private func consumptionCard(_ bean: RoastedBean) -> some View {
        let info = store.phase(of: bean)
        let brewG = Int(store.settings.defaultBrewGrams)
        let altG = brewG == 18 ? 15 : 18

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 7) {
                if !bean.isFinished {
                    Circle()
                        .fill(Theme.phaseColor(info.phase))
                        .frame(width: 7, height: 7)
                }
                Text(bean.isFinished ? "已喝完" : "\(info.phase.label) · \(info.hint)")
                    .font(Theme.text(13, weight: .medium))
                    .foregroundStyle(Theme.fg)
                Spacer()
                Text("烘后第 \(info.daysSinceRoast) 天")
                    .font(Theme.monoSmall)
                    .foregroundStyle(Theme.fg3)
            }

            if bean.weightGrams > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("剩余库存")
                            .font(Theme.text(11))
                            .foregroundStyle(Theme.fg3)
                        Spacer()
                        Text("\(Int(bean.remainingGrams))g / \(Int(bean.weightGrams))g")
                            .font(Theme.mono)
                            .foregroundStyle(Theme.fg)
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.panel3)
                            Capsule()
                                .fill(bean.isFinished ? Theme.fg3 : Theme.fg)
                                .frame(width: g.size.width * CGFloat(bean.remainingRatio))
                        }
                    }
                    .frame(height: 5)
                }
            }

            HStack(spacing: 7) {
                if !bean.isFinished && bean.weightGrams > 0 {
                    quickChip("-\(brewG)g") {
                        store.consumeRoasted(bean.id, grams: Double(brewG))
                        showToast("已扣减 \(brewG)g")
                    }
                    quickChip("-\(altG)g") {
                        store.consumeRoasted(bean.id, grams: Double(altG))
                        showToast("已扣减 \(altG)g")
                    }
                    quickChip("自定义") {
                        customConsumeText = ""
                        showCustomConsume = true
                    }
                }
                Spacer(minLength: 0)
                if bean.isFinished {
                    quickChip("恢复在喝", emphasized: true) {
                        store.reopenRoasted(bean.id)
                        showToast("已恢复在喝")
                    }
                } else {
                    quickChip("标记喝完") {
                        store.markRoastedFinished(bean.id)
                        showToast("已标记喝完")
                    }
                }
            }
        }
        .padding(13)
        .background(Theme.panel2, in: RoundedRectangle(cornerRadius: Theme.rCard))
        .overlay(RoundedRectangle(cornerRadius: Theme.rCard).strokeBorder(Theme.line, lineWidth: 0.6))
    }

    private func quickChip(_ title: String, emphasized: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.monoSmall)
                .foregroundStyle(emphasized ? Theme.bg : Theme.fg2)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(emphasized ? Theme.fg : Theme.panel3, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: 豆子档案摘要

    private func infoCard(_ bean: RoastedBean) -> some View {
        let linkedGreen = store.green(bean.greenID)
        let batch = store.roastBatch(forRoasted: bean.id)

        var pairs: [(String, String)] = []
        let origin = bean.originLine.isEmpty ? (linkedGreen?.originLine ?? "") : bean.originLine
        if !origin.isEmpty { pairs.append(("产地", origin)) }
        let proc = bean.process.isEmpty ? (linkedGreen?.process ?? "") : bean.process
        if !proc.isEmpty { pairs.append(("处理法", proc)) }
        let vari = bean.variety.isEmpty ? (linkedGreen?.variety ?? "") : bean.variety
        if !vari.isEmpty { pairs.append(("品种", vari)) }
        let alt = bean.altitude.isEmpty ? (linkedGreen?.altitude ?? "") : bean.altitude
        if !alt.isEmpty { pairs.append(("海拔", alt)) }
        pairs.append(("烘焙", "\(bean.level.rawValue) · \(CardSpec.dayFormatter.string(from: bean.roastDate))"))

        if let batch {
            let loss = batch.lossRate.map { String(format: "失重 %.1f%%", $0 * 100) } ?? ""
            let cost = batch.costPerKgRoasted.map { "¥\(Int($0))/kg" } ?? ""
            let detail = ["\(Int(batch.inputGrams))g → \(Int(batch.outputGrams))g", loss, cost]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            pairs.append(("本炉数据", detail))
        }
        if bean.score > 0 {
            pairs.append(("SCA 评分", String(format: "%.1f", bean.score)))
        }
        if !bean.notes.isEmpty {
            pairs.append(("备注", bean.notes))
        }

        return VStack(alignment: .leading, spacing: 0) {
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

    private func photoSection(_ img: UIImage, inherited: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(text: inherited ? "关联生豆标签原图" : "熟豆配图", trailing: "轻点查看大图")
            Button { showFullPhoto = true } label: {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: Theme.rCard))
                    .overlay(RoundedRectangle(cornerRadius: Theme.rCard).strokeBorder(Theme.line, lineWidth: 0.6))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 动作

    private func applyStyle(template: CardTemplate, size: CardSize) {
        self.template = template
        self.size = size
        store.updateRoasted(beanID) {
            $0.preferredTemplate = template
            $0.preferredSize = size
        }
    }

    @MainActor
    private func saveToPhotos(_ spec: CardSpec) async {
        CrashLog.mark("export:photos")
        busyExport = true
        defer { busyExport = false }
        guard let image = CardExporter.renderPNG(spec: spec) else {
            errorText = "图片渲染失败，请重试。"
            return
        }
        do {
            try await PhotoSaver.save(image)
            showToast("已存到相册")
        } catch {
            errorText = error.localizedDescription
        }
    }

    @MainActor
    private func sharePNG(_ spec: CardSpec) {
        CrashLog.mark("export:share")
        do {
            shareURL = try CardExporter.writeTempPNG(spec: spec)
        } catch {
            errorText = error.localizedDescription
        }
    }

    @MainActor
    private func printPDF(_ spec: CardSpec) {
        CrashLog.mark("export:airprint")
        do {
            try CardExporter.presentAirPrint(spec: spec)
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }

    private struct SharePayload: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }
}
