import RestageKit

@MainActor
enum VersionPreview {
    static func show(_ picked: PickedVersion, of name: String) -> String? {
        let config: WorkspaceConfig
        do {
            config = try ConfigLoader.load(path: try WorkspaceRegistry().resolve(name))
        } catch {
            return L10n.string("error.read_failed", name, "\(error)")
        }
        let draft: WorkspaceDraft = DraftFromConfig.draft(from: config, version: picked.version)
        let lines: [String] = [VersionChipLabel.text(picked), ""]
            + DraftSummary.lines(draft, numbered: false)
            + ["", L10n.string("preview.read_only")]
        Prompt.message(
            L10n.string("preview.title", name, picked.configuration.key),
            lines.joined(separator: "\n"))
        return nil
    }
}
