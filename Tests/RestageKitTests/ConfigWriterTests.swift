import Foundation
import Testing
@testable import RestageKit

private let editedAt: Date = Date(timeIntervalSince1970: 1_800_000_000)

private func screen(_ kind: ScreenKind = .laptop, _ items: [ItemDraft]) -> ScreenDraft {
    ScreenDraft(
        kind: kind, area: CGSize(width: 1512, height: 982), center: CGPoint(x: 756, y: 491),
        items: items)
}

private func yaml(_ draft: WorkspaceDraft) -> String {
    ConfigWriter.yaml(for: SettingDraft(
        name: draft.name, hotkey: draft.hotkey, hideOthers: draft.hideOthers,
        versions: [VersionDraft(editedAt: editedAt, screens: draft.screens)]))
}

private func roundTrip(_ draft: WorkspaceDraft) throws -> WorkspaceConfig {
    try ConfigLoader.validated(WorkspaceConfig.decode(yaml: yaml(draft)))
}

private func items(_ config: WorkspaceConfig, screen index: Int = 0) -> [ItemConfig] {
    config.versions[0].screens[index].items
}

@Test func writtenConfigParsesBack() throws {
    let draft = WorkspaceDraft(
        name: "dev", hotkey: "ctrl+alt+cmd+1",
        screens: [
            screen(.laptop, [
                    .app("Safari", slot: .leftHalf),
                    .app("Notion", slot: .rightHalf),
                ]),
            screen(.horizontal, [.app("iTerm", slot: .full)]),
        ])

    let config = try roundTrip(draft)
    #expect(config.workspace == "dev")
    #expect(config.hotkey == "ctrl+alt+cmd+1")
    #expect(config.versions.count == 1)
    #expect(config.versions[0].configuration == DisplayConfiguration(kinds: [.laptop, .horizontal]))
    #expect(config.versions[0].screens.map(\.kind) == [.laptop, .horizontal])
    #expect(items(config, screen: 0).count == 2)
    #expect(items(config, screen: 0)[0].appID == AppID("Safari"))
}

@Test func browserItemKeepsTabOrder() throws {
    let tabs = ["https://example.com", "https://example.org", "https://example.net"]
    let draft = WorkspaceDraft(
        name: "web",
        screens: [
            screen(.laptop, [.browser("Google Chrome", slot: .rightHalf, tabs: tabs)]),
        ])

    let config = try roundTrip(draft)
    guard case .browser(let item) = items(config, screen: 0)[0] else {
        Issue.record("not a browser item")
        return
    }
    #expect(item.app == AppID("Google Chrome"))
    #expect(item.slot == .rightHalf)
    #expect(item.tabs == tabs)
}

@Test func browserWithoutSlotStaysWithoutSlot() throws {
    let draft = WorkspaceDraft(
        name: "web",
        screens: [
            screen(.laptop, [.browser("Safari", slot: nil, tabs: ["https://example.com"])]),
        ])

    let config = try roundTrip(draft)
    guard case .browser(let item) = items(config, screen: 0)[0] else {
        Issue.record("not a browser item")
        return
    }
    #expect(item.slot == nil)
}

@Test func titleSelectorSurvivesRoundTrip() throws {
    let draft = WorkspaceDraft(
        name: "dev",
        screens: [
            screen(.laptop, [.app("Safari", slot: .leftHalf, title: "시작 페이지")]),
        ])

    let config = try roundTrip(draft)
    guard case .app(let item) = items(config, screen: 0)[0] else {
        Issue.record("not an app item")
        return
    }
    #expect(item.title == "시작 페이지")
}

@Test func specialCharactersInNamesAreQuoted() throws {
    let draft = WorkspaceDraft(
        name: "odd",
        screens: [
            screen(.laptop, [.app("Weird: App, Name", slot: .full, title: "a{b}c")]),
        ])

    let config = try roundTrip(draft)
    guard case .app(let item) = items(config, screen: 0)[0] else {
        Issue.record("not an app item")
        return
    }
    #expect(item.app == AppID("Weird: App, Name"))
    #expect(item.title == "a{b}c")
}

@Test func reservedWordsAndNumbersAreQuoted() {
    #expect(ConfigWriter.scalar("no") == "\"no\"")
    #expect(ConfigWriter.scalar("true") == "\"true\"")
    #expect(ConfigWriter.scalar("2048") == "\"2048\"")
    #expect(ConfigWriter.scalar("Safari") == "Safari")
    #expect(ConfigWriter.scalar("Google Chrome") == "Google Chrome")
}

