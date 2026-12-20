import Foundation
import Testing

@testable import RestageKit

private let launch = Date(timeIntervalSince1970: 1_800_000_000)
private let laptop = DisplayConfiguration(kinds: [.laptop])
private let desk = DisplayConfiguration(kinds: [.laptop, .horizontal])

private let longAgo: TimeInterval = -13 * 3600

private func at(_ seconds: TimeInterval) -> Date { launch.addingTimeInterval(seconds) }

private func candidate(usedAt seconds: TimeInterval?, hasVersion: Bool = true) -> AutoArrangeCandidate {
    AutoArrangeCandidate(setting: "dev", hasVersion: hasVersion, lastUsed: seconds.map(at))
}

private func pastStartup() -> AutoArrangePolicy {
    var policy = AutoArrangePolicy(launchedAt: launch, configuration: laptop)
    policy.tick(at: at(30))
    return policy
}

private func change(
    _ policy: inout AutoArrangePolicy, to configuration: DisplayConfiguration,
    at seconds: TimeInterval, candidate: AutoArrangeCandidate?
) -> AutoArrangeDecision {
    _ = policy.displayChanged(isRunning: false)
    return policy.settled(configuration, at: at(seconds + 5), candidate: candidate)
}

@Test func aSettingUsedWithinTwelveHoursApplies() {
    var policy = pastStartup()

    let decision = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 105 - 12 * 3600))

    #expect(decision == .apply(setting: "dev", configuration: desk))
    #expect(policy.isArranging("dev"))
}

@Test func aSettingUsedLongerAgoAsks() {
    var policy = pastStartup()

    let decision = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 104 - 12 * 3600))

    #expect(decision == .ask(setting: "dev", configuration: desk))
    #expect(policy.pending == PendingAsk(setting: "dev", configuration: desk))
    #expect(policy.arranging == nil)
}

@Test func aSettingNeverUsedDoesNothing() {
    var policy = pastStartup()

    let decision = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: nil))

    #expect(decision == .nothing)
    #expect(policy.pending == nil)
}

@Test func noVersionOrNoAutoSettingDoesNothing() {
    var policy = pastStartup()

    let missingVersion = change(
        &policy, to: desk, at: 100, candidate: candidate(usedAt: 90, hasVersion: false))
    let missingSetting = change(&policy, to: laptop, at: 200, candidate: nil)

    #expect(missingVersion == .nothing)
    #expect(missingSetting == .nothing)
}

@Test func returningToTheSameConfigurationDoesNothing() {
    var policy = pastStartup()

    let decision = change(&policy, to: laptop, at: 100, candidate: candidate(usedAt: 90))

    #expect(decision == .nothing)
}

@Test func changesInTheFirstThirtySecondsOnlySetTheBaseline() {
    var policy = AutoArrangePolicy(launchedAt: launch, configuration: laptop)

    let early = change(&policy, to: desk, at: 10, candidate: candidate(usedAt: 0))
    policy.tick(at: at(30))
    let baseline = policy.baseline
    let same = change(&policy, to: desk, at: 40, candidate: candidate(usedAt: 0))
    let later = change(&policy, to: laptop, at: 60, candidate: candidate(usedAt: 0))

    #expect(early == .nothing)
    #expect(baseline == desk)
    #expect(same == .nothing)
    #expect(later == .apply(setting: "dev", configuration: laptop))
}

@Test func unsettledScreensAtThirtySecondsWaitForTheFirstStableConfiguration() {
    var policy = AutoArrangePolicy(launchedAt: launch, configuration: laptop)
    _ = policy.displayChanged(isRunning: false)
    policy.tick(at: at(30))
    #expect(policy.baseline == nil)

    let decision = policy.settled(desk, at: at(33), candidate: candidate(usedAt: 0))

    #expect(decision == .nothing)
    #expect(policy.baseline == desk)
}

@Test func lockingDuringStartupRestartsTheThirtySecondsAfterUnlock() {
    var policy = AutoArrangePolicy(launchedAt: launch, configuration: laptop)
    _ = policy.paused(.locked)
    policy.tick(at: at(30))
    #expect(policy.baseline == nil)

    let resumed = policy.resumed([.locked], at: at(100))
    let decision = policy.settled(laptop, at: at(105), candidate: candidate(usedAt: 0))
    #expect(resumed)
    #expect(decision == .nothing)
    policy.tick(at: at(129))
    #expect(policy.baseline == nil)
    policy.tick(at: at(130))
    #expect(policy.baseline == laptop)
}

