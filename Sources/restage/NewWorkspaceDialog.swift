import AppKit
import RestageKit
import RestageKitDarwin

@MainActor
enum NewWorkspaceDialog {
    static func run(isBusy: @escaping (String) -> Bool) {
        guard let name = askName() else { return }
        save(
            name: name, title: L10n.string("new.contents_title", name), asksToReplace: true,
            isBusy: { isBusy(name) })
    }

    static func update(name: String, isBusy: @escaping () -> Bool) {
        save(
            name: name, title: L10n.string("checklist.update_title", name), asksToReplace: false,
            isBusy: isBusy)
    }

    private static func save(
        name: String, title: String, asksToReplace: Bool, isBusy: () -> Bool
    ) {
        guard AccessibilityPermission.isTrusted() else {
            Prompt.message(
                L10n.string("panel.permission.title"),
                AccessibilityPermission.onboardingMessage)
            return
        }
        guard !ScreenLock.isLocked() else {
            Prompt.message(L10n.string("new.screen_locked"), ScreenLock.message)
            return
        }

        while true {
            guard let displays = DisplayCatalog.current() else {
                Prompt.message(
                    L10n.string("new.display_failed"),
                    L10n.string("error.display.unavailable"))
                return
            }
            let captured = WorkspaceCapture.capture(name: name, displays: displays)
            let draft = SettingSaver.prefill(captured.draft)
            let rows: [ChecklistRow]
            do {
                rows = try SettingSaver.checklist(for: draft)
            } catch {
                Prompt.message(L10n.string("new.save_failed"), String(describing: error))
                return
            }
            guard !rows.isEmpty else {
                Prompt.message(
                    L10n.string("new.no_windows.title"),
                    L10n.string("new.no_windows.body"))
                return
            }

            switch SaveChecklistDialog.run(draft, rows: rows, title: title, notes: notes(for: captured)) {
            case .reload:
                continue
            case .cancelled:
                return
            case .displayChanged:
                Prompt.message(L10n.string("save.display_changed"), "")
                return
            case .saved(let result):
                guard !isBusy() else {
                    Prompt.message(L10n.string("new.save_failed"), L10n.string("run.busy"))
                    return
                }
                if let reason = SettingSaver.save(
                    result, prompt: .panel, asksToReplace: asksToReplace).failure {
                    Prompt.message(L10n.string("new.save_failed"), reason)
                }
                return
            }
        }
    }

    private static func askName() -> String? {
        while true {
            guard let typed = Prompt.text(
                title: L10n.string("new.title"),
                body: L10n.string("new.body"),
                confirmTitle: L10n.string("common.next"))
            else { return nil }

            let name = WorkspaceName.normalize(typed)
            if let reason = WorkspaceName.validate(name) {
                Prompt.message(L10n.string("new.bad_name"), reason)
                continue
            }
            return name
        }
    }

    private static func notes(for captured: WorkspaceCapture.Result) -> [String] {
        var notes: [String] = []

        let byOrder = captured.byOrder
        if !byOrder.isEmpty {
            let total = byOrder.values.reduce(0, +)
            let apps = byOrder.keys.sorted().joined(separator: ", ")
            notes.append(L10n.string("new.note.by_order_windows", total, apps))
        }
        if !captured.browsersWithoutTabs.isEmpty {
            let apps = captured.browsersWithoutTabs.map(\.app).joined(separator: ", ")
            notes.append(L10n.string("new.note.tabs_unreadable", apps))
        }
        if !captured.browsersWithoutURLs.isEmpty {
            let apps = captured.browsersWithoutURLs.joined(separator: ", ")
            notes.append(L10n.string("new.note.browser_no_urls", apps))
        }
        return notes
    }
}
