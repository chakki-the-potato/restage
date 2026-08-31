import Testing
@testable import RestageKit

private func windows(_ triples: [(String, String, String)]) -> [CloseSelection.Candidate] {
    triples.map { CloseSelection.Candidate(app: $0.0, bundleID: $0.1, title: $0.2) }
}

private let cursorTwo = windows([
    ("Cursor", "com.todesktop.230313mzl4w4u92", "main.swift — restage"),
    ("Cursor", "com.todesktop.230313mzl4w4u92", "index.ts — internkim"),
])

@Test func closeRowLabelIsAppNameWhenAppHasOneWindow() {
    let rows = CloseSelection.rows(for: windows([("Safari", "com.apple.Safari", "시작 페이지")]))
    #expect(rows.map(\.label) == ["Safari"])
    #expect(rows.map(\.index) == [0])
    #expect(rows.map(\.startsApp) == [true])
}

@Test func closeRowLabelUsesTitleWhenWindowsAreDistinct() {
    let rows = CloseSelection.rows(for: cursorTwo)
    #expect(rows.map(\.label) == ["Cursor · restage", "Cursor · internkim"])
    #expect(rows.map(\.startsApp) == [true, false])
}

@Test func closeRowLabelFallsBackToOrdinalWhenTitlesCollide() {
    let rows = CloseSelection.rows(for: windows([
        ("Claude", "com.anthropic.claudefordesktop", ""),
        ("Claude", "com.anthropic.claudefordesktop", ""),
        ("Claude", "com.anthropic.claudefordesktop", "Claude"),
    ]))
    #expect(rows.map(\.label) == ["Claude 1", "Claude 2", "Claude · Claude"])
}

@Test func closeRowLabelShortensLongTitles() {
    let long = String(repeating: "가", count: 40)
    let rows = CloseSelection.rows(for: windows([
        ("Notion", "notion.id", long),
        ("Notion", "notion.id", "회의록"),
    ]))
    #expect(rows[0].label == "Notion · " + String(repeating: "가", count: 24) + "…")
    #expect(rows[1].label == "Notion · 회의록")
}

@Test func closeRowsGroupWindowsOfTheSameApp() {
    let rows = CloseSelection.rows(for: windows([
        ("Cursor", "cursor.id", "a — one"),
        ("Safari", "com.apple.Safari", "시작 페이지"),
        ("Cursor", "cursor.id", "b — two"),
    ]))
    #expect(rows.map(\.index) == [0, 2, 1])
    #expect(rows.map(\.startsApp) == [true, false, true])
    #expect(rows.map(\.bundleID) == ["cursor.id", "cursor.id", "com.apple.Safari"])
}

@Test func closePlanQuitsAppWhenEveryWindowIsSelected() {
    let plan = CloseSelection.plan(selected: [0, 1], among: cursorTwo)
    #expect(plan.quitting == ["com.todesktop.230313mzl4w4u92"])
    #expect(plan.closing.isEmpty)
}

@Test func closePlanClosesWindowsWhenOnlySomeAreSelected() {
    let plan = CloseSelection.plan(selected: [1], among: cursorTwo)
    #expect(plan.quitting.isEmpty)
    #expect(plan.closing == [1])
}

@Test func closePlanNeverQuitsFinder() {
    let plan = CloseSelection.plan(selected: [0, 1], among: windows([
        ("Finder", "com.apple.finder", "다운로드"),
        ("Finder", "com.apple.finder", "문서"),
    ]))
    #expect(plan.quitting.isEmpty)
    #expect(plan.closing == [0, 1])
}

@Test func closePlanIsEmptyWhenNothingIsSelected() {
    let plan = CloseSelection.plan(selected: [], among: cursorTwo)
    #expect(plan.quitting.isEmpty)
    #expect(plan.closing.isEmpty)
}

@Test func closePlanMixesQuittingAndClosing() {
    let plan = CloseSelection.plan(selected: [0, 1, 2], among: windows([
        ("Safari", "com.apple.Safari", "시작 페이지"),
        ("Cursor", "cursor.id", "a — one"),
        ("Cursor", "cursor.id", "b — two"),
        ("Cursor", "cursor.id", "c — three"),
    ]))
    #expect(plan.quitting == ["com.apple.Safari"])
    #expect(plan.closing == [1, 2])
}

@Test func closePlanSortsClosingIndicesAcrossInterleavedApps() {
    let plan = CloseSelection.plan(selected: [1, 2], among: windows([
        ("Safari", "com.apple.Safari", "시작 페이지"),
        ("Cursor", "cursor.id", "a — one"),
        ("Safari", "com.apple.Safari", "다른 페이지"),
        ("Cursor", "cursor.id", "b — two"),
    ]))
    #expect(plan.quitting.isEmpty)
    #expect(plan.closing == [1, 2])
}

@Test func closeRowLabelIsAppNameWhenOnlyOneWindowIsUnnamed() {
    let rows = CloseSelection.rows(for: windows([
        ("Cursor", "cursor.id", ""),
        ("Cursor", "cursor.id", "a — one"),
    ]))
    #expect(rows.map(\.label) == ["Cursor", "Cursor · one"])
}
