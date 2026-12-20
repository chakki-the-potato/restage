import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private func app(_ name: String) -> ItemConfig {
    .app(AppItem(
        app: AppID(name), slot: .leftHalf, frame: nil, title: nil, open: nil, fullscreen: false))
}

private func screen(
    _ kind: ScreenKind, _ width: CGFloat, _ height: CGFloat, at x: CGFloat, _ names: [String]
) -> VersionScreen {
    VersionScreen(
        kind: kind, area: CGSize(width: width, height: height),
        center: CGPoint(x: x, y: -height / 2), items: names.map(app))
}

private func version(_ screens: [VersionScreen]) -> LayoutVersion {
    LayoutVersion(
        configuration: DisplayConfiguration(kinds: screens.map(\.kind)),
        editedAt: Date(timeIntervalSince1970: 0), screens: screens)
}

private func setting(_ versions: LayoutVersion...) -> WorkspaceConfig {
    WorkspaceConfig(workspace: "dev", hotkey: nil, hideOthers: false, versions: versions)
}

private func apps(_ screen: VersionScreen) -> [String] {
    screen.items.map(\.appID.rawValue)
}

private let laptopAlone: LayoutVersion = version([screen(.laptop, 1512, 982, at: 756, ["Cursor"])])
private let horizontalOnly = DisplayConfiguration(kinds: [.horizontal])
private let verticalOnly = DisplayConfiguration(kinds: [.vertical])

@Test func closingTheLidAtTheOfficeMovesLaptopWindowsToTheWidestLandscape() throws {
    let office = version([
        screen(.laptop, 1512, 982, at: 756, ["Cursor", "iTerm"]),
        screen(.horizontal, 1920, 1080, at: 7000, ["Mail"]),
        screen(.vertical, 1080, 1920, at: 5000, ["Slack"]),
        screen(.horizontal, 3008, 1692, at: 3000, ["Chrome"]),
    ])
    let target = DisplayConfiguration(kinds: [.horizontal, .horizontal, .vertical])
    let closed = try #require(LidClosedVersion.build(for: target, from: [office]))

    #expect(closed.source == office.configuration)
    #expect(closed.version.configuration == target)
    #expect(closed.version.screens.map(\.kind) == [.horizontal, .vertical, .horizontal])
    #expect(apps(closed.version.screens[0]) == ["Mail"])
    #expect(apps(closed.version.screens[1]) == ["Slack"])
    #expect(apps(closed.version.screens[2]) == ["Chrome", "Cursor", "iTerm"])
}

@Test func withoutALandscapeLaptopWindowsGoToTheWidestPortrait() throws {
    let portrait = version([
        screen(.laptop, 1512, 982, at: 756, ["Cursor"]),
        screen(.vertical, 1080, 1920, at: 3000, ["Slack"]),
    ])
    let closed = try #require(LidClosedVersion.build(for: verticalOnly, from: [portrait]))
    #expect(apps(closed.version.screens[0]) == ["Slack", "Cursor"])
}

@Test func aSingleLandscapeUsesTheLaptopVersion() throws {
    let closed = try #require(LidClosedVersion.build(for: horizontalOnly, from: [laptopAlone]))
    #expect(closed.source == laptopAlone.configuration)
    #expect(closed.version.screens.map(\.kind) == [.horizontal])
    #expect(closed.version.screens[0].items == laptopAlone.screens[0].items)
}

@Test func aSinglePortraitWithOnlyTheLaptopVersionHasNone() {
    #expect(LidClosedVersion.build(for: verticalOnly, from: [laptopAlone]) == nil)
    #expect(VersionPicker.pick(from: setting(laptopAlone), for: verticalOnly) == nil)
}

@Test func aConfigurationWithTheLaptopHasNoLidClosedVersion() {
    let target = DisplayConfiguration(kinds: [.laptop, .horizontal])
    #expect(LidClosedVersion.build(for: target, from: [laptopAlone]) == nil)
}

@Test func aSavedLidClosedVersionWins() throws {
    let saved = version([screen(.horizontal, 2560, 1440, at: 0, ["Figma"])])
    let picked = try #require(VersionPicker.pick(
        from: setting(laptopAlone, saved), for: horizontalOnly))
    #expect(picked.origin == .manual)
    #expect(apps(picked.version.screens[0]) == ["Figma"])
}

@Test func autoVersionsFeedTheLidClosedVersion() throws {
    let office = version([
        screen(.laptop, 1512, 982, at: 756, ["Cursor"]),
        screen(.horizontal, 3008, 1692, at: 3000, ["Chrome"]),
        screen(.vertical, 1080, 1920, at: 5000, ["Slack"]),
    ])
    let home = try #require(VersionPicker.pick(from: setting(office), for: horizontalOnly))
    #expect(home.origin == .lidClosed(source: DisplayConfiguration(kinds: [.laptop, .horizontal])))
    #expect(apps(home.version.screens[0]) == ["Chrome", "Slack", "Cursor"])

    let portrait = version([
        screen(.laptop, 1512, 982, at: 756, ["Cursor"]),
        screen(.vertical, 1080, 1920, at: 3000, ["Slack"]),
    ])
    let fromAutoLaptop = try #require(VersionPicker.pick(
        from: setting(portrait), for: horizontalOnly))
    #expect(fromAutoLaptop.origin == .lidClosed(source: DisplayConfiguration(kinds: [.laptop])))
    #expect(apps(fromAutoLaptop.version.screens[0]) == ["Cursor", "Slack"])
}
