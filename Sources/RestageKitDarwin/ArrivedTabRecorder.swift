import AppKit
import RestageKit

struct OpenedTab: Equatable {
    let saved: String
    let index: Int
}

@MainActor
enum ArrivedTabRecorder {
    static let quietPeriod: Duration = .seconds(2)
    static let longestWait: Duration = .seconds(10)
    static let sampleInterval: Duration = .milliseconds(250)

    static func session(pid: Int32) -> String? {
        guard let launched = NSRunningApplication(processIdentifier: pid)?.launchDate else {
            return nil
        }
        return "\(pid)-\(launched.timeIntervalSince1970)"
    }

    static func record(
        _ opened: [OpenedTab], windowID: Int, dialect: BrowserDialect, session: String?,
        store: RestageStateStore
    ) async throws {
        guard !opened.isEmpty else { return }
        let start: [OpenTab]? = currentTabs(of: windowID, dialect: dialect)
        let ids: [String?] = opened.map { entry in
            guard let start, start.indices.contains(entry.index) else { return nil }
            return start[entry.index].id
        }
        let arrived: [String?] = await Polling.quiet(
            interval: sampleInterval, quiet: quietPeriod, timeout: longestWait
        ) { () -> [String?] in
            let tabs: [OpenTab] = currentTabs(of: windowID, dialect: dialect) ?? []
            return zip(opened, ids).map { entry, id in
                if let id { return tabs.first { $0.id == id }?.url }
                return tabs.indices.contains(entry.index) ? tabs[entry.index].url : nil
            }
        }
        let arrivals: [ArrivedTab] = zip(opened, zip(ids, arrived)).compactMap { entry, found in
            guard let url = found.1 else { return nil }
            return ArrivedTab(
                app: dialect.applicationName, saved: entry.saved, arrived: url, tabID: found.0,
                session: session)
        }
        guard !arrivals.isEmpty else { return }
        try store.update { state in arrivals.reduce(state) { $0.recording($1) } }
    }

    private static func currentTabs(of windowID: Int, dialect: BrowserDialect) -> [OpenTab]? {
        (try? TabController.windows(dialect: dialect))?.first { $0.id == windowID }?.tabs
    }
}
