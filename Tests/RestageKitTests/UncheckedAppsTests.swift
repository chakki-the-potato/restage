import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private func screen(_ kind: ScreenKind, _ apps: [String]) -> ScreenDraft {
    ScreenDraft(
        kind: kind, area: CGSize(width: 1512, height: 982), center: CGPoint(x: 756, y: 491),
        items: apps.map { ItemDraft.app($0, slot: .full) })
}

private func row(_ app: String, checked: Bool) -> ChecklistRow {
    ChecklistRow(
        screen: 0, item: .app(app, slot: .full), state: .open, isInVersion: false,
        isChecked: checked, tabs: [])
}

@Test func propagationSkipsAppsAVersionLeftUnchecked() {
    let laptop = VersionDraft(
        editedAt: Date(timeIntervalSince1970: 1), screens: [screen(.laptop, ["Cursor"])],
        uncheckedApps: ["Slack"])
    let saved = VersionDraft(
        editedAt: Date(timeIntervalSince1970: 2),
        screens: [screen(.laptop, ["Cursor", "Slack", "Notes"]), screen(.horizontal, [])])
    let setting = SettingDraft(name: "dev", hotkey: nil, hideOthers: false, versions: [laptop, saved])

    let result = VersionSaving.propagating(["Slack", "Notes"], from: saved, into: setting)

    #expect(result.versions[0].screens[0].items.map(\.app) == ["Cursor", "Notes"])
    #expect(result.versions[0].uncheckedApps == ["Slack"])
}

@Test func aDraftNamesTheAppsWhoseWindowsAreAllUnchecked() {
    let rows: [ChecklistRow] = [
        row("Slack", checked: false), row("Cursor", checked: true),
        row("Cursor", checked: false), row("Notes", checked: false), row("Slack", checked: false),
    ]
    let captured = WorkspaceDraft(name: "dev", screens: [screen(.laptop, [])])

    let draft = SaveChecklist.draft(from: rows, of: captured)

    #expect(draft.uncheckedApps == ["Slack", "Notes"])
    #expect(draft.screens[0].items.map(\.app) == ["Cursor"])
}

@Test func uncheckedAppsRoundTripThroughTheConfig() throws {
    let version = VersionDraft(
        editedAt: Date(timeIntervalSince1970: 1_800_000_000),
        screens: [screen(.laptop, ["Cursor"])], uncheckedApps: ["Slack", "Visual Studio Code"])
    let setting = SettingDraft(name: "dev", hotkey: nil, hideOthers: false, versions: [version])

    let config = try WorkspaceConfig.decode(yaml: ConfigWriter.yaml(for: setting))

    #expect(config.versions[0].uncheckedApps == ["Slack", "Visual Studio Code"])
    #expect(DraftFromConfig.setting(from: config).versions[0].uncheckedApps == version.uncheckedApps)
}

@Test func aConfigWithoutUncheckedAppsLoadsWithNone() throws {
    let yaml = """
    format: 2
    workspace: dev
    versions:
      - configuration: L
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            items:
              - {type: app, app: cursor, cell: full}
    """

    let config = try WorkspaceConfig.decode(yaml: yaml)

    #expect(config.versions[0].uncheckedApps.isEmpty)
    #expect(!ConfigWriter.yaml(for: DraftFromConfig.setting(from: config)).contains("uncheckedApps"))
}
