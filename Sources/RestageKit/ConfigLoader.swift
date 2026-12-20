import Foundation

public enum ConfigLoader {
    public static func load(path: String) throws -> WorkspaceConfig {
        guard FileManager.default.fileExists(atPath: path) else {
            throw ConfigError.fileNotFound(path: path)
        }
        let text: String
        do {
            text = try String(contentsOfFile: path, encoding: .utf8)
        } catch {
            throw ConfigError.unreadable(path: path, underlying: error.localizedDescription)
        }
        return try validated(WorkspaceConfig.decode(yaml: text))
    }

    public static func validated(_ config: WorkspaceConfig) throws -> WorkspaceConfig {
        guard !config.versions.isEmpty else { throw ConfigError.emptyVersions }

        var seen = Set<DisplayConfiguration>()
        for version in config.versions {
            let declared: String = version.configuration.key
            guard seen.insert(version.configuration).inserted else {
                throw ConfigError.duplicateConfiguration(declared)
            }
            guard !version.screens.isEmpty else {
                throw ConfigError.emptyScreens(configuration: declared)
            }
            let fromScreens = DisplayConfiguration(kinds: version.screens.map(\.kind))
            guard fromScreens == version.configuration else {
                throw ConfigError.configurationMismatch(
                    declared: declared, screens: fromScreens.key)
            }
            guard version.itemCount > 0 else {
                throw ConfigError.emptyItems(configuration: declared)
            }
            for (screen, name) in zip(version.screens, version.screenNames) {
                guard let anchor = screen.anchor else { continue }
                guard screen.items.map(\.appID).contains(anchor) else {
                    throw ConfigError.anchorNotInItems(screenID: name.id, anchor: anchor)
                }
            }
        }
        return config
    }
}
