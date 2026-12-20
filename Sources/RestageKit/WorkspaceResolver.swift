import CoreGraphics

public enum WorkspaceResolver {
    public static func resolve(
        _ version: LayoutVersion, workspace: String, displays: DisplayList
    ) -> ResolvedWorkspace {
        var plans: [ScreenPlan] = []
        var skipped: [SkippedScreen] = []

        for (screen, name) in zip(version.screens, version.screenNames) {
            let candidates: [ActiveScreen] = displays.screens(of: screen.kind)
            let position: Int = (name.ordinal ?? 1) - 1
            guard candidates.indices.contains(position) else {
                skipped.append(SkippedScreen(
                    id: name.id, reason: L10n.string("error.display.screen_missing", name.id)))
                continue
            }
            guard !screen.items.isEmpty else { continue }
            plans.append(plan(for: screen, id: name.id, on: candidates[position].display))
        }

        return ResolvedWorkspace(workspace: workspace, screens: plans, skipped: skipped)
    }

    private static func plan(
        for screen: VersionScreen, id: String, on display: DisplayInfo
    ) -> ScreenPlan {
        let items = screen.items.map { item -> PlannedItem in
            switch item {
            case .app(let app):
                let target = SlotGeometry.frame(
                    for: app.slot, in: display.visibleFrame, primaryMaxY: display.primaryMaxY)
                return .place(Placement(
                    app: app.app, slot: app.slot, target: target,
                    selector: WindowSelector(titleContains: app.windowTitleHint),
                    open: app.open, fullscreen: app.fullscreen))
            case .browser(let browser):
                let target = browser.slot.map {
                    SlotGeometry.frame(
                        for: $0, in: display.visibleFrame, primaryMaxY: display.primaryMaxY)
                }
                return .tabs(TabPlan(
                    app: browser.app, window: browser.window, slot: browser.slot,
                    target: target, tabs: browser.tabs.map(URLNormalizer.normalize),
                    fullscreen: browser.fullscreen))
            }
        }

        return ScreenPlan(
            id: id, display: display, mode: screen.mode, anchor: screen.anchor, items: items)
    }
}
