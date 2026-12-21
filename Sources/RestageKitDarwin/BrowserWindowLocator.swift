import CoreGraphics
import RestageKit

@MainActor
enum BrowserWindowLocator {
    static let reachTimeout: Duration = .seconds(3)
    static let readAttempts = 3

    static func windows(
        holding plan: TabPlan, pid: Int32, store: RestageStateStore
    ) -> [TitledWindowLocator.Match]? {
        guard !plan.tabs.isEmpty else { return nil }
        guard TitledWindowLocator.canReadTitles else {
            TitledWindowLocator.requestTitleAccess()
            return nil
        }
        guard let dialect = try? BrowserDialect.forApp(plan.app),
              let arrivals = try? store.load().arrivedTabs,
              let open = openWindows(dialect)
        else { return nil }
        let lookup = TabLookup(
            app: dialect.applicationName, session: ArrivedTabRecorder.session(pid: pid),
            arrivals: arrivals)
        let shared: [Int] = open.map { candidate in
            BrowserWindowPairing.matchedTabs(
                saved: plan.tabs, current: candidate.window.tabs, lookup: lookup
            ).count
        }
        guard let most = shared.max(), most > 0, let best = shared.firstIndex(of: most)
        else { return nil }
        let name: String = open[best].name
        guard !name.isEmpty, open.filter({ $0.name == name }).count == 1 else { return nil }
        let matches: [TitledWindowLocator.Match] = TitledWindowLocator.matches(
            pid: pid, titleContains: name)
        return matches.isEmpty ? nil : matches
    }

    static func isFullScreen(_ plan: TabPlan, pid: Int32, store: RestageStateStore) -> Bool? {
        guard let map = SpaceInventory.map(),
              let matches = windows(holding: plan, pid: pid, store: store)
        else { return nil }
        return matches.contains { map.isFullScreen($0.spaces) }
    }

    static func window(
        for plan: TabPlan, handle: ProcessHandle, engine: AXWindowEngine, store: RestageStateStore
    ) async -> WindowHandle? {
        let numbers: Set<Int> = Set(
            (windows(holding: plan, pid: handle.pid, store: store) ?? []).map(\.number))
        let located: AXWindow? = numbers.isEmpty ? nil : await Polling.poll(timeout: reachTimeout) {
            ((try? AXWindow.windows(ofPID: handle.pid)) ?? []).first { window in
                window.windowNumber.map(numbers.contains) == true
            }
        }
        if let located {
            engine.claim(located)
            return located
        }
        return try? await engine.waitForWindow(
            handle, selector: .mostRecentlyActive, timeout: WorkspaceRunner.windowTimeout,
            mayFollowOtherSpaces: false, claim: true)
    }

    private static func openWindows(
        _ dialect: BrowserDialect
    ) -> [BrowserProfileWindows.ProfiledWindow]? {
        for _ in 0..<readAttempts {
            guard let raw = try? AppleScriptRunner.run(
                dialect.readProfiledWindowsScript(), applicationName: dialect.applicationName)
            else { return nil }
            let open: [BrowserProfileWindows.ProfiledWindow] = BrowserProfileWindows.parse(raw)
            if Set(open.map(\.window.id)).count == open.count { return open }
        }
        return nil
    }
}