@Test func whileLockedNothingHappensAndAfterUnlockTheStableConfigurationDecides() {
    var policy = pastStartup()
    _ = policy.paused(.locked)

    let whileLocked = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    let baseline = policy.baseline
    let resumed = policy.resumed([.locked], at: at(200))
    let afterUnlock = policy.settled(
        desk, at: at(205), candidate: candidate(usedAt: 205 - 12 * 3600))

    #expect(whileLocked == .nothing)
    #expect(baseline == laptop)
    #expect(resumed)
    #expect(afterUnlock == .apply(setting: "dev", configuration: desk))
}

@Test func everyPauseMustEndBeforeResuming() {
    var policy = pastStartup()
    _ = policy.paused(.locked)
    _ = policy.paused(.displaysAsleep)

    let first = policy.resumed([.locked], at: at(100))
    let stillPaused = policy.isPaused
    let second = policy.resumed([.displaysAsleep], at: at(101))

    #expect(!first)
    #expect(stillPaused)
    #expect(second)
}

@Test func aChangeDuringARunIsNotArrangedButBecomesTheBaseline() {
    var policy = pastStartup()
    _ = policy.displayChanged(isRunning: true)

    let decision = policy.settled(desk, at: at(105), candidate: candidate(usedAt: 90))

    #expect(decision == .nothing)
    #expect(policy.baseline == desk)
}

@Test func finishingOffersUndoForTenMinutes() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))

    let offer = policy.finishArranging(at: at(110))

    #expect(offer == UndoOffer(setting: "dev", expiresAt: at(710)))
    #expect(policy.undoOffer(at: at(709)) != nil)
    #expect(policy.undoOffer(at: at(710)) == nil)
}

@Test func aRunOrSaveDropsUndoAndThePendingNotice() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.finishArranging(at: at(110))
    _ = change(&policy, to: laptop, at: 200, candidate: candidate(usedAt: longAgo))
    #expect(policy.pending != nil)

    policy.runOrSaveHappened()

    #expect(policy.pending == nil)
    #expect(policy.undoOffer(at: at(220)) == nil)
}

@Test func theNextConfigurationChangeDropsUndo() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.finishArranging(at: at(110))

    _ = change(&policy, to: laptop, at: 200, candidate: nil)

    #expect(policy.undoOffer(at: at(210)) == nil)
}

@Test func acceptingTheNoticeArrangesOnlyForTheConfigurationItAskedAbout() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: longAgo))

    let duringRun = policy.acceptAsk(current: desk, isRunning: true)
    let otherScreens = policy.acceptAsk(current: laptop, isRunning: false)
    let accepted = policy.acceptAsk(current: desk, isRunning: false)

    #expect(duringRun == nil)
    #expect(otherScreens == nil)
    #expect(accepted == PendingAsk(setting: "dev", configuration: desk))
    #expect(policy.isArranging("dev"))
    #expect(policy.pending == nil)
}

@Test func aChangeDuringArrangingStopsItAndDecidesAgainFromTheOriginalBaseline() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))

    let stops = policy.displayChanged(isRunning: false)
    let interrupted = policy.arranging?.isInterrupted
    let decision = policy.settled(laptop, at: at(120), candidate: candidate(usedAt: 90))
    let offer = policy.finishArranging(at: at(120))

    #expect(stops)
    #expect(interrupted == true)
    #expect(decision == .nothing)
    #expect(offer?.setting == "dev")
}

@Test func aRestartedPolicyHasNoUndoAndNoPendingNotice() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.finishArranging(at: at(110))
    _ = change(&policy, to: laptop, at: 200, candidate: candidate(usedAt: longAgo))
    #expect(policy.pending != nil)

    let restarted = AutoArrangePolicy(launchedAt: at(300), configuration: laptop)

    #expect(restarted.pending == nil)
    #expect(restarted.undoOffer(at: at(300)) == nil)
    #expect(restarted.baseline == nil)
}

@Test func deletingTheAutoSettingHandsItToTheEarliestCreated() {
    let entries = [
        AutoArrangeEntry(name: "a", isOn: false, createdAt: nil),
        AutoArrangeEntry(name: "dev", isOn: true, createdAt: at(0)),
        AutoArrangeEntry(name: "late", isOn: false, createdAt: at(200)),
        AutoArrangeEntry(name: "early", isOn: false, createdAt: at(100)),
    ]

    #expect(AutoArrangeOwnership.owner(among: entries) == "dev")
    #expect(AutoArrangeOwnership.handOver(deleting: "dev", among: entries) == "early")
    #expect(AutoArrangeOwnership.handOver(deleting: "late", among: entries) == nil)
    #expect(AutoArrangeOwnership.handOver(
        deleting: "dev", among: [AutoArrangeEntry(name: "dev", isOn: true, createdAt: nil)]) == nil)
}
