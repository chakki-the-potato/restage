import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private func screen(_ kind: ScreenKind, _ app: String) -> ScreenDraft {
    ScreenDraft(
        kind: kind, area: CGSize(width: 1512, height: 982), center: CGPoint(x: 756, y: 491),
        items: [.app(app, slot: .full)])
}

private func version(_ screens: [ScreenDraft], at seconds: TimeInterval) -> VersionDraft {
    VersionDraft(editedAt: Date(timeIntervalSince1970: seconds), screens: screens)
}

private let empty = SettingDraft(name: "dev", hotkey: nil, hideOthers: false, versions: [])

@Test func savingANewConfigurationKeepsTheOthers() {
    let desk = version([screen(.laptop, "Cursor"), screen(.horizontal, "Safari")], at: 1)
    let laptop = version([screen(.laptop, "Notion")], at: 2)

    let result = VersionSaving.saving(laptop, into: VersionSaving.saving(desk, into: empty))

    #expect(result.versions == [desk, laptop])
}

@Test func replacingAVersionKeepsTheOthersAndTheirOrder() {
    let desk = version([screen(.laptop, "Cursor"), screen(.horizontal, "Safari")], at: 1)
    let laptop = version([screen(.laptop, "Notion")], at: 2)
    let newDesk = version([screen(.laptop, "Figma"), screen(.horizontal, "Slack")], at: 3)
    let setting = SettingDraft(name: "dev", hotkey: "ctrl+1", hideOthers: true, versions: [desk, laptop])

    let result = VersionSaving.saving(newDesk, into: setting)

    #expect(result.versions == [newDesk, laptop])
    #expect(result.hotkey == "ctrl+1")
    #expect(result.hideOthers)
}

@Test func onlyTheSameConfigurationCountsAsAnExistingVersion() {
    let setting = SettingDraft(
        name: "dev", hotkey: nil, hideOthers: false,
        versions: [version([screen(.laptop, "Cursor"), screen(.horizontal, "Safari")], at: 1)])

    #expect(VersionSaving.hasVersion(
        for: DisplayConfiguration(kinds: [.horizontal, .laptop]), in: setting))
    #expect(!VersionSaving.hasVersion(
        for: DisplayConfiguration(kinds: [.laptop, .vertical]), in: setting))
    #expect(!VersionSaving.hasVersion(for: DisplayConfiguration(kinds: [.laptop]), in: setting))
}

private func screen(_ kind: ScreenKind, _ apps: [String], width: CGFloat, x: CGFloat) -> ScreenDraft {
    ScreenDraft(
        kind: kind, area: CGSize(width: width, height: 1000), center: CGPoint(x: x, y: 500),
        items: apps.map { ItemDraft.app($0, slot: .full) })
}

private func apps(_ version: VersionDraft) -> [[String]] {
    version.screens.map { $0.items.map(\.app) }
}

@Test func anAppNewToTheSettingIsFoundAndRemovedAppsAreListed() {
    let desk = version([screen(.laptop, "Cursor"), screen(.horizontal, "Safari")], at: 1)
    let laptop = version([screen(.laptop, "Notion")], at: 2)
    let setting = SettingDraft(name: "dev", hotkey: nil, hideOthers: false, versions: [desk, laptop])
    let newDesk = version([
        ScreenDraft(
            kind: .laptop, area: CGSize(width: 1512, height: 982), center: CGPoint(x: 756, y: 491),
            items: [.app("cursor", slot: .full), .app("Notion", slot: .q1), .app("Slack", slot: .q2)]),
        screen(.horizontal, "Figma"),
    ], at: 3)

    let changes = VersionSaving.changes(replacing: desk, with: newDesk, in: setting)

    #expect(changes.added == ["Slack", "Figma"])
    #expect(changes.removed == ["Safari"])
}

@Test func addedAppsGoToTheSameKindOfScreenInTheOtherVersions() {
    let office = version([
        screen(.laptop, [], width: 1512, x: 0),
        screen(.horizontal, [], width: 2560, x: 3000),
        screen(.horizontal, [], width: 3008, x: 6000),
        screen(.vertical, [], width: 1080, x: 9000),
    ], at: 1)
    let saved = version([
        screen(.laptop, ["Notes"], width: 1512, x: 0),
        screen(.horizontal, ["Figma"], width: 2560, x: 3000),
        screen(.vertical, ["Slack"], width: 1080, x: 9000),
    ], at: 2)
    let setting = SettingDraft(name: "dev", hotkey: nil, hideOthers: false, versions: [office, saved])

    let result = VersionSaving.propagating(["Notes", "Figma", "Slack"], from: saved, into: setting)

    #expect(apps(result.versions[0]) == [["Notes"], [], ["Figma"], ["Slack"]])
    #expect(result.versions[0].editedAt == office.editedAt)
    #expect(result.versions[1] == saved)
}

@Test func addedAppsWithoutTheirKindOfScreenFollowTheFallbacks() {
    let externalsOnly = version([
        screen(.horizontal, [], width: 2560, x: 0),
        screen(.vertical, [], width: 1080, x: 3000),
    ], at: 1)
    let verticalOnly = version([screen(.vertical, [], width: 1080, x: 0)], at: 2)
    let laptopOnly = version([screen(.laptop, [], width: 1512, x: 0)], at: 3)
    let saved = version([
        screen(.laptop, ["Notes"], width: 1512, x: 0),
        screen(.horizontal, ["Figma"], width: 2560, x: 3000),
    ], at: 4)
    let setting = SettingDraft(
        name: "dev", hotkey: nil, hideOthers: false,
        versions: [externalsOnly, verticalOnly, laptopOnly, saved])

    let result = VersionSaving.propagating(["Notes", "Figma"], from: saved, into: setting)

    #expect(apps(result.versions[0]) == [["Notes", "Figma"], []])
    #expect(apps(result.versions[1]) == [["Notes", "Figma"]])
    #expect(apps(result.versions[2]) == [["Notes", "Figma"]])
}

@Test func removingAnAppEverywhereLeavesTheSavedVersionAndTimesAlone() {
    let desk = version([screen(.laptop, "Cursor"), screen(.horizontal, "Safari")], at: 1)
    let laptop = version([screen(.laptop, "Safari")], at: 2)
    let alone = version([screen(.horizontal, "Notion")], at: 3)
    let setting = SettingDraft(name: "dev", hotkey: nil, hideOthers: false, versions: [desk, laptop, alone])
    let configuration = desk.configuration

    #expect(VersionSaving.sharing(["Safari", "Figma"], outside: configuration, in: setting) == ["Safari"])

    let result = VersionSaving.removing(["safari"], outside: configuration, from: setting)

    #expect(result.versions[0] == desk)
    #expect(apps(result.versions[1]) == [[]])
    #expect(result.versions[1].editedAt == laptop.editedAt)
    #expect(result.versions[2] == alone)
}
