public enum VersionReplacement: Sendable, Equatable {
    case auto(source: DisplayConfiguration)
    case lidClosed(source: DisplayConfiguration)
    case empty
}

public struct RebuiltVersion: Sendable, Equatable {
    public let configuration: DisplayConfiguration
    public let source: DisplayConfiguration

    public init(configuration: DisplayConfiguration, source: DisplayConfiguration) {
        self.configuration = configuration
        self.source = source
    }
}

public struct VersionDeletionFacts: Sendable, Equatable {
    public let configuration: DisplayConfiguration
    public let replacement: VersionReplacement
    public let rebuilt: [RebuiltVersion]
    public let vanished: [DisplayConfiguration]
    public let isLastVersion: Bool

    public init(
        configuration: DisplayConfiguration, replacement: VersionReplacement,
        rebuilt: [RebuiltVersion], vanished: [DisplayConfiguration], isLastVersion: Bool
    ) {
        self.configuration = configuration
        self.replacement = replacement
        self.rebuilt = rebuilt
        self.vanished = vanished
        self.isLastVersion = isLastVersion
    }
}

public enum VersionDeletion {
    public static func removing(
        _ configuration: DisplayConfiguration, from setting: SettingDraft
    ) -> SettingDraft {
        var result = setting
        result.versions = setting.versions.filter { $0.configuration != configuration }
        return result
    }

    public static func facts(
        deleting configuration: DisplayConfiguration, in config: WorkspaceConfig
    ) -> VersionDeletionFacts? {
        guard config.versions.contains(where: { $0.configuration == configuration }) else {
            return nil
        }
        let after = WorkspaceConfig(
            workspace: config.workspace, hotkey: config.hotkey, hideOthers: config.hideOthers,
            versions: config.versions.filter { $0.configuration != configuration })
        let available: [PickedVersion] = VersionPicker.available(in: config)
        let dependents: [DisplayConfiguration] = candidates(in: config, available: available)
            .filter { $0 != configuration }
            .filter { target in
                guard let before = VersionPicker.pick(from: config, for: target) else { return false }
                return depends(before.origin, on: configuration, among: available)
            }

        var rebuilt: [RebuiltVersion] = []
        var vanished: [DisplayConfiguration] = []
        for target in dependents {
            if let source = VersionPicker.pick(from: after, for: target).flatMap({ source(of: $0.origin) }) {
                rebuilt.append(RebuiltVersion(configuration: target, source: source))
            } else {
                vanished.append(target)
            }
        }
        return VersionDeletionFacts(
            configuration: configuration,
            replacement: replacement(VersionPicker.pick(from: after, for: configuration)),
            rebuilt: rebuilt, vanished: vanished,
            isLastVersion: config.versions.count == 1)
    }

    private static func replacement(_ picked: PickedVersion?) -> VersionReplacement {
        switch picked?.origin {
        case .auto(let source)?: return .auto(source: source)
        case .lidClosed(let source)?: return .lidClosed(source: source)
        case .manual?, nil: return .empty
        }
    }

    private static func source(of origin: VersionOrigin) -> DisplayConfiguration? {
        switch origin {
        case .manual: return nil
        case .auto(let source), .lidClosed(let source): return source
        }
    }

    private static func depends(
        _ origin: VersionOrigin, on deleted: DisplayConfiguration, among available: [PickedVersion]
    ) -> Bool {
        guard let source = source(of: origin) else { return false }
        if source == deleted { return true }
        guard let parent = available.first(where: { $0.configuration == source }) else {
            return false
        }
        return depends(parent.origin, on: deleted, among: available)
    }

    private static func candidates(
        in config: WorkspaceConfig, available: [PickedVersion]
    ) -> [DisplayConfiguration] {
        let manual: Set<DisplayConfiguration> = Set(config.versions.map(\.configuration))
        let laptopAlone = DisplayConfiguration(kinds: [.laptop])
        let lidClosed: [DisplayConfiguration] = available.flatMap { picked -> [DisplayConfiguration] in
            let kinds: [ScreenKind] = picked.configuration.kinds
            guard kinds.contains(.laptop) else { return [] }
            if picked.configuration == laptopAlone {
                return [DisplayConfiguration(kinds: [.horizontal])]
            }
            return [DisplayConfiguration(kinds: kinds.filter { $0 != .laptop })]
        }
        var seen: Set<DisplayConfiguration> = []
        return (available.map(\.configuration) + lidClosed)
            .filter { !manual.contains($0) && seen.insert($0).inserted }
    }
}
