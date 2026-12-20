import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private let launch = Date(timeIntervalSince1970: 1_800_000_000)
private let laptop = DisplayConfiguration(kinds: [.laptop])
private let desk = DisplayConfiguration(kinds: [.laptop, .horizontal])
private let deskWide = DisplayConfiguration(kinds: [.laptop, .horizontal, .vertical])

private func setup(_ configuration: DisplayConfiguration) -> DisplaySetup {
    DisplaySetup(
        configuration: configuration,
        connected: Set((1...UInt32(configuration.kinds.count)).map { $0 }), mirrorGroups: [])
}

private let mirrored = DisplaySetup(configuration: laptop, connected: [1, 2], mirrorGroups: [[1, 2]])

private let longAgo: TimeInterval = -13 * 3600

private func at(_ seconds: TimeInterval) -> Date { launch.addingTimeInterval(seconds) }

private func candidate(usedAt seconds: TimeInterval?, hasVersion: Bool = true) -> AutoArrangeCandidate {
    AutoArrangeCandidate(setting: "dev", hasVersion: hasVersion, lastUsed: seconds.map(at))
}

private func pastStartup() -> AutoArrangePolicy {
    var policy = AutoArrangePolicy(launchedAt: launch, setup: setup(laptop))
    policy.tick(at: at(30))
    return policy
}

private func settle(
    _ policy: inout AutoArrangePolicy, to target: DisplaySetup,
    at seconds: TimeInterval, candidate: AutoArrangeCandidate?
) -> AutoArrangeOutcome {
    _ = policy.displayChanged(isRunning: false, at: at(seconds))
    return policy.settled(target, at: at(seconds + 5), candidate: candidate)
}

private func change(
    _ policy: inout AutoArrangePolicy, to configuration: DisplayConfiguration,
    at seconds: TimeInterval, candidate: AutoArrangeCandidate?
) -> AutoArrangeDecision {
    settle(&policy, to: setup(configuration), at: seconds, candidate: candidate).decision
}

private func applies(
    _ configuration: DisplayConfiguration, _ placement: ArrangePlacement = .version,
    continuing: Bool = false
) -> AutoArrangeDecision {
    .apply(ArrangeJob(
        setting: "dev", configuration: configuration, placement: placement, continuing: continuing))
}

private func asks(
    _ configuration: DisplayConfiguration, _ placement: ArrangePlacement = .version
) -> AutoArrangeDecision {
    .ask(PendingAsk(setting: "dev", configuration: configuration, placement: placement))
}

@Test func aSettingUsedWithinTwelveHoursApplies() {
    var policy = pastStartup()

    let decision = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 105 - 12 * 3600))

    #expect(decision == applies(desk))
    #expect(policy.isArranging("dev"))
}

@Test func aSettingUsedLongerAgoAsks() {
    var policy = pastStartup()

    let decision = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 104 - 12 * 3600))

    #expect(decision == asks(desk))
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

@Test func settlingOnTheSameConfigurationOnlyPutsWindowsBack() {
    var policy = pastStartup()

    let decision = change(&policy, to: laptop, at: 100, candidate: candidate(usedAt: 90))

    #expect(decision == applies(laptop, .restoring))
}

@Test func changesInTheFirstThirtySecondsOnlySetTheBaseline() {
    var policy = AutoArrangePolicy(launchedAt: launch, setup: setup(laptop))

    let early = change(&policy, to: desk, at: 10, candidate: candidate(usedAt: 0))
    policy.tick(at: at(30))
    let baseline = policy.baseline
    let same = change(&policy, to: desk, at: 40, candidate: nil)
    let later = change(&policy, to: laptop, at: 60, candidate: candidate(usedAt: 0))

    #expect(early == .nothing)
    #expect(baseline == desk)
    #expect(same == .nothing)
    #expect(later == applies(laptop))
}

@Test func unsettledScreensAtThirtySecondsWaitForTheFirstStableConfiguration() {
    var policy = AutoArrangePolicy(launchedAt: launch, setup: setup(laptop))
    _ = policy.displayChanged(isRunning: false, at: at(25))
    policy.tick(at: at(30))
    #expect(policy.baseline == nil)

    let decision = policy.settled(setup(desk), at: at(33), candidate: candidate(usedAt: 0)).decision

    #expect(decision == .nothing)
    #expect(policy.baseline == desk)
}

@Test func lockingDuringStartupRestartsTheThirtySecondsAfterUnlock() {
    var policy = AutoArrangePolicy(launchedAt: launch, setup: setup(laptop))
    _ = policy.paused(.locked)
    policy.tick(at: at(30))
    #expect(policy.baseline == nil)

    let resumed = policy.resumed([.locked], at: at(100))
    let decision = policy.settled(setup(laptop), at: at(105), candidate: candidate(usedAt: 0)).decision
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
        setup(desk), at: at(205), candidate: candidate(usedAt: 205 - 12 * 3600)).decision

    #expect(whileLocked == .nothing)
    #expect(baseline == laptop)
    #expect(resumed)
    #expect(afterUnlock == applies(desk))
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
    _ = policy.displayChanged(isRunning: true, at: at(100))

    let decision = policy.settled(setup(desk), at: at(105), candidate: candidate(usedAt: 90)).decision

    #expect(decision == .nothing)
    #expect(policy.baseline == desk)
}

