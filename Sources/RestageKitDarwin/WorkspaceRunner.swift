import AppKit
import RestageKit

@MainActor
public struct WorkspaceRunner {
    public static let windowTimeout: Duration = .seconds(30)

    static let reachRounds = 3

    private let engine: AXWindowEngine
    private let stateStore: RestageStateStore

    public init(
        engine: AXWindowEngine = AXWindowEngine(),
        stateStore: RestageStateStore = .standard()
    ) {
        self.engine = engine
        self.stateStore = stateStore
    }

    public func run(
        _ resolved: ResolvedWorkspace,
        onProgress: ((RunProgress) -> Void)? = nil
    ) async -> [ItemOutcome] {
        var outcomes: [ItemOutcome] = []
        let total = resolved.screens.reduce(0) { $0 + $1.items.count } + resolved.skipped.count
        let home = HomeSpace.captureDesktops()
        let memory = PlacedWindowMemory(
            store: stateStore, setting: resolved.workspace, configuration: resolved.configuration)
        let browsers = BrowserRunSession(resolved: resolved)

        for screen in resolved.screens {
            guard !Task.isCancelled else { return outcomes }
            outcomes.append(contentsOf: await runScreen(
                screen, home: home, memory: memory, browsers: browsers, completed: outcomes.count,
                total: total, onProgress: onProgress))
        }

        for skipped in resolved.skipped {
            outcomes.append(ItemOutcome(
                screenID: skipped.id, app: nil, status: .skipped, detail: skipped.reason))
        }

        home.restore()
        focusFirstAnchor(resolved)
        return outcomes
    }

    private func runScreen(
        _ screen: ScreenPlan, home: HomeSpace, memory: PlacedWindowMemory,
        browsers: BrowserRunSession, completed: Int, total: Int,
        onProgress: ((RunProgress) -> Void)?
    ) async -> [ItemOutcome] {
        var handles: [AppID: ProcessHandle] = [:]
        var launchFailures: [AppID: String] = [:]
        var results: [Int: ItemOutcome] = [:]
        var launched = 0

        for item in screen.items {
            guard !Task.isCancelled else { break }
            guard handles[item.app] == nil, launchFailures[item.app] == nil else { continue }
            onProgress?(RunProgress(
                phase: .launching, app: item.app, completed: completed + launched, total: total))
            do {
                handles[item.app] = try await engine.launch(item.app)
            } catch {
                launchFailures[item.app] = String(describing: error)
            }
            launched += 1
        }

        var positionsByApp: [AppID: [Int]] = [:]
        var appOrder: [AppID] = []
        for (position, item) in screen.items.enumerated() {
            if let reason = launchFailures[item.app] {
                results[position] = ItemOutcome(
                    screenID: screen.id, app: item.app, status: .failed, detail: reason)
                continue
            }
            guard handles[item.app] != nil else { continue }
            if positionsByApp[item.app] == nil { appOrder.append(item.app) }
            positionsByApp[item.app, default: []].append(position)
        }

        let sequencer = FullScreenSequencer(home: home, store: stateStore)
        await sequencer.reorder(screen.items.indices.compactMap { position in
            guard results[position] == nil, let handle = handles[screen.items[position].app],
                  wantsFullScreen(screen.items[position], screen: screen) else { return nil }
            return FullScreenSequencer.Wanted(screen.items[position], pid: handle.pid)
        })

        var done = 0
        for position in screen.items.indices.sorted() {
            guard !Task.isCancelled, results[position] == nil,
                  let handle = handles[screen.items[position].app],
                  wantsFullScreen(screen.items[position], screen: screen) else { continue }
            await sequencer.approach(
                FullScreenSequencer.Wanted(screen.items[position], pid: handle.pid))
            let outcome = await run(
                screen.items[position], handle: handle, screen: screen, follow: false,
                remembered: memory.target(at: position, on: screen), browsers: browsers)
            done += 1
            onProgress?(RunProgress(
                phase: .placing, app: screen.items[position].app,
                completed: completed + done, total: total))
            results[position] = outcome
        }
        await sequencer.returnHome()

        let tasks = appOrder.map { app -> Task<[(Int, ItemOutcome)], Never> in
            let positions = PlacementOrder.sorted(
                positionsByApp[app, default: []], in: screen.items)
                .filter { results[$0] == nil }
            let handle = handles[app]!
            return Task { @MainActor in
                var placed: [(Int, ItemOutcome)] = []
                for position in positions where !Task.isCancelled {
                    let outcome = await run(
                        screen.items[position], handle: handle, screen: screen, follow: false,
                        remembered: memory.target(at: position, on: screen), browsers: browsers)
                    done += 1
                    onProgress?(RunProgress(
                        phase: .placing, app: app, completed: completed + done, total: total))
                    placed.append((position, outcome))
                }
                return placed
            }
        }
        await withTaskCancellationHandler {
            for task in tasks {
                for (position, outcome) in await task.value { results[position] = outcome }
            }
        } onCancel: {
            for task in tasks { task.cancel() }
        }

        for _ in 0..<Self.reachRounds where !Task.isCancelled {
            var reached = false
            for (position, item) in screen.items.enumerated() {
                guard results[position]?.status == .unreachable,
                      let handle = handles[item.app] else { continue }
                let retried = await run(
                    item, handle: handle, screen: screen, follow: false,
                    remembered: memory.target(at: position, on: screen), browsers: browsers)
                if retried.status != .unreachable { reached = true }
                results[position] = retried
            }
            guard reached, results.values.contains(where: { $0.status == .unreachable })
            else { break }
        }

        if let anchor = screen.anchor, let handle = handles[anchor] {
            AXWindow.setApplicationFrontmost(pid: handle.pid)
        }

        return screen.items.indices.compactMap { results[$0] }
    }

