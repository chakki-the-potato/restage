import AppKit
import CoreGraphics
import RestageKit

public struct OpenWindow: Sendable, Equatable {
    public let app: String
    public let bundleID: String
    public let pid: Int32
    public let number: Int
    public let title: String
    public let isMinimized: Bool
    public let isOnCurrentSpace: Bool

    let space: Int?
}

@MainActor
public enum OpenWindows {
    static let messagingTimeout: Float = 1.0

    private static let minimumSide: Double = 100

    public static func current() -> [OpenWindow] {
        let apps = regularApps()
        let map = SpaceInventory.map()
        let minimized = minimizedNumbers(of: apps)

        var found: [(order: Int, window: OpenWindow)] = []
        for (order, entry) in entries().enumerated() {
            guard let pid = entry[kCGWindowOwnerPID as String] as? Int32,
                  let app = apps[pid],
                  let number = entry[kCGWindowNumber as String] as? Int else { continue }

            let spaces = SpaceInventory.spaces(ofWindow: number) ?? []
            found.append((
                order,
                OpenWindow(
                    app: app.name, bundleID: app.bundleID, pid: pid, number: number,
                    title: (entry[kCGWindowName as String] as? String) ?? "",
                    isMinimized: minimized.contains(number),
                    isOnCurrentSpace: isCurrent(spaces: spaces, map: map),
                    space: spaces.first)))
        }

        return found
            .sorted { lhs, rhs in
                if lhs.window.app != rhs.window.app {
                    return lhs.window.app.localizedStandardCompare(rhs.window.app)
                        == .orderedAscending
                }
                return lhs.order < rhs.order
            }
            .map(\.window)
    }

    static func isOpen(_ target: OpenWindow) -> Bool {
        entries().contains { $0[kCGWindowNumber as String] as? Int == target.number }
    }

    private struct AppInfo {
        let name: String
        let bundleID: String
    }

    private static func entries() -> [[String: Any]] {
        let list = CGWindowListCopyWindowInfo(
            [.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.filter { entry in
            guard entry[kCGWindowLayer as String] as? Int == 0,
                  let bounds = entry[kCGWindowBounds as String] as? [String: Any],
                  let width = bounds["Width"] as? Double,
                  let height = bounds["Height"] as? Double else { return false }
            return width >= minimumSide && height >= minimumSide
        }
    }

    private static func regularApps() -> [Int32: AppInfo] {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        var result: [Int32: AppInfo] = [:]
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular
            && !app.isTerminated
            && app.processIdentifier != selfPID {
            guard let identity = RunningAppOwner.identity(of: app) else { continue }
            result[app.processIdentifier] = AppInfo(
                name: identity.name, bundleID: identity.bundleID)
        }
        return result
    }

    private static func minimizedNumbers(of apps: [Int32: AppInfo]) -> Set<Int> {
        axWindowNumbers(of: Array(apps.keys)).minimized
    }

    struct AXWindowNumbers {
        let listed: Set<Int>
        let minimized: Set<Int>
        let frames: [Int: CGRect]
    }

    static func axWindowNumbers(of pids: [Int32]) -> AXWindowNumbers {
        var listed: Set<Int> = []
        var minimized: Set<Int> = []
        var frames: [Int: CGRect] = [:]
        for pid in pids {
            let windows = (try? AXWindow.windows(ofPID: pid, timeout: messagingTimeout)) ?? []
            for window in windows {
                guard let number = window.windowNumber else { continue }
                listed.insert(number)
                frames[number] = window.currentFrame
                if window.isMinimized { minimized.insert(number) }
            }
        }
        return AXWindowNumbers(listed: listed, minimized: minimized, frames: frames)
    }

    private static func isCurrent(spaces: [Int], map: SpaceMap?) -> Bool {
        guard let map, !spaces.isEmpty else { return true }
        return map.isCurrent(spaces)
    }
}
