public enum RunStopReason: Equatable, Sendable {
    case failures
    case sessionInterrupted
}

public struct RunList: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case running
        case waitingForDisplays
        case completed
        case stopped(RunStopReason)
    }

    public let runID: Int
    public var rows: [RunRow]
    public var state: State
    public var note: String?

    public init(runID: Int, rows: [RunRow], state: State = .running, note: String? = nil) {
        self.runID = runID
        self.rows = rows
        self.state = state
        self.note = note
    }

    public var awaitsChoice: Bool {
        if case .stopped = state { return true }
        return false
    }
}

public struct RunBoard: Equatable, Sendable {
    public struct Current: Equatable, Sendable {
        public let name: String
        public let id: Int
        public var isWaitingForDisplays: Bool
    }

    public enum Command: Equatable, Sendable {
        case start(name: String, id: Int)
        case cancel(id: Int)
    }

    public private(set) var current: Current?
    public private(set) var lists: [String: RunList] = [:]
    private var nextID: Int = 1

    public init() {}

    public var runningName: String? { current?.name }

    public func isRunning(_ name: String) -> Bool { current?.name == name }

    public mutating func press(_ name: String) -> [Command] {
        guard current?.name != name else { return [] }
        var commands: [Command] = []
        if let current {
            if !current.isWaitingForDisplays { commands.append(.cancel(id: current.id)) }
            lists[current.name] = nil
        }
        lists[name] = nil
        commands.append(begin(name))
        return commands
    }

    public mutating func start(id: Int, rows: [RunRow]) {
        guard let current, current.id == id else { return }
        lists[current.name] = RunList(runID: id, rows: rows)
    }

    public mutating func abandon(id: Int) {
        guard let current, current.id == id else { return }
        lists[current.name] = nil
        self.current = nil
    }

    public mutating func progress(id: Int, app: AppID) {
        guard let current, current.id == id, var list = lists[current.name],
              let index = list.rows.firstIndex(where: { $0.app == app && $0.mark == .pending })
        else { return }
        list.rows[index].mark = .done
        lists[current.name] = list
    }

    public mutating func finish(id: Int, results: [RunResult], note: String? = nil) {
        guard let current, current.id == id, var list = lists[current.name] else { return }
        for (index, result) in results.enumerated() where list.rows.indices.contains(index) {
            list.rows[index].mark = result.mark
            list.rows[index].detail = result.detail
        }
        let failed: Bool = list.rows.contains { !$0.mark.isFinal || $0.mark.isFailure }
        list.state = failed ? .stopped(.failures) : .completed
        list.note = note
        lists[current.name] = list
        self.current = nil
    }

    public mutating func displayChanged() -> [Command] {
        guard let current, !current.isWaitingForDisplays else { return [] }
        self.current?.isWaitingForDisplays = true
        if var list = lists[current.name] {
            list.state = .waitingForDisplays
            lists[current.name] = list
        }
        return [.cancel(id: current.id)]
    }

    public mutating func displaysSettled() -> [Command] {
        guard let current, current.isWaitingForDisplays else { return [] }
        return [begin(current.name)]
    }

    public mutating func sessionInterrupted() -> [Command] {
        guard let current else { return [] }
        var list: RunList = lists[current.name] ?? RunList(runID: current.id, rows: [])
        list.state = .stopped(.sessionInterrupted)
        lists[current.name] = list
        self.current = nil
        return current.isWaitingForDisplays ? [] : [.cancel(id: current.id)]
    }

    public mutating func accept(_ name: String) {
        guard current?.name != name, lists[name]?.awaitsChoice == true else { return }
        lists[name] = nil
    }

    public mutating func closeCompleted(runID: Int) {
        guard let name = lists.first(where: { $0.value.runID == runID })?.key,
              lists[name]?.state == .completed else { return }
        lists[name] = nil
    }

    public mutating func retain(_ names: Set<String>) -> [Command] {
        lists = lists.filter { names.contains($0.key) }
        guard let current, !names.contains(current.name) else { return [] }
        self.current = nil
        return current.isWaitingForDisplays ? [] : [.cancel(id: current.id)]
    }

    private mutating func begin(_ name: String) -> Command {
        let id: Int = nextID
        nextID += 1
        current = Current(name: name, id: id, isWaitingForDisplays: false)
        return .start(name: name, id: id)
    }
}
