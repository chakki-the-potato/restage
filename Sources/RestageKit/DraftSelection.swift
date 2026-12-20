public enum DraftSelection {
    public struct Entry: Sendable, Equatable {
        public let index: Int
        public let display: ScreenName
        public let startsScreen: Bool
        public let item: ItemDraft
        public let ordinal: Int?
    }

    public static func entries(in draft: WorkspaceDraft) -> [Entry] {
        var unnamedCounts: [String: Int] = [:]
        for screen in draft.screens {
            for item in screen.items where !item.hasIdentity {
                unnamedCounts[item.app, default: 0] += 1
            }
        }

        var result: [Entry] = []
        var index = 0
        var seen: [String: Int] = [:]
        for (screen, name) in zip(draft.screens, draft.screenNames) {
            for (position, item) in screen.items.enumerated() {
                var ordinal: Int?
                if !item.hasIdentity, unnamedCounts[item.app, default: 0] > 1 {
                    seen[item.app, default: 0] += 1
                    ordinal = seen[item.app]
                }
                result.append(
                    Entry(
                        index: index, display: name,
                        startsScreen: position == 0, item: item, ordinal: ordinal))
                index += 1
            }
        }
        return result
    }

    public static func label(for entry: Entry, titleLimit: Int = 24) -> String {
        label(app: entry.item.app, title: entry.item.titleHint, ordinal: entry.ordinal, titleLimit: titleLimit)
    }

    public static func label(
        app: String, title: String?, ordinal: Int? = nil, titleLimit: Int = 24
    ) -> String {
        if let title, !title.isEmpty {
            let short = title.count > titleLimit ? String(title.prefix(titleLimit)) + "…" : title
            return "\(app) · \(short)"
        }
        if let ordinal { return "\(app) \(ordinal)" }
        return app
    }

    public static func apply(
        excluding excluded: Set<Int>, slots: [Int: Slot] = [:],
        fullscreen: [Int: Bool] = [:], tabs: [Int: [String]] = [:],
        folders: [Int: String?] = [:],
        added: [ItemDraft] = [], to draft: WorkspaceDraft
    ) -> WorkspaceDraft {
        var index = 0
        var screens: [ScreenDraft] = []

        for screen in draft.screens {
            var kept: [ItemDraft] = []
            for item in screen.items {
                defer { index += 1 }
                guard !excluded.contains(index) else { continue }
                var updated = item
                if let slot = slots[index] {
                    updated.slot = slot
                    updated.overlap = nil
                }
                if let wantsFullScreen = fullscreen[index] {
                    updated.fullscreen = wantsFullScreen
                    updated.overlap = nil
                }
                if let urls = tabs[index], updated.isBrowser {
                    updated.kind = .browser(tabs: urls)
                }
                if let folder = folders[index], !updated.isBrowser {
                    updated.open = folder
                }
                kept.append(updated)
            }
            var updatedScreen = screen
            updatedScreen.items = kept
            screens.append(updatedScreen)
        }

        var result = draft
        result.screens = screens
        guard !added.isEmpty, !result.screens.isEmpty else { return result }
        result.screens[0].items.append(contentsOf: added)
        return result
    }
}
