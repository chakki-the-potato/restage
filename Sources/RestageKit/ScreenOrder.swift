import CoreGraphics

public struct ScreenShape: Sendable, Equatable {
    public let area: CGSize
    public let center: CGPoint

    public init(area: CGSize, center: CGPoint) {
        self.area = area
        self.center = center
    }

    var size: CGFloat { area.width * area.height }
}

public enum ScreenOrder {
    public static let sameAreaTolerance: CGFloat = 0.02

    public static func groups(_ screens: [ScreenShape]) -> [[Int]] {
        var remaining: [Int] = screens.indices.sorted { screens[$0].size > screens[$1].size }
        var groups: [[Int]] = []
        while let first = remaining.first {
            let largest: CGFloat = screens[first].size
            let members: [Int] = remaining.filter { index in
                largest - screens[index].size <= largest * sameAreaTolerance
            }
            remaining.removeAll { members.contains($0) }
            groups.append(columns(members, in: screens))
        }
        return groups
    }

    public static func columns(_ screens: [ScreenShape]) -> [Int] {
        columns(Array(screens.indices), in: screens)
    }

    private static func columns(_ indices: [Int], in screens: [ScreenShape]) -> [Int] {
        let byX: [Int] = indices.sorted { screens[$0].center.x < screens[$1].center.x }
        var columns: [[Int]] = []
        for index in byX {
            if let first = columns.last?.first, sharesColumn(screens[index], screens[first]) {
                columns[columns.count - 1].append(index)
            } else {
                columns.append([index])
            }
        }
        return columns.flatMap { column in
            column.sorted { screens[$0].center.y < screens[$1].center.y }
        }
    }

    private static func sharesColumn(_ screen: ScreenShape, _ first: ScreenShape) -> Bool {
        abs(screen.center.x - first.center.x) < min(screen.area.width, first.area.width) / 2
    }
}
