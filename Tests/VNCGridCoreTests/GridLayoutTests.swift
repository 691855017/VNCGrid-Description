import XCTest
@testable import VNCGridCore

final class GridLayoutTests: XCTestCase {

    let layout = GridLayout()
    let area = LayoutRect(x: 0, y: 0, width: 1920, height: 1080)

    func testEmptyCountReturnsNoFrames() {
        XCTAssertTrue(layout.frames(for: 0, in: area).isEmpty)
    }

    func testFrameCountMatchesWindowCount() {
        for count in 1...20 {
            let frames = layout.frames(for: count, in: area)
            XCTAssertEqual(frames.count, count, "count=\(count)")
        }
    }

    func testSingleWindowFillsArea() {
        let frame = layout.frames(for: 1, in: area)[0]
        XCTAssertEqual(frame.width, 1920, accuracy: 0.001)
        XCTAssertEqual(frame.height, 1080, accuracy: 0.001)
    }

    func testFramesStayInsideAreaAndDoNotOverlap() {
        let count = 7
        let frames = layout.frames(for: count, in: area, mode: .autoGrid, spacing: 12)
        for frame in frames {
            XCTAssertGreaterThanOrEqual(frame.x, -0.001)
            XCTAssertGreaterThanOrEqual(frame.y, -0.001)
            XCTAssertLessThanOrEqual(frame.x + frame.width, area.width + 0.001)
            XCTAssertLessThanOrEqual(frame.y + frame.height, area.height + 0.001)
        }
        for i in 0..<frames.count {
            for j in (i + 1)..<frames.count {
                XCTAssertFalse(overlap(frames[i], frames[j]), "\(i) overlaps \(j)")
            }
        }
    }

    func testGridDimensionsAreReasonable() {
        let (rows, columns) = layout.gridDimensions(count: 6, area: area, targetAspect: 1.6)
        XCTAssertEqual(rows * columns, 6)
        XCTAssertGreaterThanOrEqual(rows, 1)
        XCTAssertGreaterThanOrEqual(columns, 1)
    }

    func testHorizontalStripHasSameY() {
        let frames = layout.frames(for: 4, in: area, mode: .horizontal, spacing: 10)
        XCTAssertEqual(frames.count, 4)
        let firstY = frames[0].y
        XCTAssertTrue(frames.allSatisfy { abs($0.y - firstY) < 0.001 })
    }

    func testVerticalStripHasSameX() {
        let frames = layout.frames(for: 4, in: area, mode: .vertical, spacing: 10)
        let firstX = frames[0].x
        XCTAssertTrue(frames.allSatisfy { abs($0.x - firstX) < 0.001 })
    }

    // MARK: - 辅助

    private func overlap(_ a: LayoutRect, _ b: LayoutRect) -> Bool {
        let eps = 0.01
        let overlapX = min(a.x + a.width, b.x + b.width) - max(a.x, b.x)
        let overlapY = min(a.y + a.height, b.y + b.height) - max(a.y, b.y)
        return overlapX > eps && overlapY > eps
    }
}
