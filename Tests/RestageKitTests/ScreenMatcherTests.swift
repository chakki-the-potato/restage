import CoreGraphics
import Testing

@testable import RestageKit

private func saved(_ kind: ScreenKind, _ width: CGFloat, _ height: CGFloat, at x: CGFloat) -> VersionScreen {
    VersionScreen(
        kind: kind, area: CGSize(width: width, height: height),
        center: CGPoint(x: x, y: -height / 2), items: [])
}

private func current(_ kind: ScreenKind, _ width: CGFloat, _ height: CGFloat, at x: CGFloat) -> ActiveScreen {
    let frame = CGRect(x: x - width / 2, y: -height, width: width, height: height)
    return ActiveScreen(
        kind: kind,
        display: DisplayInfo(visibleFrame: CGRect(x: frame.minX, y: 0, width: width, height: height),
                             primaryMaxY: 0),
        frame: frame)
}

@Test func theSameGroupShapePairsByScreenOrder() {
    let pairs = ScreenMatcher.pairs(
        saved: [
            saved(.laptop, 1512, 982, at: 0),
            saved(.horizontal, 2560, 1440, at: 2000),
            saved(.horizontal, 1920, 1080, at: 5000),
        ],
        current: [
            current(.horizontal, 1920, 1080, at: -2000),
            current(.laptop, 1512, 982, at: 0),
            current(.horizontal, 2560, 1440, at: 3000),
        ])
    #expect(pairs == [
        ScreenPair(saved: 0, current: 1),
        ScreenPair(saved: 1, current: 2),
        ScreenPair(saved: 2, current: 0),
    ])
}

@Test func aDifferentGroupShapeFallsBackToColumns() {
    let pairs = ScreenMatcher.pairs(
        saved: [
            saved(.horizontal, 2560, 1440, at: 5000),
            saved(.horizontal, 2560, 1440, at: 2000),
        ],
        current: [
            current(.horizontal, 2560, 1440, at: 5000),
            current(.horizontal, 1920, 1080, at: 2000),
        ])
    #expect(pairs == [
        ScreenPair(saved: 1, current: 1),
        ScreenPair(saved: 0, current: 0),
    ])
}

@Test func orientationsArePairedSeparately() {
    let pairs = ScreenMatcher.pairs(
        saved: [saved(.vertical, 1080, 1920, at: 0), saved(.horizontal, 2560, 1440, at: 3000)],
        current: [current(.horizontal, 1920, 1080, at: 0), current(.vertical, 1080, 1920, at: 3000)])
    #expect(pairs == [ScreenPair(saved: 1, current: 0), ScreenPair(saved: 0, current: 1)])
}
