public struct AppChanges: Sendable, Equatable {
    public let added: [String]
    public let removed: [String]

    public init(added: [String], removed: [String]) {
        self.added = added
        self.removed = removed
    }
}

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

    public static func changes(
        replacing previous: VersionDraft, with version: VersionDraft, in setting: SettingDraft
    ) -> AppChanges {
        let known: [String] = setting.versions.flatMap(apps(in:))
        let before: [String] = apps(in: previous)
        let after: [String] = apps(in: version)
        return AppChanges(
            added: after.filter { !holds(known, $0) },
            removed: before.filter { !holds(after, $0) })
    }

    public static func propagating(
        _ added: [String], from version: VersionDraft, into setting: SettingDraft
    ) -> SettingDraft {
        guard !added.isEmpty else { return setting }
        let moving: [(kind: ScreenKind, item: ItemDraft)] = version.screens.flatMap { screen in
            screen.items.filter { holds(added, $0.app) }.map { (kind: screen.kind, item: $0) }
        }
        var result = setting
        result.versions = setting.versions.map { other in
            guard other.configuration != version.configuration else { return other }
            var updated = other
            for entry in moving where !holds(other.uncheckedApps, entry.item.app) {
                guard let target = destination(for: entry.kind, in: updated.screens) else { continue }
                updated.screens[target].items.append(entry.item)
            }
            return updated
        }
        return result
    }

    public static func sharing(
        _ removed: [String], outside configuration: DisplayConfiguration, in setting: SettingDraft
    ) -> [String] {
        let elsewhere: [String] = setting.versions
            .filter { $0.configuration != configuration }
            .flatMap(apps(in:))
        return removed.filter { holds(elsewhere, $0) }
    }

    public static func removing(
        _ removed: [String], outside configuration: DisplayConfiguration, from setting: SettingDraft
    ) -> SettingDraft {
        guard !removed.isEmpty else { return setting }
        var result = setting
        result.versions = setting.versions.map { other in
            guard other.configuration != configuration else { return other }
            var updated = other
            updated.screens = other.screens.map { screen in
                var kept = screen
                kept.items = screen.items.filter { !holds(removed, $0.app) }
                return kept
            }
            return updated
        }
        return result
    }

    static func destination(for kind: ScreenKind, in screens: [ScreenDraft]) -> Int? {
        let candidates: [[ScreenKind]] = kind == .laptop
            ? [[.laptop], [.horizontal], [.vertical]]
            : [[kind], [ScreenKind.horizontal, .vertical].filter { $0 != kind }, [.laptop]]
        for kinds in candidates {
            if let index = widest(screens.indices.filter { kinds.contains(screens[$0].kind) }, in: screens) {
                return index
            }
        }
        return nil
    }

    private static func widest(_ indices: [Int], in screens: [ScreenDraft]) -> Int? {
        let shapes: [ScreenShape] = indices.map {
            ScreenShape(area: screens[$0].area, center: screens[$0].center)
        }
        return ScreenOrder.groups(shapes).first?.first.map { indices[$0] }
    }

    private static func apps(in version: VersionDraft) -> [String] {
        var result: [String] = []
        for item in version.screens.flatMap(\.items) where !holds(result, item.app) {
            result.append(item.app)
        }
        return result
    }

    private static func holds(_ apps: [String], _ app: String) -> Bool {
        apps.contains { ItemPairing.sameApp($0, app) }
    }
}
