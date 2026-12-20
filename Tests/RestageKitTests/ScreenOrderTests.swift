import CoreGraphics
import Testing

@testable import RestageKit

private func shape(_ width: CGFloat, _ height: CGFloat, at x: CGFloat, _ y: CGFloat) -> ScreenShape {
    ScreenShape(area: CGSize(width: width, height: height), center: CGPoint(x: x, y: y))
}

@Test func areaGroupsStartFromTheLargestScreen() {
    let screens: [ScreenShape] = [
        shape(970, 1000, at: 0, 0),
        shape(1000, 1000, at: 2000, 0),
        shape(985, 1000, at: 1000, 0),
    ]
    #expect(ScreenOrder.groups(screens) == [[2, 1], [0]])
}

@Test func screensWithinTwoPercentShareAGroup() {
    let screens: [ScreenShape] = [
        shape(2560, 1440, at: 4000, 0),
        shape(2540, 1440, at: 0, 0),
        shape(1920, 1080, at: 2000, 0),
    ]
    #expect(ScreenOrder.groups(screens) == [[1, 0], [2]])
}

@Test func columnsGoLeftToRightThenTopToBottom() {
    let screens: [ScreenShape] = [
        shape(1000, 800, at: 0, 0),
        shape(1000, 800, at: 400, -900),
        shape(1000, 800, at: 1500, -400),
    ]
    #expect(ScreenOrder.columns(screens) == [1, 0, 2])
}

@Test func theNarrowerScreenDecidesTheColumn() {
    let screens: [ScreenShape] = [
        shape(1000, 800, at: 0, 0),
        shape(600, 800, at: 400, -900),
    ]
    #expect(ScreenOrder.columns(screens) == [0, 1])
}
