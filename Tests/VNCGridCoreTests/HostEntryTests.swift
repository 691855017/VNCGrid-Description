import XCTest
@testable import VNCGridCore

final class HostEntryTests: XCTestCase {

    func testParseHostOnly() {
        let entry = HostEntry.parse(line: "192.168.1.10")
        XCTAssertNotNil(entry)
        XCTAssertEqual(entry?.host, "192.168.1.10")
        XCTAssertEqual(entry?.port, 5900)
    }

    func testParseHostWithPort() {
        let entry = HostEntry.parse(line: "10.0.0.5:5901")
        XCTAssertEqual(entry?.host, "10.0.0.5")
        XCTAssertEqual(entry?.port, 5901)
    }

    func testParseNameAndHost() {
        let entry = HostEntry.parse(line: "MacBook, 192.168.1.20:5900")
        XCTAssertEqual(entry?.name, "MacBook")
        XCTAssertEqual(entry?.host, "192.168.1.20")
    }

    func testParseNameHostPort() {
        let entry = HostEntry.parse(line: "开发机, 10.0.0.8, 5902")
        XCTAssertEqual(entry?.name, "开发机")
        XCTAssertEqual(entry?.host, "10.0.0.8")
        XCTAssertEqual(entry?.port, 5902)
    }

    func testIgnoresCommentsAndBlankLines() {
        let entries = HostEntry.parse(text: """
        # 这是注释

        192.168.1.1
        192.168.1.2
        """)
        XCTAssertEqual(entries.count, 2)
    }

    func testDeduplicatesByEndpoint() {
        let entries = HostEntry.parse(text: """
        192.168.1.1
        192.168.1.1:5900
        host-a:5900, 192.168.1.1
        """)
        XCTAssertEqual(entries.count, 1)
    }
}
