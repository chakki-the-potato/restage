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
