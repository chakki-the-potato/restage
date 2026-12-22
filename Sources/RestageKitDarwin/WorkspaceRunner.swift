import AppKit
import RestageKit

@MainActor
public struct WorkspaceRunner {
    public static let windowTimeout: Duration = .seconds(30)

    static let reachRounds = 3

    private let engine: AXWindowEngine
    private let stateStore: RestageStateStore
    private let windows: WindowItemRunner
    private let browserItems: BrowserItemRunner

    public init(
        engine: AXWindowEngine = AXWindowEngine(),
        stateStore: RestageStateStore = .standard()
    ) {
        self.engine = engine
        self.stateStore = stateStore
        self.windows = WindowItemRunner(engine: engine)
        self.browserItems = BrowserItemRunner(
            engine: engine, stateStore: stateStore, windows: windows)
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
                  screen.wantsFullScreen(screen.items[position]) else { return nil }
            return FullScreenSequencer.Wanted(screen.items[position], pid: handle.pid)
        })

        var done = 0
        for position in screen.items.indices.sorted() {
            guard !Task.isCancelled, results[position] == nil,
                  let handle = handles[screen.items[position].app],
                  screen.wantsFullScreen(screen.items[position]) else { continue }
            await sequencer.approach(
                FullScreenSequencer.Wanted(screen.items[position], pid: handle.pid))
            let outcome = await run(
                screen.items[position], handle: handle, screen: screen,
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
                        screen.items[position], handle: handle, screen: screen,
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
                    item, handle: handle, screen: screen,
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
        _ item: PlannedItem, handle: ProcessHandle, screen: ScreenPlan,
        remembered: PlacedWindowTarget?, browsers: BrowserRunSession
    ) async -> ItemOutcome {
        switch item {
        case .place(let placement):
            return await windows.apply(
                placement, handle: handle, screen: screen, remembered: remembered)
        case .tabs(let plan):
            return await browserItems.apply(
                plan, handle: handle, screen: screen, browsers: browsers)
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
