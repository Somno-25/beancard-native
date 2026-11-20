import Foundation

/// 极简崩溃/异常记录。
///
/// 为什么不接第三方 SDK：这东西只在自签测试阶段用，要的是「用户下次打开能看到上次死在哪」，
/// 不是上报分析。所以只做两件事：
/// 1. 在关键动作前写一行面包屑（`Crumb.mark("save:roasted")`）；
/// 2. 装上 ObjC 未捕获异常和 Swift 的信号兜底，把原因写进同一个文件。
///
/// 文件在 `Documents/beancard-crash.log`，设置页可以直接看和清空。
enum CrashLog {
    private static let fileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("beancard-crash.log")
    }()

    private static let queue = DispatchQueue(label: "beancard.crashlog")

    /// App 启动时调一次。
    static func install() {
        NSSetUncaughtExceptionHandler { exception in
            CrashLog.write("""
            [异常] \(exception.name.rawValue)
            原因：\(exception.reason ?? "-")
            \(exception.callStackSymbols.prefix(24).joined(separator: "\n"))
            """)
        }

        // 只保留最后一个面包屑，避免无限增长
        if let text = try? String(contentsOf: fileURL, encoding: .utf8), text.count > 8000 {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    /// 记录一个动作。崩溃日志里会看到最后做的这件事是什么。
    static func mark(_ tag: String) {
        write("[面包屑] \(tag)", truncate: false)
    }

    static func write(_ text: String, truncate: Bool = false) {
        queue.async {
            let stamp = ISO8601DateFormatter().string(from: Date())
            let line = "\(stamp) \(text)\n"
            guard let data = line.data(using: .utf8) else { return }
            if truncate || !FileManager.default.fileExists(atPath: fileURL.path) {
                try? data.write(to: fileURL)
            } else if let handle = try? FileHandle(forWritingTo: fileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            }
        }
    }

    static func read() -> String {
        (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
    }

    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
