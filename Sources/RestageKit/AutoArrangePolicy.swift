import Foundation

public struct AutoArrangeCandidate: Sendable, Equatable {
    public let setting: String
    public let hasVersion: Bool
    public let lastUsed: Date?
    public let hasUnseenDisplay: Bool
    public let canReturn: Bool

    public init(
        setting: String, hasVersion: Bool, lastUsed: Date?, hasUnseenDisplay: Bool = false,
        canReturn: Bool = false
    ) {
        self.setting = setting
        self.hasVersion = hasVersion
        self.lastUsed = lastUsed
        self.hasUnseenDisplay = hasUnseenDisplay
        self.canReturn = canReturn
    }
}

public enum ArrangePlacement: Sendable, Equatable {
    case version
    case returning
    case restoring
}

public struct ArrangeJob: Sendable, Equatable {
    public let setting: String
    public let configuration: DisplayConfiguration
    public let placement: ArrangePlacement
    public let continuing: Bool

    public init(
        setting: String, configuration: DisplayConfiguration, placement: ArrangePlacement = .version,
        continuing: Bool = false
    ) {
        self.setting = setting
        self.configuration = configuration
        self.placement = placement
        self.continuing = continuing
    }
}

public struct PendingAsk: Sendable, Equatable {
    public let setting: String
    public let configuration: DisplayConfiguration
    public let placement: ArrangePlacement

    public init(
        setting: String, configuration: DisplayConfiguration, placement: ArrangePlacement = .version
    ) {
        self.setting = setting
        self.configuration = configuration
        self.placement = placement
    }
}

public enum AutoArrangeDecision: Sendable, Equatable {
    case nothing
    case apply(ArrangeJob)
    case ask(PendingAsk)
}

public struct Arrangement: Sendable, Equatable {
    public let setting: String
    public let configuration: DisplayConfiguration
    public let base: DisplaySetup
    public let placement: ArrangePlacement
    public let offersUndo: Bool
    public var isInterrupted: Bool

    public init(
        setting: String, configuration: DisplayConfiguration, base: DisplaySetup,
        placement: ArrangePlacement, offersUndo: Bool, isInterrupted: Bool = false
    ) {
        self.setting = setting
        self.configuration = configuration
        self.base = base
        self.placement = placement
        self.offersUndo = offersUndo
        self.isInterrupted = isInterrupted
    }
}

public struct ArrangementEnd: Sendable, Equatable {
    public let setting: String
    public let placement: ArrangePlacement
    public let undo: UndoOffer?

    public init(setting: String, placement: ArrangePlacement, undo: UndoOffer?) {
        self.setting = setting
        self.placement = placement
        self.undo = undo
    }
}

public struct AutoArrangeOutcome: Sendable, Equatable {
    public let decision: AutoArrangeDecision
    public let ended: ArrangementEnd?

    public init(decision: AutoArrangeDecision, ended: ArrangementEnd? = nil) {
        self.decision = decision
        self.ended = ended
    }
}

public enum SessionPause: Sendable, Hashable, CaseIterable {
    case locked
    case screenSaver
    case displaysAsleep
    case systemAsleep
}

public struct UndoOffer: Sendable, Equatable {
    public let setting: String
    public let expiresAt: Date

    public init(setting: String, expiresAt: Date) {
        self.setting = setting
        self.expiresAt = expiresAt
    }
}

public struct MouseGate: Sendable, Equatable {
    public static let releaseDelay: TimeInterval = 1

    private var wasHeld = false
    private var releasedAt: Date?

    public init() {}

    public mutating func movesAt(isHeld: Bool, at date: Date) -> Date? {
        guard !isHeld else {
            wasHeld = true
            releasedAt = nil
            return nil
        }
        guard wasHeld else { return date }
        let released: Date = releasedAt ?? date
        releasedAt = released
        return released.addingTimeInterval(Self.releaseDelay)
    }
}

public struct AutoArrangePolicy: Sendable, Equatable {
    public static let startupInterval: TimeInterval = 30
    public static let recentUseInterval: TimeInterval = 12 * 60 * 60
    public static let undoInterval: TimeInterval = 10 * 60
    public static let pingPongInterval: TimeInterval = 60

    private struct Finished: Sendable, Equatable {
        let base: DisplayConfiguration
        let configuration: DisplayConfiguration
        let at: Date
    }

