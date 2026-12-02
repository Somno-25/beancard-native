import Foundation

/// 拍照 → 文字 → 字段。三步分开，前两步失败都能降级：
/// 识别不到文字还可以手贴文字，字段拆不准就少填几项。
struct LabelScanner {

    struct Result {
        var text: String
        var parsed: ParsedLabel
        var usedVision: Bool
    }

    /// 走系统 OCR（端侧、离线、免费）。
    static func scan(imageData: Data) async throws -> Result {
        let text = try await VisionOCR.recognize(imageData)
        return Result(text: text, parsed: LabelParser.parse(text), usedVision: true)
    }

    /// 用户手动粘贴文字时走这条，不经过 Vision。
    static func scan(text: String) -> Result {
        Result(text: text, parsed: LabelParser.parse(text), usedVision: false)
    }

    /// 把解析结果落到一支新生豆上。只覆盖「识别到了」的字段，
    /// 用户已经手填的内容不会被空值冲掉。
    static func apply(_ parsed: ParsedLabel, to bean: inout GreenBean, overwrite: Bool = false) {
        func set(_ keyPath: WritableKeyPath<GreenBean, String>, _ value: String) {
            guard !value.isEmpty else { return }
            if overwrite || bean[keyPath: keyPath].isEmpty {
                bean[keyPath: keyPath] = value
            }
        }

        set(\.name, parsed.name)
        set(\.nameEn, parsed.nameEn)
        set(\.country, parsed.country)
        set(\.region, parsed.region)
        set(\.farm, parsed.farm)
        set(\.altitude, parsed.altitude)
        set(\.variety, parsed.variety)
        set(\.process, parsed.process)
        set(\.importer, parsed.importer)
        set(\.batch, parsed.batch)
        set(\.cropYear, parsed.cropYear)
        set(\.moisture, parsed.moisture)
        set(\.density, parsed.density)

        if !parsed.flavors.isEmpty && (overwrite || bean.flavors.isEmpty) {
            bean.flavors = Array(parsed.flavors.prefix(Flavor.maxOnCard))
        }
        if let price = parsed.price, price > 0, overwrite || bean.pricePerKg == 0 {
            bean.pricePerKg = price
        }
        if let weight = parsed.weightGrams, weight > 0, overwrite || bean.weightGrams == 0 {
            bean.weightGrams = weight
        }
        bean.source = bean.source == .manual ? .ocr : bean.source
        bean.updatedAt = Date()
    }

    /// 把解析结果落到一支新熟豆上（同样只补空字段或按需覆盖）。
    static func apply(_ parsed: ParsedLabel, to bean: inout RoastedBean, overwrite: Bool = false) {
        func set(_ keyPath: WritableKeyPath<RoastedBean, String>, _ value: String) {
            guard !value.isEmpty else { return }
            if overwrite || bean[keyPath: keyPath].isEmpty {
                bean[keyPath: keyPath] = value
            }
        }

        set(\.name, parsed.name)
        set(\.nameEn, parsed.nameEn)
        set(\.country, parsed.country)
        set(\.region, parsed.region)
        set(\.farm, parsed.farm)
        set(\.altitude, parsed.altitude)
        set(\.variety, parsed.variety)
        set(\.process, parsed.process)

        if !parsed.flavors.isEmpty && (overwrite || bean.flavors.isEmpty) {
            bean.flavors = Array(parsed.flavors.prefix(Flavor.maxOnCard))
        }
        if let price = parsed.price, price > 0, overwrite || bean.price == 0 {
            bean.price = price
        }
        if let weight = parsed.weightGrams, weight > 0, overwrite || bean.weightGrams == 0 {
            bean.weightGrams = weight
            bean.remainingGrams = weight
        }
        if !parsed.importer.isEmpty && bean.story.isEmpty {
            bean.story = "烘焙商：\(parsed.importer)"
        }
        bean.updatedAt = Date()
    }
}
