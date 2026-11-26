import Foundation
import UIKit

/// 含照片的完整归档备份格式（标准 JSON，零第三方依赖，可随时通过「文件」或微信转移）。
struct BeanBackupArchive: Codable {
    var format: String = "beancard-archive"
    var version: Int = 3
    var exportedAt: Date = Date()
    var database: BeanDatabase
    /// 文件名 -> JPEG 数据（Codable 自动编码为 base64）。
    var images: [String: Data] = [:]
}

/// 唯一碰磁盘的地方。
///
/// 三条保证：
/// 1. **原子写**：先写临时文件再替换，断电不会留下半个 JSON。
/// 2. **留一份 .bak**：每次覆盖前把旧的挪走，改坏了还能退回去。
/// 3. **读坏了不崩**：解析失败返回空库 + 错误信息，界面提示而不是闪退。
struct StoreFile {
    let directory: URL
    var fileName: String = "beans.json"

    static var `default`: StoreFile {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return StoreFile(directory: base.appendingPathComponent("BeanCard", isDirectory: true))
    }

    var url: URL { directory.appendingPathComponent(fileName) }
    var backupURL: URL { directory.appendingPathComponent(fileName + ".bak") }
    var labelsDirectory: URL { directory.appendingPathComponent("labels", isDirectory: true) }

    private var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return e
    }

    // MARK: - 读

    /// 读主文件；主文件坏了自动退到 .bak；都坏了返回空库。
    func loadOrRecover() -> (database: BeanDatabase, problem: String?) {
        if let data = try? Data(contentsOf: url) {
            do {
                return (try BeanDatabase.decode(from: data), nil)
            } catch {
                if let backup = try? Data(contentsOf: backupURL),
                   let db = try? BeanDatabase.decode(from: backup) {
                    return (db, "主数据文件损坏，已从备份恢复")
                }
                return (BeanDatabase(), "数据文件无法解析，已用空库启动（旧文件保留在磁盘上）")
            }
        }
        if let backup = try? Data(contentsOf: backupURL),
           let db = try? BeanDatabase.decode(from: backup) {
            return (db, "主数据文件丢失，已从备份恢复")
        }
        return (BeanDatabase(), nil)
    }

    // MARK: - 写

    func save(_ db: BeanDatabase) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let data = try encoder.encode(db)
        let tmp = directory.appendingPathComponent("beans.json.tmp")

        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: backupURL)
            try? FileManager.default.moveItem(at: url, to: backupURL)
        }

        do {
            try data.write(to: tmp, options: .atomic)
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }

        do {
            try FileManager.default.moveItem(at: tmp, to: url)
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
    }

    // MARK: - 导入导出（纯 JSON / 含照片完整备份）

    func exportData(_ db: BeanDatabase) throws -> Data {
        try encoder.encode(db)
    }

    /// 导出含照片的完整归档：收集所有生豆与熟豆引用的图片并打包进单个 JSON 文件。
    func exportArchive(_ db: BeanDatabase, includeImages: Bool = true) throws -> Data {
        guard includeImages else { return try exportData(db) }

        var names = Set<String>()
        for g in db.greens {
            if let f = g.labelImageFile, !f.isEmpty { names.insert(f) }
        }
        for r in db.roasted {
            if let f = r.photoFile, !f.isEmpty { names.insert(f) }
        }

        var map: [String: Data] = [:]
        for name in names where isSafeFileName(name) {
            let fileURL = labelsDirectory.appendingPathComponent(name)
            if let bytes = try? Data(contentsOf: fileURL) {
                map[name] = bytes
            }
        }

        let archive = BeanBackupArchive(database: db, images: map)
        let compact = JSONEncoder()
        compact.dateEncodingStrategy = .iso8601
        compact.outputFormatting = [.withoutEscapingSlashes]
        return try compact.encode(archive)
    }

    func importData(_ data: Data) throws -> BeanDatabase {
        try BeanDatabase.decode(from: data)
    }

    /// 导入任意豆卡备份：自动识别「v0.3 含图完整归档」「原生 JSON」「网页版 JSON」。
    func importArchiveOrJSON(_ data: Data) throws -> (database: BeanDatabase, imageCount: Int) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let archive = try? decoder.decode(BeanBackupArchive.self, from: data),
           archive.format == "beancard-archive" {
            var restored = 0
            if !archive.images.isEmpty {
                try? FileManager.default.createDirectory(at: labelsDirectory, withIntermediateDirectories: true)
                for (name, bytes) in archive.images where isSafeFileName(name) {
                    let target = labelsDirectory.appendingPathComponent(name)
                    if (try? bytes.write(to: target, options: .atomic)) != nil {
                        restored += 1
                    }
                }
            }
            return (archive.database.migrated(), restored)
        }

        let db = try BeanDatabase.decode(from: data)
        return (db, 0)
    }

    // MARK: - 照片存储

    /// 保存压缩后的 JPEG 照片，返回相对文件名（换机、改路径不失效）。
    func saveLabelImage(_ data: Data) throws -> String {
        try FileManager.default.createDirectory(at: labelsDirectory, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".jpg"
        try data.write(to: labelsDirectory.appendingPathComponent(name), options: .atomic)
        return name
    }

    /// 把任意 UIImage 归一化方向、限制长边并压缩落盘（约 80–180KB/张，兼顾清晰度与备份体积）。
    func saveImage(_ image: UIImage, maxDimension: CGFloat = 1400, quality: CGFloat = 0.78) throws -> String {
        let prepared = Self.resizeAndNormalize(image, maxDimension: maxDimension)
        guard let jpeg = prepared.jpegData(compressionQuality: quality) else {
            throw StoreError.writeFailed("图片编码失败")
        }
        return try saveLabelImage(jpeg)
    }

    func imageURL(for fileName: String) -> URL {
        labelsDirectory.appendingPathComponent(fileName)
    }

    func loadImage(named fileName: String) -> UIImage? {
        guard isSafeFileName(fileName) else { return nil }
        let fileURL = imageURL(for: fileName)
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return UIImage(data: data)
    }

    func deleteImage(named fileName: String) {
        guard isSafeFileName(fileName) else { return }
        try? FileManager.default.removeItem(at: imageURL(for: fileName))
    }

    private func isSafeFileName(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && !name.contains("\\") && !name.contains("..")
    }

    private static func resizeAndNormalize(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let maxSide = max(size.width, size.height)
        let scale = maxSide > maxDimension ? (maxDimension / maxSide) : 1.0
        let target = CGSize(width: (size.width * scale).rounded(),
                            height: (size.height * scale).rounded())

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
