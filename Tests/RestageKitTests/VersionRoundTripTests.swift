import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private let laptopFrame = CGRect(x: 0, y: 0, width: 1512, height: 982)
private let horizontalFrame = CGRect(x: 1512, y: -400, width: 2560, height: 1440)
private let verticalFrame = CGRect(x: -1080, y: -500, width: 1080, height: 1920)

private func active(_ kind: ScreenKind, _ frame: CGRect) -> ActiveScreen {
    ActiveScreen(
        kind: kind,
        display: DisplayInfo(
            visibleFrame: CGRect(
                x: frame.minX, y: laptopFrame.height - frame.maxY,
                width: frame.width, height: frame.height),
            primaryMaxY: laptopFrame.height),
        frame: frame)
}

private func draftScreen(_ screen: ActiveScreen, _ apps: [String]) -> ScreenDraft {
    ScreenDraft(
        kind: screen.kind, area: screen.frame.size,
        center: CGPoint(x: screen.frame.midX, y: screen.frame.midY),
        items: apps.map { ItemDraft.app($0, slot: .full) })
}

private func makeTemporaryDirectory() throws -> String {
    let path = FileManager.default.temporaryDirectory
        .appendingPathComponent("restage-versions-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    return path.path
}

private func save(
    _ screens: [ScreenDraft], as name: String, in directory: String, at seconds: TimeInterval
) throws {
    let registry = WorkspaceRegistry(directory: directory)
    let path = "\(directory)/\(name).yaml"
    let base: SettingDraft = FileManager.default.fileExists(atPath: path)
        ? DraftFromConfig.setting(from: try ConfigLoader.load(path: try registry.resolve(name)))
        : SettingDraft(name: name, hotkey: nil, hideOthers: false, versions: [])
    let version = VersionDraft(editedAt: Date(timeIntervalSince1970: seconds), screens: screens)
    try ConfigWriter.yaml(for: VersionSaving.saving(version, into: base))
        .write(toFile: path, atomically: true, encoding: .utf8)
}

private func apps(_ picked: PickedVersion?) -> [String] {
    picked?.version.screens.flatMap(\.items).map(\.appID.rawValue) ?? []
}

@Test func eachConfigurationRunsItsOwnVersion() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }

    let laptop = active(.laptop, laptopFrame)
    let horizontal = active(.horizontal, horizontalFrame)
    let desk = DisplayList(screens: [horizontal, laptop])
    let alone = DisplayList(screens: [laptop])

    try save(
        [draftScreen(laptop, ["Cursor"]), draftScreen(horizontal, ["Safari"])],
        as: "dev", in: directory, at: 1)
    try save([draftScreen(laptop, ["Notion"])], as: "dev", in: directory, at: 2)

    let registry = WorkspaceRegistry(directory: directory)
    let config = try ConfigLoader.load(path: try registry.resolve("dev"))
    #expect(config.versions.map(\.configuration.description) == ["L+H", "L"])

    let deskPick = try #require(VersionPicker.pick(from: config, for: desk.configuration))
    let deskVersion = deskPick.version
    #expect(apps(deskPick) == ["Cursor", "Safari"])
    #expect(apps(VersionPicker.pick(from: config, for: alone.configuration)) == ["Notion"])
    #expect(VersionPicker.pick(
        from: config, for: DisplayConfiguration(kinds: [.laptop, .vertical])) == nil)

    let resolved = WorkspaceResolver.resolve(
        deskVersion, workspace: config.workspace, displays: desk)
    #expect(resolved.skipped.isEmpty)
    #expect(resolved.screens.map(\.id) == ["L", "H"])
    #expect(resolved.screens[0].display.visibleFrame == laptop.display.visibleFrame)
    #expect(resolved.screens[1].display.visibleFrame == horizontal.display.visibleFrame)
}

@Test func savingTheSameConfigurationAgainReplacesOnlyThatVersion() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }

    let laptop = active(.laptop, laptopFrame)
    let horizontal = active(.horizontal, horizontalFrame)

    try save(
        [draftScreen(laptop, ["Cursor"]), draftScreen(horizontal, ["Safari"])],
        as: "dev", in: directory, at: 1)
    try save([draftScreen(laptop, ["Notion"])], as: "dev", in: directory, at: 2)
    try save(
        [draftScreen(laptop, ["Figma"]), draftScreen(horizontal, [])],
        as: "dev", in: directory, at: 3)

    let config = try ConfigLoader.load(path: "\(directory)/dev.yaml")
    #expect(config.versions.count == 2)
    #expect(apps(VersionPicker.pick(
        from: config, for: DisplayConfiguration(kinds: [.laptop, .horizontal]))) == ["Figma"])
    #expect(apps(VersionPicker.pick(
        from: config, for: DisplayConfiguration(kinds: [.laptop]))) == ["Notion"])
}

