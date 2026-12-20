import RestageKit

@MainActor
enum SettingActions {
    static func deleteSetting(_ name: String, isRunning: Bool) -> String? {
        guard !isRunning else { return L10n.string("delete.running") }
        let entries: [AutoArrangeEntry] = AutoArrangeSetting.entries()
        let wasOn: Bool = entries.contains { $0.name == name && $0.isOn }
        let heir: String? = AutoArrangeOwnership.handOver(deleting: name, among: entries)
        var body: [String] = [L10n.string("dialog.delete.body")]
        if wasOn {
            body.append(heir.map { L10n.string("dialog.delete.auto_arrange_moves", $0) }
                ?? L10n.string("dialog.delete.auto_arrange_off"))
        }
        guard Prompt.confirmDestructive(
            title: L10n.string("dialog.delete.title", name),
            body: body.joined(separator: "\n\n"),
            confirmTitle: L10n.string("card.menu.delete"))
        else { return nil }
        if let failure = WorkspaceFiles.moveToTrash(name) { return failure }
        AutoArrangeController.forget(name)
        guard let heir else { return nil }
        return AutoArrangeSetting.set(true, for: heir)
    }

    static func rename(_ name: String, to newName: String) -> String? {
        if let failure = WorkspaceFiles.rename(name, to: newName) { return failure }
        let renamed: String = WorkspaceName.normalize(newName)
        guard renamed != name else { return nil }
        AutoArrangeController.rename(name, to: renamed)
        return nil
    }

    static func deleteVersion(
        _ configuration: DisplayConfiguration, of name: String, isRunning: Bool
    ) -> String? {
        guard !isRunning else { return L10n.string("delete.running") }
        let config: WorkspaceConfig
        do {
            config = try ConfigLoader.load(path: try WorkspaceRegistry().resolve(name))
        } catch {
            return L10n.string("error.read_failed", name, "\(error)")
        }
        guard let facts = VersionDeletion.facts(deleting: configuration, in: config) else {
            return L10n.string("delete_version.missing", configuration.key)
        }
        guard !facts.isLastVersion else {
            Prompt.message(
                L10n.string("delete_version.last.title", name),
                L10n.string("delete_version.last.body"))
            return nil
        }
        guard Prompt.confirmDestructive(
            title: L10n.string("delete_version.title", configuration.key, name),
            body: DeletionText.lines(facts).joined(separator: "\n"),
            confirmTitle: L10n.string("delete_version.confirm"))
        else { return nil }
        let setting: SettingDraft = VersionDeletion.removing(
            configuration, from: DraftFromConfig.setting(from: config))
        return WorkspaceFiles.save(setting)
    }
}

enum DeletionText {
    static func lines(_ facts: VersionDeletionFacts) -> [String] {
        let deleted: String = facts.configuration.key
        var lines: [String]
        switch facts.replacement {
        case .auto(let source):
            lines = [L10n.string("delete_version.becomes_auto", deleted, source.key)]
        case .lidClosed(let source):
            lines = [L10n.string("delete_version.becomes_lid_closed", deleted, source.key)]
        case .empty:
            lines = [L10n.string("delete_version.becomes_empty", deleted)]
        }
        for rebuilt in facts.rebuilt {
            lines.append(L10n.string(
                "delete_version.rebuilt", rebuilt.configuration.key, rebuilt.source.key))
        }
        for vanished in facts.vanished {
            lines.append(L10n.string("delete_version.vanished", vanished.key))
        }
        return lines
    }
}