@Test func hotkeyIsOmittedWhenAbsent() {
    let draft = WorkspaceDraft(
        name: "dev",
        screens: [screen(.laptop, [.app("Safari", slot: .full)])])
    #expect(!yaml(draft).contains("hotkey"))
}

@Test func writesFormatConfigurationAndScreenGeometry() throws {
    let draft = WorkspaceDraft(
        name: "w",
        screens: [
            screen(.laptop, []),
            ScreenDraft(
                kind: .vertical, area: CGSize(width: 1080, height: 1920),
                center: CGPoint(x: 4304, y: -470), items: [.app("Notion", slot: .leftHalf)]),
        ])
    let text = yaml(draft)
    #expect(text.hasPrefix("format: 2\n"))
    #expect(text.contains("configuration: L+V"))
    #expect(text.contains("area: [1080, 1920]"))
    #expect(text.contains("center: [4304, -470]"))
    #expect(text.contains("items: []"))

    let version = try roundTrip(draft).versions[0]
    #expect(version.editedAt == editedAt)
    #expect(version.screens[0].items.isEmpty)
    #expect(version.screens[1].area == CGSize(width: 1080, height: 1920))
    #expect(version.screens[1].center == CGPoint(x: 4304, y: -470))
}

@Test func frameAndProfileSurviveRoundTrip() throws {
    var app = ItemDraft.app("iTerm", slot: .full)
    app.frame = RatioFrame(x: 0.5, y: 0, width: 0.5, height: 0.62)
    var browser = ItemDraft.browser("Google Chrome", slot: .centered, tabs: ["https://example.com"])
    browser.profile = "Default"
    let parsed = items(try roundTrip(WorkspaceDraft(name: "w", screens: [screen(.laptop, [app, browser])])))
    guard case .app(let parsedApp) = parsed[0], case .browser(let parsedBrowser) = parsed[1] else {
        Issue.record("unexpected item kinds")
        return
    }
    #expect(parsedApp.frame == app.frame)
    #expect(parsedBrowser.profile == "Default")
    #expect(parsedBrowser.slot == .centered)
}

@Test func aBrowserWithoutAddressesStaysABrowser() throws {
    let draft = WorkspaceDraft(
        name: "w",
        screens: [
            screen(.laptop, [.browser("Safari", slot: .leftHalf, tabs: [])]),
        ])
    let config = try roundTrip(draft)
    guard case .browser(let browser) = items(config, screen: 0)[0] else {
        Issue.record("not a browser")
        return
    }
    #expect(browser.tabs.isEmpty)
    #expect(browser.slot == .leftHalf)
}

@Test func hideOthersIsWrittenOnlyWhenItIsOn() throws {
    let screens = [screen(.laptop, [.app("Safari", slot: .full)])]

    let off = yaml(WorkspaceDraft(name: "dev", screens: screens))
    #expect(!off.contains("hideOthers"))
    #expect(try roundTrip(WorkspaceDraft(name: "dev", screens: screens)).hideOthers == false)

    let on = WorkspaceDraft(name: "dev", hideOthers: true, screens: screens)
    #expect(yaml(on).contains("\nhideOthers: true\n"))
    #expect(try roundTrip(on).hideOthers)
}

@Test func aFullScreenBrowserSurvivesTheRoundTrip() throws {
    let draft = WorkspaceDraft(
        name: "web",
        screens: [
            screen(.laptop, [
                    .browser("Safari", slot: .leftHalf, tabs: ["https://example.com"],
                             fullscreen: true),
                    .browser("Google Chrome", slot: .rightHalf, tabs: []),
                ]),
        ])

    #expect(yaml(draft).contains("            fullscreen: true"))

    let parsed = items(try roundTrip(draft))
    guard case .browser(let safari) = parsed[0], case .browser(let chrome) = parsed[1] else {
        Issue.record("not a browser item")
        return
    }
    #expect(safari.fullscreen)
    #expect(!chrome.fullscreen)
}

@Test func openFolderSurvivesRoundTrip() throws {
    var item = ItemDraft.app("Cursor", slot: .full, fullscreen: true)
    item.open = "~/Desktop/project one"
    let draft = WorkspaceDraft(
        name: "dev",
        screens: [screen(.laptop, [item])])

    let config = try roundTrip(draft)
    guard case .app(let parsed) = items(config, screen: 0)[0] else {
        Issue.record("not an app item")
        return
    }
    #expect(parsed.open == "~/Desktop/project one")
    #expect(parsed.windowTitleHint == "project one")
}
