import XCTest
@testable import VNCGridCore

final class CredentialsTests: XCTestCase {

    func testParseIPPortUserPassword() {
        let e = HostEntry.parseWithCredentials(line: "192.168.1.10:5901, admin, pass123")
        XCTAssertEqual(e?.host, "192.168.1.10")
        XCTAssertEqual(e?.port, 5901)
        XCTAssertEqual(e?.username, "admin")
        XCTAssertEqual(e?.password, "pass123")
    }

    func testParseIPPortUserPasswordName() {
        let e = HostEntry.parseWithCredentials(line: "10.0.0.5:5900, root, secret, 开发机")
        XCTAssertEqual(e?.username, "root")
        XCTAssertEqual(e?.password, "secret")
        XCTAssertEqual(e?.name, "开发机")
    }

    func testParseIPPortAsSeparateColumn() {
        let e = HostEntry.parseWithCredentials(line: "10.0.0.6, 5902, admin, pwd, 测试机")
        XCTAssertEqual(e?.host, "10.0.0.6")
        XCTAssertEqual(e?.port, 5902)
        XCTAssertEqual(e?.username, "admin")
        XCTAssertEqual(e?.password, "pwd")
        XCTAssertEqual(e?.name, "测试机")
    }

    func testParseCredentialsPlainHostStillWorks() {
        let e = HostEntry.parseWithCredentials(line: "192.168.1.1")
        XCTAssertEqual(e?.host, "192.168.1.1")
        XCTAssertEqual(e?.port, 5900)
        XCTAssertEqual(e?.username, "")
        XCTAssertEqual(e?.password, "")
    }

    func testParseCredentialsBatchDedupes() {
        let entries = HostEntry.parseWithCredentials(text: """
        # 注释
        192.168.1.1, admin, pass, 一号
        192.168.1.1:5900, admin, pass, 重复
        192.168.1.2:5901, root, pwd, 二号
        """)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].name, "一号")
        XCTAssertEqual(entries[1].password, "pwd")
    }

    func testLegacyParseAPIStillWorks() {
        let e = HostEntry.parse(line: "MacBook, 192.168.1.20:5900")
        XCTAssertEqual(e?.name, "MacBook")
        XCTAssertEqual(e?.host, "192.168.1.20")
    }

    func testLegacyJSONDecodesWithEmptyCredentials() throws {
        let json = """
        {"id":"00000000-0000-0000-0000-000000000001","name":"旧机","host":"1.2.3.4","port":5900,"enabled":true}
        """
        let e = try JSONDecoder().decode(HostEntry.self, from: Data(json.utf8))
        XCTAssertEqual(e.username, "")
        XCTAssertEqual(e.password, "")
        XCTAssertEqual(e.host, "1.2.3.4")
    }
}
