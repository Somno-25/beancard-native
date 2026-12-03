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
}