    private func run(
        _ item: PlannedItem, handle: ProcessHandle, screen: ScreenPlan, follow: Bool,
        remembered: PlacedWindowTarget?, browsers: BrowserRunSession
    ) async -> ItemOutcome {
        switch item {
        case .place(let placement):
            return await apply(
                placement, handle: handle, screen: screen, follow: follow, remembered: remembered)
        case .tabs(let plan):
            return await applyTabs(
                plan, handle: handle, screen: screen, follow: follow, browsers: browsers)
        }
    }

    private func apply(
        _ placement: Placement, handle: ProcessHandle, screen: ScreenPlan, follow: Bool,
        remembered: PlacedWindowTarget? = nil
    ) async -> ItemOutcome {
        if placement.selector.titleContains == nil,
           isSatisfied(placement, handle: handle, screen: screen) {
            engine.claim(pid: handle.pid, matching: placement.target)
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .alreadySatisfied,
                expected: placement.target, detail: L10n.string("outcome.already_satisfied"))
        }

        var opened = false
        var titlesBlind = false
        if let wanted = placement.selector.titleContains {
            if !TitledWindowLocator.canReadTitles {
                titlesBlind = true
                TitledWindowLocator.requestTitleAccess()
            }
            let wantsFullScreen = screen.mode == .fullscreen || placement.fullscreen
            switch TitledWindowLocator.check(
                pid: handle.pid, titleContains: wanted, fullscreen: wantsFullScreen,
                target: placement.target)
            {
            case .satisfied:
                return ItemOutcome(
                    screenID: screen.id, app: placement.app, status: .alreadySatisfied,
                    expected: placement.target, detail: L10n.string("outcome.already_satisfied"))
            case .absent:
                guard let path = placement.open else { break }
                do {
                    try await ProjectOpener.open(path, in: placement.app)
                    opened = true
                } catch {
                    return ItemOutcome(
                        screenID: screen.id, app: placement.app, status: .failed,
                        expected: placement.target, detail: String(describing: error))
                }
                let appeared = await Polling.poll(timeout: Self.windowTimeout) {
                    let verdict = TitledWindowLocator.check(
                        pid: handle.pid, titleContains: wanted, fullscreen: wantsFullScreen,
                        target: placement.target)
                    return verdict == .absent ? nil : verdict
                }
                if appeared == .satisfied {
                    return ItemOutcome(
                        screenID: screen.id, app: placement.app, status: .placed,
                        expected: placement.target,
                        detail: L10n.string(
                            "outcome.opened_path", (path as NSString).lastPathComponent))
                }
            case .present:
                break
            }
        }

