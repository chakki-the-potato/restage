public enum DraftFromConfig {
    public static func draft(from config: WorkspaceConfig, version: LayoutVersion) -> WorkspaceDraft {
        WorkspaceDraft(
            name: config.workspace,
            hotkey: config.hotkey,
            hideOthers: config.hideOthers,
            screens: screens(of: version),
            uncheckedApps: version.uncheckedApps)
    }

    public static func setting(from config: WorkspaceConfig) -> SettingDraft {
        SettingDraft(
            name: config.workspace,
            hotkey: config.hotkey,
            hideOthers: config.hideOthers,
            autoArrange: config.autoArrange,
            createdAt: config.createdAt,
            versions: config.versions.map { version in
                VersionDraft(
                    editedAt: version.editedAt, screens: screens(of: version),
                    uncheckedApps: version.uncheckedApps)
            })
    }

    private static func screens(of version: LayoutVersion) -> [ScreenDraft] {
        version.screens.map { screen in
            ScreenDraft(
                kind: screen.kind,
                area: screen.area,
                center: screen.center,
                items: screen.items.map(item(from:)),
                mode: screen.mode,
                anchor: screen.anchor?.rawValue)
        }
    }

    private static func item(from config: ItemConfig) -> ItemDraft {
        switch config {
        case .app(let app):
            var draft = ItemDraft(
                app: app.app.rawValue, slot: app.slot, kind: .app(title: app.title),
                fullscreen: app.fullscreen, open: app.open)
            draft.frame = app.frame
            return draft
        case .browser(let browser):
            var draft = ItemDraft(
                app: browser.app.rawValue, slot: browser.slot,
                kind: .browser(tabs: browser.tabs), fullscreen: browser.fullscreen)
            draft.window = browser.window
            draft.profile = browser.profile
            draft.frame = browser.frame
            return draft
        }
    }
}
