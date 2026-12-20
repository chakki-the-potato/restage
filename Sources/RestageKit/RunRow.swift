public enum RunMark: Equatable, Sendable {
    case pending
    case done
    case placed
    case alreadySatisfied
    case constrained
    case otherDesktop
    case fullScreen
    case failed

    public init(status: OutcomeStatus) {
        switch status {
        case .placed: self = .placed
        case .alreadySatisfied: self = .alreadySatisfied
        case .constrained: self = .constrained
        case .unreachable, .failed, .skipped: self = .failed
        }
    }

    public var isFailure: Bool { self == .failed }

    public var isFinal: Bool {
        switch self {
        case .pending, .done: return false
        case .placed, .alreadySatisfied, .constrained, .otherDesktop, .fullScreen, .failed:
            return true
        }
    }
}

public struct RunRow: Equatable, Sendable, Identifiable {
    public let id: Int
    public let screenID: String
    public let app: AppID?
    public var mark: RunMark
    public var detail: String

    public init(
        id: Int, screenID: String, app: AppID?, mark: RunMark = .pending, detail: String = ""
    ) {
        self.id = id
        self.screenID = screenID
        self.app = app
        self.mark = mark
        self.detail = detail
    }

    public var label: String { app?.rawValue ?? screenID }

    public static func rows(for resolved: ResolvedWorkspace) -> [RunRow] {
        let planned: [(screenID: String, app: AppID?)] = resolved.screens.flatMap { screen in
            screen.items.map { (screenID: screen.id, app: Optional($0.app)) }
        } + resolved.skipped.map { (screenID: $0.id, app: nil) }
        return planned.enumerated().map { index, entry in
            RunRow(id: index, screenID: entry.screenID, app: entry.app)
        }
    }
}

public struct RunResult: Equatable, Sendable {
    public let mark: RunMark
    public let detail: String

    public init(mark: RunMark, detail: String) {
        self.mark = mark
        self.detail = detail
    }
}
