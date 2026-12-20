import Foundation

public struct AutoArrangeCandidate: Sendable, Equatable {
    public let setting: String
    public let hasVersion: Bool
    public let lastUsed: Date?

    public init(setting: String, hasVersion: Bool, lastUsed: Date?) {
        self.setting = setting
        self.hasVersion = hasVersion
        self.lastUsed = lastUsed
    }
}

public enum AutoArrangeDecision: Sendable, Equatable {
    case nothing
    case apply(setting: String, configuration: DisplayConfiguration)
    case ask(setting: String, configuration: DisplayConfiguration)
}

public struct PendingAsk: Sendable, Equatable {
    public let setting: String
    public let configuration: DisplayConfiguration

    public init(setting: String, configuration: DisplayConfiguration) {
        self.setting = setting
        self.configuration = configuration
    }
}

public struct Arrangement: Sendable, Equatable {
    public let setting: String
    public let configuration: DisplayConfiguration
    public let base: DisplayConfiguration
    public var isInterrupted: Bool

    public init(
        setting: String, configuration: DisplayConfiguration, base: DisplayConfiguration,
        isInterrupted: Bool = false
    ) {
        self.setting = setting
        self.configuration = configuration
        self.base = base
        self.isInterrupted = isInterrupted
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

public struct AutoArrangePolicy: Sendable, Equatable {
    public static let startupInterval: TimeInterval = 30
    public static let recentUseInterval: TimeInterval = 12 * 60 * 60
    public static let undoInterval: TimeInterval = 10 * 60

    public private(set) var baseline: DisplayConfiguration?
    public private(set) var startupEndsAt: Date?
    public private(set) var pending: PendingAsk?
    public private(set) var arranging: Arrangement?
    private var undo: UndoOffer?
    private var lastStable: DisplayConfiguration?
    private var isSettling = false
    private var changedDuringRun = false
    private var pauses: Set<SessionPause> = []

    public init(launchedAt: Date, configuration: DisplayConfiguration?) {
        lastStable = configuration
        startupEndsAt = launchedAt.addingTimeInterval(Self.startupInterval)
    }

    public var isPaused: Bool { !pauses.isEmpty }

    public func undoOffer(at date: Date) -> UndoOffer? {
        guard let undo, date < undo.expiresAt else { return nil }
        return undo
    }

    public func isArranging(_ setting: String) -> Bool { arranging?.setting == setting }

    public mutating func displayChanged(isRunning: Bool) -> Bool {
        isSettling = true
        if isRunning { changedDuringRun = true }
        return interruptArranging()
    }

    public mutating func paused(_ reason: SessionPause) -> Bool {
        pauses.insert(reason)
        return interruptArranging()
    }

    public mutating func resumed(_ reasons: Set<SessionPause>, at date: Date) -> Bool {
        guard !pauses.isEmpty else { return false }
        pauses.subtract(reasons)
        guard pauses.isEmpty else { return false }
        isSettling = true
        if baseline == nil {
            startupEndsAt = date.addingTimeInterval(Self.startupInterval)
        }
        return true
    }

    public mutating func tick(at date: Date) {
        guard baseline == nil, !isPaused, !isSettling,
              let ends = startupEndsAt, date >= ends, let lastStable else { return }
        baseline = lastStable
        startupEndsAt = nil
    }

    public mutating func settled(
        _ configuration: DisplayConfiguration, at date: Date, candidate: AutoArrangeCandidate?
    ) -> AutoArrangeDecision {
        isSettling = false
        guard !isPaused else { return .nothing }
        lastStable = configuration

        guard let baseline else {
            if let ends = startupEndsAt, date >= ends {
                self.baseline = configuration
                startupEndsAt = nil
            }
            changedDuringRun = false
            return .nothing
        }

        let interrupted: Arrangement? = arranging?.isInterrupted == true ? arranging : nil
        let reference: DisplayConfiguration = interrupted?.base ?? baseline

        if changedDuringRun {
            changedDuringRun = false
            self.baseline = configuration
            return .nothing
        }
        guard configuration != reference else {
            self.baseline = configuration
            return .nothing
        }
        self.baseline = configuration
        pending = nil
        undo = nil

        guard let candidate, candidate.hasVersion, let lastUsed = candidate.lastUsed else {
            return .nothing
        }
        guard date.timeIntervalSince(lastUsed) <= Self.recentUseInterval else {
            pending = PendingAsk(setting: candidate.setting, configuration: configuration)
            return .ask(setting: candidate.setting, configuration: configuration)
        }
        arranging = Arrangement(
            setting: candidate.setting, configuration: configuration, base: reference)
        return .apply(setting: candidate.setting, configuration: configuration)
    }

    public mutating func acceptAsk(
        current configuration: DisplayConfiguration, isRunning: Bool
    ) -> PendingAsk? {
        guard !isRunning, arranging == nil, !isPaused, !isSettling,
              let pending, pending.configuration == configuration else { return nil }
        self.pending = nil
        undo = nil
        arranging = Arrangement(
            setting: pending.setting, configuration: configuration,
            base: baseline ?? configuration)
        return pending
    }

    public mutating func finishArranging(at date: Date) -> UndoOffer? {
        guard let arranging else { return nil }
        self.arranging = nil
        let offer = UndoOffer(
            setting: arranging.setting, expiresAt: date.addingTimeInterval(Self.undoInterval))
        undo = offer
        return offer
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
        pending = nil
    }

    public mutating func dropPending() {
        pending = nil
    }

    private mutating func interruptArranging() -> Bool {
        guard arranging != nil, arranging?.isInterrupted == false else { return false }
        arranging?.isInterrupted = true
        return true
    }
}
