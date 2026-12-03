import Testing
@testable import RestageKit

private func candidates(_ pairs: [(String, String)]) -> [WindowIdentity.Candidate] {
    pairs.map { WindowIdentity.Candidate(app: $0.0, title: $0.1) }
}

@Test func singleWindowNeedsNoTitle() {
    let result = WindowIdentity.select(candidates([("Safari", "시작 페이지")]))
    #expect(result.kept == [0])
    #expect(result.needsTitle.isEmpty)
    #expect(result.byOrderByApp.isEmpty)
}

@Test func distinctTitlesAreAllKeptWithTitles() {
    let result = WindowIdentity.select(
        candidates([("Cursor", "restage"), ("Cursor", "internkim")]))
    #expect(result.kept == [0, 1])
    #expect(result.needsTitle == [0, 1])
    #expect(result.byOrderByApp.isEmpty)
}

/// Windows that titles cannot tell apart are not dropped. They are placed in order.
@Test func indistinguishableWindowsAreAllKeptByOrder() {
    let result = WindowIdentity.select(
        candidates([("Claude", ""), ("Claude", ""), ("Claude", ""), ("Claude", "")]))
    #expect(result.kept == [0, 1, 2, 3])
    #expect(result.needsTitle.isEmpty)
    #expect(result.byOrderByApp == ["Claude": 4])
}

@Test func duplicateTitlesGoByOrder() {
    let result = WindowIdentity.select(
        candidates([("Safari", "Example Domain"), ("Safari", "Example Domain")]))
    #expect(result.kept == [0, 1])
    #expect(result.needsTitle.isEmpty)
    #expect(result.byOrderByApp == ["Safari": 2])
}

/// Windows with a title match by title, those without by order. Mixing is fine.
@Test func mixedTitlesKeepEveryoneAndTitleTheIdentifiableOnes() {
    let result = WindowIdentity.select(
        candidates([("Safari", "문서"), ("Safari", ""), ("Safari", "메일")]))
    #expect(result.kept == [0, 1, 2])
    #expect(result.needsTitle == [0, 2])
    #expect(result.byOrderByApp == ["Safari": 1])
}

@Test func differentAppsDoNotInterfere() {
    let result = WindowIdentity.select(
        candidates([("Safari", ""), ("Notion", ""), ("iTerm", "")]))
    #expect(result.kept == [0, 1, 2])
    #expect(result.byOrderByApp.isEmpty)
}

@Test func sameTitleAcrossAppsIsFine() {
    let result = WindowIdentity.select(
        candidates([("Safari", "GitHub"), ("Google Chrome", "GitHub")]))
    #expect(result.kept == [0, 1])
    #expect(result.needsTitle.isEmpty)
}

@Test func emptyInputYieldsEmptySelection() {
    let result = WindowIdentity.select([])
    #expect(result.kept.isEmpty)
    #expect(result.byOrderByApp.isEmpty)
}

@Test func stableTitleKeepsTheTrailingProjectName() {
    #expect(WindowIdentity.stableTitle("main.swift — restage") == "restage")
    #expect(WindowIdentity.stableTitle("a — b — c") == "c")
    #expect(WindowIdentity.stableTitle("Untitled") == "Untitled")
    #expect(WindowIdentity.stableTitle("ends with — ") == "ends with — ")
}
