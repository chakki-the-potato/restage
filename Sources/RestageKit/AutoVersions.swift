public struct AutoVersion: Sendable, Equatable {
    public let version: LayoutVersion
    public let source: DisplayConfiguration

    public init(version: LayoutVersion, source: DisplayConfiguration) {
        self.version = version
        self.source = source
    }
}

public enum AutoVersions {
    public static func derive(from manual: [LayoutVersion]) -> [AutoVersion] {
        let taken: Set<DisplayConfiguration> = Set(manual.map(\.configuration))
        var seen: Set<DisplayConfiguration> = []
        let targets: [DisplayConfiguration] = manual
            .flatMap { smallerConfigurations(of: $0.configuration) }
            .filter { !taken.contains($0) && seen.insert($0).inserted }
        return targets.compactMap { target in
            guard let source = source(for: target, among: manual) else { return nil }
            return AutoVersion(
                version: reduced(source, to: target), source: source.configuration)
        }
    }

    public static func source(
        for target: DisplayConfiguration, among manual: [LayoutVersion]
    ) -> LayoutVersion? {
        manual
            .filter { contains($0.configuration, target) }
            .min { lhs, rhs in
                if lhs.screens.count != rhs.screens.count {
                    return lhs.screens.count < rhs.screens.count
                }
                return lhs.editedAt > rhs.editedAt
            }
    }

    static func contains(_ source: DisplayConfiguration, _ target: DisplayConfiguration) -> Bool {
        guard source.kinds.contains(.laptop), target.kinds.contains(.laptop),
              target.kinds.count < source.kinds.count else { return false }
        return ScreenKind.allCases.allSatisfy { kind in
            target.kinds.filter { $0 == kind }.count <= source.kinds.filter { $0 == kind }.count
        }
    }

    static func smallerConfigurations(of configuration: DisplayConfiguration) -> [DisplayConfiguration] {
        guard configuration.kinds.contains(.laptop) else { return [] }
        let externals: [ScreenKind] = configuration.kinds.filter { $0 != .laptop }
        let horizontal: Int = externals.filter { $0 == .horizontal }.count
        let vertical: Int = externals.filter { $0 == .vertical }.count
        return (0...horizontal).reversed().flatMap { keptHorizontal in
            (0...vertical).reversed().compactMap { keptVertical -> DisplayConfiguration? in
                guard keptHorizontal + keptVertical < externals.count else { return nil }
                return DisplayConfiguration(
                    kinds: [.laptop]
                        + Array(repeating: .horizontal, count: keptHorizontal)
                        + Array(repeating: .vertical, count: keptVertical))
            }
        }
    }

    static func reduced(_ source: LayoutVersion, to target: DisplayConfiguration) -> LayoutVersion {
        let kept: [Int] = ScreenKind.allCases.flatMap { kind -> [Int] in
            let wanted: Int = target.kinds.filter { $0 == kind }.count
            let ofKind: [Int] = source.screens.indices.filter { source.screens[$0].kind == kind }
            return Array(ScreenPlacement.ordered(ofKind, in: source.screens).prefix(wanted))
        }.sorted()
        let removed: [Int] = source.screens.indices.filter { !kept.contains($0) }
        let screens: [VersionScreen] = ScreenPlacement.moving(
            removed, into: kept, of: source.screens) { screen, remaining in
                let sameKind: [Int] = remaining.filter { source.screens[$0].kind == screen.kind }
                let externals: [Int] = remaining.filter { source.screens[$0].kind != .laptop }
                let laptop: [Int] = remaining.filter { source.screens[$0].kind == .laptop }
                return ScreenPlacement.widest(sameKind, in: source.screens)
                    ?? ScreenPlacement.widest(externals, in: source.screens)
                    ?? ScreenPlacement.widest(laptop, in: source.screens)
            }
        return LayoutVersion(configuration: target, editedAt: source.editedAt, screens: screens)
    }
}
