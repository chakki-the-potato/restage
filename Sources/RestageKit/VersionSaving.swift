public enum VersionSaving {
    public static func saving(_ version: VersionDraft, into setting: SettingDraft) -> SettingDraft {
        var result = setting
        guard let index = setting.versions.firstIndex(where: {
            $0.configuration == version.configuration
        }) else {
            result.versions.append(version)
            return result
        }
        result.versions[index] = version
        return result
    }

    public static func hasVersion(
        for configuration: DisplayConfiguration, in setting: SettingDraft
    ) -> Bool {
        setting.versions.contains { $0.configuration == configuration }
    }
}
