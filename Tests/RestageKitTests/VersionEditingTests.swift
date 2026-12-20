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

private func version(_ screens: [VersionScreen], at seconds: TimeInterval) -> LayoutVersion {
    LayoutVersion(
        configuration: DisplayConfiguration(kinds: screens.map(\.kind)),
        editedAt: Date(timeIntervalSince1970: seconds), screens: screens)
}

private func setting(_ versions: LayoutVersion...) -> WorkspaceConfig {
    WorkspaceConfig(workspace: "dev", hotkey: nil, hideOthers: false, versions: versions)
}

private func reloaded(_ draft: SettingDraft) throws -> WorkspaceConfig {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("restage-edit-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let path: String = directory.appendingPathComponent("dev.yaml").path
    try ConfigWriter.yaml(for: draft).write(toFile: path, atomically: true, encoding: .utf8)
    return try ConfigLoader.load(path: path)
}

private func apps(_ picked: PickedVersion?) -> [[String]] {
    picked?.version.screens.map { $0.items.map(\.appID.rawValue) } ?? []
}

private let laptopAndLandscape = DisplayConfiguration(kinds: [.laptop, .horizontal])
private let landscapeOnly = DisplayConfiguration(kinds: [.horizontal])

private let office: LayoutVersion = version([
    screen(.laptop, 1512, 982, at: 756, ["Cursor"]),
    screen(.horizontal, 2560, 1440, at: 3000, ["Chrome"]),
    screen(.vertical, 1080, 1920, at: 5000, ["Slack"]),
], at: 1)

@Test func editingAnAutoVersionSavesItAsManual() throws {
    let config = setting(office)
    let picked = try #require(VersionPicker.pick(from: config, for: laptopAndLandscape))
    #expect(picked.origin == .auto(source: office.configuration))

    var screens: [ScreenDraft] = DraftFromConfig.draft(from: config, version: picked.version).screens
    let slack: ItemDraft = screens[1].items.removeLast()
    screens[0].items.append(slack)

    let edit = VersionEditing.applying(
        screens, editing: picked.origin, into: DraftFromConfig.setting(from: config),
        at: Date(timeIntervalSince1970: 5))
    #expect(edit.sharedRemovals.isEmpty)

    let saved = try reloaded(edit.setting)
    let edited = try #require(VersionPicker.pick(from: saved, for: laptopAndLandscape))
    #expect(edited.origin == .manual)
    #expect(edited.version.editedAt == Date(timeIntervalSince1970: 5))
    #expect(apps(edited) == [["Cursor", "Slack"], ["Chrome"]])
    #expect(apps(VersionPicker.pick(from: saved, for: office.configuration))
        == [["Cursor"], ["Chrome"], ["Slack"]])
}

@Test func editingTheLidClosedVersionCreatesItsManualVersionAndKeepsTheSource() throws {
    let home: LayoutVersion = version([
        screen(.laptop, 1512, 982, at: 756, ["Cursor"]),
        screen(.horizontal, 2560, 1440, at: 3000, ["Chrome"]),
    ], at: 1)
    let config = setting(home)
    let picked = try #require(VersionPicker.pick(from: config, for: landscapeOnly))
    #expect(picked.origin == .lidClosed(source: home.configuration))

    var screens: [ScreenDraft] = DraftFromConfig.draft(from: config, version: picked.version).screens
    screens[0].items.removeAll { $0.app == "Cursor" }

    let edit = VersionEditing.applying(
        screens, editing: picked.origin, into: DraftFromConfig.setting(from: config),
        at: Date(timeIntervalSince1970: 5))
    #expect(edit.sharedRemovals.isEmpty)

    let saved = try reloaded(edit.setting)
    #expect(saved.versions.map(\.configuration) == [laptopAndLandscape, landscapeOnly])
    let closed = try #require(VersionPicker.pick(from: saved, for: landscapeOnly))
    #expect(closed.origin == .manual)
    #expect(apps(closed) == [["Chrome"]])
    let source = try #require(VersionPicker.pick(from: saved, for: laptopAndLandscape))
    #expect(source.version == home)
}

@Test func removingAnAppFromAManualVersionReportsItsOtherVersions() throws {
    let laptop: LayoutVersion = version([screen(.laptop, 1512, 982, at: 756, ["Cursor"])], at: 2)
    let config = setting(office, laptop)
    let picked = try #require(VersionPicker.pick(from: config, for: office.configuration))

    var screens: [ScreenDraft] = DraftFromConfig.draft(from: config, version: picked.version).screens
    screens[0].items.removeAll()

    let edit = VersionEditing.applying(
        screens, editing: picked.origin, into: DraftFromConfig.setting(from: config),
        at: Date(timeIntervalSince1970: 5))
    #expect(edit.sharedRemovals == ["Cursor"])
}
