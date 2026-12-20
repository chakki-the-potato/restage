import Foundation

@MainActor
enum BrowserSettling {
    static let quietPeriod: Duration = .seconds(3)
    static let longestWait: Duration = .seconds(30)
    static let sampleInterval: Duration = .milliseconds(250)

    private struct Counts: Equatable {
        let windows: Int
        let tabs: Int
    }

    private static var settledSessions: Set<String> = []

    static func waitUntilQuiet(dialect: BrowserDialect, session: String?) async {
        if let session, settledSessions.contains(session) { return }
        _ = await Polling.quiet(
            interval: sampleInterval, quiet: quietPeriod, timeout: longestWait
        ) { () -> Counts? in
            guard let windows = try? TabController.windows(dialect: dialect) else { return nil }
            return Counts(windows: windows.count, tabs: windows.reduce(0) { $0 + $1.tabs.count })
        }
        if let session, !Task.isCancelled { settledSessions.insert(session) }
    }
}