    public private(set) var startupEndsAt: Date?
    public private(set) var pending: PendingAsk?
    public private(set) var arranging: Arrangement?
    private var baselineSetup: DisplaySetup?
    private var pendingBase: DisplaySetup?
    private var undo: UndoOffer?
    private var lastStable: DisplaySetup?
    private var isSettling = false
    private var changeStartedAt: Date?
    private var changedDuringRun = false
    private var pausedSinceSettle = false
    private var pauses: Set<SessionPause> = []
    private var lastFinished: Finished?
    private var askOnlySince: Date?

    public init(launchedAt: Date, setup: DisplaySetup?) {
        lastStable = setup
        startupEndsAt = launchedAt.addingTimeInterval(Self.startupInterval)
    }

    public var baseline: DisplayConfiguration? { baselineSetup?.configuration }

    public var isPaused: Bool { !pauses.isEmpty }

    public func undoOffer(at date: Date) -> UndoOffer? {
        guard let undo, date < undo.expiresAt else { return nil }
        return undo
    }

    public func isArranging(_ setting: String) -> Bool { arranging?.setting == setting }

    public mutating func displayChanged(isRunning: Bool, at date: Date) -> Bool {
        isSettling = true
        if changeStartedAt == nil { changeStartedAt = date }
        if isRunning { changedDuringRun = true }
        return interruptArranging()
    }

    public mutating func paused(_ reason: SessionPause) -> Bool {
        pauses.insert(reason)
        pausedSinceSettle = true
        return interruptArranging()
    }

    public mutating func resumed(_ reasons: Set<SessionPause>, at date: Date) -> Bool {
        guard !pauses.isEmpty else { return false }
        pauses.subtract(reasons)
        guard pauses.isEmpty else { return false }
        isSettling = true
        if baselineSetup == nil {
            startupEndsAt = date.addingTimeInterval(Self.startupInterval)
        }
        return true
    }

    public mutating func tick(at date: Date) {
        guard baselineSetup == nil, !isPaused, !isSettling,
              let ends = startupEndsAt, date >= ends, let lastStable else { return }
        baselineSetup = lastStable
        startupEndsAt = nil
    }

    public mutating func settled(
        _ setup: DisplaySetup, at date: Date, candidate: AutoArrangeCandidate?
    ) -> AutoArrangeOutcome {
        isSettling = false
        guard !isPaused else { return AutoArrangeOutcome(decision: .nothing) }
        let changedAt: Date = changeStartedAt ?? date
        let wasPaused: Bool = pausedSinceSettle
        changeStartedAt = nil
        pausedSinceSettle = false
        lastStable = setup

        guard let baselineSetup else {
            if let ends = startupEndsAt, date >= ends {
                self.baselineSetup = setup
                startupEndsAt = nil
            }
            changedDuringRun = false
            return AutoArrangeOutcome(decision: .nothing)
        }

        let interrupted: Arrangement? = arranging?.isInterrupted == true ? arranging : nil
        let reference: DisplaySetup = interrupted?.base ?? baselineSetup
        self.baselineSetup = setup

        if changedDuringRun {
            changedDuringRun = false
            return outcome(.nothing, ending: interrupted, at: date)
        }
        guard setup.configuration != reference.configuration else {
            return restore(setup, reference: reference, candidate: candidate,
                           interrupted: interrupted, at: date)
        }

        pending = nil
        undo = nil
        let finished: Finished? = lastFinished
        lastFinished = nil
        let isHolding: Bool = askOnlySince.map {
            changedAt.timeIntervalSince($0) < Self.pingPongInterval
        } ?? false
        askOnlySince = isHolding ? date : nil

        if setup.isMirroringChange(from: reference) {
            return outcome(.nothing, ending: interrupted, at: date)
        }

        let isPingPong: Bool = !wasPaused && finished.map { last in
            reference.configuration == last.configuration
                && setup.configuration == last.base
                && changedAt.timeIntervalSince(last.at) <= Self.pingPongInterval
        } ?? false
        if isPingPong { askOnlySince = date }

        guard let candidate, candidate.hasVersion, let lastUsed = candidate.lastUsed else {
            return outcome(.nothing, ending: interrupted, at: date)
        }
        let placement: ArrangePlacement = candidate.canReturn ? .returning : .version
        let isRecent: Bool = date.timeIntervalSince(lastUsed) <= Self.recentUseInterval
        guard isRecent, !candidate.hasUnseenDisplay, !isPingPong, !isHolding else {
            return ask(
                PendingAsk(setting: candidate.setting, configuration: setup.configuration,
                           placement: placement),
                base: reference, ending: interrupted, at: date)
        }
        return start(
            ArrangeJob(setting: candidate.setting, configuration: setup.configuration,
                       placement: placement, continuing: interrupted != nil),
            base: reference, offersUndo: true)
    }

