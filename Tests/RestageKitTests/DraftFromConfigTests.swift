import Testing
@testable import RestageKit

private let yaml = """
    workspace: dev
    hotkey: "ctrl+alt+cmd+1"
    screens:
      - id: main
        display: builtin
        items:
          - {type: app, app: Safari, slot: left-half, title: 문서}
          - {type: app, app: Notion, slot: right-half}
      - id: external-1
        display: external-1
        items:
          - type: browser
            app: Google Chrome
            slot: full
            tabs:
              - https://example.com
              - https://example.org
    """

@Test func configBecomesEditableDraft() throws {
    let draft = DraftFromConfig.draft(from: try WorkspaceConfig.decode(yaml: yaml))

    #expect(draft.name == "dev")
    #expect(draft.hotkey == "ctrl+alt+cmd+1")
    #expect(draft.screens.map(\.id) == ["main", "external-1"])
    #expect(draft.screens[0].display == .builtin)
    #expect(draft.screens[1].display == .external(index: 1))
    #expect(draft.itemCount == 3)
}

@Test func appItemKeepsSlotAndTitle() throws {
    let draft = DraftFromConfig.draft(from: try WorkspaceConfig.decode(yaml: yaml))
    let item = draft.screens[0].items[0]
    #expect(item.app == "Safari")
    #expect(item.slot == .leftHalf)
    #expect(item.titleHint == "문서")
}

@Test func browserItemKeepsTabs() throws {
    let draft = DraftFromConfig.draft(from: try WorkspaceConfig.decode(yaml: yaml))
    guard case .browser(let tabs) = draft.screens[1].items[0].kind else {
        Issue.record("not a browser item")
        return
    }
    #expect(tabs == ["https://example.com", "https://example.org"])
}

@Test func savedItemsAreConfident() throws {
    let draft = DraftFromConfig.draft(from: try WorkspaceConfig.decode(yaml: yaml))
    for screen in draft.screens {
        for item in screen.items {
            #expect(item.isConfident)
            #expect(item.wasOnCurrentSpace)
        }
    }
}

@Test func draftSurvivesRoundTripThroughWriter() throws {
    let original = try WorkspaceConfig.decode(yaml: yaml)
    let draft = DraftFromConfig.draft(from: original)
    let reparsed = try WorkspaceConfig.decode(yaml: ConfigWriter.yaml(for: draft))

    #expect(reparsed.workspace == original.workspace)
    #expect(reparsed.hotkey == original.hotkey)
    #expect(reparsed.screens.count == original.screens.count)
    #expect(reparsed.screens[0].items.count == 2)

    guard case .app(let item) = reparsed.screens[0].items[0] else {
        Issue.record("not an app item")
        return
    }
    #expect(item.app == AppID("Safari"))
    #expect(item.slot == .leftHalf)
    #expect(item.title == "문서")
}

@Test func editedBrowserWithoutSlotStaysWithoutSlot() throws {
    let config = try WorkspaceConfig.decode(yaml: """
        workspace: web
        screens:
          - id: main
            display: any
            items:
              - type: browser
                app: Safari
                tabs: [https://example.com]
        """)
    let draft = DraftFromConfig.draft(from: config)
    #expect(draft.screens[0].items[0].slot == nil)
}

@Test func draftCarriesHideOthers() throws {
    let yaml = """
    workspace: dev
    hideOthers: true
    screens:
      - id: main
        items:
          - {type: app, app: safari}
    """
    let draft = DraftFromConfig.draft(from: try WorkspaceConfig.decode(yaml: yaml))
    #expect(draft.hideOthers)
    #expect(ConfigWriter.yaml(for: draft).contains("hideOthers: true"))
}

@Test func draftKeepsAFullScreenBrowser() throws {
    let yaml = """
    workspace: web
    screens:
      - id: main
        items:
          - {type: browser, app: safari, fullscreen: true}
    """
    let draft = DraftFromConfig.draft(from: try WorkspaceConfig.decode(yaml: yaml))
    #expect(draft.screens[0].items[0].fullscreen)
    #expect(ConfigWriter.yaml(for: draft).contains("fullscreen: true"))
}

private let fullSchemaYAML = """
    workspace: full
    screens:
      - id: focus
        display: builtin
        mode: fullscreen
        anchor: Safari
        items:
          - {type: app, app: Safari, slot: full}
      - id: side
        display: external-1
        whenMissing: skip
        items:
          - type: browser
            app: Google Chrome
            window: separate
            slot: left-half
            tabs:
              - https://example.com
      - id: extra
        display: external-2
        whenMissing: fullscreen
        items:
          - type: browser
            app: Safari
            window: shared
            tabs:
              - https://example.org
          - type: browser
            app: Arc
    """

private func expectSameSchema(_ lhs: WorkspaceConfig, _ rhs: WorkspaceConfig) {
    #expect(lhs.screens.count == rhs.screens.count)
    for (left, right) in zip(lhs.screens, rhs.screens) {
        #expect(left.mode == right.mode)
        #expect(left.anchor == right.anchor)
        #expect(left.whenMissing == right.whenMissing)
        #expect(left.items.count == right.items.count)
        for (leftItem, rightItem) in zip(left.items, right.items) {
            if case .browser(let leftBrowser) = leftItem,
               case .browser(let rightBrowser) = rightItem {
                #expect(leftBrowser.window == rightBrowser.window)
            }
        }
    }
}

@Test func fullSchemaSurvivesRoundTripThroughWriter() throws {
    let original = try WorkspaceConfig.decode(yaml: fullSchemaYAML)
    let draft = DraftFromConfig.draft(from: original)
    expectSameSchema(original, try WorkspaceConfig.decode(yaml: ConfigWriter.yaml(for: draft)))

    let untouched = DraftSelection.apply(excluding: [], to: draft)
    expectSameSchema(original, try WorkspaceConfig.decode(yaml: ConfigWriter.yaml(for: untouched)))
}
