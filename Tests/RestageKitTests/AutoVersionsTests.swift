import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private func app(_ name: String, frame: RatioFrame? = nil) -> ItemConfig {
    .app(AppItem(
        app: AppID(name), slot: frame == nil ? .full : nil, frame: frame, title: nil, open: nil,
        fullscreen: false))
}

private func screen(
    _ kind: ScreenKind, _ width: CGFloat, _ height: CGFloat, at x: CGFloat, _ items: [ItemConfig]
) -> VersionScreen {
    VersionScreen(
        kind: kind, area: CGSize(width: width, height: height),
        center: CGPoint(x: x, y: -height / 2), items: items)
}

private func manual(_ screens: [VersionScreen], at seconds: TimeInterval = 0) -> LayoutVersion {
    LayoutVersion(
        configuration: DisplayConfiguration(kinds: screens.map(\.kind)),
        editedAt: Date(timeIntervalSince1970: seconds), screens: screens)
}

private func configuration(_ kinds: ScreenKind...) -> DisplayConfiguration {
    DisplayConfiguration(kinds: kinds)
}

private func apps(_ screen: VersionScreen) -> [String] {
    screen.items.map(\.appID.rawValue)
}

private func auto(_ target: DisplayConfiguration, from manual: [LayoutVersion]) -> AutoVersion? {
    AutoVersions.derive(from: manual).first { $0.version.configuration == target }
}

private let office: LayoutVersion = manual([
    screen(.laptop, 1512, 982, at: 756, [app("Cursor")]),
    screen(.horizontal, 3008, 1692, at: 3000, [app("Chrome")]),
    screen(.vertical, 1080, 1920, at: 5000, [app("Slack")]),
])

@Test func anOfficeSaveCoversHomeAndTheLaptopAlone() {
    let derived = AutoVersions.derive(from: [office])
    #expect(Set(derived.map(\.version.configuration)) == [
        configuration(.laptop, .horizontal),
        configuration(.laptop, .vertical),
        configuration(.laptop),
    ])
    #expect(derived.allSatisfy { $0.source == office.configuration })
    #expect(derived.allSatisfy { $0.version.editedAt == office.editedAt })
}

@Test func theLaterScreenOfTheSameKindIsRemovedFirst() throws {
    let source = manual([
        screen(.laptop, 1512, 982, at: 756, [app("Cursor")]),
        screen(.vertical, 1080, 1920, at: 4000, [app("Notion")]),
        screen(.vertical, 1080, 1920, at: 2000, [app("Slack")]),
    ])
    let derived = AutoVersions.derive(from: [source])
    #expect(Set(derived.map(\.version.configuration)) == [
        configuration(.laptop, .vertical), configuration(.laptop),
    ])

    let home = try #require(auto(configuration(.laptop, .vertical), from: [source]))
    #expect(home.version.screens.map(\.kind) == [.laptop, .vertical])
    #expect(home.version.screens[1].center.x == 2000)
    #expect(apps(home.version.screens[1]) == ["Slack", "Notion"])
}

@Test func removedWindowsGoToTheWidestScreenAndStackBehind() throws {
    let kept = RatioFrame(x: 0.1, y: 0.2, width: 0.3, height: 0.4)
    let source = manual([
        screen(.laptop, 1512, 982, at: 756, [app("Cursor")]),
        screen(.horizontal, 1920, 1080, at: 7000, [app("Mail"), app("Music")]),
        screen(.vertical, 1200, 1920, at: 5000, [app("Slack", frame: kept), app("Notion")]),
        screen(.horizontal, 2560, 1440, at: 3000, [app("Chrome")]),
    ])

    let home = try #require(auto(configuration(.laptop, .horizontal), from: [source]))
    #expect(home.version.screens.map(\.kind) == [.laptop, .horizontal])
    #expect(home.version.screens[1].area == CGSize(width: 2560, height: 1440))
    #expect(apps(home.version.screens[0]) == ["Cursor"])
    #expect(apps(home.version.screens[1]) == ["Chrome", "Slack", "Notion", "Mail", "Music"])
    guard case .app(let slack) = home.version.screens[1].items[1] else {
        Issue.record("expected an app item")
        return
    }
    #expect(slack.frame == kept)

    let alone = try #require(auto(configuration(.laptop), from: [source]))
    #expect(apps(alone.version.screens[0]) == [
        "Cursor", "Chrome", "Slack", "Notion", "Mail", "Music",
    ])

    let portrait = try #require(auto(configuration(.laptop, .vertical), from: [source]))
    #expect(apps(portrait.version.screens[1]) == ["Slack", "Notion", "Chrome", "Mail", "Music"])
}

@Test func anAutoVersionNeverReplacesASavedOne() throws {
    let laptop = manual([screen(.laptop, 1512, 982, at: 756, [app("Notion")])], at: -10)
    let derived = AutoVersions.derive(from: [office, laptop])
    #expect(!derived.map(\.version.configuration).contains(configuration(.laptop)))

    let config = WorkspaceConfig(
        workspace: "dev", hotkey: nil, hideOthers: false, versions: [office, laptop])
    let picked = try #require(VersionPicker.pick(from: config, for: configuration(.laptop)))
    #expect(picked.origin == .manual)
    #expect(apps(picked.version.screens[0]) == ["Notion"])
}

@Test func theSourceHasTheFewestScreensThenTheLatestEdit() throws {
    let home = manual([
        screen(.laptop, 1512, 982, at: 756, [app("Notion")]),
        screen(.horizontal, 2560, 1440, at: 3000, [app("Safari")]),
    ], at: -100)
    let fewest = try #require(auto(configuration(.laptop), from: [office, home]))
    #expect(fewest.source == home.configuration)

    let portrait = manual([
        screen(.laptop, 1512, 982, at: 756, [app("Figma")]),
        screen(.vertical, 1080, 1920, at: 3000, [app("Slack")]),
    ], at: 50)
    let latest = try #require(auto(configuration(.laptop), from: [home, portrait]))
    #expect(latest.source == portrait.configuration)
    #expect(apps(latest.version.screens[0]) == ["Figma", "Slack"])
}

@Test func noVersionHasMoreScreensThanTheSavedOne() {
    let home = manual([
        screen(.laptop, 1512, 982, at: 756, [app("Notion")]),
        screen(.horizontal, 2560, 1440, at: 3000, [app("Safari")]),
    ])
    #expect(AutoVersions.derive(from: [home]).map(\.version.configuration) == [
        configuration(.laptop),
    ])

    let closed = manual([
        screen(.horizontal, 2560, 1440, at: 0, [app("Safari")]),
        screen(.vertical, 1080, 1920, at: 3000, [app("Slack")]),
    ])
    #expect(AutoVersions.derive(from: [closed]).isEmpty)
}
