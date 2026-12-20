import Testing

@testable import RestageKit

private func summary(_ yaml: String) throws -> WorkspaceSummary {
    WorkspaceSummary(version: try WorkspaceConfig.decode(yaml: yaml).versions[0])
}

private func version(_ configuration: String, screens: String) -> String {
    """
    format: 2
    workspace: w
    versions:
      - configuration: \(configuration)
        editedAt: 2026-12-20T09:00:00Z
        screens:
    \(screens)
    """
}

private func screenLines(_ kind: String, _ items: String, mode: String = "desktop") -> String {
    [
        "      - kind: \(kind)",
        "        area: [1512, 982]",
        "        center: [756, 491]",
        "        mode: \(mode)",
        "        items: [\(items)]",
    ].joined(separator: "\n")
}

private func screen(_ items: String, mode: String = "desktop") -> String {
    version("L", screens: screenLines("L", items, mode: mode))
}

@Test func halvesAreReadAsALeftRightSplit() throws {
    let shape = try summary(
        screen("{type: app, app: safari, cell: left-half}, {type: app, app: notion, cell: right-half}")
    ).shape
    #expect(shape == .leftRight)
}

@Test func topAndBottomHalvesAreTheirOwnShape() throws {
    let shape = try summary(
        screen("{type: app, app: safari, cell: top-half}, {type: app, app: notion, cell: bottom-half}")
    ).shape
    #expect(shape == .topBottom)
}

@Test func fourQuartersAreReadAsQuarters() throws {
    let items = ["q1", "q2", "q3", "q4"].enumerated()
        .map { "{type: app, app: app\($0.offset), cell: \($0.element)}" }
        .joined(separator: ", ")
    #expect(try summary(screen(items)).shape == .quarters)
}

@Test func oneWindowFillingTheScreenIsFullScreen() throws {
    #expect(try summary(screen("{type: app, app: safari, cell: full}")).shape == .fullScreen)
}

@Test func fullscreenScreenModeIsFullScreenWhateverTheSlots() throws {
    let shape = try summary(
        screen("{type: app, app: safari, cell: left-half}", mode: "fullscreen")).shape
    #expect(shape == .fullScreen)
}

@Test func oneWindowInAHalfKeepsTheSlotName() throws {
    #expect(try summary(screen("{type: app, app: safari, cell: left-half}")).shape
        == .single(.leftHalf))
}

@Test func threeDistinctSlotsAreCountedAsPanes() throws {
    let shape = try summary(screen("""
        {type: app, app: a, cell: left-half}, {type: app, app: b, cell: q2}, \
        {type: app, app: c, cell: q4}
        """)).shape
    #expect(shape == .panes(3))
}

@Test func itemsWithoutASlotLeaveTheShapeUnknown() throws {
    let shape = try summary(screen("{type: browser, app: safari, tabs: [https://a.dev]}")).shape
    #expect(shape == .mixed)
}

@Test func appsKeepTheirOrderAndAppearOnce() throws {
    let config = version("L+H", screens: screenLines(
        "L", "{type: app, app: safari, cell: left-half}, {type: app, app: notion, cell: right-half}")
        + "\n" + screenLines("H", "{type: app, app: safari, cell: full}"))
    #expect(try summary(config).apps == [AppID("safari"), AppID("notion")])
}

@Test func screensAndItemsAreCountedAcrossEveryScreen() throws {
    let config = version("L+H", screens: screenLines("L", "{type: app, app: safari, cell: full}")
        + "\n" + screenLines(
            "H", "{type: app, app: notion, cell: full}, {type: app, app: music, cell: full}"))
    let result = try summary(config)
    #expect(result.screenCount == 2)
    #expect(result.itemCount == 3)
}

@Test func theShapeComesFromTheFirstScreenWithItems() throws {
    let config = version("L+H", screens: screenLines("L", "")
        + "\n" + screenLines("H", "{type: app, app: safari, cell: left-half}"))
    #expect(try summary(config).shape == .single(.leftHalf))
}
