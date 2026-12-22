import CoreGraphics
import RestageKit

@MainActor
struct BrowserItemRunner {
    let engine: AXWindowEngine
    let stateStore: RestageStateStore
    let windows: WindowItemRunner

    func apply(
        _ plan: TabPlan, handle: ProcessHandle, screen: ScreenPlan,
        browsers: BrowserRunSession
    ) async -> ItemOutcome {
        let dialect: BrowserDialect
        do {
            dialect = try BrowserDialect.forApp(plan.app)
        } catch {
            return ItemOutcome(
                screenID: screen.id, app: plan.app, status: .failed,
                detail: String(describing: error))
        }

        if plan.tabs.isEmpty {
            guard let target = plan.target else {
                return ItemOutcome(
                    screenID: screen.id, app: plan.app, status: .alreadySatisfied,
                    detail: L10n.string("outcome.nothing_to_do"))
            }
            return await windows.apply(
                Placement(
                    app: plan.app, slot: plan.slot, target: target, fullscreen: plan.fullscreen),
                handle: handle, screen: screen)
        }

        let alreadyFullScreen: Bool = screen.wantsFullScreen(plan)
            && BrowserWindowLocator.isFullScreen(plan, pid: handle.pid, store: stateStore) == true
        if !alreadyFullScreen {
            do {
                _ = try await engine.waitForWindow(
                    handle, selector: .mostRecentlyActive, timeout: WorkspaceRunner.windowTimeout,
                    claim: false)
            } catch {
                let status: OutcomeStatus = CurrentState.windowCount(pid: handle.pid) > 0
                    ? .unreachable : .failed
                return ItemOutcome(
                    screenID: screen.id, app: plan.app, status: status,
                    detail: String(describing: error))
            }
        }

        let tabs: TabController.Result
        do {
            tabs = try await TabController.apply(
                plan, screenID: screen.id, dialect: dialect,
                context: TabRunContext(
                    pid: handle.pid, launchedBrowser: handle.wasLaunched, store: stateStore),
                run: browsers)
        } catch {
            return ItemOutcome(
                screenID: screen.id, app: plan.app, status: .failed,
                detail: String(describing: error))
        }

        guard tabs.windowID != nil else {
            return ItemOutcome(
                screenID: screen.id, app: plan.app, status: .alreadySatisfied,
                detail: L10n.string("outcome.tabs_open_elsewhere", plan.tabs.count))
        }
        if alreadyFullScreen { return tabOutcome(tabs, plan: plan, screen: screen) }
        guard let target = plan.target else {
            return await fullScreenOnly(plan, handle: handle, screen: screen, tabs: tabs)
        }
        return await placeBrowserWindow(
            target, plan: plan, handle: handle, screen: screen, tabs: tabs)
    }

    private func placeBrowserWindow(
        _ target: CGRect, plan: TabPlan, handle: ProcessHandle,
        screen: ScreenPlan, tabs: TabController.Result
    ) async -> ItemOutcome {
        if !tabs.changedTabs, isBrowserSatisfied(plan, target: target, handle: handle,
                                                     screen: screen) {
            return ItemOutcome(
                screenID: screen.id, app: plan.app, status: .alreadySatisfied,
                expected: target, detail: L10n.string("outcome.tabs_and_placement_satisfied", plan.tabs.count))
        }

        AXWindow.setApplicationFrontmost(pid: handle.pid)
        guard let window = await BrowserWindowLocator.window(
            for: plan, handle: handle, engine: engine, store: stateStore)
        else {
            return tabOutcome(tabs, plan: plan, screen: screen)
        }
        var result = await engine.place(window, target: target, display: screen.display)
        if screen.wantsFullScreen(plan), result.isPass {
            result = await engine.fullscreen(window)
        }
        let placed = ItemOutcome(
            from: result,
            placement: Placement(app: plan.app, slot: plan.slot, target: target),
            screen: screen)
        guard tabs.openedCount > 0 else { return tabs.noting(placed) }
        return tabs.noting(ItemOutcome(
            screenID: placed.screenID, app: placed.app, status: placed.status,
            expected: placed.expected, actual: placed.actual,
            detail: L10n.string("outcome.tabs_added_with_placement", tabs.openedCount, placed.detail)))
    }

    private func isBrowserSatisfied(
        _ plan: TabPlan, target: CGRect, handle: ProcessHandle, screen: ScreenPlan
    ) -> Bool {
        if screen.wantsFullScreen(plan) {
            return BrowserWindowLocator.isFullScreen(plan, pid: handle.pid, store: stateStore)
                ?? CurrentState.isFullScreen(pid: handle.pid, on: screen.display)
        }
        return CurrentState.isPlaced(pid: handle.pid, target: target)
    }

    private func fullScreenOnly(
        _ plan: TabPlan, handle: ProcessHandle, screen: ScreenPlan, tabs: TabController.Result
    ) async -> ItemOutcome {
        guard screen.wantsFullScreen(plan) else {
            return tabOutcome(tabs, plan: plan, screen: screen)
        }
        if BrowserWindowLocator.isFullScreen(plan, pid: handle.pid, store: stateStore)
            ?? CurrentState.isFullScreen(pid: handle.pid, on: screen.display) {
            return tabOutcome(tabs, plan: plan, screen: screen)
        }
        guard let window = await BrowserWindowLocator.window(
            for: plan, handle: handle, engine: engine, store: stateStore)
        else { return tabOutcome(tabs, plan: plan, screen: screen) }
        let result = await engine.fullscreen(window)
        return ItemOutcome(
            from: result,
            placement: Placement(app: plan.app, slot: .full, target: .zero),
            screen: screen)
    }

    private func tabOutcome(
        _ result: TabController.Result, plan: TabPlan, screen: ScreenPlan
    ) -> ItemOutcome {
        guard result.changedTabs else {
            return ItemOutcome(
                screenID: screen.id, app: plan.app, status: .alreadySatisfied,
                detail: L10n.string("outcome.tabs_all_open", plan.tabs.count))
        }
        guard result.openedCount > 0 else {
            return ItemOutcome(
                screenID: screen.id, app: plan.app, status: .placed,
                detail: L10n.string("outcome.tabs_moved", result.movedCount))
        }
        return result.noting(ItemOutcome(
            screenID: screen.id, app: plan.app, status: .placed,
            detail: L10n.string("outcome.tabs_added", result.openedCount)))
    }
}
