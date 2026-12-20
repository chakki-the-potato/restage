import Testing
@testable import RestageKit

private let sample = """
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
        mode: fullscreen
        anchor: cursor
        items:
          - {type: app, app: cursor, cell: left-half}
          - {type: app, app: iterm}
      - kind: H
        area: [2560, 1440]
        center: [2792, -229]
        items:
          - type: browser
            app: chrome
            tabs:
              - https://example.com/a
              - https://example.com/b
"""

private func screens(_ yaml: String) throws -> [VersionScreen] {
    try WorkspaceConfig.decode(yaml: yaml).versions[0].screens
}

private func single(_ items: String) -> String {
    """
    format: 2
    workspace: x
    versions:
      - configuration: L
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            items: \(items)
    """
}

@Test func decodesFullSchema() throws {
    let config = try WorkspaceConfig.decode(yaml: sample)
    #expect(config.workspace == "dev")
    #expect(config.hotkey == "ctrl+alt+cmd+1")
    #expect(config.versions.count == 1)
    #expect(config.versions[0].configuration == DisplayConfiguration(kinds: [.laptop, .horizontal]))
    #expect(config.versions[0].screens.count == 2)
}

@Test func decodesScreenKindAreaAndCenter() throws {
    let external = try screens(sample)[1]
    #expect(external.kind == .horizontal)
    #expect(external.area.width == 2560)
    #expect(external.area.height == 1440)
    #expect(external.center.x == 2792)
    #expect(external.center.y == -229)
}

@Test func decodesAppItemsWithCell() throws {
    let items = try screens(sample)[0].items
    #expect(items.count == 2)
    guard case .app(let first) = items[0], case .app(let second) = items[1] else {
        Issue.record("not an app item")
        return
    }
    #expect(first.app == AppID("cursor"))
    #expect(first.slot == .leftHalf)
    #expect(second.app == AppID("iterm"))
    #expect(second.slot == .full)
}

@Test func decodesBrowserItemWithTabs() throws {
    guard case .browser(let browser) = try screens(sample)[1].items[0] else {
        Issue.record("not a browser item")
        return
    }
    #expect(browser.app == AppID("chrome"))
    #expect(browser.tabs.count == 2)
}

@Test func appliesDefaults() throws {
    let external = try screens(sample)[1]
    #expect(external.mode == .desktop)
    #expect(external.anchor == nil)
}

@Test func rejectsAFileWithoutFormatTwo() {
    let yaml = """
    workspace: x
    screens:
      - id: a
        display: builtin
        items: [{type: app, app: safari}]
    """
    #expect(throws: ConfigError.self) { try WorkspaceConfig.decode(yaml: yaml) }
    do {
        _ = try WorkspaceConfig.decode(yaml: yaml)
    } catch ConfigError.outdatedFormat {
    } catch {
        Issue.record("expected outdatedFormat, got \(error)")
    }
}

@Test func rejectsUnknownConfiguration() {
    let yaml = single("[{type: app, app: safari}]")
        .replacingOccurrences(of: "configuration: L", with: "configuration: H+L")
    #expect(throws: ConfigError.self) { try WorkspaceConfig.decode(yaml: yaml) }
}

@Test func rejectsAreaWithWrongNumberCount() {
    let yaml = single("[{type: app, app: safari}]")
        .replacingOccurrences(of: "area: [1512, 982]", with: "area: [1512]")
    #expect(throws: ConfigError.self) { try WorkspaceConfig.decode(yaml: yaml) }
}

@Test func rejectsInvalidCell() {
    #expect(throws: ConfigError.self) {
        try WorkspaceConfig.decode(yaml: single("[{type: app, app: safari, cell: bogus}]"))
    }
}

@Test func rejectsUnknownItemType() {
    #expect(throws: ConfigError.self) {
        try WorkspaceConfig.decode(yaml: single("[{type: widget, app: safari}]"))
    }
}

@Test func errorMessageKeepsPath() {
    do {
        _ = try WorkspaceConfig.decode(yaml: single("[{type: app, app: safari, cell: bogus}]"))
        Issue.record("no error was raised")
    } catch {
        #expect("\(error)".contains("cell"))
    }
}

@Test func decodesFrameAndProfile() throws {
    let items = try screens(single("""
    [{type: app, app: iterm, frame: [0.5, 0.0, 0.5, 0.62]}, {type: browser, app: chrome, profile: Default, cell: center}]
    """))[0].items
    guard case .app(let app) = items[0], case .browser(let browser) = items[1] else {
        Issue.record("unexpected item kinds")
        return
    }
    #expect(app.frame == RatioFrame(x: 0.5, y: 0.0, width: 0.5, height: 0.62))
    #expect(browser.profile == "Default")
    #expect(browser.slot == .centered)
}

@Test func browserWithoutProfileMeansAnyProfile() throws {
    let items = try screens(single("[{type: browser, app: chrome, tabs: [https://a.com]}]"))[0].items
    guard case .browser(let browser) = items[0] else {
        Issue.record("unexpected item kind")
        return
    }
    #expect(browser.profile == nil)
}

@Test func hideOthersDefaultsToOff() throws {
    #expect(try WorkspaceConfig.decode(yaml: sample).hideOthers == false)
}

@Test func hideOthersIsReadWhenDeclared() throws {
    let yaml = single("[{type: app, app: safari}]")
        .replacingOccurrences(of: "workspace: x", with: "workspace: x\nhideOthers: true")
    #expect(try WorkspaceConfig.decode(yaml: yaml).hideOthers)
}

@Test func aBrowserCanAskForFullScreen() throws {
    let items = try screens(single("""
    [{type: browser, app: safari, fullscreen: true}, {type: browser, app: chrome}]
    """))[0].items
    guard case .browser(let safari) = items[0], case .browser(let chrome) = items[1] else {
        Issue.record("not a browser item")
        return
    }
    #expect(safari.fullscreen)
    #expect(!chrome.fullscreen)
}
