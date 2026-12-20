import Foundation
import RestageKit

struct BrowserWindow {
    let id: Int
    let tabs: [OpenTab]

    var tabURLs: [String] { tabs.map(\.url) }
}

public struct TabRunContext {
    public let pid: Int32
    public let launchedBrowser: Bool
    public let store: RestageStateStore

    public init(pid: Int32, launchedBrowser: Bool, store: RestageStateStore) {
        self.pid = pid
        self.launchedBrowser = launchedBrowser
        self.store = store
    }
}

@MainActor
enum TabController {
    static let windowAppearTimeout: Duration = .seconds(5)

    struct Result {
        let openedCount: Int
        let movedCount: Int
        let windowID: Int?

        var changedTabs: Bool { openedCount > 0 || movedCount > 0 }

        func noting(_ outcome: ItemOutcome) -> ItemOutcome {
            guard movedCount > 0 else { return outcome }
            return outcome.noting(L10n.string("outcome.tabs_moved", movedCount))
        }
    }

    static func apply(
        _ plan: TabPlan, screenID: String, dialect: BrowserDialect, context: TabRunContext,
        run: BrowserRunSession
    ) async throws -> Result {
        guard !plan.tabs.isEmpty else {
            throw AppleScriptError.executionFailed(code: 0, message: L10n.string("error.tabs.empty"))
        }
        guard let member = run.member(for: plan, screenID: screenID) else {
            throw AppleScriptError.executionFailed(
                code: 0, message: L10n.string("error.tabs.window_not_found"))
        }
        let session: String? = ArrivedTabRecorder.session(pid: context.pid)
        if context.launchedBrowser {
            await BrowserSettling.waitUntilQuiet(dialect: dialect, session: session)
        }
        let profiles: ProfileContext = try BrowserProfileWindows.context(
            for: plan.profile, dialect: dialect)
        let lookup = TabLookup(
            app: dialect.applicationName, session: session,
            arrivals: try context.store.load().arrivedTabs)
        let windows: [BrowserWindow] = try BrowserProfileWindows.windows(
            in: profiles, dialect: dialect, pid: context.pid)
        let indexByID: [Int: Int] = Dictionary(
            windows.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        let decided: [Int: Int] = run.decidedWindows(of: member)
        let tasks: [BrowserWindowTask] = BrowserRunPlanning.plan(
            saved: member.group.map {
                SavedBrowserWindow(tabs: $0.tabs, sharesFrontWindow: $0.window == .shared)
            },
            current: windows.map(\.tabs), lookup: lookup,
            fixed: decided.compactMapValues { indexByID[$0] },
            canMoveTabs: dialect.canMoveTabs)
        for (peer, task) in tasks.enumerated() {
            if case .current(let index) = task.target {
                run.decide(member, peer: peer, windowID: windows[index].id)
            }
        }

        let task: BrowserWindowTask = tasks[member.index]
        var opened: [OpenedTab] = []
        var missing: [String] = task.missing.map { plan.tabs[$0] }
        let windowID: Int
        switch task.target {
        case .alreadyOpen:
            return Result(openedCount: 0, movedCount: 0, windowID: nil)
        case .current(let index):
            windowID = windows[index].id
        case .newWindow:
            let made = try await makeWindow(
                firstURL: missing.first, dialect: dialect, profiles: profiles, among: windows,
                reserved: Set(decided.values))
            windowID = made.id
            run.decide(member, peer: member.index, windowID: windowID)
            if made.openedFirst, let first = missing.first {
                opened.append(OpenedTab(saved: first, index: 0))
                missing.removeFirst()
            }
        }

        let movedCount: Int = try move(task.moves, from: windows, into: windowID, dialect: dialect)
        let tabs: [OpenTab] = try tabs(of: windowID, dialect: dialect)
        if let first = missing.first, !tabs.isEmpty, BlankTabs.allBlank(tabs.map(\.url)) {
            _ = try AppleScriptRunner.run(
                dialect.setFirstTabURLScript(windowID: windowID, url: first),
                applicationName: dialect.applicationName)
            opened.append(OpenedTab(saved: first, index: 0))
            missing.removeFirst()
        }
        var nextIndex: Int = tabs.count
        for url in missing {
            _ = try AppleScriptRunner.run(
                dialect.addTabScript(windowID: windowID, url: url),
                applicationName: dialect.applicationName)
            opened.append(OpenedTab(saved: url, index: nextIndex))
            nextIndex += 1
        }
        try await ArrivedTabRecorder.record(
            opened, windowID: windowID, dialect: dialect, session: session, store: context.store)
        if dialect.canMoveTabs {
            try reorder(
                plan.tabs, in: windowID, dialect: dialect,
                lookup: TabLookup(
                    app: dialect.applicationName, session: session,
                    arrivals: try context.store.load().arrivedTabs))
        }
        _ = try AppleScriptRunner.run(
            dialect.raiseWindowScript(windowID: windowID), applicationName: dialect.applicationName)
        return Result(openedCount: opened.count, movedCount: movedCount, windowID: windowID)
    }

    private static func makeWindow(
        firstURL: String?, dialect: BrowserDialect, profiles: ProfileContext,
        among windows: [BrowserWindow], reserved: Set<Int>
    ) async throws -> (id: Int, openedFirst: Bool) {
        if let blank = windows.first(where: {
            !reserved.contains($0.id) && !$0.tabs.isEmpty && BlankTabs.allBlank($0.tabURLs)
        }) {
            guard let firstURL else { return (blank.id, false) }
            _ = try AppleScriptRunner.run(
                dialect.setFirstTabURLScript(windowID: blank.id, url: firstURL),
                applicationName: dialect.applicationName)
            return (blank.id, true)
        }

        let before: Set<Int> = Set(try self.windows(dialect: dialect).map(\.id))
        if let directory = profiles.directoryNeedingCommand {
            try BrowserProfileOpener.openWindow(dialect: dialect, directory: directory, url: firstURL)
        } else {
            _ = try AppleScriptRunner.run(
                firstURL.map(dialect.newWindowScript) ?? dialect.newBlankWindowScript(),
                applicationName: dialect.applicationName)
        }
        let appeared: Int? = await Polling.poll(timeout: windowAppearTimeout) {
            (try? self.windows(dialect: dialect))?.first { !before.contains($0.id) }?.id
        }
        guard let appeared else {
            throw AppleScriptError.executionFailed(
                code: 0, message: L10n.string("error.tabs.no_new_window"))
        }
        return (appeared, firstURL != nil)
    }

    private static func move(
        _ moves: [TabSource], from windows: [BrowserWindow], into windowID: Int,
        dialect: BrowserDialect
    ) throws -> Int {
        let ordered: [TabSource] = moves.sorted { lhs, rhs in
            lhs.window != rhs.window ? lhs.window < rhs.window : lhs.tab > rhs.tab
        }
        for source in ordered {
            _ = try AppleScriptRunner.run(
                dialect.moveTabScript(
                    tabNumber: source.tab + 1, fromWindowID: windows[source.window].id,
                    toWindowID: windowID),
                applicationName: dialect.applicationName)
        }
        return ordered.count
    }

    private static func reorder(
        _ saved: [String], in windowID: Int, dialect: BrowserDialect, lookup: TabLookup
    ) throws {
        let tabs: [OpenTab] = try tabs(of: windowID, dialect: dialect)
        let matched: [Int: Int] = BrowserWindowPairing.matchedTabs(
            saved: saved, current: tabs, lookup: lookup)
        for position in BrowserRunPlanning.reorder(matched: matched, tabCount: tabs.count) {
            _ = try AppleScriptRunner.run(
                dialect.moveTabScript(
                    tabNumber: position + 1, fromWindowID: windowID, toWindowID: windowID),
                applicationName: dialect.applicationName)
        }
    }

    private static func tabs(of windowID: Int, dialect: BrowserDialect) throws -> [OpenTab] {
        guard let window = try windows(dialect: dialect).first(where: { $0.id == windowID }) else {
            throw AppleScriptError.executionFailed(
                code: 0, message: L10n.string("error.tabs.window_not_found"))
        }
        return window.tabs
    }

    static func windows(dialect: BrowserDialect) throws -> [BrowserWindow] {
        let raw = try AppleScriptRunner.run(
            dialect.readWindowsScript(), applicationName: dialect.applicationName)
        return raw.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard let id = Int(fields.first ?? "") else { return nil }
            return BrowserWindow(id: id, tabs: fields.dropFirst().map(tab))
        }
    }

    static func tab(_ field: Substring) -> OpenTab {
        let parts = field.split(
            separator: BrowserDialect.tabIDSeparator, maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return OpenTab(url: String(field)) }
        return OpenTab(url: String(parts[1]), id: parts[0].isEmpty ? nil : String(parts[0]))
    }
}
