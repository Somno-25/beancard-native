import Foundation
import CryptoKit
import Observation

struct BrewConnection: Codable, Equatable {
    var address = ""
    var folder = "brew-guide-data"
    var username = ""
    var password = ""

    func fileURL() throws -> URL {
        guard let base = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              base.scheme?.lowercased() == "https", base.host?.isEmpty == false,
              base.user == nil, base.password == nil, base.query == nil, base.fragment == nil,
              var url = base.url else { throw BrewIssue("请输入 HTTPS 服务器地址，账号密码请单独填写。") }
        for part in folder.split(separator: "/") {
            let value = String(part).removingPercentEncoding ?? String(part)
            guard value != ".", value != "..", !value.contains("/") else { throw BrewIssue("远程目录格式无效。") }
            url.appendPathComponent(value)
        }
        return url.appendingPathComponent("brew-guide-data.json")
    }

    func sourceKey() throws -> String {
        let url = try fileURL()
        return Data(SHA256.hash(data: Data((url.absoluteString + "\n" + username).utf8))).base64EncodedString()
    }
}

private final class BrewTransfer: NSObject, URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if max(totalBytesWritten, totalBytesExpectedToWrite) > Int64(BrewSnapshot.limit) { downloadTask.cancel() }
    }
}

struct BrewFetch {
    let snapshot: BrewSnapshot?
    let etag: String?

    private static func download(_ request: URLRequest) async throws -> (URL, URLResponse) {
        let settings = URLSessionConfiguration.ephemeral
        settings.urlCredentialStorage = nil
        settings.urlCache = nil
        let session = URLSession(configuration: settings)
        defer { session.finishTasksAndInvalidate() }
        return try await session.download(for: request, delegate: BrewTransfer())
    }

    static func read(_ config: BrewConnection, etag: String?,
                     transfer: (URLRequest) async throws -> (URL, URLResponse) = download) async throws -> Self {
        var request = URLRequest(url: try config.fileURL())
        request.timeoutInterval = 45
        let auth = Data("\(config.username):\(config.password)".utf8).base64EncodedString()
        request.setValue("Basic \(auth)", forHTTPHeaderField: "Authorization")
        request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        let (file, response) = try await transfer(request)
        defer { try? FileManager.default.removeItem(at: file) }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        switch http.statusCode {
        case 304 where etag != nil: return Self(snapshot: nil, etag: etag)
        case 401, 403: throw BrewIssue("访问被拒绝，请检查账号、应用密码及读取权限。")
        case 404: throw BrewIssue("未找到快照，请核对远程目录，并在 Brew Guide 上传一次。")
        case 200: break
        default: throw BrewIssue("读取失败（HTTP \(http.statusCode)），请核对最终服务器地址。")
        }
        guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= BrewSnapshot.limit else {
            throw BrewIssue("快照超过 64 MB。")
        }
        return Self(snapshot: try BrewSnapshot(data: Data(contentsOf: file, options: .mappedIfSafe)),
                    etag: http.value(forHTTPHeaderField: "ETag"))
    }
}

@Observable @MainActor final class BrewSyncController {
    static let account = "brew-guide-webdav.connection"
    var saved: BrewConnection?
    var busy = false
    var message = ""
    var pending: BrewFetch?
    var pendingConfig: BrewConnection?
    var autoRefresh: Bool {
        didSet { UserDefaults.standard.set(autoRefresh, forKey: "brewDAV.auto") }
    }

    init() {
        autoRefresh = UserDefaults.standard.bool(forKey: "brewDAV.auto")
        if let string = KeychainSecret.load(account: Self.account) {
            saved = try? JSONDecoder().decode(BrewConnection.self, from: Data(string.utf8))
        }
    }

    func refresh(_ config: BrewConnection, store: BeanStore, automatic: Bool = false) async {
        guard !busy, pending == nil else { return }
        busy = true
        defer { busy = false }
        do {
            let key = try config.sourceKey()
            let previous = store.database.brewSources[key]
            let needsPreview = saved != config || previous == nil
            let fetch = try await BrewFetch.read(config, etag: needsPreview ? nil : previous?.etag)
            if let snapshot = fetch.snapshot, needsPreview || (snapshot.rows.isEmpty && previous?.records.values.contains(where: { !$0.archived }) == true) {
                if automatic { message = "来源已变化，请打开同步设置并手动确认。"; return }
                pending = fetch
                pendingConfig = config
                message = "请核对豆库并确认导入。"
            } else {
                message = try store.applyBrew(fetch, key: key, links: [:])
            }
        } catch { message = error.localizedDescription }
    }

    func confirm(store: BeanStore, links: [String: UUID]) {
        guard let fetch = pending, let config = pendingConfig else { return }
        do {
            message = try store.applyBrew(fetch, key: config.sourceKey(), links: links)
            let json = try JSONEncoder().encode(config)
            let value = String(decoding: json, as: UTF8.self)
            KeychainSecret.save(value, account: Self.account)
            if KeychainSecret.load(account: Self.account) == value { saved = config }
            else { message += " · 钥匙串保存失败，请重新连接。" }
            cancel()
        } catch { message = error.localizedDescription }
    }

    func cancel() { pending = nil; pendingConfig = nil }
    func disconnect() {
        cancel()
        saved = nil
        autoRefresh = false
        KeychainSecret.delete(account: Self.account)
        message = "已断开，豆卡保留在本机。"
    }
}
