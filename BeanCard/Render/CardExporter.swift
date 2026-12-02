import SwiftUI
import UIKit
import Photos

/// 纯 SwiftUI 豆卡导出器：基于系统 `ImageRenderer`，彻底替代 WKWebView 截图。
///
/// 支持三条输出通道：
/// 1. **高清 PNG**：3x / 300dpi，存相册或发系统分享面板（微信、小红书、热敏打印机 App）；
/// 2. **精确毫米矢量 PDF**：按 `CardSize.millimeters` 生成真实物理尺寸页面；
/// 3. **iOS AirPrint 直打**：直接呼出系统打印面板。
@MainActor
enum CardExporter {

    enum ExportError: LocalizedError {
        case renderFailed
        case pdfFailed
        case printUnavailable

        var errorDescription: String? {
            switch self {
            case .renderFailed: return "图片渲染失败，请稍后重试。"
            case .pdfFailed: return "PDF 生成失败。"
            case .printUnavailable: return "当前设备不支持直接打印。"
            }
        }
    }

    /// 渲染高清 PNG `UIImage`。
    static func renderPNG(spec: CardSpec) -> UIImage? {
        let view = CardCanvasView(spec: spec)
        let renderer = ImageRenderer(content: view)
        renderer.scale = spec.style.size.exportScale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// 专供 203 DPI 热敏直打：直接按物理点阵尺寸（`widthMm*8 × lengthMm*8`）1:1 矢量光栅化，
    /// 彻底避免先出 3x 大图再非整数降采样带来的发糊和笔画断层。
    static func renderThermalPNG(spec: CardSpec, widthMm: Int, lengthMm: Int) -> UIImage? {
        let targetW = min(SupvanProtocol.t50HeadDots, max(8, widthMm * SupvanProtocol.dotsPerMm))
        let canvas = spec.style.size.canvasSize
        let view = CardCanvasView(spec: spec)
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(targetW) / max(canvas.width, 1)
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// 渲染精确毫米尺寸的矢量 PDF 数据。
    static func renderPDF(spec: CardSpec) -> Data? {
        let canvas = spec.style.size.canvasSize
        let pdfSize = spec.style.size.pdfPoints
        let view = CardCanvasView(spec: spec)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3.0

        let data = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: pdfSize)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return nil
        }

        context.beginPDFPage(nil)
        let scale = min(pdfSize.width / max(canvas.width, 1),
                        pdfSize.height / max(canvas.height, 1))
        let drawW = canvas.width * scale
        let drawH = canvas.height * scale
        let dx = (pdfSize.width - drawW) / 2
        let dy = (pdfSize.height - drawH) / 2
        context.translateBy(x: dx, y: dy)
        context.scaleBy(x: scale, y: scale)
        renderer.render { _, draw in
            draw(context)
        }
        context.endPDFPage()
        context.closePDF()

        return data.length > 0 ? (data as Data) : nil
    }

    /// 导出到临时 PNG 文件（供系统分享面板或热敏打印机 App 接收）。
    static func writeTempPNG(spec: CardSpec) throws -> URL {
        guard let image = renderPNG(spec: spec),
              let data = image.pngData() else {
            throw ExportError.renderFailed
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(safeFileName(spec: spec, ext: "png"))
        try data.write(to: url, options: .atomic)
        return url
    }

    /// 导出到临时 PDF 文件（带精确毫米尺寸）。
    static func writeTempPDF(spec: CardSpec) throws -> URL {
        guard let data = renderPDF(spec: spec) else {
            throw ExportError.pdfFailed
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(safeFileName(spec: spec, ext: "pdf"))
        try data.write(to: url, options: .atomic)
        return url
    }

    /// 调起系统 AirPrint 打印面板（直接按毫米物理尺寸打印）。
    static func presentAirPrint(spec: CardSpec) throws {
        guard let pdfData = renderPDF(spec: spec) else { throw ExportError.pdfFailed }
        guard UIPrintInteractionController.canPrint(pdfData) else { throw ExportError.printUnavailable }

        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = spec.style.template == .thermal ? .grayscale : .general
        info.jobName = "\(spec.displayTitle) - 豆卡"
        controller.printInfo = info
        controller.printingItem = pdfData
        controller.present(animated: true)
    }

    private static func safeFileName(spec: CardSpec, ext: String) -> String {
        let base = spec.displayTitle
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = base.isEmpty ? "beancard" : String(base.prefix(24))
        return "\(prefix)-\(spec.style.size.shortLabel).\(ext)"
    }
}

/// 存相册：只请求 `.addOnly` 写入权限，不索取全相册读取权限。
enum PhotoSaver {
    static func save(_ image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw SaverError.denied
        }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAsset(from: image)
        }
    }

    enum SaverError: LocalizedError {
        case denied
        var errorDescription: String? {
            switch self {
            case .denied:
                return "没有相册写入权限。去「设置 → 豆卡 → 照片」里打开「仅添加照片」。"
            }
        }
    }
}
