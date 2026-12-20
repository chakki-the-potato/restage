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
        let windowID: Int
    }

    static func apply(
        _ plan: TabPlan, dialect: BrowserDialect, context: TabRunContext
    ) async throws -> Result {
        guard let first = plan.tabs.first else {
            throw AppleScriptError.executionFailed(code: 0, message: L10n.string("error.tabs.empty"))
        }
        let session: String? = ArrivedTabRecorder.session(pid: context.pid)
        if context.launchedBrowser {
            await BrowserSettling.waitUntilQuiet(dialect: dialect, session: session)
        }
        let lookup = TabLookup(
            app: dialect.applicationName, session: session,
            arrivals: try context.store.load().arrivedTabs)

        var opened: [OpenedTab] = []
        let windowID: Int
        switch plan.window {
        case .separate:
            let dedicated = try await resolveDedicatedWindow(
                firstURL: first, dialect: dialect, lookup: lookup)
            windowID = dedicated.id
            if dedicated.openedFirst { opened.append(OpenedTab(saved: first, index: 0)) }
        case .shared, .existing:
            windowID = try resolveFrontWindow(firstURL: first, dialect: dialect)
        }

        let tabs: [OpenTab] = try windows(dialect: dialect)
            .first { $0.id == windowID }?
            .tabs ?? []
        var present: Set<Int> = Set(
            BrowserWindowPairing.matchedTabs(saved: plan.tabs, current: tabs, lookup: lookup).values)
        if !opened.isEmpty { present.insert(0) }

        var openedCount = 0
        var missing: [String] = plan.tabs.indices.filter { !present.contains($0) }.map { plan.tabs[$0] }
        if let first = missing.first, BlankTabs.allBlank(tabs.map(\.url)) {
            _ = try AppleScriptRunner.run(
                dialect.setFirstTabURLScript(windowID: windowID, url: first),
                applicationName: dialect.applicationName)
            opened.append(OpenedTab(saved: first, index: 0))
            missing.removeFirst()
            openedCount += 1
        }
        var nextIndex: Int = tabs.count
        for url in missing {
            _ = try AppleScriptRunner.run(
                dialect.addTabScript(windowID: windowID, url: url),
                applicationName: dialect.applicationName)
            opened.append(OpenedTab(saved: url, index: nextIndex))
            nextIndex += 1
            openedCount += 1
        }
        try await ArrivedTabRecorder.record(
            opened, windowID: windowID, dialect: dialect, session: session, store: context.store)
        return Result(openedCount: openedCount, windowID: windowID)
    }

    private static func resolveDedicatedWindow(
        firstURL: String, dialect: BrowserDialect, lookup: TabLookup
    ) async throws -> (id: Int, openedFirst: Bool) {
        if let found = try findWindow(firstURL: firstURL, dialect: dialect, lookup: lookup) {
            return (found, false)
        }

        if let blank = try windows(dialect: dialect).first(where: { BlankTabs.allBlank($0.tabURLs) }) {
            _ = try AppleScriptRunner.run(
                dialect.setFirstTabURLScript(windowID: blank.id, url: firstURL),
                applicationName: dialect.applicationName)
            let claimed = await Polling.poll(timeout: windowAppearTimeout) {
                (try? findWindow(firstURL: firstURL, dialect: dialect, lookup: lookup)) ?? nil
            }
            if let claimed { return (claimed, true) }
        }

        _ = try AppleScriptRunner.run(
            dialect.newWindowScript(url: firstURL),
            applicationName: dialect.applicationName)

        let appeared = await Polling.poll(timeout: windowAppearTimeout) {
            (try? findWindow(firstURL: firstURL, dialect: dialect, lookup: lookup)) ?? nil
        }
        guard let appeared else {
            throw AppleScriptError.executionFailed(
                code: 0, message: L10n.string("error.tabs.no_new_window"))
        }
        return (appeared, true)
    }

    private static func resolveFrontWindow(
        firstURL: String, dialect: BrowserDialect
    ) throws -> Int {
        let raw = try AppleScriptRunner.run(
            dialect.frontWindowIDScript(), applicationName: dialect.applicationName)
        if let id = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)) { return id }

        _ = try AppleScriptRunner.run(
            dialect.newWindowScript(url: firstURL),
            applicationName: dialect.applicationName)
        let retry = try AppleScriptRunner.run(
            dialect.frontWindowIDScript(), applicationName: dialect.applicationName)
        guard let id = Int(retry.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw AppleScriptError.executionFailed(code: 0, message: L10n.string("error.tabs.window_not_found"))
        }
        return id
    }

    private static func findWindow(
        firstURL: String, dialect: BrowserDialect, lookup: TabLookup
    ) throws -> Int? {
        try windows(dialect: dialect).first {
            guard let first = $0.tabs.first else { return false }
            return TabIdentity.matches(saved: firstURL, tab: first, lookup: lookup)
        }?.id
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

    private static func tab(_ field: Substring) -> OpenTab {
        let parts = field.split(
            separator: BrowserDialect.tabIDSeparator, maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return OpenTab(url: String(field)) }
        return OpenTab(url: String(parts[1]), id: parts[0].isEmpty ? nil : String(parts[0]))
    }
}