        let onOtherSpace = isOnlyElsewhere(pid: handle.pid)

        if placement.selector.titleContains == nil,
           satisfiedElsewhere(placement, handle: handle, screen: screen) {
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .alreadySatisfied,
                expected: placement.target, detail: L10n.string("outcome.already_satisfied")
            ).noting(L10n.string("outcome.placed_on_other_space"))
        }

        let window: WindowHandle
        do {
            window = try await engine.waitForWindow(
                handle, selector: placement.selector, timeout: Self.windowTimeout,
                mayFollowOtherSpaces: follow, claim: true,
                preferring: remembered?.preferred(pid: handle.pid))
        } catch {
            var failure = ItemOutcome(
                screenID: screen.id, app: placement.app,
                status: status(for: error, pid: handle.pid),
                expected: placement.target, detail: String(describing: error))
            if titlesBlind {
                failure = failure.noting(L10n.string("error.titles.unreadable"))
            }
            return failure
        }

        if placement.selector.titleContains != nil, screen.mode != .fullscreen,
           !placement.fullscreen,
           let frame = window.currentFrame, CurrentState.matches(frame, placement.target) {
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .alreadySatisfied,
                expected: placement.target, actual: frame, detail: L10n.string("outcome.already_satisfied"))
        }

        let result = await engine.place(window, target: placement.target, display: screen.display)
        let wantsFullScreen = screen.mode == .fullscreen || placement.fullscreen
        guard wantsFullScreen, result.isPass else {
            let placed: ItemOutcome = noting(
                outcome(from: result, placement: placement, screen: screen),
                window: window, onOtherSpace: onOtherSpace, openedPath: opened ? placement.open : nil)
            return remembered?.recording(window, into: placed) ?? placed
        }

        let fullScreenResult = await engine.fullscreen(window)
        let placed: ItemOutcome = noting(
            outcome(from: fullScreenResult, placement: placement, screen: screen),
            window: window, onOtherSpace: onOtherSpace, openedPath: opened ? placement.open : nil)
        return remembered?.recording(window, into: placed) ?? placed
    }

    private func noting(
        _ outcome: ItemOutcome, window: WindowHandle, onOtherSpace: Bool, openedPath: String? = nil
    ) -> ItemOutcome {
        var result = outcome
        if let openedPath {
            result = result.noting(
                L10n.string("outcome.opened_path", (openedPath as NSString).lastPathComponent))
        } else if window.wasOpened {
            result = result.noting(L10n.string("outcome.opened_new_window"))
        }
        guard onOtherSpace, result.status.isSuccess else { return result }
        return result.noting(L10n.string("outcome.placed_on_other_space"))
    }

    private func isOnlyElsewhere(pid: Int32) -> Bool {
        guard let census = WindowInventory.census(pid: pid) else { return false }
        return census.here.isEmpty && !census.elsewhere.isEmpty
    }

    private func satisfiedElsewhere(
        _ placement: Placement, handle: ProcessHandle, screen: ScreenPlan
    ) -> Bool {
        if screen.mode == .fullscreen || placement.fullscreen {
            return CurrentState.isFullScreenElsewhere(pid: handle.pid)
        }
        return CurrentState.isPlacedElsewhere(pid: handle.pid, target: placement.target)
    }

    private func applyTabs(
        _ plan: TabPlan, handle: ProcessHandle, screen: ScreenPlan, follow: Bool,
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
            return await apply(
                Placement(
                    app: plan.app, slot: plan.slot, target: target, fullscreen: plan.fullscreen),
                handle: handle, screen: screen, follow: follow)
        }

        let alreadyFullScreen: Bool = wantsFullScreen(plan, screen: screen)
            && BrowserWindowLocator.isFullScreen(plan, pid: handle.pid, store: stateStore) == true
        if !alreadyFullScreen {
            do {
                _ = try await engine.waitForWindow(
                    handle, selector: .mostRecentlyActive, timeout: Self.windowTimeout,
                    mayFollowOtherSpaces: follow, claim: false)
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
            target, plan: plan, handle: handle, screen: screen, tabs: tabs,
            follow: follow)
    }

    private func placeBrowserWindow(
        _ target: CGRect, plan: TabPlan, handle: ProcessHandle,
        screen: ScreenPlan, tabs: TabController.Result, follow: Bool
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
        if wantsFullScreen(plan, screen: screen), result.isPass {
            result = await engine.fullscreen(window)
        }
        let placed = outcome(
            from: result,
            placement: Placement(app: plan.app, slot: plan.slot, target: target),
            screen: screen)
        guard tabs.openedCount > 0 else { return tabs.noting(placed) }
        return tabs.noting(ItemOutcome(
            screenID: placed.screenID, app: placed.app, status: placed.status,
            expected: placed.expected, actual: placed.actual,
            detail: L10n.string("outcome.tabs_added_with_placement", tabs.openedCount, placed.detail)))
    }

    private func wantsFullScreen(_ plan: TabPlan, screen: ScreenPlan) -> Bool {
        plan.fullscreen || screen.mode == .fullscreen
    }

    private func wantsFullScreen(_ item: PlannedItem, screen: ScreenPlan) -> Bool {
        switch item {
        case .place(let placement):
            return placement.fullscreen || screen.mode == .fullscreen
        case .tabs(let plan):
            return wantsFullScreen(plan, screen: screen)
        }
    }

    private func isBrowserSatisfied(
        _ plan: TabPlan, target: CGRect, handle: ProcessHandle, screen: ScreenPlan
    ) -> Bool {
        if wantsFullScreen(plan, screen: screen) {
            return BrowserWindowLocator.isFullScreen(plan, pid: handle.pid, store: stateStore)
                ?? CurrentState.isFullScreen(pid: handle.pid, on: screen.display)
        }
        return CurrentState.isPlaced(pid: handle.pid, target: target)
    }

    private func fullScreenOnly(
        _ plan: TabPlan, handle: ProcessHandle, screen: ScreenPlan, tabs: TabController.Result
    ) async -> ItemOutcome {
        guard wantsFullScreen(plan, screen: screen) else {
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
        return outcome(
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

    private func status(for error: Error, pid: Int32) -> OutcomeStatus {
        if case EngineError.noWindowMatchingTitle = error { return .failed }
        if case EngineError.windowsExhausted = error { return .failed }
        return CurrentState.windowCount(pid: pid) > 0 ? .unreachable : .failed
    }

    private func isSatisfied(
        _ placement: Placement, handle: ProcessHandle, screen: ScreenPlan
    ) -> Bool {
        if screen.mode == .fullscreen || placement.fullscreen {
            return CurrentState.isFullScreen(pid: handle.pid, on: screen.display)
        }
        return CurrentState.isPlaced(pid: handle.pid, target: placement.target)
    }

    private func outcome(
        from result: PlacementResult, placement: Placement, screen: ScreenPlan
    ) -> ItemOutcome {
        switch result {
        case .ok(let actual, _, _, let warnings):
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .placed,
                expected: placement.target, actual: actual,
                detail: warnings.joined(separator: "; "))
        case .constrained(let actual, let expected, let reason):
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .constrained,
                expected: expected, actual: actual, detail: reason)
        case .failed(let expected, let actual, let reason):
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .failed,
                expected: expected, actual: actual, detail: reason)
        }
    }

    private func focusFirstAnchor(_ resolved: ResolvedWorkspace) {
        guard let screen = resolved.screens.first,
              let anchor = screen.anchor,
              let bundleID = try? InstalledApps.bundleID(for: anchor),
              let app = AppLauncher.runningApplication(bundleID: bundleID) else { return }

        let pid = app.processIdentifier
        guard WindowInventory.hereCount(pid: pid) > 0 else { return }

        AXWindow.setApplicationFrontmost(pid: pid)
        (try? AXWindow.windows(ofPID: pid))?.first { $0.currentFrame != nil }?.raise()
    }
}
