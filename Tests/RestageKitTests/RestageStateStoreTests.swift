import Foundation
import Testing

@testable import RestageKit

private func temporaryStore() -> (store: RestageStateStore, directory: URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("restage-state-\(UUID().uuidString)", isDirectory: true)
    return (RestageStateStore(fileURL: directory.appendingPathComponent("nested/state.json")), directory)
}

private let arrival = ArrivedTab(
    app: "Google Chrome", saved: "https://example.com/login", arrived: "https://example.com/home",
    tabID: "7", session: "s1")

@Test func stateRoundTripsThroughTheFile() throws {
    let (store, directory) = temporaryStore()
    defer { try? FileManager.default.removeItem(at: directory) }

    try store.save(RestageState(arrivedTabs: [arrival]))

    #expect(try store.load() == RestageState(arrivedTabs: [arrival]))
}

@Test func aMissingFileIsEmptyState() throws {
    let (store, directory) = temporaryStore()
    defer { try? FileManager.default.removeItem(at: directory) }

    #expect(try store.load() == RestageState())
}

@Test func aCorruptFileIsAnErrorNamingThePath() throws {
    let (store, directory) = temporaryStore()
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(
        at: store.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("{ not json".utf8).write(to: store.fileURL)

    #expect {
        try store.load()
    } throws: { error in
        guard case RestageStateError.unreadable(let path, _) = error else { return false }
        return path == store.fileURL.path
    }
}

@Test func recordingReplacesTheEntryForTheSameSavedURLAndSkipsSameTabArrivals() throws {
    let (store, directory) = temporaryStore()
    defer { try? FileManager.default.removeItem(at: directory) }
    let newer = ArrivedTab(
        app: "Google Chrome", saved: "https://example.com/login/", arrived: "https://example.com/feed",
        tabID: "9", session: "s2")
    let unchanged = ArrivedTab(
        app: "Google Chrome", saved: "https://b.com", arrived: "https://b.com/?utm_source=x",
        tabID: "3", session: "s2")

    try store.update { $0.recording(arrival) }
    try store.update { $0.recording(newer).recording(unchanged) }

    #expect(try store.load().arrivedTabs == [newer])
}

@Test func lastUseRoundTripsAndFollowsRenameAndDelete() throws {
    let (store, directory) = temporaryStore()
    defer { try? FileManager.default.removeItem(at: directory) }
    let used = Date(timeIntervalSince1970: 1_800_000_000)

    try store.update { $0.using("dev", at: used).using("old", at: used) }
    #expect(try store.load().lastUse == ["dev": used, "old": used])

    try store.update { $0.renaming("dev", to: "work").forgetting("old") }
    #expect(try store.load().lastUse == ["work": used])
}

@Test func seenDisplaysRoundTripAndFollowRenameAndDelete() throws {
    let (store, directory) = temporaryStore()
    defer { try? FileManager.default.removeItem(at: directory) }
    let monitor = DisplayIdentity(vendor: 1552, model: 41040, serial: 7)
    let tv = DisplayIdentity(vendor: 19501, model: 1, serial: nil)
    let sameTV = DisplayIdentity(vendor: 19501, model: 1, serial: nil)

    try store.update { $0.seeing("dev", [monitor]).seeing("dev", [monitor, tv]).seeing("old", [tv]) }
    let loaded = try store.load()
    #expect(loaded.seenDisplays == ["dev": [monitor, tv], "old": [tv]])
    #expect(!loaded.hasUnseenDisplay("dev", among: [monitor, sameTV]))
    #expect(loaded.hasUnseenDisplay("old", among: [monitor, tv]))
    #expect(loaded.hasUnseenDisplay("new", among: [monitor]))

    try store.update { $0.renaming("dev", to: "work").forgetting("old") }
    #expect(try store.load().seenDisplays == ["work": [monitor, tv]])
}
