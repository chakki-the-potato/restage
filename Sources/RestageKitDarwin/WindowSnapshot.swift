import AppKit
import CoreGraphics
import RestageKit

public struct CapturedWindow: Sendable, Equatable {
    public let appName: String
    public let bundleID: String
    public let title: String
    public let frame: CGRect
    public let isOnCurrentSpace: Bool
    public let isFullScreen: Bool
    public let isSharedFullScreen: Bool
    public let isMinimized: Bool
    public let isHidden: Bool
    public let sourceWindow: PlacedWindow?

    public init(
        appName: String, bundleID: String, title: String, frame: CGRect,
        isOnCurrentSpace: Bool, isFullScreen: Bool = false, isSharedFullScreen: Bool = false,
        isMinimized: Bool = false, isHidden: Bool = false, sourceWindow: PlacedWindow? = nil
    ) {
        self.appName = appName
        self.bundleID = bundleID
        self.title = title
        self.frame = frame
        self.isOnCurrentSpace = isOnCurrentSpace
        self.isFullScreen = isFullScreen
        self.isSharedFullScreen = isSharedFullScreen
        self.isMinimized = isMinimized
        self.isHidden = isHidden
        self.sourceWindow = sourceWindow
    }
}

@MainActor
public enum WindowSnapshot {
    private static let minimumSide: CGFloat = 100

    public static func current() -> [CapturedWindow] {
        let apps = regularApps()
        let visible = onScreenWindowIDs()
        let displays = NSScreen.screens.map(\.frame)
        let bounds = WindowInventory.displayBounds()
        let map = SpaceInventory.map()
        let ax = OpenWindows.axWindowNumbers(of: Array(apps.keys))

        let all = CGWindowListCopyWindowInfo(
            [.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

        return all.compactMap { window -> (window: CapturedWindow, spacePosition: Int)? in
            guard let pid = window[kCGWindowOwnerPID as String] as? Int32,
                  let app = apps[pid],
                  window[kCGWindowLayer as String] as? Int == 0,
                  let drawnFrame = rect(from: window) else { return nil }

            let id = window[kCGWindowNumber as String] as? Int ?? -1
            let frame = ax.frames[id] ?? drawnFrame
            guard frame.width >= minimumSide, frame.height >= minimumSide else { return nil }
            let isMinimized = ax.minimized.contains(id)
            let isHidden = app.isHidden
            let isTucked = isMinimized || (isHidden && ax.listed.contains(id))
            let source: PlacedWindow? = PlacedWindowMemory.marker(windowID: id, pid: pid)
            guard let map else {
                let onCurrentSpace = visible.contains(id) || isTucked
                return (CapturedWindow(
                    appName: app.name, bundleID: app.bundleID,
                    title: (window[kCGWindowName as String] as? String) ?? "",
                    frame: frame, isOnCurrentSpace: onCurrentSpace,
                    isFullScreen: !onCurrentSpace && coversWholeDisplay(frame, displays),
                    isMinimized: isMinimized, isHidden: isHidden, sourceWindow: source),
                    Int.max)
            }

            let spaces = SpaceInventory.spaces(ofWindow: id) ?? []
            let isPlaceable = !spaces.isEmpty
                && bounds.contains(where: { $0.intersects(frame) })
                && map.holdsAllOf(spaces, window: id)
            guard isPlaceable || isTucked else { return nil }
            guard !isUndrawn(
                isOnCurrentSpace: map.isCurrent(spaces), isOnScreen: visible.contains(id),
                isListed: ax.listed.contains(id)) else { return nil }

            return (CapturedWindow(
                appName: app.name,
                bundleID: app.bundleID,
                title: (window[kCGWindowName as String] as? String) ?? "",
                frame: frame,
                isOnCurrentSpace: spaces.isEmpty || map.isCurrent(spaces),
                isFullScreen: !spaces.isEmpty && map.isFullScreen(spaces),
                isSharedFullScreen: !spaces.isEmpty && map.isSharedFullScreen(spaces),
                isMinimized: isMinimized, isHidden: isHidden, sourceWindow: source),
                map.position(of: spaces))
        }
        .sorted { lhs, rhs in
            if lhs.window.isOnCurrentSpace != rhs.window.isOnCurrentSpace {
                return lhs.window.isOnCurrentSpace
            }
            if lhs.window.isFullScreen, rhs.window.isFullScreen,
               lhs.spacePosition != rhs.spacePosition {
                return lhs.spacePosition < rhs.spacePosition
            }
            if lhs.window.frame.minX != rhs.window.frame.minX {
                return lhs.window.frame.minX < rhs.window.frame.minX
            }
            if lhs.window.frame.minY != rhs.window.frame.minY {
                return lhs.window.frame.minY < rhs.window.frame.minY
            }
            return lhs.window.appName < rhs.window.appName
        }
        .map(\.window)
    }

    nonisolated static func isUndrawn(
        isOnCurrentSpace: Bool, isOnScreen: Bool, isListed: Bool
    ) -> Bool {
        isOnCurrentSpace && !isOnScreen && !isListed
    }

    private struct AppInfo {
        let name: String
        let bundleID: String
        let isHidden: Bool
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
                name: identity.name, bundleID: identity.bundleID, isHidden: app.isHidden)
        }
        return result
    }

    private static func onScreenWindowIDs() -> Set<Int> {
        let onScreen = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
            ?? []
        return Set(onScreen.compactMap { $0[kCGWindowNumber as String] as? Int })
    }

    private static func coversWholeDisplay(_ frame: CGRect, _ displays: [CGRect]) -> Bool {
        displays.contains { display in
            abs(frame.width - display.width) <= fullScreenTolerance
                && abs(frame.height - display.height) <= fullScreenTolerance
        }
    }

    private static let fullScreenTolerance: CGFloat = 4

    private static func rect(from window: [String: Any]) -> CGRect? {
        guard let bounds = window[kCGWindowBounds as String] as? [String: Any],
              let x = bounds["X"] as? Double, let y = bounds["Y"] as? Double,
              let width = bounds["Width"] as? Double,
              let height = bounds["Height"] as? Double else { return nil }
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
