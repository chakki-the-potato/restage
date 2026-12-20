import AppKit
import CoreGraphics
import RestageKit

public struct MovedWindow {
    let window: AXWindow
    let frame: CGRect
}

public enum MoveTargets: Sendable {
    case version
    case preferring([Int: CGRect])
    case only([Int: CGRect])
}

@MainActor
public struct WindowMover {
    public struct Result {
        public let moved: [MovedWindow]
        public let failures: [String]
    }

    private struct Step {
        let window: AXWindow
        let frame: CGRect
        let target: CGRect
        let bounds: CGRect
        let remembered: PlacedWindowTarget?
    }

    private let stateStore: RestageStateStore

    public init(stateStore: RestageStateStore = .standard()) {
        self.stateStore = stateStore
    }

    public func move(
        _ resolved: ResolvedWorkspace, targets: MoveTargets = .version
    ) async throws -> Result {
        var failures: [String] = []
        let steps: [Step] = try plan(resolved, targets: targets, failures: &failures)
        var moved: [MovedWindow] = []
        for step in steps {
            guard !Task.isCancelled else { break }
            moved.append(MovedWindow(window: step.window, frame: step.frame))
            let result: PlacementResult = await WindowPlacer.place(step.window, target: step.target)
            _ = await WindowPlacer.keepInside(step.window, after: result, bounds: step.bounds)
            do {
                try step.remembered?.record(step.window)
            } catch {
                failures.append(String(describing: error))
            }
        }
        return Result(moved: moved, failures: failures)
    }

    public func needsMoving(_ resolved: ResolvedWorkspace, targets: MoveTargets) throws -> Bool {
        var failures: [String] = []
        return !(try plan(resolved, targets: targets, failures: &failures)).isEmpty
    }

    private func plan(
        _ resolved: ResolvedWorkspace, targets: MoveTargets, failures: inout [String]
    ) throws -> [Step] {
        let arrivals: [ArrivedTab] = try stateStore.load().arrivedTabs
        let browserWindows: [ItemKey: AXWindow] = pairBrowserWindows(
            resolved, arrivals: arrivals, failures: &failures)
        var taken: Set<AXUIElement> = Set(browserWindows.values.map(\.element))
        var steps: [Step] = []
        let memory = PlacedWindowMemory(
            store: stateStore, setting: resolved.workspace, configuration: resolved.configuration)

        for (screenIndex, screen) in resolved.screens.enumerated() {
            for (itemIndex, item) in screen.items.enumerated() {
                guard !wantsFullScreen(item, on: screen) else { continue }
                let window: AXWindow?
                let versionTarget: CGRect?
                let remembered: PlacedWindowTarget? = memory.target(at: itemIndex, on: screen)
                switch item {
                case .place(let placement):
                    versionTarget = placement.target
                    window = nextWindow(
                        of: placement.app, titleContains: placement.selector.titleContains,
                        excluding: taken, remembered: remembered)
                case .tabs(let plan) where plan.tabs.isEmpty:
                    versionTarget = plan.target
                    window = nextWindow(
                        of: plan.app, titleContains: nil, excluding: taken, remembered: nil)
                case .tabs(let plan):
                    versionTarget = plan.target
                    window = browserWindows[ItemKey(screen: screenIndex, item: itemIndex)]
                }
                guard let window, let frame = window.currentFrame else { continue }
                taken.insert(window.element)
                guard let target = target(for: window, version: versionTarget, targets: targets),
                      !WindowGeometry.isInPlace(frame, target) else { continue }
                steps.append(Step(
                    window: window, frame: frame, target: target, bounds: screen.display.axBounds,
                    remembered: remembered))
            }
        }
        return steps
    }

    private func target(
        for window: AXWindow, version: CGRect?, targets: MoveTargets
    ) -> CGRect? {
        switch targets {
        case .version:
            return version
        case .preferring(let preferred):
            return window.windowNumber.flatMap { preferred[$0] } ?? version
        case .only(let chosen):
            return window.windowNumber.flatMap { chosen[$0] }
        }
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

    private func movableWindows(of pid: Int32) -> [AXWindow] {
        guard let windows = try? AXWindow.windows(ofPID: pid) else { return [] }
        return windows.filter(isMovable)
    }

    private func isMovable(_ window: AXWindow) -> Bool {
        guard window.role == AXAttributes.windowRole, !window.isMinimized, !window.isFullScreen,
              window.isOnActiveSpace, let frame = window.currentFrame else { return false }
        return frame.width > 0 && frame.height > 0
    }

    private func nextWindow(
        of app: AppID, titleContains wanted: String?, excluding taken: Set<AXUIElement>,
        remembered: PlacedWindowTarget?
    ) -> AXWindow? {
        guard let pid = runningPID(of: app) else { return nil }
        let free: [AXWindow] = movableWindows(of: pid).filter { !taken.contains($0.element) }
        let candidates: [AXWindow] = wanted.map { wanted in
            free.filter { $0.title?.lowercased().contains(wanted.lowercased()) == true }
        } ?? free
        return LastPlacedOrder.ordered(candidates, preferring: remembered?.preferred(pid: pid)).first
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
