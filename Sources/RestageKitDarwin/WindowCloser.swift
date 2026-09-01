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
    private static let spaceSwitchTimeout: Duration = .seconds(2)
    private static let pollInterval: Duration = .milliseconds(100)

    public static func run(
        _ plan: CloseSelection.Plan, among windows: [OpenWindow]
    ) async -> Report {
        let remainingApps = await quit(plan.quitting)

        var remainingWindows: [Int] = []
        for index in plan.closing where windows[index].isOnCurrentSpace {
            let gone = await close(windows[index])
            if !gone { remainingWindows.append(index) }
        }
        remainingWindows += await closeElsewhere(
            plan.closing.filter { !windows[$0].isOnCurrentSpace }, among: windows)

        return Report(remainingApps: remainingApps, remainingWindows: remainingWindows.sorted())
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

    private static func closeElsewhere(
        _ indices: [Int], among windows: [OpenWindow]
    ) async -> [Int] {
        guard !indices.isEmpty else { return [] }

        let home = HomeSpace.capture()
        defer { home.restore() }

        var remaining: [Int] = []
        var grouped: [Int: [Int]] = [:]
        for index in indices {
            guard let space = windows[index].space else {
                remaining.append(index)
                continue
            }
            grouped[space, default: []].append(index)
        }

        let map = SpaceInventory.map()
        for (space, group) in grouped.sorted(by: { visitOrder($0.key, map) < visitOrder($1.key, map) }) {
            guard let display = SpaceInventory.display(of: space),
                  SpaceInventory.show(space: space, on: display) else {
                remaining.append(contentsOf: group)
                continue
            }
            await arrive(at: group.map { windows[$0] })
            for index in group {
                let gone = await close(windows[index])
                if !gone { remaining.append(index) }
            }
        }
        return remaining
    }

    private static func visitOrder(_ space: Int, _ map: SpaceMap?) -> Int {
        map?.position(of: [space]) ?? space
    }

    private static func arrive(at targets: [OpenWindow]) async {
        _ = await Polling.poll(interval: pollInterval, timeout: spaceSwitchTimeout) {
            guard targets.contains(where: { OpenWindows.isOpen($0) }) else { return true }
            return targets.contains { element(for: $0) != nil } ? true : nil
        }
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
