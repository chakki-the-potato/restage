public enum VersionOrigin: Sendable, Equatable {
    case manual
    case auto(source: DisplayConfiguration)
    case lidClosed(source: DisplayConfiguration)
}

public struct PickedVersion: Sendable, Equatable {
    public let version: LayoutVersion
    public let origin: VersionOrigin

    public init(version: LayoutVersion, origin: VersionOrigin) {
        self.version = version
        self.origin = origin
    }

    public var configuration: DisplayConfiguration { version.configuration }
}

public enum VersionPicker {
    public static func pick(
        from config: WorkspaceConfig, for configuration: DisplayConfiguration
    ) -> PickedVersion? {
        let stored: [PickedVersion] = available(in: config)
        if let match = stored.first(where: { $0.configuration == configuration }) {
            return match
        }
        guard let lidClosed = LidClosedVersion.build(
            for: configuration, from: stored.map(\.version)) else { return nil }
        return PickedVersion(
            version: lidClosed.version, origin: .lidClosed(source: lidClosed.source))
    }

    public static func available(in config: WorkspaceConfig) -> [PickedVersion] {
        let manual: [PickedVersion] = config.versions.map {
            PickedVersion(version: $0, origin: .manual)
        }
        let auto: [PickedVersion] = AutoVersions.derive(from: config.versions).map {
            PickedVersion(version: $0.version, origin: .auto(source: $0.source))
        }
        return manual + auto
    }
}
