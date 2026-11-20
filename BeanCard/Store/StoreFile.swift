import Foundation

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

        // 旧文件先挪成 .bak（有旧文件才挪）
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

    // MARK: - 导入导出

    /// 导出成一句话就能发给朋友的 JSON（和网页版格式兼容）。
    func exportData(_ db: BeanDatabase) throws -> Data {
        try encoder.encode(db)
    }

    /// 从文件导入：先解码，再整体替换。
    func importData(_ data: Data) throws -> BeanDatabase {
        try BeanDatabase.decode(from: data)
    }

    /// 标签照片存这里，返回文件名（只存相对名，换机不炸）。
    func saveLabelImage(_ data: Data) throws -> String {
        try FileManager.default.createDirectory(at: labelsDirectory, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".jpg"
        try data.write(to: labelsDirectory.appendingPathComponent(name), options: .atomic)
        return name
    }
}