@Test func theListSummarizesOnlyTheCurrentConfiguration() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }

    let laptop = active(.laptop, laptopFrame)
    let vertical = active(.vertical, verticalFrame)
    try save(
        [draftScreen(laptop, ["Cursor", "iTerm"]), draftScreen(vertical, ["Slack"])],
        as: "dev", in: directory, at: 1)

    let registry = WorkspaceRegistry(directory: directory)
    let matching = try registry.list(current: DisplayConfiguration(kinds: [.laptop, .vertical]))
    #expect(matching.first?.summary?.itemCount == 3)
    #expect(matching.first?.summary?.screenCount == 2)

    let other = try registry.list(current: DisplayConfiguration(kinds: [.laptop, .horizontal]))
    #expect(other.first?.error == nil)
    #expect(other.first?.summary == nil)
}

private let planExample = """
format: 2
workspace: dev
hotkey: "ctrl+alt+cmd+1"
hideOthers: false
autoArrange: true
createdAt: 2026-12-20T09:00:00Z
versions:
  - configuration: L+H+V
    editedAt: 2026-12-20T09:00:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: cursor, cell: left-half, title: restage}
          - {type: app, app: iterm, frame: [0.5, 0.0, 0.5, 0.62], open: ~/src/restage}
      - kind: H
        area: [3008, 1692]
        center: [2260, -355]
        items:
          - type: browser
            app: Google Chrome
            profile: Default
            cell: full
            tabs:
              - https://github.com/chakki-the-potato/restage/pulls
              - https://calendar.google.com
      - kind: V
        area: [1080, 1920]
        center: [4304, -470]
        items:
          - {type: app, app: slack, cell: top-half}
          - {type: app, app: notion, cell: center, frame: [0.1, 0.55, 0.8, 0.4], fullscreen: false}
  - configuration: L
    editedAt: 2026-12-19T18:30:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: cursor, cell: full}
"""

@Test func thePlanExampleSurvivesTheWriterAndLoader() throws {
    let original = try ConfigLoader.validated(WorkspaceConfig.decode(yaml: planExample))
    let written = ConfigWriter.yaml(for: DraftFromConfig.setting(from: original))
    let reloaded = try ConfigLoader.validated(WorkspaceConfig.decode(yaml: written))

    #expect(reloaded == original)
    #expect(original.versions.map(\.configuration.description) == ["L+H+V", "L"])
    #expect(original.versions[0].screens[2].center == CGPoint(x: 4304, y: -470))

    guard case .browser(let chrome) = original.versions[0].screens[1].items[0] else {
        Issue.record("expected a browser item")
        return
    }
    #expect(chrome.profile == "Default")
    #expect(chrome.tabs.count == 2)

    guard case .app(let notion) = original.versions[0].screens[2].items[1] else {
        Issue.record("expected an app item")
        return
    }
    #expect(notion.slot == .centered)
    #expect(notion.frame == RatioFrame(x: 0.1, y: 0.55, width: 0.8, height: 0.4))
}

@Test func aRatioSavedOnALargeScreenKeepsItsShareOnASmallerOne() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }

    let laptop = active(.laptop, laptopFrame)
    let large = active(.horizontal, horizontalFrame)
    let window = CGRect(x: 1768, y: -112, width: 1536, height: 720)
    let position = WindowGeometry.position(of: window, in: large.display)
    #expect(position == WindowPosition(
        slot: nil, frame: RatioFrame(x: 0.1, y: 0.2, width: 0.6, height: 0.5)))

    var item = ItemDraft(app: "iTerm", slot: position.slot, kind: .app(title: nil))
    item.frame = position.frame
    let largeScreen = ScreenDraft(
        kind: .horizontal, area: large.frame.size,
        center: CGPoint(x: large.frame.midX, y: large.frame.midY), items: [item])
    try save([draftScreen(laptop, ["Cursor"]), largeScreen], as: "dev", in: directory, at: 1)

    let config = try ConfigLoader.load(path: try WorkspaceRegistry(directory: directory).resolve("dev"))
    let small = active(.horizontal, CGRect(x: 1512, y: -100, width: 1920, height: 1080))
    let displays = DisplayList(screens: [laptop, small])
    let version = try #require(VersionPicker.pick(from: config, for: displays.configuration)?.version)
    let resolved = WorkspaceResolver.resolve(version, workspace: config.workspace, displays: displays)

    #expect(resolved.screens.map(\.id) == ["L", "H"])
    guard case .place(let placement) = resolved.screens[1].items[0] else {
        Issue.record("not a place item")
        return
    }
    #expect(placement.slot == nil)
    #expect(placement.target == CGRect(x: 1704, y: 116, width: 1152, height: 540))
}