    public mutating func acceptAsk(
        current configuration: DisplayConfiguration, isRunning: Bool
    ) -> ArrangeJob? {
        guard !isRunning, arranging == nil, !isPaused, !isSettling,
              let pending, pending.configuration == configuration,
              let base = pendingBase ?? baselineSetup else { return nil }
        self.pending = nil
        pendingBase = nil
        let isRestoring: Bool = pending.placement == .restoring
        if !isRestoring { undo = nil }
        arranging = Arrangement(
            setting: pending.setting, configuration: configuration, base: base,
            placement: pending.placement, offersUndo: !isRestoring)
        return ArrangeJob(
            setting: pending.setting, configuration: configuration, placement: pending.placement)
    }

    public mutating func finishArranging(at date: Date) -> ArrangementEnd? {
        guard let arranging else { return nil }
        return end(arranging, at: date)
    }

    public mutating func abandonArranging() {
        arranging = nil
    }

    public mutating func takeUndo(at date: Date) -> UndoOffer? {
        guard let offer = undoOffer(at: date) else { return nil }
        undo = nil
        return offer
    }

    public mutating func expireUndo(at date: Date) {
        guard let undo, date >= undo.expiresAt else { return }
        self.undo = nil
    }

    public mutating func runOrSaveHappened() {
        undo = nil
        dropPending()
    }

    public mutating func dropPending() {
        pending = nil
        pendingBase = nil
    }

    private mutating func restore(
        _ setup: DisplaySetup, reference: DisplaySetup, candidate: AutoArrangeCandidate?,
        interrupted: Arrangement?, at date: Date
    ) -> AutoArrangeOutcome {
        guard let candidate, candidate.hasVersion, let lastUsed = candidate.lastUsed else {
            return outcome(.nothing, ending: interrupted, at: date)
        }
        let isRecent: Bool = date.timeIntervalSince(lastUsed) <= Self.recentUseInterval
        guard isRecent, !candidate.hasUnseenDisplay else {
            guard pending == nil else { return outcome(.nothing, ending: interrupted, at: date) }
            return ask(
                PendingAsk(setting: candidate.setting, configuration: setup.configuration,
                           placement: .restoring),
                base: reference, ending: interrupted, at: date)
        }
        return start(
            ArrangeJob(setting: candidate.setting, configuration: setup.configuration,
                       placement: .restoring, continuing: interrupted != nil),
            base: reference, offersUndo: interrupted?.offersUndo ?? false)
    }

    private mutating func ask(
        _ ask: PendingAsk, base: DisplaySetup, ending interrupted: Arrangement?, at date: Date
    ) -> AutoArrangeOutcome {
        pending = ask
        pendingBase = base
        return outcome(.ask(ask), ending: interrupted, at: date)
    }

    private mutating func start(
        _ job: ArrangeJob, base: DisplaySetup, offersUndo: Bool
    ) -> AutoArrangeOutcome {
        arranging = Arrangement(
            setting: job.setting, configuration: job.configuration, base: base,
            placement: job.placement, offersUndo: offersUndo)
        return AutoArrangeOutcome(decision: .apply(job))
    }

    private mutating func outcome(
        _ decision: AutoArrangeDecision, ending interrupted: Arrangement?, at date: Date
    ) -> AutoArrangeOutcome {
        guard let interrupted else { return AutoArrangeOutcome(decision: decision) }
        return AutoArrangeOutcome(decision: decision, ended: end(interrupted, at: date))
    }

    private mutating func end(_ arrangement: Arrangement, at date: Date) -> ArrangementEnd {
        arranging = nil
        guard arrangement.offersUndo else {
            return ArrangementEnd(
                setting: arrangement.setting, placement: arrangement.placement, undo: nil)
        }
        let offer = UndoOffer(
            setting: arrangement.setting, expiresAt: date.addingTimeInterval(Self.undoInterval))
        undo = offer
        if arrangement.placement != .restoring {
            lastFinished = Finished(
                base: arrangement.base.configuration, configuration: arrangement.configuration,
                at: date)
        }
        return ArrangementEnd(
            setting: arrangement.setting, placement: arrangement.placement, undo: offer)
    }

    private mutating func interruptArranging() -> Bool {
        guard arranging != nil, arranging?.isInterrupted == false else { return false }
        arranging?.isInterrupted = true
        return true
    }
}
