import Foundation
import RestageKit
import RestageKitDarwin

@MainActor
enum SettingSaver {
    enum Prompting {
        case none
        case panel
        case console
    }

    enum Outcome {
        case saved(path: String)
        case kept
        case failed(String)

        var failure: String? {
            if case .failed(let reason) = self { return reason }
            return nil
        }
    }

    private enum Existing {
        case none
        case found(WorkspaceConfig)
        case unreadable(String)
    }

    static func prefill(_ draft: WorkspaceDraft) -> WorkspaceDraft {
        guard case .found(let config) = existing(draft.name) else { return draft }
        var result = draft
        result.hotkey = config.hotkey
        result.hideOthers = config.hideOthers
        return result
    }

    static func checklist(for draft: WorkspaceDraft) throws -> [ChecklistRow] {
        let config: WorkspaceConfig?
        if case .found(let found) = existing(draft.name) { config = found } else { config = nil }
        return SaveChecklist.rows(
            captured: draft, inPlace: SaveChecklist.inPlace(in: config, for: draft.configuration),
            arrivals: try RestageStateStore.standard().load().arrivedTabs)
    }

    static func save(
        _ draft: WorkspaceDraft, prompt: Prompting, asksToReplace: Bool = true
    ) -> Outcome {
        guard DisplayCatalog.current()?.configuration == draft.configuration else {
            return .failed(L10n.string("save.display_changed"))
        }
        let base: SettingDraft
        switch existing(draft.name) {
        case .none:
            base = SettingDraft(
                name: draft.name, hotkey: draft.hotkey, hideOthers: draft.hideOthers,
                autoArrange: AutoArrangeSetting.entries().isEmpty, createdAt: Date(),
                versions: [])
        case .found(let config):
            base = DraftFromConfig.setting(from: config)
        case .unreadable(let reason):
            return .failed(reason)
        }

        let configuration = draft.configuration
        if asksToReplace, VersionSaving.hasVersion(for: configuration, in: base),
           !confirmReplace(name: draft.name, configuration: configuration, prompt: prompt) {
            return .kept
        }

        let version = VersionDraft(
            editedAt: Date(), screens: draft.screens, uncheckedApps: draft.uncheckedApps)
        var setting = VersionSaving.saving(version, into: base)
        if let previous = base.versions.first(where: { $0.configuration == configuration }) {
            let changes = VersionSaving.changes(replacing: previous, with: version, in: base)
            setting = VersionSaving.propagating(changes.added, from: version, into: setting)
            let shared = VersionSaving.sharing(changes.removed, outside: configuration, in: setting)
            if !shared.isEmpty, confirmRemoveElsewhere(shared, prompt: prompt) {
                setting = VersionSaving.removing(shared, outside: configuration, from: setting)
            }
        }
        setting.name = draft.name
        setting.hideOthers = draft.hideOthers

        do {
            try PlacedWindowMemory.recordSaved(draft, store: .standard())
        } catch {
            return .failed(String(describing: error))
        }
        if let reason = WorkspaceFiles.save(setting) { return .failed(reason) }
        AutoArrangeController.record(draft.name, .save)
        return .saved(path: WorkspaceFiles.savePath(for: draft.name))
    }

    private static func confirmReplace(
        name: String, configuration: DisplayConfiguration, prompt: Prompting
    ) -> Bool {
        switch prompt {
        case .none:
            return true
        case .panel:
            return Prompt.confirmDestructive(
                title: L10n.string("save.replace.title", name, configuration.description),
                body: L10n.string("save.replace.body"),
                confirmTitle: L10n.string("save.replace.confirm"))
        case .console:
            return Console.confirm(
                L10n.string("save.replace_confirm", name, configuration.description))
        }
    }

    private static func confirmRemoveElsewhere(_ apps: [String], prompt: Prompting) -> Bool {
        let names: String = apps.joined(separator: ", ")
        switch prompt {
        case .none:
            return false
        case .panel:
            return Prompt.choose(
                title: L10n.string("save.remove_elsewhere.title", names),
                body: L10n.string("save.remove_elsewhere.body"),
                defaultTitle: L10n.string("save.remove_elsewhere.this_only"),
                otherTitle: L10n.string("save.remove_elsewhere.all"))
        case .console:
            return Console.confirm(L10n.string("save.remove_elsewhere_confirm", names))
        }
    }

    private static func existing(_ name: String) -> Existing {
        guard let path = WorkspaceFiles.path(for: name) else { return .none }
        do {
            return .found(try ConfigLoader.load(path: path))
        } catch ConfigError.outdatedFormat {
            return .none
        } catch {
            return .unreadable(L10n.string("error.file.existing_unreadable", path, "\(error)"))
        }
    }
}
