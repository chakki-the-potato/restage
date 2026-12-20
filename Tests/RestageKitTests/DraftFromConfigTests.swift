import Foundation
import Testing
@testable import RestageKit

private let yaml = """
    format: 2
    workspace: dev
    hotkey: "ctrl+alt+cmd+1"
    versions:
      - configuration: L+H
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            items:
              - {type: app, app: Safari, cell: left-half, title: 문서}
              - {type: app, app: Notion, cell: right-half}
          - kind: H
            area: [2560, 1440]
            center: [2792, -229]
            items:
              - type: browser
                app: Google Chrome
                cell: full
                tabs:
                  - https://example.com
                  - https://example.org
      - configuration: L
        editedAt: 2026-12-19T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            items:
              - {type: app, app: Cursor}
    """

private func firstDraft(_ text: String = yaml) throws -> WorkspaceDraft {
    let config = try WorkspaceConfig.decode(yaml: text)
    return DraftFromConfig.draft(from: config, version: config.versions[0])
}

private func writtenSetting(_ setting: SettingDraft) throws -> WorkspaceConfig {
    try ConfigLoader.validated(WorkspaceConfig.decode(yaml: ConfigWriter.yaml(for: setting)))
}

private func single(_ items: String, extra: String = "") -> String {
    """
    format: 2
    workspace: web\(extra)
    versions:
      - configuration: L
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            items:
    \(items)
    """
}

@Test func configBecomesEditableDraft() throws {
    let draft = try firstDraft()

    #expect(draft.name == "dev")
    #expect(draft.hotkey == "ctrl+alt+cmd+1")
    #expect(draft.screens.map(\.kind) == [.laptop, .horizontal])
    #expect(draft.configuration == DisplayConfiguration(kinds: [.laptop, .horizontal]))
    #expect(draft.screens[1].area == CGSize(width: 2560, height: 1440))
    #expect(draft.screens[1].center == CGPoint(x: 2792, y: -229))
    #expect(draft.itemCount == 3)
}

@Test func draftUsesTheChosenVersion() throws {
    let config = try WorkspaceConfig.decode(yaml: yaml)
    let draft = DraftFromConfig.draft(from: config, version: config.versions[1])
    #expect(draft.configuration == DisplayConfiguration(kinds: [.laptop]))
    #expect(draft.screens[0].items.map(\.app) == ["Cursor"])
}

@Test func appItemKeepsSlotAndTitle() throws {
    let item = try firstDraft().screens[0].items[0]
    #expect(item.app == "Safari")
    #expect(item.slot == .leftHalf)
    #expect(item.titleHint == "문서")
}

@Test func browserItemKeepsTabs() throws {
    guard case .browser(let tabs) = try firstDraft().screens[1].items[0].kind else {
        Issue.record("not a browser item")
        return
    }
    #expect(tabs == ["https://example.com", "https://example.org"])
}

@Test func savedItemsAreConfident() throws {
    for screen in try firstDraft().screens {
        for item in screen.items {
            #expect(item.isConfident)
            #expect(item.wasOnCurrentSpace)
        }
    }
}

@Test func settingSurvivesRoundTripThroughWriter() throws {
    let original = try WorkspaceConfig.decode(yaml: yaml)
    let reparsed = try writtenSetting(DraftFromConfig.setting(from: original))
    #expect(reparsed == original)
}

@Test func editedBrowserWithoutSlotStaysWithoutSlot() throws {
    let draft = try firstDraft(single("""
              - type: browser
                app: Safari
                tabs: [https://example.com]
    """))
    #expect(draft.screens[0].items[0].slot == nil)
}

@Test func draftCarriesHideOthers() throws {
    let text = single("          - {type: app, app: safari}", extra: "\nhideOthers: true")
    let config = try WorkspaceConfig.decode(yaml: text)
    #expect(try firstDraft(text).hideOthers)
    #expect(ConfigWriter.yaml(for: DraftFromConfig.setting(from: config)).contains("hideOthers: true"))
}

@Test func draftKeepsAFullScreenBrowser() throws {
    let text = single("          - {type: browser, app: safari, fullscreen: true}")
    #expect(try firstDraft(text).screens[0].items[0].fullscreen)
    let config = try WorkspaceConfig.decode(yaml: text)
    #expect(ConfigWriter.yaml(for: DraftFromConfig.setting(from: config)).contains("fullscreen: true"))
}

private let fullSchemaYAML = """
    format: 2
    workspace: full
    versions:
      - configuration: L+H+H
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            mode: fullscreen
            anchor: Safari
            items:
              - {type: app, app: Safari, cell: full}
          - kind: H
            area: [2560, 1440]
            center: [2792, -229]
            items:
              - type: browser
                app: Google Chrome
                window: separate
                cell: left-half
                tabs:
                  - https://example.com
          - kind: H
            area: [1920, 1080]
            center: [5032, -49]
            items:
              - type: browser
                app: Safari
                window: shared
                tabs:
                  - https://example.org
              - type: browser
                app: Arc
    """

@Test func fullSchemaSurvivesRoundTripThroughWriter() throws {
    let original = try WorkspaceConfig.decode(yaml: fullSchemaYAML)
    #expect(try writtenSetting(DraftFromConfig.setting(from: original)) == original)

    let draft = DraftFromConfig.draft(from: original, version: original.versions[0])
    let untouched = DraftSelection.apply(excluding: [], to: draft)
    let rewritten = try writtenSetting(SettingDraft(
        name: untouched.name, hotkey: untouched.hotkey, hideOthers: untouched.hideOthers,
        versions: [VersionDraft(editedAt: original.versions[0].editedAt, screens: untouched.screens)]))
    #expect(rewritten == original)
}
