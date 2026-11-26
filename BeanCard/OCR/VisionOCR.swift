import Foundation
import UIKit
import CoreImage
import Vision

/// Vision 的文字识别封装。
///
/// 准确率靠四件事撑着：
/// 1. **先按 EXIF 方向摆正**——iPhone 竖拍 JPEG 往往带着 90° 旋转标记，直接喂 `CGImageSource` 会横着识别并打乱行聚类；
/// 2. **放大到至少 1600px 宽**——生豆标签小字字高常不足 20px，放大后再识别不易漏字；
/// 3. **温和提对比度且不做二值化**——反光与折痕二值化会糊成黑块，去色 + 轻度提对比更稳；
/// 4. **按行聚合**——把同一水平线上的中英碎片拼成完整一行，再交给本地 AI 或规则归位。
enum VisionOCR {

    static func recognize(_ data: Data,
                          languages: [String] = ["zh-Hans", "en-US"]) async throws -> String {
        guard let uiImage = UIImage(data: data) else {
            throw OCRError.badImage
        }
        return try await recognize(uiImage, languages: languages)
    }

    static func recognize(_ image: UIImage,
                          languages: [String] = ["zh-Hans", "en-US"]) async throws -> String {
        // 先在主/调用侧拿到标准正向 CGImage，避免跨线程反复解析 EXIF
        guard let prepared = prepare(image) else {
            throw OCRError.badImage
        }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let text = try recognizeSync(prepared, languages: languages)
                    continuation.resume(returning: text)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - 同步识别

    private static func recognizeSync(_ cgImage: CGImage, languages: [String]) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = languages
        request.minimumTextHeight = 0.004
        request.customWords = [
            "瑰夏", "艺伎", "花魁", "耶加雪菲", "西达摩", "古吉", "科契尔", "班莎", "乌拉嘎",
            "曼特宁", "帕卡马拉", "铁皮卡", "波旁", "粉红波旁", "粉波旁", "卡杜拉", "卡杜艾",
            "奇洛索", "原生种", "厌氧日晒", "厌氧水洗", "厌氧", "蜜处理", "黄蜜", "红蜜", "黑蜜",
            "日晒", "水洗", "湿刨", "二氧化碳浸渍", "生豆商", "含水率",
            "Geisha", "Gesha", "Heirloom", "Bourbon", "Pink Bourbon", "Typica", "Pacamara",
            "Caturra", "Catuai", "SL28", "SL34", "Yirgacheffe", "Sidamo", "Guji",
            "Ethiopia", "Colombia", "Panama", "Costa Rica", "Guatemala", "Kenya",
            "Boquete", "Huila", "Tarrazu", "Washed", "Natural", "Honey", "Anaerobic",
        ]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            throw OCRError.visionFailed(error.localizedDescription)
        }

        guard let observations = request.results, !observations.isEmpty else { return "" }
        return joinRows(observations)
    }

    // MARK: - 摆正 + 放大 + 温和增强

    private static func prepare(_ image: UIImage) -> CGImage? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image.cgImage }

        // 限制最终宽度在 1600...2400 之间：小图最多放大 2x，大图适当收束避免内存暴涨
        let minTarget: CGFloat = 1600
        let maxTarget: CGFloat = 2400
        let scale: CGFloat
        if size.width < minTarget {
            scale = min(2.0, minTarget / size.width)
        } else if max(size.width, size.height) > maxTarget {
            scale = maxTarget / max(size.width, size.height)
        } else {
            scale = 1.0
        }

        let targetSize = CGSize(width: max(1, (size.width * scale).rounded()),
                                height: max(1, (size.height * scale).rounded()))

        // 用 UIImage.draw(in:) 一次性解决 EXIF 旋转摆正 + 缩放
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let upright = renderer.image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: targetSize))
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }

        guard let scaled = upright.cgImage else { return image.cgImage }

        let ci = CIImage(cgImage: scaled)
        guard let filter = CIFilter(name: "CIColorControls") else { return scaled }
        filter.setValue(ci, forKey: kCIInputImageKey)
        filter.setValue(1.12, forKey: kCIInputContrastKey)
        filter.setValue(0.02, forKey: kCIInputBrightnessKey)
        filter.setValue(0.0, forKey: kCIInputSaturationKey)

        guard let output = filter.outputImage else { return scaled }
        let context = CIContext(options: [.useSoftwareRenderer: false])
        return context.createCGImage(output, from: ci.extent) ?? scaled
    }

    // MARK: - 行聚合

    private static func joinRows(_ observations: [VNRecognizedTextObservation]) -> String {
        struct Piece { let text: String; let conf: Float; let box: CGRect }
        var pieces: [Piece] = []

        for ob in observations {
            let candidates = ob.topCandidates(3)
            guard let best = pick(candidates) else { continue }
            pieces.append(Piece(text: best.string, conf: best.confidence, box: ob.boundingBox))
        }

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

    private static func pick(_ candidates: [VNRecognizedText]) -> VNRecognizedText? {
        guard !candidates.isEmpty else { return nil }
        let known = candidates.filter { c in
            c.string.contains("瑰夏") || c.string.contains("耶加") || c.string.contains("水洗")
                || c.string.contains("日晒") || c.string.contains("蜜处理") || c.string.contains("厌氧")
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
