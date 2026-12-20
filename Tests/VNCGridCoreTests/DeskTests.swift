import XCTest
@testable import VNCGridCore

final class DeskTests: XCTestCase {

    func testDeskDefaults() {
        let desk = Desk(name: "机房A")
        XCTAssertEqual(desk.name, "机房A")
        XCTAssertEqual(desk.spacePolicy, .activeSpace)
        XCTAssertEqual(desk.arrangeMode, .autoGrid)
        XCTAssertTrue(desk.hosts.isEmpty)
    }

    func testUniqueHostsDedupesByEndpoint() {
        let desk = Desk(name: "测试", hosts: [
            HostEntry(host: "192.168.1.1", port: 5900),
            HostEntry(host: "192.168.1.1", port: 5900, password: "p"),
            HostEntry(host: "192.168.1.2", port: 5901)
        ])
        XCTAssertEqual(desk.uniqueHosts.count, 2)
    }

    func testDeskCodableRoundTrip() throws {
        let desk = Desk(
            name: "机房B",
            hosts: [HostEntry(host: "10.0.0.5", port: 5901, username: "admin", password: "pass")],
            arrangeMode: .horizontal,
            spacing: 20,
            targetAspect: 1.78,
            spacePolicy: .allSpaces
        )
        let data = try JSONEncoder().encode(desk)
        let decoded = try JSONDecoder().decode(Desk.self, from: data)
        XCTAssertEqual(decoded.name, "机房B")
        XCTAssertEqual(decoded.hosts.first?.username, "admin")
        XCTAssertEqual(decoded.hosts.first?.password, "pass")
        XCTAssertEqual(decoded.arrangeMode, .horizontal)
        XCTAssertEqual(decoded.spacing, 20)
        XCTAssertEqual(decoded.spacePolicy, .allSpaces)
    }

    func testDeskDecodesLegacyJSONWithoutSpacePolicy() throws {
        let json = """
        {"id":"00000000-0000-0000-0000-000000000001","name":"旧桌面","hosts":[],"arrangeMode":"自动网格","spacing":12,"targetAspect":1.6}
        """
        let decoded = try JSONDecoder().decode(Desk.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.name, "旧桌面")
        XCTAssertEqual(decoded.spacePolicy, .activeSpace)
    }
}
