import Foundation

public struct VersionEdit: Sendable, Equatable {
    public let setting: SettingDraft
    public let sharedRemovals: [String]

    public init(setting: SettingDraft, sharedRemovals: [String]) {
        self.setting = setting
        self.sharedRemovals = sharedRemovals
    }
}

public enum VersionEditing {
    public static func applying(
        _ screens: [ScreenDraft], editing origin: VersionOrigin, into setting: SettingDraft,
        at date: Date
    ) -> VersionEdit {
        let edited = VersionDraft(
            editedAt: date, screens: screens,
            uncheckedApps: setting.versions.first {
                $0.configuration == DisplayConfiguration(kinds: screens.map(\.kind))
            }?.uncheckedApps ?? [])
        let saved: SettingDraft = VersionSaving.saving(edited, into: setting)
        guard origin == .manual,
              let previous = setting.versions.first(where: {
                  $0.configuration == edited.configuration
              })
        else { return VersionEdit(setting: saved, sharedRemovals: []) }
        let removed: [String] = VersionSaving.changes(
            replacing: previous, with: edited, in: setting).removed
        return VersionEdit(
            setting: saved,
            sharedRemovals: VersionSaving.sharing(
                removed, outside: edited.configuration, in: saved))
    }
}
