import Foundation

/// 与框架无关的矩形，原点约定为左下角（与 AppKit NSRect 一致）。
public struct LayoutRect: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// 自动排列模式。
public enum ArrangeMode: String, Codable, CaseIterable, Sendable {
    case autoGrid = "自动网格"
    case horizontal = "水平平铺"
    case vertical = "垂直平铺"
    case cascade = "层叠"
}

/// 最后一行/列不满时的对齐方式。
public enum PartialAlignment: String, Sendable {
    case leading = "左对齐"
    case center = "居中"
}

/// 纯函数式窗口网格布局器：输入窗口数量与屏幕区域，输出每个窗口的 frame。
/// 不包含任何 AppKit/UIKit 依赖，可直接单元测试。
public struct GridLayout: Sendable {

    public init() {}

    /// 主入口：根据窗口数量与排列模式计算所有 frame（顺序与传入的窗口顺序一致）。
    ///
    /// - parameters:
    ///   - count: 窗口数量
    ///   - area: 可用区域（左下角原点）
    ///   - mode: 排列模式
    ///   - spacing: 窗口间距（pt）
    ///   - targetAspect: 单个监控窗口的目标宽高比（width / height）
    ///   - partial: 不满行时的对齐方式
    public func frames(
        for count: Int,
        in area: LayoutRect,
        mode: ArrangeMode = .autoGrid,
        spacing: Double = 12,
        targetAspect: Double = 16.0 / 10.0,
        partial: PartialAlignment = .center
    ) -> [LayoutRect] {
        guard count > 0, area.width > 0, area.height > 0 else { return [] }

        switch mode {
        case .autoGrid:
            return gridFrames(count: count, area: area, spacing: spacing,
                              targetAspect: targetAspect, partial: partial)
        case .horizontal:
            return stripFrames(count: count, area: area, spacing: spacing, axis: .horizontal)
        case .vertical:
            return stripFrames(count: count, area: area, spacing: spacing, axis: .vertical)
        case .cascade:
            return cascadeFrames(count: count, area: area, spacing: spacing)
        }
    }

    /// 计算最优网格行列数。选取使单元格宽高比最接近 targetAspect 的方案。
    public func gridDimensions(
        count: Int,
        area: LayoutRect,
        targetAspect: Double = 16.0 / 10.0
    ) -> (rows: Int, columns: Int) {
        guard count > 0 else { return (0, 0) }
        let containerAspect = area.width / area.height
        var best: (rows: Int, columns: Int, error: Double) = (1, count, .infinity)

        for columns in 1...count {
            let rows = (count + columns - 1) / columns // ceil
            let cellAspect = containerAspect * Double(rows) / Double(columns)
            // 用对数距离衡量宽高比偏差，比对绝对差值更稳定
            let error = abs(log(cellAspect / targetAspect))
            if error < best.error {
                best = (rows, columns, error)
            }
        }
        return (best.rows, best.columns)
    }

    // MARK: - 私有实现

    private func gridFrames(
        count: Int,
        area: LayoutRect,
        spacing: Double,
        targetAspect: Double,
        partial: PartialAlignment
    ) -> [LayoutRect] {
        let (rows, columns) = gridDimensions(count: count, area: area, targetAspect: targetAspect)

        let totalGapX = spacing * Double(columns - 1)
        let totalGapY = spacing * Double(rows - 1)
        let cellWidth = max(1, (area.width - totalGapX) / Double(columns))
        let cellHeight = max(1, (area.height - totalGapY) / Double(rows))

        var result: [LayoutRect] = []
        result.reserveCapacity(count)

        for index in 0..<count {
            let row = index / columns      // 0 = 顶行
            let column = index % columns
            let rowCount = min(columns, count - row * columns) // 该行实际窗口数

            var x: Double
            if partial == .center {
                let rowWidth = Double(rowCount) * cellWidth + spacing * Double(rowCount - 1)
                x = area.x + (area.width - rowWidth) / 2.0 + Double(column) * (cellWidth + spacing)
            } else {
                x = area.x + Double(column) * (cellWidth + spacing)
            }
            // macOS 坐标：y 从顶部往下递减。row 0 位于最上方。
            let y = area.y + area.height - Double(row + 1) * cellHeight - Double(row) * spacing
            result.append(LayoutRect(x: x, y: y, width: cellWidth, height: cellHeight))
        }
        return result
    }

    private enum StripAxis { case horizontal, vertical }

    private func stripFrames(
        count: Int,
        area: LayoutRect,
        spacing: Double,
        axis: StripAxis
    ) -> [LayoutRect] {
        var result: [LayoutRect] = []
        result.reserveCapacity(count)
        let totalGap = spacing * Double(count - 1)

        switch axis {
        case .horizontal:
            let w = max(1, (area.width - totalGap) / Double(count))
            for i in 0..<count {
                result.append(LayoutRect(
                    x: area.x + Double(i) * (w + spacing),
                    y: area.y,
                    width: w,
                    height: area.height
                ))
            }
        case .vertical:
            let h = max(1, (area.height - totalGap) / Double(count))
            for i in 0..<count {
                result.append(LayoutRect(
                    x: area.x,
                    // 索引 0 在最上方
                    y: area.y + area.height - Double(i + 1) * h - Double(i) * spacing,
                    width: area.width,
                    height: h
                ))
            }
        }
        return result
    }

    private func cascadeFrames(count: Int, area: LayoutRect, spacing: Double) -> [LayoutRect] {
        var result: [LayoutRect] = []
        result.reserveCapacity(count)
        let baseWidth = area.width * 0.7
        let baseHeight = area.height * 0.7
        let step = max(spacing, 24)
        for i in 0..<count {
            result.append(LayoutRect(
                x: area.x + Double(i) * step,
                y: area.y + area.height - baseHeight - Double(i) * step,
                width: baseWidth,
                height: baseHeight
            ))
        }
        return result
    }
}
