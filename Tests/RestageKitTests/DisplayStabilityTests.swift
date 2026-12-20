import Foundation
import Testing

@testable import RestageKit

private let start = Date(timeIntervalSince1970: 1_800_000_000)

@Test func aChangeSettlesAfterFiveQuietSeconds() {
    var stability = DisplayStability()
    stability.noteChange(at: start)

    let stableEarly = stability.isStable(at: start.addingTimeInterval(4.9))
    let settledEarly = stability.settle(at: start.addingTimeInterval(4.9))
    let settled = stability.settle(at: start.addingTimeInterval(5))

    #expect(!stableEarly)
    #expect(!settledEarly)
    #expect(settled)
    #expect(!stability.isWaiting)
}

@Test func anotherChangeRestartsTheQuietSeconds() {
    var stability = DisplayStability()
    stability.noteChange(at: start)
    stability.noteChange(at: start.addingTimeInterval(3))

    let settledAtFive = stability.settle(at: start.addingTimeInterval(5))
    let settlesAt = stability.settlesAt
    let settledAtEight = stability.settle(at: start.addingTimeInterval(8))

    #expect(!settledAtFive)
    #expect(settlesAt == start.addingTimeInterval(8))
    #expect(settledAtEight)
}

@Test func noChangeIsAlreadyStable() {
    var stability = DisplayStability()

    let stable = stability.isStable(at: start)
    let settled = stability.settle(at: start)

    #expect(stable)
    #expect(!settled)
}
