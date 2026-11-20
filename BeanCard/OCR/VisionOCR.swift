import Foundation
import ImageIO
import CoreImage
import Vision

/// Vision 的文字识别封装。
///
/// 用 `VNRecognizeTextRequest` 而不是 iOS 26 的 `RecognizeDocumentsRequest`：
/// 前者从 iOS 13 就有，覆盖所有还在用的机器；后者只在最新系统能跑，
/// 而它带来的「自动矫正透视」收益，我们在拍照那一层用裁剪框补上了。
///
/// 识别准确率靠三件事撑着，缺一件都会明显掉：
/// 1. **先把图放大到 1600px 宽**——生豆标签的字高常常只有 10–20px，
///    直接喂原图 Vision 会把小字整个漏掉；
/// 2. **提对比度**——麻袋标签经常是浅底浅字或反光，二值化会把字吃掉，
///    只做温和的对比度/亮度归一；
/// 3. **按行聚合**——Vision 会把同一行的中英文切成好几段，
///    不合并的话「Washed」和「水洗」会各占一行，解析时互相干扰。
enum VisionOCR {

    /// 识别一张图，返回按阅读顺序拼好的多行文字。
    ///
    /// - Parameters:
    ///   - data: JPEG / PNG / HEIC 的原始字节
    ///   - languages: 识别语言，中文标签要 `zh-Hans`，英文名靠 `en-US` 兜底
    static func recognize(_ data: Data,
                          languages: [String] = ["zh-Hans", "en-US"]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let text = try recognizeSync(data, languages: languages)
                    continuation.resume(returning: text)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - 同步实现

    private static func recognizeSync(_ data: Data, languages: [String]) throws -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let original = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw OCRError.badImage
        }

        let prepared = prepare(original)

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate          // 标签字小，必须 accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = languages
        // 小字也要认：默认阈值会直接丢掉 8pt 以下的字
        request.minimumTextHeight = 0.004
        // 专有名词纠正：不加这些，「瑰夏」常被纠成「鬼下」
        request.customWords = [
            "瑰夏", "耶加雪菲", "西达摩", "古吉", "科契尔", "曼特宁", "帕卡马拉",
            "铁皮卡", "波旁", "卡杜拉", "卡杜艾", "厌氧", "蜜处理", "日晒", "水洗",
            "Geisha", "Gesha", "Heirloom", "Bourbon", "Typica", "Pacamara",
            "Yirgacheffe", "Sidamo", "Guji", "Ethiopia", "Colombia", "Panama",
        ]

        let handler = VNImageRequestHandler(cgImage: prepared, options: [:])
        do {
            try handler.perform([request])
        } catch {
            throw OCRError.visionFailed(error.localizedDescription)
        }

        guard let observations = request.results, !observations.isEmpty else { return "" }

        return joinRows(observations)
    }

    // MARK: - 预处理

    /// 放大 + 提对比度。失败就退回原图，宁可少一点增益也不要识别不了。
    private static func prepare(_ image: CGImage) -> CGImage {
        let width = image.width
        // 宽度不足 1600 就放大（最多放大 2 倍，再多只会糊）
        let scale = min(2.0, max(1.0, 1600.0 / Double(max(width, 1))))
        let targetW = Int(Double(width) * scale)
        let targetH = Int(Double(image.height) * scale)

        guard let ctx = CGContext(data: nil,
                                  width: targetW,
                                  height: targetH,
                                  bitsPerComponent: 8,
                                  bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return image
        }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        guard let scaled = ctx.makeImage() else { return image }

        // 温和的对比度/亮度归一（不是二值化：反光和褶皱会被吃成黑块）
        let ci = CIImage(cgImage: scaled)
        guard let filter = CIFilter(name: "CIColorControls") else { return scaled }
        filter.setValue(ci, forKey: kCIInputImageKey)
        filter.setValue(1.12, forKey: kCIInputContrastKey)
        filter.setValue(0.02, forKey: kCIInputBrightnessKey)
        filter.setValue(0.0, forKey: kCIInputSaturationKey)   // 去色，彩色包装上的字更干净

        guard let output = filter.outputImage else { return scaled }
        let context = CIContext(options: [.useSoftwareRenderer: false])
        return context.createCGImage(output, from: ci.extent) ?? scaled
    }

    // MARK: - 行聚合

    /// 把同一水平线上的碎片合成一行（Vision 常把「YIRGACHEFFE」「KOCHERE」切成两段）。
    private static func joinRows(_ observations: [VNRecognizedTextObservation]) -> String {
        struct Piece { let text: String; let conf: Float; let box: CGRect }
        var pieces: [Piece] = []

        for ob in observations {
            let candidates = ob.topCandidates(3)
            guard let best = pick(candidates) else { continue }
            pieces.append(Piece(text: best.string, conf: best.confidence, box: ob.boundingBox))
        }

        // 按 y 聚类：中位高差小于 0.6 倍行高就算同一行
        let sorted = pieces.sorted { $0.box.midY > $1.box.midY }
        var rows: [[Piece]] = []
        for p in sorted {
            if let last = rows.last, let ref = last.first,
               abs(ref.box.midY - p.box.midY) < max(0.012, ref.box.height * 0.6) {
                rows[rows.count - 1].append(p)
            } else {
                rows.append([p])
            }
        }

        return rows
            .map { row in
                row.sorted { $0.box.minX < $1.box.minX }
                    .map(\.text)
                    .joined(separator: " ")
                    .trimmingCharacters(in: .whitespaces)
            }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// 三个候选里挑一个：先要认得准，再看有没有命中专有名词。
    private static func pick(_ candidates: [VNRecognizedText]) -> VNRecognizedText? {
        guard !candidates.isEmpty else { return nil }
        let known = candidates.filter { c in
            c.string.contains("瑰夏") || c.string.contains("耶加") || c.string.contains("水洗")
                || c.string.contains("日晒") || c.string.contains("蜜处理")
        }
        if let best = known.max(by: { $0.confidence < $1.confidence }), best.confidence > 0.3 {
            return best
        }
        return candidates.max { $0.confidence < $1.confidence }
    }

    enum OCRError: LocalizedError {
        case badImage
        case visionFailed(String)

        var errorDescription: String? {
            switch self {
            case .badImage: return "这张图读不出来，换一张试试"
            case .visionFailed(let m): return "识别失败：\(m)"
            }
        }
    }
}
