import RestageKit

@MainActor
public enum OtherSpaceVerdict {
    public static func mark(for app: AppID) -> RunMark? {
        guard let bundleID = try? InstalledApps.bundleID(for: app),
              let running = AppLauncher.runningApplication(bundleID: bundleID) else { return nil }
        let pid: Int32 = running.processIdentifier
        guard let census = WindowInventory.census(pid: pid),
              census.here.isEmpty, !census.elsewhere.isEmpty else { return nil }
        return CurrentState.isFullScreenElsewhere(pid: pid) ? .fullScreen : .otherDesktop
    }

    public static func result(for outcome: ItemOutcome) -> RunResult {
        guard outcome.status == .unreachable, let app = outcome.app,
              let mark = mark(for: app) else {
            return RunResult(mark: RunMark(status: outcome.status), detail: outcome.detail)
        }
        return RunResult(mark: mark, detail: outcome.detail)
    }
}
