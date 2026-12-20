import CoreGraphics
import Testing

@testable import RestageKit

private let display = DisplayInfo(
    visibleFrame: CGRect(x: 0, y: 70, width: 1440, height: 805), primaryMaxY: 900)

@Test func aWindowWithinThreePercentOfACellSnapsToIt() {
    let position = WindowGeometry.position(
        of: CGRect(x: 10, y: 30, width: 700, height: 790), in: display)
    #expect(position == WindowPosition(slot: .leftHalf, frame: nil))
}

@Test func aWindowBeyondThreePercentKeepsItsRatio() {
    let position = WindowGeometry.position(
        of: CGRect(x: 0, y: 25, width: 780, height: 805), in: display)
    #expect(position == WindowPosition(
        slot: nil, frame: RatioFrame(x: 0, y: 0, width: 0.5417, height: 1)))
}

@Test func cellsArePreferredInTheRuleOrder() {
    #expect(WindowGeometry.cellPriority == [
        .full, .leftHalf, .rightHalf, .topHalf, .bottomHalf,
        .q1, .q2, .q3, .q4, .third1, .third2, .third3,
    ])
    #expect(WindowGeometry.position(of: CGRect(x: 0, y: 25, width: 1440, height: 805), in: display)
        == WindowPosition(slot: .full, frame: nil))
    #expect(WindowGeometry.position(of: CGRect(x: 480, y: 25, width: 480, height: 805), in: display)
        == WindowPosition(slot: .third2, frame: nil))
}

@Test func aCenteredWindowKeepsItsRatioSize() throws {
    let window = CGRect(x: 320, y: 177.5, width: 800, height: 500)
    let position = WindowGeometry.position(of: window, in: display)
    #expect(position.slot == .centered)
    #expect(position.frame?.width == 0.5556)

    let target = try #require(
        WindowGeometry.target(slot: position.slot, frame: position.frame, in: display))
    #expect(target == CGRect(x: 320, y: 177, width: 800, height: 500))
}

@Test func aRatioFrameRoundTrips() {
    let window = CGRect(x: 100, y: 100, width: 900, height: 500)
    let position = WindowGeometry.position(of: window, in: display)
    #expect(position.slot == nil)
    #expect(WindowGeometry.target(slot: nil, frame: position.frame, in: display) == window)
}

@Test func thirdsSplitTheWidthIntoColumns() {
    let frames: [CGRect] = [Slot.third1, .third2, .third3].map {
        SlotGeometry.frame(for: $0, in: display.visibleFrame, primaryMaxY: 900)
    }
    #expect(frames == [
        CGRect(x: 0, y: 25, width: 480, height: 805),
        CGRect(x: 480, y: 25, width: 480, height: 805),
        CGRect(x: 960, y: 25, width: 480, height: 805),
    ])
}

@Test func aWindowAcrossTwoScreensBelongsToTheOneHoldingItsCenter() {
    let screens: [CGRect] = [
        CGRect(x: 0, y: 0, width: 1000, height: 800),
        CGRect(x: 1000, y: 0, width: 1000, height: 800),
    ]
    #expect(WindowGeometry.screenIndex(
        containing: CGRect(x: 900, y: 100, width: 400, height: 300), in: screens) == 1)
    #expect(WindowGeometry.screenIndex(
        containing: CGRect(x: 600, y: 100, width: 400, height: 300), in: screens) == 0)
}

@Test func aCenterOnTheBorderGoesLeftOrUp() {
    let sideBySide: [CGRect] = [
        CGRect(x: 1000, y: 0, width: 1000, height: 800),
        CGRect(x: 0, y: 0, width: 1000, height: 800),
    ]
    #expect(WindowGeometry.screenIndex(
        containing: CGRect(x: 800, y: 100, width: 400, height: 300), in: sideBySide) == 1)

    let stacked: [CGRect] = [
        CGRect(x: 0, y: 0, width: 1000, height: 800),
        CGRect(x: 0, y: -800, width: 1000, height: 800),
    ]
    #expect(WindowGeometry.screenIndex(
        containing: CGRect(x: 100, y: -150, width: 400, height: 300), in: stacked) == 1)
}

@Test func tenPointsCountsAsInPlace() {
    let target = CGRect(x: 100, y: 100, width: 800, height: 600)
    #expect(WindowGeometry.isInPlace(CGRect(x: 110, y: 90, width: 810, height: 590), target))
    #expect(!WindowGeometry.isInPlace(CGRect(x: 111, y: 100, width: 800, height: 600), target))
}

@Test func anOversizedWindowIsKeptInsideTheScreen() {
    let bounds = CGRect(x: 0, y: 25, width: 1440, height: 805)
    #expect(WindowGeometry.keepingInside(CGRect(x: 1300, y: 100, width: 400, height: 300), bounds: bounds)
        == CGRect(x: 1040, y: 100, width: 400, height: 300))
    #expect(WindowGeometry.keepingInside(CGRect(x: 200, y: 0, width: 1600, height: 900), bounds: bounds)
        == CGRect(x: 0, y: 25, width: 1600, height: 900))
}
