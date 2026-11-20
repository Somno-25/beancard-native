import Foundation
import ImageIO
import Vision

/// Vision 的文字识别封装。
///
/// 用 `VNRecognizeTextRequest` 而不是 iOS 26 的 `RecognizeDocumentsRequest`：
/// 前者从 iOS 13 就有，覆盖所有还在用的机器；后者只在最新系统能跑，
/// 而它带来的「自动矫正透视」收益，我们在拍照那一层用裁剪框补上了。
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

    private static func recognizeSync(_ data: Data, languages: [String]) throws -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw OCRError.badImage
        }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate          // 标签字小，必须 accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = languages
        // 专有名词纠正：不加这些，「瑰夏」常被纠成「鬼下」
        request.customWords = [
            "瑰夏", "耶加雪菲", "西达摩", "古吉", "科契尔", "曼特宁", "帕卡马拉",
            "铁皮卡", "波旁", "卡杜拉", "卡杜艾", "厌氧", "蜜处理", "日晒", "水洗",
            "Geisha", "Gesha", "Heirloom", "Bourbon", "Typica", "Pacamara",
            "Yirgacheffe", "Sidamo", "Guji", "Ethiopia", "Colombia", "Panama",
        ]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            throw OCRError.visionFailed(error.localizedDescription)
        }

        guard let observations = request.results else { return "" }

        // 按纵坐标从上到下（Vision 的原点在左下，y 越大越靠上）
        let sorted = observations.sorted { a, b in
            let ay = a.boundingBox.midY, by = b.boundingBox.midY
            if abs(ay - by) > 0.02 { return ay > by }
            return a.boundingBox.minX < b.boundingBox.minX
        }

        return sorted
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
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
