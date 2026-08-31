import AppKit

@MainActor
public struct OpenWindow {
    public let app: String
    public let bundleID: String
    public let pid: Int32
    public let title: String
    public let isMinimized: Bool
    public let isOnCurrentSpace: Bool

    let number: Int?
    let window: AXWindow
}

@MainActor
public enum OpenWindows {
    private static let messagingTimeout: Float = 1.0

    public static func current() -> [OpenWindow] {
        let map = SpaceInventory.map()
        var result: [OpenWindow] = []

        for app in regularApps() {
            let windows = (try? AXWindow.windows(ofPID: app.pid, timeout: messagingTimeout)) ?? []
            for window in windows where window.role == AXAttributes.windowRole {
                let title = window.title ?? ""
                guard !title.isEmpty || window.currentFrame != nil else { continue }
                let number = window.windowNumber
                result.append(
                    OpenWindow(
                        app: app.name, bundleID: app.bundleID, pid: app.pid, title: title,
                        isMinimized: window.isMinimized,
                        isOnCurrentSpace: isCurrent(number: number, map: map),
                        number: number, window: window))
            }
        }
        return result
    }

    static func isOpen(_ target: OpenWindow) -> Bool {
        let windows = (try? AXWindow.windows(ofPID: target.pid, timeout: messagingTimeout)) ?? []
        if let number = target.number {
            return windows.contains { $0.windowNumber == number }
        }
        guard !target.title.isEmpty else { return true }
        return windows.contains { $0.title == target.title }
    }

    private struct AppInfo {
        let name: String
        let bundleID: String
        let pid: Int32
    }

    private static func regularApps() -> [AppInfo] {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        var result: [AppInfo] = []
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular
            && !app.isTerminated
            && app.processIdentifier != selfPID {
            guard let bundleID = app.bundleIdentifier else { continue }
            let name = InstalledApps.displayName(bundleID: bundleID)
                ?? app.localizedName ?? bundleID
            result.append(AppInfo(name: name, bundleID: bundleID, pid: app.processIdentifier))
        }
        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func isCurrent(number: Int?, map: SpaceMap?) -> Bool {
        guard let map, let number, let spaces = SpaceInventory.spaces(ofWindow: number),
              !spaces.isEmpty else { return true }
        return map.isCurrent(spaces)
    }
}
