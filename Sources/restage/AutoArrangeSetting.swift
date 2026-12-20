import Foundation
import RestageKit

@MainActor
enum AutoArrangeSetting {
    static func entries() -> [AutoArrangeEntry] {
        let listed: [WorkspaceEntry]
        do {
            listed = try WorkspaceRegistry().list(current: nil)
        } catch ConfigError.directoryNotFound {
            return []
        } catch {
            AutoArrangeController.report("settings unreadable", detail: "\(error)")
            return []
        }
        return listed.compactMap { entry in
            guard entry.error == nil, let config = try? ConfigLoader.load(path: entry.path) else {
                return nil
            }
            return AutoArrangeEntry(
                name: entry.name, isOn: config.autoArrange, createdAt: config.createdAt)
        }
    }

    static func owner() -> String? {
        AutoArrangeOwnership.owner(among: entries())
    }

    static func set(_ isOn: Bool, for name: String) -> String? {
        guard isOn else { return write(false, for: name) }
        for entry in entries() where entry.isOn && entry.name != name {
            if let failure = write(false, for: entry.name) { return failure }
        }
        if let failure = write(true, for: name) { return failure }
        AutoArrangeController.record(name, .enabled)
        return nil
    }

    private static func write(_ isOn: Bool, for name: String) -> String? {
        let config: WorkspaceConfig
        do {
            config = try ConfigLoader.load(path: try WorkspaceRegistry().resolve(name))
        } catch {
            return L10n.string("error.read_failed", name, "\(error)")
        }
        guard config.autoArrange != isOn else { return nil }
        var setting: SettingDraft = DraftFromConfig.setting(from: config)
        setting.autoArrange = isOn
        return WorkspaceFiles.save(setting)
    }
}
