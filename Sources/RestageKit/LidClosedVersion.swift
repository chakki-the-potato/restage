public struct LidClosedVersion: Sendable, Equatable {
    public let version: LayoutVersion
    public let source: DisplayConfiguration

    public init(version: LayoutVersion, source: DisplayConfiguration) {
        self.version = version
        self.source = source
    }

    public static func build(
        for target: DisplayConfiguration, from available: [LayoutVersion]
    ) -> LidClosedVersion? {
        guard !target.kinds.isEmpty, !target.kinds.contains(.laptop) else { return nil }
        let opened = DisplayConfiguration(kinds: [.laptop] + target.kinds)
        if let source = available.first(where: { $0.configuration == opened }) {
            return LidClosedVersion(
                version: closingTheLid(source, to: target), source: source.configuration)
        }
        let laptopAlone = DisplayConfiguration(kinds: [.laptop])
        guard target.kinds == [.horizontal],
              let source = available.first(where: { $0.configuration == laptopAlone }),
              let laptop = source.screens.first else { return nil }
        let screen = VersionScreen(
            kind: .horizontal, area: laptop.area, center: laptop.center, mode: laptop.mode,
            anchor: laptop.anchor, items: laptop.items)
        return LidClosedVersion(
            version: LayoutVersion(configuration: target, editedAt: source.editedAt, screens: [screen]),
            source: source.configuration)
    }

    private static func closingTheLid(
        _ source: LayoutVersion, to target: DisplayConfiguration
    ) -> LayoutVersion {
        let removed: [Int] = source.screens.indices.filter { source.screens[$0].kind == .laptop }
        let kept: [Int] = source.screens.indices.filter { source.screens[$0].kind != .laptop }
        let screens: [VersionScreen] = ScreenPlacement.moving(
            removed, into: kept, of: source.screens) { _, remaining in
                let horizontal: [Int] = remaining.filter { source.screens[$0].kind == .horizontal }
                let vertical: [Int] = remaining.filter { source.screens[$0].kind == .vertical }
                return ScreenPlacement.widest(horizontal, in: source.screens)
                    ?? ScreenPlacement.widest(vertical, in: source.screens)
            }
        return LayoutVersion(configuration: target, editedAt: source.editedAt, screens: screens)
    }
}
