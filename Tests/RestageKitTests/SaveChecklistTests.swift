import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private func screen(_ kind: ScreenKind, _ items: [ItemDraft], x: CGFloat = 0) -> ScreenDraft {
    ScreenDraft(
        kind: kind, area: CGSize(width: 1512, height: 982), center: CGPoint(x: 756 + x, y: 491),
        items: items)
}

private func captured(_ screens: [ScreenDraft]) -> WorkspaceDraft {
    WorkspaceDraft(name: "dev", screens: screens)
}

private func inPlace(_ screens: [ScreenDraft], manual: Bool) -> InPlaceVersion {
    InPlaceVersion(
        version: VersionDraft(editedAt: Date(timeIntervalSince1970: 1), screens: screens),
        isManual: manual)
}

private func minimized(_ app: String) -> ItemDraft {
    var item = ItemDraft.app(app, slot: .leftHalf)
    item.isMinimized = true
    return item
}

private func hidden(_ app: String) -> ItemDraft {
    var item = ItemDraft.app(app, slot: .rightHalf)
    item.isHidden = true
    return item
}

private func checked(_ rows: [ChecklistRow]) -> [String] {
    rows.filter(\.isChecked).map(\.item.app)
}

@Test func theFirstSaveStartsWithEveryOpenWindowChecked() {
    let now = captured([screen(.laptop, [
        .app("Cursor", slot: .full),
        .browser("Safari", slot: .rightHalf, tabs: ["https://a.com", "https://b.com"]),
    ])])

    let rows = SaveChecklist.rows(captured: now, inPlace: nil)

    #expect(checked(rows) == ["Cursor", "Safari"])
    #expect(rows[1].tabs.allSatisfy { $0.isChecked })
}

@Test func savingAgainChecksOnlyWhatTheVersionHolds() {
    let now = captured([screen(.laptop, [
        .app("Cursor", slot: .full),
        .app("Slack", slot: .leftHalf),
        .browser("Safari", slot: .rightHalf, tabs: ["https://a.com/", "https://new.com"]),
    ])])
    let stored = inPlace([screen(.laptop, [
        .app("Cursor", slot: .leftHalf),
        .browser("Safari", slot: .rightHalf, tabs: ["https://a.com"]),
    ])], manual: true)

    let rows = SaveChecklist.rows(captured: now, inPlace: stored)

    #expect(checked(rows) == ["Cursor", "Safari"])
    #expect(rows[0].item.slot == .full)
    #expect(rows[2].tabs.map(\.isChecked) == [true, false])
}

@Test func anAutoVersionInPlaceStillChecksEverything() {
    let now = captured([screen(.laptop, [.app("Cursor", slot: .full), .app("Slack", slot: .leftHalf)])])
    let stored = inPlace([screen(.laptop, [.app("Cursor", slot: .full)])], manual: false)

    #expect(checked(SaveChecklist.rows(captured: now, inPlace: stored)) == ["Cursor", "Slack"])
}

@Test func minimizedAndHiddenWindowsStartCheckedOnlyWhenTheVersionHoldsThem() {
    let now = captured([screen(.laptop, [
        minimized("Notes"), hidden("Music"), minimized("Mail"), hidden("Photos"),
    ])])
    let stored = inPlace([screen(.laptop, [
        .app("Notes", slot: .q1), .app("Music", slot: .q2),
    ])], manual: false)

    let rows = SaveChecklist.rows(captured: now, inPlace: stored)

    #expect(checked(rows) == ["Notes", "Music"])
    #expect(rows.map(\.state) == [.minimized, .hidden, .minimized, .hidden])
    #expect(rows[0].item.slot == .q1)
    #expect(rows[1].item.slot == .q2)
    #expect(checked(SaveChecklist.rows(captured: now, inPlace: nil)).isEmpty)
}

@Test func closedItemsOfTheVersionShowCheckedAndKeepTheirPlace() throws {
    let now = captured([
        screen(.laptop, [.app("Cursor", slot: .full)]),
        screen(.horizontal, [], x: 2000),
    ])
    let stored = inPlace([
        screen(.laptop, [.app("Cursor", slot: .full)]),
        screen(.horizontal, [.app("Figma", slot: .rightHalf)], x: 2000),
    ], manual: true)

    let rows = SaveChecklist.rows(captured: now, inPlace: stored)
    let closed = try #require(rows.first { $0.state == .closed })

    #expect(closed.item.app == "Figma")
    #expect(closed.isChecked)
    #expect(closed.screen == 1)
    let saved = SaveChecklist.draft(from: rows, of: now)
    #expect(saved.screens[1].items.map(\.app) == ["Figma"])
    #expect(saved.screens[1].items.first?.slot == .rightHalf)
}

@Test func checkingABrowserWindowOutsideTheVersionChecksAllItsTabs() {
    let now = captured([screen(.laptop, [
        .app("Cursor", slot: .full),
        .browser("Chrome", slot: .rightHalf, tabs: ["https://a.com", "https://b.com"]),
    ])])
    let stored = inPlace([screen(.laptop, [.app("Cursor", slot: .full)])], manual: true)

    var rows = SaveChecklist.rows(captured: now, inPlace: stored)
    #expect(!rows[1].isChecked)
    #expect(rows[1].tabs.allSatisfy { !$0.isChecked })

    rows[1].setChecked(true)

    #expect(rows[1].tabs.allSatisfy { $0.isChecked })
    #expect(SaveChecklist.draft(from: rows, of: now).screens[0].items[1].tabs == [
        "https://a.com", "https://b.com",
    ])
}

@Test func uncheckedTabsAreLeftOutOfTheSavedWindow() {
    let now = captured([screen(.laptop, [
        .browser("Chrome", slot: .full, tabs: ["https://a.com", "https://b.com"]),
    ])])
    var rows = SaveChecklist.rows(captured: now, inPlace: nil)
    rows[0].tabs[1].isChecked = false

    #expect(SaveChecklist.draft(from: rows, of: now).screens[0].items[0].tabs == ["https://a.com"])
}

@Test func savingAgainKeepsTheFolderTheVersionOpens() {
    var stored = ItemDraft.app("Cursor", slot: .full)
    stored.open = "~/src/restage"
    let now = captured([screen(.laptop, [.app("Cursor", slot: .leftHalf)])])

    let rows = SaveChecklist.rows(
        captured: now, inPlace: inPlace([screen(.laptop, [stored])], manual: true))

    #expect(rows[0].item.open == "~/src/restage")
    #expect(rows[0].item.slot == .leftHalf)
}
