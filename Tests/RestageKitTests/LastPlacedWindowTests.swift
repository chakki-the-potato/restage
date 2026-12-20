import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private let desk = DisplayConfiguration(kinds: [.laptop, .horizontal])

private func place(_ app: String) -> PlannedItem {
    .place(Placement(app: AppID(app), slot: .full, target: .zero))
}

@Test func theRememberedWindowComesFirstAndTheRestKeepFrontOrder() {
    #expect(LastPlacedOrder.ordered([11, 22, 33], preferring: 33) == [2, 0, 1])
    #expect(LastPlacedOrder.ordered([11, nil, 33], preferring: 44) == [0, 1, 2])
    #expect(LastPlacedOrder.ordered([11, 22], preferring: nil) == [0, 1])
}

@Test func aRelaunchedAppForgetsTheRememberedWindow() {
    let placed = PlacedWindow(windowID: 42, session: "100-1.0")

    #expect(LastPlacedOrder.remembered(placed, session: "100-1.0") == 42)
    #expect(LastPlacedOrder.remembered(placed, session: "200-2.0") == nil)
    #expect(LastPlacedOrder.remembered(placed, session: nil) == nil)
    #expect(LastPlacedOrder.remembered(nil, session: "100-1.0") == nil)
}

@Test func plannedAndSavedItemsShareTheirKeys() {
    let items: [PlannedItem] = [
        place("Terminal"),
        .tabs(TabPlan(app: AppID("Safari"), window: .existing, slot: .full, target: nil, tabs: [])),
        place("Notes"), place("Terminal"),
    ]
    let draft = WorkspaceDraft(name: "dev", screens: [
        ScreenDraft(kind: .laptop, area: CGSize(width: 1512, height: 982), center: .zero, items: [
            .app("Terminal", slot: .full), .browser("Safari", slot: .full, tabs: []),
            .app("Notes", slot: .full), .app("Terminal", slot: .full),
        ]),
        ScreenDraft(kind: .horizontal, area: CGSize(width: 2560, height: 1440), center: .zero, items: []),
    ])

    let planned: [PlacedItemKey?] = items.indices.map {
        PlacedItemKey.planned(at: $0, in: items, screen: "L", configuration: desk)
    }

    #expect(planned[1] == nil)
    #expect(planned.compactMap { $0 } == PlacedItemKey.drafted(in: draft).map(\.key))
    #expect(planned[3]?.ordinal == 1)
}

@Test func placingKeepsOneItemPerWindowAndFollowsTheSetting() {
    let first = PlacedItemKey(configuration: desk, screen: "L", app: "Terminal", ordinal: 0)
    let second = PlacedItemKey(configuration: desk, screen: "L", app: "Terminal", ordinal: 1)
    let window = PlacedWindow(windowID: 7, session: "s")

    let state = RestageState()
        .placing(window, for: first, in: "dev")
        .placing(window, for: second, in: "dev")

    #expect(state.placedWindow(for: first, in: "dev") == nil)
    #expect(state.placedWindow(for: second, in: "dev") == window)
    #expect(state.renaming("dev", to: "work").placedWindow(for: second, in: "work") == window)
    #expect(state.forgetting("dev").placedWindows.isEmpty)
}

@Test func anOlderStateFileWithoutPlacedWindowsStillLoads() throws {
    let json = #"{"arrivedTabs": [], "lastUse": {}, "seenDisplays": {}}"#

    let state = try JSONDecoder().decode(RestageState.self, from: Data(json.utf8))

    #expect(state.placedWindows.isEmpty)
}
