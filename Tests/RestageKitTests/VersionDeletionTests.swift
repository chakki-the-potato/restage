import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private func app(_ name: String) -> ItemConfig {
    .app(AppItem(
        app: AppID(name), slot: .full, frame: nil, title: nil, open: nil, fullscreen: false))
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

private func configuration(_ kinds: ScreenKind...) -> DisplayConfiguration {
    DisplayConfiguration(kinds: kinds)
}

private let office: LayoutVersion = version([
    screen(.laptop, 1512, 982, at: 756, ["Cursor"]),
    screen(.horizontal, 2560, 1440, at: 3000, ["Chrome"]),
    screen(.vertical, 1080, 1920, at: 5000, ["Slack"]),
], at: 1)

private let home: LayoutVersion = version([
    screen(.laptop, 1512, 982, at: 756, ["Notion"]),
    screen(.horizontal, 2560, 1440, at: 3000, ["Safari"]),
], at: 2)

@Test func deletingASmallerVersionNamesWhatIsRebuiltFromAnotherSource() throws {
    let facts = try #require(VersionDeletion.facts(
        deleting: home.configuration, in: setting(office, home)))

    #expect(facts.replacement == .auto(source: office.configuration))
    #expect(facts.rebuilt == [
        RebuiltVersion(configuration: configuration(.laptop), source: office.configuration),
        RebuiltVersion(
            configuration: configuration(.horizontal), source: configuration(.laptop, .horizontal)),
    ])
    #expect(facts.vanished.isEmpty)
    #expect(!facts.isLastVersion)
}

@Test func deletingTheLargestVersionNamesWhatVanishes() throws {
    let facts = try #require(VersionDeletion.facts(
        deleting: office.configuration, in: setting(office, home)))

    #expect(facts.replacement == .empty)
    #expect(facts.rebuilt.isEmpty)
    #expect(facts.vanished == [
        configuration(.laptop, .vertical),
        configuration(.horizontal, .vertical),
        configuration(.vertical),
    ])
}

@Test func deletingALidClosedVersionFallsBackToTheTemporaryOne() throws {
    let closed: LayoutVersion = version(
        [screen(.horizontal, 2560, 1440, at: 3000, ["Safari"])], at: 3)
    let facts = try #require(VersionDeletion.facts(
        deleting: closed.configuration, in: setting(home, closed)))

    #expect(facts.replacement == .lidClosed(source: home.configuration))
    #expect(facts.rebuilt.isEmpty)
    #expect(facts.vanished.isEmpty)
}

@Test func onlyManualVersionsHaveDeletionFacts() {
    #expect(VersionDeletion.facts(
        deleting: configuration(.laptop, .horizontal), in: setting(office)) == nil)
    #expect(VersionDeletion.facts(deleting: office.configuration, in: setting(office))?
        .isLastVersion == true)
}

@Test func deletingAVersionThatABiggerOneCoversLeavesTheAutoVersion() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("restage-delete-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let path: String = directory.appendingPathComponent("dev.yaml").path
    try ConfigWriter.yaml(for: DraftFromConfig.setting(from: setting(office, home)))
        .write(toFile: path, atomically: true, encoding: .utf8)

    let registry = WorkspaceRegistry(directory: directory.path)
    let before = try ConfigLoader.load(path: try registry.resolve("dev"))
    let after: SettingDraft = VersionDeletion.removing(
        home.configuration, from: DraftFromConfig.setting(from: before))
    try ConfigWriter.yaml(for: after).write(toFile: path, atomically: true, encoding: .utf8)

    let reloaded = try ConfigLoader.load(path: try registry.resolve("dev"))
    #expect(reloaded.versions.map(\.configuration) == [office.configuration])
    let picked = try #require(VersionPicker.pick(from: reloaded, for: home.configuration))
    #expect(picked.origin == .auto(source: office.configuration))
    #expect(picked.version.screens.map { $0.items.map(\.appID.rawValue) }
        == [["Cursor"], ["Chrome", "Slack"]])
}