@Test func finishingOffersUndoForTenMinutes() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))

    let offer = policy.finishArranging(at: at(110))

    #expect(offer?.undo == UndoOffer(setting: "dev", expiresAt: at(710)))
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
    #expect(accepted == ArrangeJob(setting: "dev", configuration: desk))
    #expect(policy.isArranging("dev"))
    #expect(policy.pending == nil)
}

@Test func aChangeDuringArrangingStopsItAndDecidesAgainFromTheOriginalBaseline() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))

    let stops = policy.displayChanged(isRunning: false, at: at(110))
    let interrupted = policy.arranging?.isInterrupted
    let outcome = policy.settled(setup(deskWide), at: at(120), candidate: candidate(usedAt: 90))

    #expect(stops)
    #expect(interrupted == true)
    #expect(outcome.decision == applies(deskWide, continuing: true))
    #expect(outcome.ended == nil)
    #expect(policy.arranging?.base == setup(laptop))
}

@Test func anInterruptedPlacementIsOnePlacementWithOneUndo() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.displayChanged(isRunning: false, at: at(110))
    let continued = policy.settled(setup(deskWide), at: at(120), candidate: candidate(usedAt: 90))
    let undoWhileContinuing = policy.undoOffer(at: at(121))

    let ended = policy.finishArranging(at: at(130))

    #expect(continued.ended == nil)
    #expect(undoWhileContinuing == nil)
    #expect(ended?.undo == UndoOffer(setting: "dev", expiresAt: at(730)))
    #expect(policy.finishArranging(at: at(131)) == nil)
}

@Test func anInterruptedPlacementThatStopsMovingEndsWithItsUndo() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: longAgo + 100))
    #expect(policy.pending != nil)
    _ = policy.acceptAsk(current: desk, isRunning: false)
    _ = policy.displayChanged(isRunning: false, at: at(110))

    let outcome = policy.settled(setup(deskWide), at: at(120), candidate: candidate(usedAt: longAgo))

    #expect(outcome.decision == asks(deskWide))
    #expect(outcome.ended?.undo == UndoOffer(setting: "dev", expiresAt: at(720)))
    #expect(policy.arranging == nil)
}

@Test func returningToThePreviousScreensWithinSixtySecondsAsks() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.finishArranging(at: at(110))

    let back = change(&policy, to: laptop, at: 160, candidate: candidate(usedAt: 110))
    let stillAsking = change(&policy, to: deskWide, at: 200, candidate: candidate(usedAt: 110))
    let calm = change(&policy, to: desk, at: 265, candidate: candidate(usedAt: 110))

    #expect(back == asks(laptop))
    #expect(stillAsking == asks(deskWide))
    #expect(calm == applies(desk))
}

@Test func returningAfterSixtySecondsAppliesAndAddingAScreenAppliesAtOnce() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.finishArranging(at: at(110))
    let added = change(&policy, to: deskWide, at: 120, candidate: candidate(usedAt: 110))
    _ = policy.finishArranging(at: at(130))

    let late = change(&policy, to: desk, at: 191, candidate: candidate(usedAt: 130))

    #expect(added == applies(deskWide))
    #expect(late == applies(desk))
}

@Test func aChangeAfterALockIsNotAPingPong() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.finishArranging(at: at(110))
    _ = policy.paused(.locked)
    _ = policy.displayChanged(isRunning: false, at: at(120))
    _ = policy.resumed([.locked], at: at(130))

    let decision = policy.settled(setup(laptop), at: at(135), candidate: candidate(usedAt: 110))

    #expect(decision.decision == applies(laptop))
}

@Test func mirroringBecomesTheNewBaselineWithoutArranging() {
    var policy = AutoArrangePolicy(
        launchedAt: launch,
        setup: DisplaySetup(configuration: desk, connected: [1, 2], mirrorGroups: []))
    policy.tick(at: at(30))
    _ = policy.finishArranging(at: at(31))

    let mirroring = settle(&policy, to: mirrored, at: 100, candidate: candidate(usedAt: 90))
    let baseline = policy.baseline
    let unmirroring = settle(
        &policy, to: DisplaySetup(configuration: desk, connected: [1, 2], mirrorGroups: []),
        at: 200, candidate: candidate(usedAt: 90))

    #expect(mirroring.decision == .nothing)
    #expect(baseline == laptop)
    #expect(unmirroring.decision == .nothing)
    #expect(policy.baseline == desk)
}

