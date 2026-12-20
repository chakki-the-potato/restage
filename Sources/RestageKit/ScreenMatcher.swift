import CoreGraphics

public struct ScreenPair: Sendable, Equatable {
    public let saved: Int
    public let current: Int

    public init(saved: Int, current: Int) {
        self.saved = saved
        self.current = current
    }
}

public enum ScreenMatcher {
    public static func pairs(saved: [VersionScreen], current: [ActiveScreen]) -> [ScreenPair] {
        ScreenKind.allCases.flatMap { kind -> [ScreenPair] in
            let savedIndices: [Int] = saved.indices.filter { saved[$0].kind == kind }
            let currentIndices: [Int] = current.indices.filter { current[$0].kind == kind }
            let (savedOrder, currentOrder) = orders(
                saved: savedIndices.map { ScreenShape(area: saved[$0].area, center: saved[$0].center) },
                current: currentIndices.map { index in
                    let frame: CGRect = current[index].frame
                    return ScreenShape(area: frame.size, center: CGPoint(x: frame.midX, y: frame.midY))
                })
            return zip(savedOrder, currentOrder).map { savedPosition, currentPosition in
                ScreenPair(saved: savedIndices[savedPosition], current: currentIndices[currentPosition])
            }
        }
    }

    private static func orders(
        saved: [ScreenShape], current: [ScreenShape]
    ) -> (saved: [Int], current: [Int]) {
        let savedGroups: [[Int]] = ScreenOrder.groups(saved)
        let currentGroups: [[Int]] = ScreenOrder.groups(current)
        guard savedGroups.map(\.count) == currentGroups.map(\.count) else {
            return (ScreenOrder.columns(saved), ScreenOrder.columns(current))
        }
        return (savedGroups.flatMap { $0 }, currentGroups.flatMap { $0 })
    }
}
