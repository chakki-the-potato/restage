import Testing

@testable import RestageKit

private let lookup = TabLookup(app: "Aside")

private func tabs(_ urls: [String]) -> [OpenTab] {
    urls.map { OpenTab(url: $0) }
}

@Test func pairedWindowOpensOnlyMissingTabsAndMovesTheRest() {
    let saved = [SavedBrowserWindow(tabs: ["https://a.com", "https://b.com", "https://c.com"])]
    let current = [tabs(["https://b.com", "https://x.com"]), tabs(["https://a.com", "https://a.com"])]

    let movable = BrowserRunPlanning.plan(
        saved: saved, current: current, lookup: lookup, canMoveTabs: true)
    #expect(movable == [BrowserWindowTask(
        target: .current(0), moves: [TabSource(saved: 0, window: 1, tab: 0)], missing: [2])])

    let fixed = BrowserRunPlanning.plan(
        saved: saved, current: current, lookup: lookup, canMoveTabs: false)
    #expect(fixed == [BrowserWindowTask(target: .current(0), moves: [], missing: [2])])
}

@Test func unpairedWindowIsAlreadyOpenOnlyWhenTabsCannotMove() {
    let saved = [
        SavedBrowserWindow(tabs: ["https://a.com", "https://b.com"]),
        SavedBrowserWindow(tabs: ["https://c.com"]),
    ]
    let current = [tabs(["https://a.com", "https://b.com", "https://c.com"])]

    let fixed = BrowserRunPlanning.plan(
        saved: saved, current: current, lookup: lookup, canMoveTabs: false)
    #expect(fixed[1] == BrowserWindowTask(target: .alreadyOpen, moves: [], missing: []))

    let movable = BrowserRunPlanning.plan(
        saved: saved, current: current, lookup: lookup, canMoveTabs: true)
    #expect(movable[1] == BrowserWindowTask(
        target: .newWindow, moves: [TabSource(saved: 0, window: 0, tab: 2)], missing: []))
}

@Test func tabsClaimedByAnotherPairStayPut() {
    let saved = [
        SavedBrowserWindow(tabs: ["https://a.com"]),
        SavedBrowserWindow(tabs: ["https://a.com", "https://z.com"]),
    ]
    let current = [tabs(["https://a.com"])]

    let plan = BrowserRunPlanning.plan(
        saved: saved, current: current, lookup: lookup, canMoveTabs: true)
    #expect(plan[1] == BrowserWindowTask(target: .newWindow, moves: [], missing: [1]))
}

@Test func fixedPairsWinOverOverlap() {
    let saved = [SavedBrowserWindow(tabs: ["https://a.com"])]
    let current = [tabs(["https://a.com"]), tabs(["https://q.com"])]

    let plan = BrowserRunPlanning.plan(
        saved: saved, current: current, lookup: lookup, fixed: [0: 1], canMoveTabs: false)
    #expect(plan == [BrowserWindowTask(target: .current(1), moves: [], missing: [])])
}

@Test func reorderMovesSavedTabsToTheEndInSavedOrder() {
    #expect(BrowserRunPlanning.reorder(matched: [0: 0, 2: 1], tabCount: 3).isEmpty)
    #expect(BrowserRunPlanning.reorder(matched: [0: 1, 2: 0], tabCount: 3) == [2, 0])
}
