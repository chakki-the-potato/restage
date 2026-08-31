import AppKit
import RestageKit

@MainActor
public enum WindowCloser {
    public struct Report: Sendable, Equatable {
        public let remainingApps: [String]
        public let remainingWindows: [Int]

        public var isClean: Bool { remainingApps.isEmpty && remainingWindows.isEmpty }
    }

    private static let waitTimeout: Duration = .milliseconds(1500)
    private static let pollInterval: Duration = .milliseconds(100)

    public static func run(
        _ plan: CloseSelection.Plan, among windows: [OpenWindow]
    ) async -> Report {
        var remainingApps: [String] = []
        var remainingWindows: [Int] = []

        for bundleID in plan.quitting {
            let gone = await quit(bundleID)
            if !gone { remainingApps.append(bundleID) }
        }

        for index in plan.closing where windows.indices.contains(index) {
            let gone = await close(windows[index])
            if !gone { remainingWindows.append(index) }
        }

        return Report(remainingApps: remainingApps, remainingWindows: remainingWindows)
    }

    private static func quit(_ bundleID: String) async -> Bool {
        let running = AppLauncher.runningApplications(bundleID: bundleID)
        guard !running.isEmpty else { return true }
        running.forEach { $0.terminate() }

        let gone = await Polling.poll(interval: pollInterval, timeout: waitTimeout) {
            AppLauncher.isRunning(bundleID: bundleID) ? nil : true
        }
        return gone == true
    }

    private static func close(_ target: OpenWindow) async -> Bool {
        guard target.window.pressCloseButton() else { return false }
        let gone = await Polling.poll(interval: pollInterval, timeout: waitTimeout) {
            OpenWindows.isOpen(target) ? nil : true
        }
        return gone == true
    }
}
