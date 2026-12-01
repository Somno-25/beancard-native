import SwiftUI

/// 熟豆详情页（方案 A · 原味手账）：
/// 单一连续底面、彻底去掉白盒套娃。
/// 上方直接悬浮实时渲染的纯 SwiftUI 豆卡 + 纯文字模板/尺寸切换条，
/// 下方用 brew-guide 经典的「左 60pt 灰标签 + 右平铺值」排布状态微环、虚线可点容量、本炉失重与风味，
/// 底部为渐隐细线文字操作栏（存相册 — 分享 — 打印 — 文案）。
struct RoastedDetailView: View {
    @Environment(BeanStore.self) private var store

    let beanID: UUID
    var onOpenGreen: ((UUID) -> Void)? = nil

    @State private var template: CardTemplate = .paper
    @State private var size: CardSize = .portrait
    @State private var styleInitialized = false

    @State private var showConsumeInline = false
    @State private var showCustomConsume = false
    @State private var customConsumeText = ""
    @State private var showEditor = false
    @State private var showFullCard = false
    @State private var showThermalPrint = false
    @State private var showFullPhoto = false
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
                Text("这支熟豆已被删除")
                    .font(Theme.text(12.5))
                    .foregroundStyle(Theme.fg3)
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
                        .font(Theme.text(12.5, weight: .medium))
                        .foregroundStyle(Theme.fg2)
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
                .presentationDragIndicator(.visible)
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
        .sheet(isPresented: $showThermalPrint) {
            if let bean {
                ThermalPrintSheet(spec: currentSpec(for: bean))
                    .presentationBackground(Theme.bg)
                    .presentationDragIndicator(.visible)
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
        let info = store.phase(of: bean)
        let linkedGreen = store.green(bean.greenID)
        let batch = store.roastBatch(forRoasted: bean.id)

        return ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // 1) 无框实时豆卡展台
                    VStack(spacing: 14) {
                        Button { showFullCard = true } label: {
                            ScaledCardView(spec: spec)
                                .frame(maxWidth: .infinity)
                                .frame(height: stageHeight)
                        }
                        .buttonStyle(.plain)

                        // 纯文字模板与尺寸切换条（零灰框盒子）
                        styleTextStrip
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 18)

                    Rectangle().fill(Theme.line).frame(height: 0.6)

                    // 2) brew-guide 左 60pt 标签平铺区
                    VStack(alignment: .leading, spacing: 14) {
                        // 状态（配 1em 赏味微环）
                        BrewKVRow(label: "状态") {
                            HStack(spacing: 6) {
                                FlavorStatusRing(info: info, isFinished: bean.isFinished)
                                Text(bean.isFinished ? "已喝完" : "\(info.phase.label) · \(info.hint)")
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                                Spacer()
                                Text("烘后第 \(info.daysSinceRoast) 天")
                                    .font(Theme.monoSmall)
                                    .foregroundStyle(Theme.fg3)
                            }
                        }

                        // 容量与快捷扣减（点虚线克数展开原位快捷芯片）
                        BrewKVRow(label: "容量") {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 10) {
                                    if bean.weightGrams > 0 {
                                        Button {
                                            withAnimation(.easeOut(duration: 0.16)) {
                                                showConsumeInline.toggle()
                                            }
                                        } label: {
                                            HStack(spacing: 0) {
                                                DashedValueLabel(text: "\(Int(bean.remainingGrams))",
                                                                 showDash: !bean.isFinished)
                                                Text(" / \(Int(bean.weightGrams))g")
                                                    .monospacedDigit()
                                            }
                                            .font(Theme.text(12.5, weight: .medium))
                                            .foregroundStyle(Theme.fg)
                                        }
                                        .buttonStyle(.plain)
                                    } else {
                                        Text("未记录净重")
                                            .font(Theme.text(12.5))
                                            .foregroundStyle(Theme.fg3)
                                    }

                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) {
                                            showConsumeInline.toggle()
                                        }
                                    } label: {
                                        Text(showConsumeInline ? "收起" : (bean.isFinished ? "恢复" : "点数字扣减"))
                                            .font(Theme.text(11))
                                            .foregroundStyle(Theme.fg3)
                                    }
                                    .buttonStyle(.plain)
                                }

                                if showConsumeInline {
                                    inlineConsumeBar(for: bean)
                                        .transition(.opacity.combined(with: .move(edge: .top)))
                                }
                            }
                        }

                        // 本炉数据与母本生豆溯源
                        if let batch {
                            BrewKVRow(label: "本炉") {
                                let loss = batch.lossRate.map { String(format: "失重 %.1f%%", $0 * 100) } ?? ""
                                let cost = batch.costPerKgRoasted.map { "¥\(Int($0))/kg" } ?? ""
                                let text = ["\(Int(batch.inputGrams))g → \(Int(batch.outputGrams))g", loss, cost]
                                    .filter { !$0.isEmpty }
                                    .joined(separator: " · ")
                                Text(text)
                                    .font(Theme.text(12.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(Theme.fg)
                            }
                        }

                        if bean.isBlend && !bean.components.isEmpty {
                            BrewKVRow(label: "拼配") {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(bean.components) { comp in
                                        HStack(spacing: 6) {
                                            Text("\(comp.displayLabel)\(comp.grams > 0 ? " · \(Int(comp.grams))g" : "")")
                                                .font(Theme.text(12.5, weight: .medium).monospacedDigit())
                                                .foregroundStyle(Theme.fg)
                                                .lineLimit(1)
                                            Spacer()
                                            if let gid = comp.greenID, store.green(gid) != nil {
                                                Button {
                                                    onOpenGreen?(gid)
                                                } label: {
                                                    Text("生豆 ›")
                                                        .font(Theme.text(11.5))
                                                        .foregroundStyle(Theme.fg3)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                }
                            }
                        } else if let linkedGreen {
                            BrewKVRow(label: "生豆") {
                                Button {
                                    onOpenGreen?(linkedGreen.id)
                                } label: {
                                    HStack(spacing: 4) {
                                        Text("\(linkedGreen.displayTitle) · 剩 \(Int(store.remaining(ofGreen: linkedGreen.id)))g")
                                            .font(Theme.text(12.5, weight: .medium))
                                            .foregroundStyle(Theme.fg)
                                            .lineLimit(1)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(Theme.fg3)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // 产地 & 规格
                        let origin = bean.originLine.isEmpty ? (linkedGreen?.originLine ?? "") : bean.originLine
                        if !origin.isEmpty {
                            BrewKVRow(label: "产地") {
                                Text(origin)
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                            }
                        }

                        let specs = [
                            bean.process.isEmpty ? (linkedGreen?.process ?? "") : bean.process,
                            bean.variety.isEmpty ? (linkedGreen?.variety ?? "") : bean.variety,
                            bean.altitude.isEmpty ? (linkedGreen?.altitude ?? "") : bean.altitude,
                        ].filter { !$0.isEmpty }
                        if !specs.isEmpty {
                            BrewKVRow(label: "规格") {
                                Text(specs.joined(separator: " · "))
                                    .font(Theme.text(12.5, weight: .medium))
                                    .foregroundStyle(Theme.fg)
                            }
                        }

                        if bean.score > 0 {
                            BrewKVRow(label: "评分") {
                                Text("SCA \(String(format: "%.1f", bean.score))")
                                    .font(Theme.mono)
                                    .foregroundStyle(Theme.fg)
                            }
                        }

                        // 风味标签（brew-guide 小灰块）
                        if !bean.flavors.isEmpty {
                            BrewKVRow(label: "风味") {
                                FlowLayout(spacing: 6) {
                                    ForEach(bean.flavors, id: \.self) { f in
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

                        if !bean.notes.isEmpty {
                            BrewKVRow(label: "备注") {
                                Text(bean.notes)
                                    .font(Theme.text(12.5))
                                    .foregroundStyle(Theme.fg2)
                                    .lineSpacing(3)
                            }
                        }

                        if let img = store.image(named: store.effectivePhotoFile(for: bean)) {
                            BrewKVRow(label: "照片") {
                                Button { showFullPhoto = true } label: {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 84, height: 84)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: Theme.rThumb))
                                        .overlay(RoundedRectangle(cornerRadius: Theme.rThumb).strokeBorder(Theme.line, lineWidth: 0.6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 16)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 96)
            }
            .scrollIndicators(.hidden)

            // 渐隐细线文字底栏
            BrewBottomActionBar(actions: exportBottomActions(for: spec))
                .disabled(busyExport)
        }
        .panelBackground()
    }

    private var stageHeight: CGFloat {
        switch size {
        case .square:       return 280
        case .story:        return 345
        case .portrait:     return 315
        case .thermal50x70: return 295
        case .thermal40x60: return 305
        case .thermal40x30: return 225
        }
    }

    // MARK: 纯文字模板 & 尺寸条

    private var styleTextStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(CardTemplate.allCases) { tpl in
                    let on = template == tpl
                    Button {
                        var nextSize = size
                        if tpl == .thermal && !size.isThermal { nextSize = .thermal50x70 }
                        else if tpl != .thermal && size.isThermal { nextSize = .portrait }
                        applyStyle(template: tpl, size: nextSize)
                    } label: {
                        Text(tpl.shortTitle)
                            .font(Theme.text(12, weight: on ? .semibold : .regular))
                            .foregroundStyle(on ? Theme.fg : Theme.fg3)
                            .padding(.bottom, 3)
                            .overlay(alignment: .bottom) {
                                if on { Rectangle().fill(Theme.fg).frame(height: 1.5) }
                            }
                    }
                    .buttonStyle(.plain)
                }

                Rectangle().fill(Theme.line2).frame(width: 1, height: 11)

                ForEach(CardSize.allCases) { sz in
                    let on = size == sz
                    Button {
                        applyStyle(template: template, size: sz)
                    } label: {
                        Text(sz.shortLabel)
                            .font(Theme.monoSmall)
                            .foregroundStyle(on ? Theme.fg : Theme.fg3)
                            .padding(.bottom, 3)
                            .overlay(alignment: .bottom) {
                                if on { Rectangle().fill(Theme.fg).frame(height: 1.5) }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
        }
        .scrollIndicators(.hidden)
    }

    private func inlineConsumeBar(for bean: RoastedBean) -> some View {
        let g1 = Int(store.settings.defaultBrewGrams)
        let g2 = g1 == 18 ? 15 : 18
        return FlowLayout(spacing: 6) {
            if !bean.isFinished && bean.weightGrams > 0 {
                smallChip("-\(g1)g") {
                    store.consumeRoasted(bean.id, grams: Double(g1))
                    showToast("已扣减 \(g1)g")
                }
                smallChip("-\(g2)g") {
                    store.consumeRoasted(bean.id, grams: Double(g2))
                    showToast("已扣减 \(g2)g")
                }
                smallChip("自定义") {
                    customConsumeText = ""
                    showCustomConsume = true
                }
            }
            if bean.isFinished {
                smallChip("恢复在喝", emphasized: true) {
                    store.reopenRoasted(bean.id)
                    showToast("已恢复在喝")
                }
            } else {
                smallChip("标记喝完", emphasized: true) {
                    store.markRoastedFinished(bean.id)
                    showToast("已标记喝完")
                }
            }
        }
    }

    private func smallChip(_ title: String, emphasized: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.monoSmall)
                .foregroundStyle(emphasized ? Theme.bg : Theme.fg)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(emphasized ? Theme.fg : Theme.panel, in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
    }

    private func exportBottomActions(for spec: CardSpec) -> [BrewBottomAction] {
        if template == .thermal {
            return [
                BrewBottomAction(title: "蓝牙打印", emphasized: true) {
                    showThermalPrint = true
                },
                BrewBottomAction(title: "存黑白图") {
                    Task { await saveToPhotos(spec) }
                },
                BrewBottomAction(title: "分享") {
                    Task { @MainActor in sharePNG(spec) }
                },
                BrewBottomAction(title: "文案") {
                    UIPasteboard.general.string = spec.caption
                    showToast("文案已复制")
                },
            ]
        }
        return [
            BrewBottomAction(title: "存相册", emphasized: true) {
                Task { await saveToPhotos(spec) }
            },
            BrewBottomAction(title: "分享") {
                Task { @MainActor in sharePNG(spec) }
            },
            BrewBottomAction(title: "打印") {
                showThermalPrint = true
            },
            BrewBottomAction(title: "文案") {
                UIPasteboard.general.string = spec.caption
                showToast("文案已复制")
            },
        ]
    }

    // MARK: 动作

    private func applyStyle(template: CardTemplate, size: CardSize) {
        withAnimation(.easeOut(duration: 0.14)) {
            self.template = template
            self.size = size
        }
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
