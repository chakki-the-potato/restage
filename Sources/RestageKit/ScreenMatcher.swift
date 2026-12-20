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
        pairs(
            saved: saved.map { ($0.kind, ScreenShape(area: $0.area, center: $0.center)) },
            current: current.map(shape(of:)))
    }

    public static func pairs(saved: [ActiveScreen], current: [ActiveScreen]) -> [ScreenPair] {
        pairs(saved: saved.map(shape(of:)), current: current.map(shape(of:)))
    }

    public static func pairs(saved: [ScreenDraft], current: [ScreenDraft]) -> [ScreenPair] {
        pairs(
            saved: saved.map { ($0.kind, ScreenShape(area: $0.area, center: $0.center)) },
            current: current.map { ($0.kind, ScreenShape(area: $0.area, center: $0.center)) })
    }

    private static func shape(of screen: ActiveScreen) -> (kind: ScreenKind, shape: ScreenShape) {
        let frame: CGRect = screen.frame
        return (screen.kind, ScreenShape(area: frame.size, center: CGPoint(x: frame.midX, y: frame.midY)))
    }

    private static func pairs(
        saved: [(kind: ScreenKind, shape: ScreenShape)],
        current: [(kind: ScreenKind, shape: ScreenShape)]
    ) -> [ScreenPair] {
        ScreenKind.allCases.flatMap { kind -> [ScreenPair] in
            let savedIndices: [Int] = saved.indices.filter { saved[$0].kind == kind }
            let currentIndices: [Int] = current.indices.filter { current[$0].kind == kind }
            let (savedOrder, currentOrder) = orders(
                saved: savedIndices.map { saved[$0].shape },
                current: currentIndices.map { current[$0].shape })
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
