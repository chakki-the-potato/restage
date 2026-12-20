import CoreGraphics

public enum WorkspaceResolver {
    public static func resolve(
        _ version: LayoutVersion, workspace: String, displays: DisplayList
    ) -> ResolvedWorkspace {
        let pairs: [ScreenPair] = ScreenMatcher.pairs(saved: version.screens, current: displays.screens)
        var plans: [ScreenPlan] = []
        var skipped: [SkippedScreen] = []

        for (index, (screen, name)) in zip(version.screens, version.screenNames).enumerated() {
            guard let pair = pairs.first(where: { $0.saved == index }) else {
                skipped.append(SkippedScreen(
                    id: name.id, reason: L10n.string("error.display.screen_missing", name.id)))
                continue
            }
            guard !screen.items.isEmpty else { continue }
            plans.append(plan(for: screen, id: name.id, on: displays.screens[pair.current].display))
        }

        return ResolvedWorkspace(
            workspace: workspace, configuration: version.configuration, screens: plans,
            skipped: skipped)
    }

    private static func plan(
        for screen: VersionScreen, id: String, on display: DisplayInfo
    ) -> ScreenPlan {
        let items = screen.items.compactMap { item -> PlannedItem? in
            switch item {
            case .app(let app):
                guard let target = WindowGeometry.target(
                    slot: app.slot, frame: app.frame, in: display) else { return nil }
                return .place(Placement(
                    app: app.app, slot: app.slot, target: target,
                    selector: WindowSelector(titleContains: app.windowTitleHint),
                    open: app.open, fullscreen: app.fullscreen))
            case .browser(let browser):
                return .tabs(TabPlan(
                    app: browser.app, window: browser.window, slot: browser.slot,
                    target: WindowGeometry.target(
                        slot: browser.slot, frame: browser.frame, in: display),
                    tabs: browser.tabs.map(URLNormalizer.normalize),
                    fullscreen: browser.fullscreen, profile: browser.profile))
            }
        }

        return ScreenPlan(
            id: id, display: display, mode: screen.mode, anchor: screen.anchor, items: items)
    }
}
