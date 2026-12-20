import Testing
import CoreGraphics
@testable import RestageKit

private let builtin = DisplayInfo(
    visibleFrame: CGRect(x: 0, y: 57, width: 1728, height: 1027), primaryMaxY: 1117)
private let external = DisplayInfo(
    visibleFrame: CGRect(x: -419, y: 1117, width: 2560, height: 1440), primaryMaxY: 1117)
private let rightExternal = DisplayInfo(
    visibleFrame: CGRect(x: 2141, y: 1117, width: 2560, height: 1440), primaryMaxY: 1117)

private let laptopScreen = ActiveScreen(
    kind: .laptop, display: builtin, frame: CGRect(x: 0, y: 0, width: 1728, height: 1117))
private let leftScreen = ActiveScreen(
    kind: .horizontal, display: external,
    frame: CGRect(x: -419, y: -1440, width: 2560, height: 1440))
private let rightScreen = ActiveScreen(
    kind: .horizontal, display: rightExternal,
    frame: CGRect(x: 2141, y: -1440, width: 2560, height: 1440))

private let singleDisplay = DisplayList(screens: [laptopScreen])
private let twoDisplays = DisplayList(screens: [laptopScreen, leftScreen])
private let threeDisplays = DisplayList(screens: [rightScreen, laptopScreen, leftScreen])

private func resolve(
    _ configuration: String, screens: String, _ displays: DisplayList
) throws -> ResolvedWorkspace {
    let yaml = """
    format: 2
    workspace: dev
    versions:
      - configuration: \(configuration)
        editedAt: 2026-12-20T09:00:00Z
        screens:
    \(screens)
    """
    let config = try ConfigLoader.validated(WorkspaceConfig.decode(yaml: yaml))
    return WorkspaceResolver.resolve(config.versions[0], workspace: "dev", displays: displays)
}

private func laptop(_ items: String, extra: String = "") -> String {
    screen("L", area: "[1728, 1117]", center: "[864, 558]", items: items, extra: extra)
}

private func horizontal(_ items: String) -> String {
    screen("H", area: "[2560, 1440]", center: "[861, -720]", items: items)
}

private func screen(
    _ kind: String, area: String, center: String, items: String, extra: String = ""
) -> String {
    var lines: [String] = [
        "      - kind: \(kind)",
        "        area: \(area)",
        "        center: \(center)",
    ]
    if !extra.isEmpty {
        lines.append(contentsOf: extra.split(separator: "\n").map { "        " + $0 })
    }
    if items.isEmpty {
        lines.append("        items: []")
    } else {
        lines.append("        items:")
        lines.append(contentsOf: items.split(separator: "\n").map { "          " + $0 })
    }
    return lines.joined(separator: "\n")
}

private func firstPlacement(_ screen: ScreenPlan) -> Placement? {
    for item in screen.items {
        if case .place(let placement) = item { return placement }
    }
    return nil
}

@Test func resolvesLaptopToLaptop() throws {
    let result = try resolve(
        "L+H",
        screens: laptop("- {type: app, app: safari, cell: left-half}")
            + "\n" + horizontal("- {type: app, app: iterm, cell: full}"),
        twoDisplays)
    #expect(result.screens.count == 2)
    #expect(result.screens[0].id == "L")
    #expect(result.screens[0].display.visibleFrame == builtin.visibleFrame)
    #expect(firstPlacement(result.screens[0])!.target
        == SlotGeometry.frame(for: .leftHalf, in: builtin.visibleFrame, primaryMaxY: 1117))
}

@Test func resolvesHorizontalToTheExternalScreen() throws {
    let result = try resolve(
        "L+H",
        screens: laptop("") + "\n" + horizontal("- {type: app, app: safari, cell: full}"),
        twoDisplays)
    #expect(result.screens.count == 1)
    #expect(result.screens[0].display.visibleFrame == external.visibleFrame)
    #expect(firstPlacement(result.screens[0])!.target
        == SlotGeometry.frame(for: .full, in: external.visibleFrame, primaryMaxY: 1117))
    #expect(firstPlacement(result.screens[0])!.target.minY < 0)
}

