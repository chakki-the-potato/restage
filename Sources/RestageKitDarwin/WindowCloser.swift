import AppKit
import RestageKit

@MainActor
public enum WindowCloser {
    public struct Report: Sendable, Equatable {
        public let remainingApps: [String]
        public let remainingWindows: [Int]

        public var isClean: Bool { remainingApps.isEmpty && remainingWindows.isEmpty }
    }

    private static let quitTimeout: Duration = .seconds(3)
    private static let closeTimeout: Duration = .milliseconds(1500)
    private static let pollInterval: Duration = .milliseconds(100)

    public static func run(
        _ plan: CloseSelection.Plan, among windows: [OpenWindow]
    ) async -> Report {
        let remainingApps = await quit(plan.quitting)

        var remainingWindows: [Int] = []
        for index in plan.closing {
            let gone = await close(windows[index])
            if !gone { remainingWindows.append(index) }
        }

        return Report(remainingApps: remainingApps, remainingWindows: remainingWindows)
    }

    private static func quit(_ bundleIDs: [String]) async -> [String] {
        let asked = bundleIDs.filter { AppLauncher.isRunning(bundleID: $0) }
        guard !asked.isEmpty else { return [] }

        for bundleID in asked {
            AppLauncher.runningApplications(bundleID: bundleID).forEach { $0.terminate() }
        }
        _ = await Polling.poll(interval: pollInterval, timeout: quitTimeout) {
            asked.allSatisfy { !AppLauncher.isRunning(bundleID: $0) } ? true : nil
        }
        return asked.filter { AppLauncher.isRunning(bundleID: $0) }
    }

    private static func close(_ target: OpenWindow) async -> Bool {
        guard let window = element(for: target), window.pressCloseButton() else {
            return !OpenWindows.isOpen(target)
        }
        let gone = await Polling.poll(interval: pollInterval, timeout: closeTimeout) {
            OpenWindows.isOpen(target) ? nil : true
        }
        return gone == true
    }

    private static func element(for target: OpenWindow) -> AXWindow? {
        let windows = (try? AXWindow.windows(
            ofPID: target.pid, timeout: OpenWindows.messagingTimeout)) ?? []
        return windows.first { $0.windowNumber == target.number }
    }
}
