import AppKit
import CoreGraphics
import RestageKit

public struct MovedWindow {
    let window: AXWindow
    let frame: CGRect
}

@MainActor
public struct WindowMover {
    public struct Result {
        public let moved: [MovedWindow]
        public let failures: [String]
    }

    private let stateStore: RestageStateStore

    public init(stateStore: RestageStateStore = .standard()) {
        self.stateStore = stateStore
    }

    public func move(_ resolved: ResolvedWorkspace) async throws -> Result {
        let arrivals: [ArrivedTab] = try stateStore.load().arrivedTabs
        var failures: [String] = []
        let browserWindows: [ItemKey: AXWindow] = pairBrowserWindows(
            resolved, arrivals: arrivals, failures: &failures)
        var taken: Set<AXUIElement> = Set(browserWindows.values.map(\.element))
        var moved: [MovedWindow] = []

        for (screenIndex, screen) in resolved.screens.enumerated() {
            for (itemIndex, item) in screen.items.enumerated() {
                guard !Task.isCancelled else { return Result(moved: moved, failures: failures) }
                guard !wantsFullScreen(item, on: screen) else { continue }
                let window: AXWindow?
                let target: CGRect?
                switch item {
                case .place(let placement):
                    target = placement.target
                    window = nextWindow(
                        of: placement.app, titleContains: placement.selector.titleContains,
                        excluding: taken)
                case .tabs(let plan) where plan.tabs.isEmpty:
                    target = plan.target
                    window = nextWindow(of: plan.app, titleContains: nil, excluding: taken)
                case .tabs(let plan):
                    target = plan.target
                    window = browserWindows[ItemKey(screen: screenIndex, item: itemIndex)]
                }
                guard let window, let target, let frame = window.currentFrame else { continue }
                taken.insert(window.element)
                guard !WindowGeometry.isInPlace(frame, target) else { continue }
                moved.append(MovedWindow(window: window, frame: frame))
                let result: PlacementResult = await WindowPlacer.place(window, target: target)
                _ = await WindowPlacer.keepInside(
                    window, after: result, bounds: screen.display.axBounds)
            }
        }
        return Result(moved: moved, failures: failures)
    }

    public func restore(_ moved: [MovedWindow]) async {
        for record in moved.reversed() {
            guard let frame = record.window.currentFrame, isMovable(record.window),
                  !WindowGeometry.isInPlace(frame, record.frame) else { continue }
            _ = await WindowPlacer.place(record.window, target: record.frame)
        }
    }

    private struct ItemKey: Hashable {
        let screen: Int
        let item: Int
    }

    private func wantsFullScreen(_ item: PlannedItem, on screen: ScreenPlan) -> Bool {
        guard screen.mode != .fullscreen else { return true }
        switch item {
        case .place(let placement): return placement.fullscreen
        case .tabs(let plan): return plan.fullscreen
        }
    }

    private func runningPID(of app: AppID) -> Int32? {
        guard let bundleID = try? InstalledApps.bundleID(for: app),
              let running = AppLauncher.runningApplication(bundleID: bundleID) else { return nil }
        return running.processIdentifier
    }

    private func movableWindows(of app: AppID) -> [AXWindow] {
        guard let pid = runningPID(of: app),
              let windows = try? AXWindow.windows(ofPID: pid) else { return [] }
        return windows.filter(isMovable)
    }

    private func isMovable(_ window: AXWindow) -> Bool {
        guard window.role == AXAttributes.windowRole, !window.isMinimized, !window.isFullScreen,
              window.isOnActiveSpace, let frame = window.currentFrame else { return false }
        return frame.width > 0 && frame.height > 0
    }

    private func nextWindow(
        of app: AppID, titleContains wanted: String?, excluding taken: Set<AXUIElement>
    ) -> AXWindow? {
        let free: [AXWindow] = movableWindows(of: app).filter { !taken.contains($0.element) }
        guard let wanted = wanted?.lowercased() else { return free.first }
        return free.first { $0.title?.lowercased().contains(wanted) == true }
    }

    private func pairBrowserWindows(
        _ resolved: ResolvedWorkspace, arrivals: [ArrivedTab], failures: inout [String]
    ) -> [ItemKey: AXWindow] {
        var plansByApp: [AppID: [(key: ItemKey, plan: TabPlan)]] = [:]
        for (screenIndex, screen) in resolved.screens.enumerated() {
            for (itemIndex, item) in screen.items.enumerated() {
                guard case .tabs(let plan) = item, !plan.tabs.isEmpty,
                      !wantsFullScreen(item, on: screen) else { continue }
                plansByApp[plan.app, default: []].append(
                    (ItemKey(screen: screenIndex, item: itemIndex), plan))
            }
        }

        var result: [ItemKey: AXWindow] = [:]
        for (app, plans) in plansByApp {
            guard let pid = runningPID(of: app) else { continue }
            let dialect: BrowserDialect
            let captured: [CapturedBrowserWindow]
            do {
                dialect = try BrowserDialect.forApp(app)
                captured = try BrowserSnapshot.windows(of: app).filter { !$0.isPrivate }
            } catch {
                failures.append(L10n.string("auto_arrange.tabs_unreadable", app.rawValue, "\(error)"))
                continue
            }
            let pairs: [BrowserWindowPair] = BrowserWindowPairing.pairs(
                saved: plans.map { BrowserWindowTabs(app: dialect.applicationName, urls: $0.plan.tabs) },
                current: captured.map { BrowserWindowTabs(app: dialect.applicationName, urls: $0.tabs) },
                arrivals: arrivals, session: ArrivedTabRecorder.session(pid: pid))
            let windows: [AXWindow] = ((try? AXWindow.windows(ofPID: pid)) ?? []).filter(isMovable)
            for pair in pairs {
                let frame: CGRect = captured[pair.current].frame
                guard let window = windows.first(where: { window in
                    guard let current = window.currentFrame else { return false }
                    return BrowserSnapshot.index(
                        matching: current, in: [CapturedBrowserWindow(frame: frame, tabs: [])]) != nil
                }) else { continue }
                result[plans[pair.saved].key] = window
            }
        }
        return result
    }
}