@Test func twoHorizontalScreensKeepLeftToRightOrder() throws {
    let result = try resolve(
        "L+H+H",
        screens: laptop("- {type: app, app: notion, cell: full}")
            + "\n" + horizontal("- {type: app, app: safari, cell: full}")
            + "\n" + horizontal("- {type: app, app: iterm, cell: full}"),
        threeDisplays)
    #expect(result.screens.map(\.id) == ["L", "H1", "H2"])
    #expect(result.screens[1].display.visibleFrame == external.visibleFrame)
    #expect(result.screens[2].display.visibleFrame == rightExternal.visibleFrame)
    #expect(result.screens[2].items.map(\.app.rawValue) == ["iterm"])
}

@Test func emptyScreensProduceNoPlan() throws {
    let result = try resolve(
        "L+H",
        screens: laptop("- {type: app, app: safari, cell: full}") + "\n" + horizontal(""),
        twoDisplays)
    #expect(result.screens.map(\.id) == ["L"])
    #expect(result.skipped.isEmpty)
}

@Test func reportsAMissingScreenAsSkipped() throws {
    let result = try resolve(
        "L+H",
        screens: laptop("- {type: app, app: safari, cell: full}")
            + "\n" + horizontal("- {type: app, app: iterm, cell: full}"),
        singleDisplay)
    #expect(result.screens.map(\.id) == ["L"])
    #expect(result.skipped.map(\.id) == ["H"])
}

@Test func browserItemsBecomeTabPlans() throws {
    let result = try resolve(
        "L",
        screens: laptop("""
        - {type: app, app: safari, cell: left-half}
        - type: browser
          app: chrome
          tabs: [example.com/a, https://example.com/b/]
        """),
        singleDisplay)
    #expect(result.screens[0].items.count == 2)
    guard case .tabs(let plan) = result.screens[0].items[1] else {
        Issue.record("not a tabs item")
        return
    }
    #expect(plan.app == AppID("chrome"))
    #expect(plan.window == .existing)
    #expect(plan.slot == nil)
    #expect(plan.target == nil)
    #expect(plan.tabs == ["https://example.com/a", "https://example.com/b"])
}

@Test func browserCellProducesTarget() throws {
    let result = try resolve(
        "L",
        screens: laptop("""
        - type: browser
          app: safari
          window: shared
          cell: right-half
          tabs: [https://example.com]
        """),
        singleDisplay)
    guard case .tabs(let plan) = result.screens[0].items[0] else {
        Issue.record("not a tabs item")
        return
    }
    #expect(plan.window == .shared)
    #expect(plan.slot == .rightHalf)
    #expect(plan.target
        == SlotGeometry.frame(for: .rightHalf, in: builtin.visibleFrame, primaryMaxY: 1117))
}

@Test func preservesItemOrder() throws {
    let result = try resolve(
        "L",
        screens: laptop("""
        - {type: app, app: safari, cell: left-half}
        - {type: app, app: iterm, cell: right-half}
        - {type: app, app: notion, cell: q1}
        """),
        singleDisplay)
    #expect(result.screens[0].items.map(\.app.rawValue) == ["safari", "iterm", "notion"])
}

@Test func carriesModeAndAnchor() throws {
    let result = try resolve(
        "L",
        screens: laptop(
            "- {type: app, app: safari, cell: full}", extra: "mode: fullscreen\nanchor: safari"),
        singleDisplay)
    #expect(result.screens[0].mode == .fullscreen)
    #expect(result.screens[0].anchor == AppID("safari"))
}

@Test func openFolderBecomesTheTitleSelector() throws {
    let result = try resolve(
        "L",
        screens: laptop("""
        - {type: app, app: safari, cell: full, open: ~/work/alpha}
        - {type: app, app: safari, cell: full, open: ~/work/beta, title: custom}
        """),
        singleDisplay)
    guard case .place(let first) = result.screens[0].items[0],
          case .place(let second) = result.screens[0].items[1] else {
        Issue.record("not a place item")
        return
    }
    #expect(first.selector.titleContains == "alpha")
    #expect(first.open == "~/work/alpha")
    #expect(second.selector.titleContains == "custom")
}
