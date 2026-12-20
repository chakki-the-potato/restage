import Testing
import CoreGraphics
@testable import RestageKit

private let display = DisplayInfo(
    visibleFrame: CGRect(x: 0, y: 57, width: 1728, height: 1027), primaryMaxY: 1117)
private let displays = DisplayList(screens: [
    ActiveScreen(
        kind: .laptop, display: display, frame: CGRect(x: 0, y: 0, width: 1728, height: 1117)),
])

private func resolve(items: String) throws -> ResolvedWorkspace {
    let indented = items.split(separator: "\n").map { "          " + $0 }.joined(separator: "\n")
    let yaml = """
    format: 2
    workspace: dev
    versions:
      - configuration: L
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1728, 1117]
            center: [864, 558]
            items:
    \(indented)
    """
    let config = try ConfigLoader.validated(WorkspaceConfig.decode(yaml: yaml))
    return WorkspaceResolver.resolve(config.versions[0], workspace: "dev", displays: displays)
}

private func placements(_ result: ResolvedWorkspace) -> [Placement] {
    result.screens.flatMap { screen in
        screen.items.compactMap { item in
            if case .place(let placement) = item { return placement }
            return nil
        }
    }
}

@Test func appItemWithoutTitleUsesMostRecentlyActive() throws {
    let result = try resolve(items: """
      - {type: app, app: safari, cell: left-half}
    """)
    #expect(placements(result)[0].selector == .mostRecentlyActive)
    #expect(placements(result)[0].selector.titleContains == nil)
}

@Test func appItemCarriesTitleIntoSelector() throws {
    let result = try resolve(items: """
      - {type: app, app: safari, cell: left-half, title: 시작 페이지}
    """)
    #expect(placements(result)[0].selector.titleContains == "시작 페이지")
}

@Test func titleIsIndependentPerItem() throws {
    let result = try resolve(items: """
      - {type: app, app: safari, cell: left-half, title: 시작 페이지}
      - {type: app, app: safari, cell: right-half}
    """)
    let all = placements(result)
    #expect(all.count == 2)
    #expect(all[0].selector.titleContains == "시작 페이지")
    #expect(all[1].selector.titleContains == nil)
}

@Test func placementDefaultsToMostRecentlyActive() {
    let placement = Placement(app: AppID("safari"), slot: .full, target: .zero)
    #expect(placement.selector == .mostRecentlyActive)
}

@Test func noWindowMatchingTitleErrorListsAvailableTitles() {
    let error = EngineError.noWindowMatchingTitle(
        pid: 1, wanted: "설정", available: ["시작 페이지", "Example Domain"])
    let text = "\(error)"
    #expect(text.contains("설정"))
    #expect(text.contains("시작 페이지"))
    #expect(text.contains("Example Domain"))
}

@Test func noWindowMatchingTitleErrorHandlesEmptyList() {
    let error = EngineError.noWindowMatchingTitle(pid: 1, wanted: "설정", available: [])
    #expect("\(error)".contains(L10n.string("error.engine.no_windows_open")))
}
