public enum VersionPicker {
    public static func pick(
        from config: WorkspaceConfig, for configuration: DisplayConfiguration
    ) -> LayoutVersion? {
        config.versions.first { $0.configuration == configuration }
    }
}
