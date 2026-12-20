import Foundation
import RestageKit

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

    static func save(_ draft: WorkspaceDraft, prompt: Prompting) -> Outcome {
        let base: SettingDraft
        switch existing(draft.name) {
        case .none:
            base = SettingDraft(
                name: draft.name, hotkey: draft.hotkey, hideOthers: draft.hideOthers,
                versions: [])
        case .found(let config):
            base = DraftFromConfig.setting(from: config)
        case .unreadable(let reason):
            return .failed(reason)
        }

        let configuration = draft.configuration
        if VersionSaving.hasVersion(for: configuration, in: base),
           !confirmReplace(name: draft.name, configuration: configuration, prompt: prompt) {
            return .kept
        }

        var setting = VersionSaving.saving(
            VersionDraft(editedAt: Date(), screens: draft.screens), into: base)
        setting.name = draft.name
        setting.hideOthers = draft.hideOthers

        if let reason = WorkspaceFiles.save(setting) { return .failed(reason) }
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