@Test func mirroringDropsUndoAndThePendingNotice() {
    var policy = AutoArrangePolicy(
        launchedAt: launch,
        setup: DisplaySetup(configuration: desk, connected: [1, 2], mirrorGroups: []))
    policy.tick(at: at(30))
    _ = change(&policy, to: deskWide, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.finishArranging(at: at(110))
    _ = settle(
        &policy, to: DisplaySetup(configuration: desk, connected: [1, 2, 3], mirrorGroups: [[2, 3]]),
        at: 200, candidate: candidate(usedAt: 90))

    #expect(policy.undoOffer(at: at(206)) == nil)
}

@Test func anUnseenDisplayAsksWithoutHoldingLaterChanges() {
    var policy = pastStartup()

    let unknown = change(
        &policy, to: desk, at: 100,
        candidate: AutoArrangeCandidate(
            setting: "dev", hasVersion: true, lastUsed: at(90), hasUnseenDisplay: true))
    let next = change(&policy, to: laptop, at: 120, candidate: candidate(usedAt: 90))

    #expect(unknown == asks(desk))
    #expect(next == applies(laptop))
}

@Test func comingBackWithLeavePositionsUsesThem() {
    var policy = pastStartup()
    let screens = [screen(.laptop, x: 0)]
    var returns = ReturnPositions()
    returns.leave(Departure(
        snapshot: PositionSnapshot(screens: screens, frames: [7: CGRect(x: 0, y: 25, width: 500, height: 400)]),
        leftAt: at(100), owner: "dev", versionEditedAt: nil))
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.finishArranging(at: at(110))

    let canReturn = returns.departure(
        returningTo: laptop, at: at(1000), owner: "dev", versionEditedAt: nil) != nil
    let decision = change(
        &policy, to: laptop, at: 995,
        candidate: AutoArrangeCandidate(
            setting: "dev", hasVersion: true, lastUsed: at(110), canReturn: canReturn))
    let lateReturn = returns.departure(
        returningTo: laptop, at: at(100 + 12 * 3600 + 1), owner: "dev", versionEditedAt: nil)

    #expect(decision == applies(laptop, .returning))
    #expect(lateReturn == nil)
}

@Test func windowsMovedByMacOSOnTheSameScreensGoBackWithoutANewUndo() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.finishArranging(at: at(110))

    let restore = change(&policy, to: desk, at: 200, candidate: candidate(usedAt: 110))
    let undoKept = policy.undoOffer(at: at(206))
    let ended = policy.finishArranging(at: at(207))

    #expect(restore == applies(desk, .restoring))
    #expect(undoKept != nil)
    #expect(ended?.undo == nil)
    #expect(policy.undoOffer(at: at(208)) == undoKept)
}

@Test func sameScreensAskToRestoreOnceAndKeepAnExistingNotice() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: longAgo))

    let kept = change(&policy, to: desk, at: 200, candidate: candidate(usedAt: longAgo))
    policy.dropPending()
    let restoreAsk = change(&policy, to: desk, at: 300, candidate: candidate(usedAt: longAgo))
    let accepted = policy.acceptAsk(current: desk, isRunning: false)

    #expect(kept == .nothing)
    #expect(policy.pending == nil)
    #expect(restoreAsk == asks(desk, .restoring))
    #expect(accepted == ArrangeJob(setting: "dev", configuration: desk, placement: .restoring))
}

@Test func aHeldMouseDelaysMovingUntilOneSecondAfterRelease() {
    var gate = MouseGate()
    var free = MouseGate()

    let held = gate.movesAt(isHeld: true, at: at(0))
    let released = gate.movesAt(isHeld: false, at: at(2))
    let stillWaiting = gate.movesAt(isHeld: false, at: at(2.5))
    let heldAgain = gate.movesAt(isHeld: true, at: at(2.7))
    let releasedAgain = gate.movesAt(isHeld: false, at: at(4))

    #expect(free.movesAt(isHeld: false, at: at(0)) == at(0))
    #expect(held == nil)
    #expect(released == at(3))
    #expect(stillWaiting == at(3))
    #expect(heldAgain == nil)
    #expect(releasedAgain == at(5))
}

@Test func aRestartedPolicyHasNoUndoAndNoPendingNotice() {
    var policy = pastStartup()
    _ = change(&policy, to: desk, at: 100, candidate: candidate(usedAt: 90))
    _ = policy.finishArranging(at: at(110))
    _ = change(&policy, to: laptop, at: 200, candidate: candidate(usedAt: longAgo))
    #expect(policy.pending != nil)

    let restarted = AutoArrangePolicy(launchedAt: at(300), setup: setup(laptop))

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

private func screen(_ kind: ScreenKind, x: CGFloat) -> ActiveScreen {
    let frame = CGRect(x: x, y: 0, width: 1000, height: 800)
    return ActiveScreen(
        kind: kind, display: DisplayInfo(visibleFrame: frame, primaryMaxY: 800), frame: frame)
}
