import SwiftUI
import WebKit

/// 卡片渲染器：一个 WebView 只干一件事——把 SVG 画出来。
///
/// 为什么不全用 SwiftUI 画：三套模板的排版（折行均衡、标点避头尾、字号自适应）
/// 是调了很久的，重写一遍等于把那些坑再踩一遍。这里只把「画」这一步交给 WebKit，
/// 整个 App 其余部分都是真原生。
@Observable
final class CardRenderer {
    let web: WKWebView
    /// 最近一次渲染出的 SVG，导出时要用。
    private(set) var lastSVG: String = ""
    private(set) var isReady = false

    private var loaded = false
    private var pendingCompletion: ((Result<String, Error>) -> Void)?

    init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.suppressesIncrementalRendering = false
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: 600, height: 800), configuration: config)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.isUserInteractionEnabled = false
        // 双击放大、双指缩放都关掉（这里只是画布）
        web.scrollView.pinchGestureRecognizer?.isEnabled = false
    }

    /// 首次使用时加载本地 bundle 里的 card.html。
    func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let dir = Bundle.main.url(forResource: "card", withExtension: nil),
              FileManager.default.fileExists(atPath: dir.appendingPathComponent("card.html").path) else {
            isReady = false
            return
        }
        web.loadFileURL(dir.appendingPathComponent("card.html"),
                        allowingReadAccessTo: dir)
        // loadFileURL 是异步的，先给一个轮询：ready 出现就算加载完
        pollReady()
    }

    private func pollReady(attempt: Int = 0) {
        guard attempt < 40 else { isReady = false; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.web.evaluateJavaScript("!!(window.__bean && window.__bean.buildSVG)") { value, _ in
                if (value as? Bool) == true {
                    self.isReady = true
                } else {
                    self.pollReady(attempt: attempt + 1)
                }
            }
        }
    }

    /// 渲染一张卡，返回 SVG。
    @discardableResult
    func render(_ request: CardRequest) async throws -> String {
        loadIfNeeded()
        // 等 web 就绪（最多 2 秒）
        for _ in 0..<40 where !isReady {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        guard isReady else { throw RenderError.notReady }

        let js = request.svgJavaScript()
        let result = try await web.evaluateJavaScript(js)
        guard let svg = result as? String, !svg.isEmpty else { throw RenderError.empty }
        lastSVG = svg
        return svg
    }

    /// 把当前画面截成图。`scale` = 2 时输出 1200×1600。
    func snapshot(size: CardSize, scale: CGFloat = 2) async throws -> UIImage {
        let base = size.pixels
        web.frame = CGRect(origin: .zero, size: base)

        let config = WKSnapshotConfiguration()
        config.snapshotWidth = NSNumber(value: Double(base.width * scale))

        return try await withCheckedThrowingContinuation { cont in
            web.takeSnapshot(with: config) { image, error in
                if let image {
                    cont.resume(returning: image)
                } else {
                    cont.resume(throwing: error ?? RenderError.snapshotFailed)
                }
            }
        }
    }

    enum RenderError: LocalizedError {
        case notReady
        case empty
        case snapshotFailed

        var errorDescription: String? {
            switch self {
            case .notReady: return "卡片渲染器没加载起来（card.js 缺失或加载失败）"
            case .empty: return "渲染出来的卡片是空的"
            case .snapshotFailed: return "截图失败"
            }
        }
    }
}

/// SwiftUI 里包一层 WKWebView。尺寸由外部给定（卡片比例）。
struct CardWebView: UIViewRepresentable {
    let renderer: CardRenderer

    func makeUIView(context: Context) -> WKWebView {
        renderer.loadIfNeeded()
        return renderer.web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
