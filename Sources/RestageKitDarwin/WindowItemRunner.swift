import Foundation
import RestageKit

@MainActor
struct WindowItemRunner {
    let engine: AXWindowEngine

    func apply(
        _ placement: Placement, handle: ProcessHandle, screen: ScreenPlan,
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
            let wantsFullScreen = screen.wantsFullScreen(placement)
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
                let appeared = await Polling.poll(timeout: WorkspaceRunner.windowTimeout) {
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
                handle, selector: placement.selector, timeout: WorkspaceRunner.windowTimeout,
                claim: true, preferring: remembered?.preferred(pid: handle.pid))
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

        if placement.selector.titleContains != nil, !screen.wantsFullScreen(placement),
           let frame = window.currentFrame, CurrentState.matches(frame, placement.target) {
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .alreadySatisfied,
                expected: placement.target, actual: frame, detail: L10n.string("outcome.already_satisfied"))
        }

        let result = await engine.place(window, target: placement.target, display: screen.display)
        let wantsFullScreen = screen.wantsFullScreen(placement)
        guard wantsFullScreen, result.isPass else {
            let placed: ItemOutcome = noting(
                ItemOutcome(from: result, placement: placement, screen: screen),
                window: window, onOtherSpace: onOtherSpace, openedPath: opened ? placement.open : nil)
            return remembered?.recording(window, into: placed) ?? placed
        }

        let fullScreenResult = await engine.fullscreen(window)
        let placed: ItemOutcome = noting(
            ItemOutcome(from: fullScreenResult, placement: placement, screen: screen),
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
        if screen.wantsFullScreen(placement) {
            return CurrentState.isFullScreenElsewhere(pid: handle.pid)
        }
        return CurrentState.isPlacedElsewhere(pid: handle.pid, target: placement.target)
    }

    private func status(for error: Error, pid: Int32) -> OutcomeStatus {
        if case EngineError.noWindowMatchingTitle = error { return .failed }
        if case EngineError.windowsExhausted = error { return .failed }
        return CurrentState.windowCount(pid: pid) > 0 ? .unreachable : .failed
    }

    private func isSatisfied(
        _ placement: Placement, handle: ProcessHandle, screen: ScreenPlan
    ) -> Bool {
        if screen.wantsFullScreen(placement) {
            return CurrentState.isFullScreen(pid: handle.pid, on: screen.display)
        }
        return CurrentState.isPlaced(pid: handle.pid, target: placement.target)
    }
}