private let officeOnly = """
format: 2
workspace: dev
versions:
  - configuration: L+H+V
    editedAt: 2026-12-20T09:00:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: cursor, cell: left-half}
      - kind: H
        area: [3008, 1692]
        center: [2260, -355]
        items:
          - {type: app, app: chrome, cell: full}
      - kind: V
        area: [1080, 1920]
        center: [4304, -470]
        items:
          - {type: app, app: slack, cell: top-half}
"""

@Test func oneOfficeSaveAnswersEverySmallerConfiguration() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try officeOnly.write(toFile: "\(directory)/dev.yaml", atomically: true, encoding: .utf8)

    let registry = WorkspaceRegistry(directory: directory)
    let config = try ConfigLoader.load(path: try registry.resolve("dev"))
    #expect(config.versions.map(\.configuration.description) == ["L+H+V"])

    let office = DisplayConfiguration(kinds: [.laptop, .horizontal, .vertical])
    let expected: [(String, VersionOrigin, [String])] = [
        ("L+H+V", .manual, ["cursor", "chrome", "slack"]),
        ("L+H", .auto(source: office), ["cursor", "chrome", "slack"]),
        ("L+V", .auto(source: office), ["cursor", "slack", "chrome"]),
        ("L", .auto(source: office), ["cursor", "chrome", "slack"]),
        ("H+V", .lidClosed(source: office), ["chrome", "cursor", "slack"]),
        ("H", .lidClosed(source: DisplayConfiguration(kinds: [.laptop, .horizontal])),
         ["chrome", "slack", "cursor"]),
        ("V", .lidClosed(source: DisplayConfiguration(kinds: [.laptop, .vertical])),
         ["slack", "chrome", "cursor"]),
    ]
    for (key, origin, names) in expected {
        let configuration = try #require(DisplayConfiguration(key: key))
        let picked = try #require(VersionPicker.pick(from: config, for: configuration))
        #expect(picked.origin == origin)
        #expect(picked.configuration == configuration)
        #expect(apps(picked) == names)
    }

    let entry = try #require(try registry.list(current: DisplayConfiguration(kinds: [.horizontal])).first)
    #expect(entry.versions.map(\.configuration.description) == ["L+H+V", "L+H", "L+V", "L"])
    #expect(entry.current?.origin == .lidClosed(
        source: DisplayConfiguration(kinds: [.laptop, .horizontal])))
    #expect(entry.summary?.itemCount == 3)
}

@Test func anAppAddedAtTheDeskReachesTheLaptopVersion() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }

    let laptop = active(.laptop, laptopFrame)
    let horizontal = active(.horizontal, horizontalFrame)
    try save(
        [draftScreen(laptop, ["Cursor"]), draftScreen(horizontal, ["Safari"])],
        as: "dev", in: directory, at: 1)
    try save([draftScreen(laptop, ["Notion"])], as: "dev", in: directory, at: 2)

    let registry = WorkspaceRegistry(directory: directory)
    let path: String = try registry.resolve("dev")
    let base: SettingDraft = DraftFromConfig.setting(from: try ConfigLoader.load(path: path))
    let previous: VersionDraft = try #require(base.versions.first)
    let resaved = VersionDraft(
        editedAt: Date(timeIntervalSince1970: 3),
        screens: [draftScreen(laptop, ["Cursor"]), draftScreen(horizontal, ["Safari", "Slack"])])
    let changes = VersionSaving.changes(replacing: previous, with: resaved, in: base)
    let setting = VersionSaving.propagating(
        changes.added, from: resaved, into: VersionSaving.saving(resaved, into: base))
    try ConfigWriter.yaml(for: setting).write(toFile: path, atomically: true, encoding: .utf8)

    let config = try ConfigLoader.load(path: path)
    let alone = try #require(VersionPicker.pick(
        from: config, for: DisplayList(screens: [laptop]).configuration))
    #expect(changes.added == ["Slack"])
    #expect(alone.origin == .manual)
    #expect(alone.version.screens.map { $0.items.map(\.appID.rawValue) } == [["Notion", "Slack"]])
    #expect(alone.version.editedAt == Date(timeIntervalSince1970: 2))
}
