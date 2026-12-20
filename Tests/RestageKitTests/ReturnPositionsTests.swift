import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private let leftAt = Date(timeIntervalSince1970: 1_800_000_000)
private let edited = Date(timeIntervalSince1970: 1_700_000_000)

private func screen(_ kind: ScreenKind, x: CGFloat, width: CGFloat = 1000, height: CGFloat = 800) -> ActiveScreen {
    let frame = CGRect(x: x, y: 0, width: width, height: height)
    return ActiveScreen(
        kind: kind, display: DisplayInfo(visibleFrame: frame, primaryMaxY: height), frame: frame)
}

private let laptop = screen(.laptop, x: 0)
private let window = CGRect(x: 100, y: 80, width: 400, height: 320)

private func departure(
    screens: [ActiveScreen] = [laptop], frames: [Int: CGRect] = [7: window], owner: String = "dev",
    versionEditedAt: Date? = edited
) -> Departure {
    Departure(
        snapshot: PositionSnapshot(screens: screens, frames: frames), leftAt: leftAt, owner: owner,
        versionEditedAt: versionEditedAt)
}

@Test func leavePositionsComeBackOnTheSameScreen() {
    let snapshot = PositionSnapshot(screens: [laptop], frames: [7: window])

    #expect(snapshot.configuration == DisplayConfiguration(kinds: [.laptop]))
    #expect(snapshot.targets(on: [laptop]) == [7: window])
}

@Test func leavePositionsKeepTheirRatioOnALargerScreen() {
    let snapshot = PositionSnapshot(screens: [laptop], frames: [7: window])
    let larger = screen(.laptop, x: 0, width: 2000, height: 1600)

    #expect(snapshot.targets(on: [larger]) == [7: CGRect(x: 200, y: 160, width: 800, height: 640)])
}

@Test func windowsOffEveryScreenHaveNoLeavePosition() {
    let snapshot = PositionSnapshot(
        screens: [laptop], frames: [7: window, 8: CGRect(x: 5000, y: 5000, width: 100, height: 100)])

    #expect(snapshot.targets(on: [laptop]).keys.sorted() == [7])
}

@Test func returningWithinTwelveHoursFindsTheLeavePositions() {
    var returns = ReturnPositions()
    returns.leave(departure())
    let laptopOnly = DisplayConfiguration(kinds: [.laptop])

    let inTime = returns.departure(
        returningTo: laptopOnly, at: leftAt.addingTimeInterval(12 * 3600), owner: "dev",
        versionEditedAt: edited)
    let tooLate = returns.departure(
        returningTo: laptopOnly, at: leftAt.addingTimeInterval(12 * 3600 + 1), owner: "dev",
        versionEditedAt: edited)

    #expect(inTime != nil)
    #expect(tooLate == nil)
}

@Test func aChangedVersionOrOwnerUsesTheVersionPositions() {
    var returns = ReturnPositions()
    returns.leave(departure())
    let laptopOnly = DisplayConfiguration(kinds: [.laptop])
    let soon: Date = leftAt.addingTimeInterval(60)

    let editedSince = returns.departure(
        returningTo: laptopOnly, at: soon, owner: "dev", versionEditedAt: soon)
    let otherOwner = returns.departure(
        returningTo: laptopOnly, at: soon, owner: "work", versionEditedAt: edited)
    returns.forgetAll()
    let forgotten = returns.departure(
        returningTo: laptopOnly, at: soon, owner: "dev", versionEditedAt: edited)

    #expect(editedSince == nil)
    #expect(otherOwner == nil)
    #expect(forgotten == nil)
}

@Test func aDifferentScreenCountInOneOrientationMatchesByColumns() {
    let big = screen(.horizontal, x: 1000, width: 2560, height: 1440)
    let small = screen(.horizontal, x: 3560, width: 1920, height: 1080)
    let windowOnSmall = CGRect(x: 3560, y: 0, width: 960, height: 1080)
    let snapshot = PositionSnapshot(screens: [laptop, big, small], frames: [9: windowOnSmall])

    let leftScreen = screen(.horizontal, x: 1000, width: 1920, height: 1080)
    let targets = snapshot.targets(on: [laptop, leftScreen])

    #expect(targets == [:])

    let twoEqual = [
        laptop, screen(.horizontal, x: 1000, width: 1920, height: 1080),
        screen(.horizontal, x: 2920, width: 2560, height: 1440),
        screen(.horizontal, x: 5480, width: 1920, height: 1080),
    ]
    #expect(snapshot.targets(on: twoEqual)[9] == CGRect(x: 2920, y: 0, width: 1280, height: 1440))
}
