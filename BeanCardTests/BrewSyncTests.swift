import XCTest
@testable import BeanCard

final class BrewSyncTests: XCTestCase {
    private func snapshot(_ rows: [[String: Any]]) throws -> BrewSnapshot {
        try BrewSnapshot(data: JSONSerialization.data(withJSONObject: ["data": ["coffeeBeans": rows]]))
    }

    func testRefreshRenameArchiveAndRestore() throws {
        var db = BeanDatabase()
        var green = ["id": "g", "name": "A", "beanState": "green", "remaining": "75"]
        let roasted = ["id": "r", "name": "A", "sourceGreenBeanId": "g"]
        func apply(_ rows: [[String: Any]]) throws {
            _ = try snapshot(rows).applying(to: &db, sourceKey: "test", etag: nil, links: [:]) { _ in nil }
        }
        try apply([roasted, green])
        let id = try XCTUnwrap(db.greens.first?.id)
        XCTAssertEqual(db.roasted.first?.greenID, id)
        db.greens[0].notes = "本机"
        green["name"] = "B"
        try apply([green, roasted])
        XCTAssertEqual(db.greens.first?.name, "B")
        XCTAssertEqual(db.roasted.first?.greenName, "B")
        XCTAssertEqual(db.greens.first?.notes, "本机")
        XCTAssertEqual(db.greenRemaining(id), 75)
        try apply([roasted])
        XCTAssertEqual(db.brewRecord(id)?.archived, true)
        try apply([roasted, green])
        XCTAssertEqual(db.greens.map(\.id), [id])
        XCTAssertEqual(db.brewRecord(id)?.archived, false)
    }

    func testDuplicateMissingAndEmpty() throws {
        let item = ["id": "g", "name": "豆"]
        XCTAssertThrowsError(try snapshot([item, item]))
        XCTAssertThrowsError(try snapshot([["name": "豆"]]))
        XCTAssertTrue(try snapshot([]).rows.isEmpty)
        XCTAssertThrowsError(try BrewSnapshot(data: Data("{}".utf8)))
    }

    func testPrefixAndEncodedFolder() throws {
        let config = BrewConnection(address: "https://example.com/dav/", folder: "/my%20beans/豆库/")
        XCTAssertEqual(try config.fileURL().path, "/dav/my beans/豆库/brew-guide-data.json")
        XCTAssertThrowsError(try BrewConnection(address: "http://example.com").fileURL())
    }

    func testNetworkResponsesAndValidators() async throws {
        let config = BrewConnection(address: "https://server.example/dav", folder: "豆")
        for code in [200, 304, 401, 403, 404, 302, 500] {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try Data(#"{"data":{"coffeeBeans":[]}}"#.utf8).write(to: file)
            do {
                let result = try await BrewFetch.read(config, etag: "old") { request in
                    XCTAssertEqual(request.httpMethod, "GET")
                    XCTAssertEqual(request.value(forHTTPHeaderField: "If-None-Match"), "old")
                    XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Basic Og==")
                    let response = HTTPURLResponse(url: try config.fileURL(), statusCode: code,
                                                   httpVersion: nil, headerFields: ["ETag": "new"])!
                    return (file, response)
                }
                XCTAssertTrue([200, 304].contains(code))
                XCTAssertEqual(result.etag, code == 304 ? "old" : "new")
                XCTAssertEqual(result.snapshot == nil, code == 304)
            } catch { XCTAssertTrue([401, 403, 404, 302, 500].contains(code)) }
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        }
    }
}
