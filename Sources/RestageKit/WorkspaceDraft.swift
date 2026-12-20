import CoreGraphics
import Foundation

public struct WorkspaceDraft: Sendable, Equatable {
    public var name: String
    public var hotkey: String?
    public var hideOthers: Bool
    public var screens: [ScreenDraft]
    public var uncheckedApps: [String]

    public init(
        name: String, hotkey: String? = nil, hideOthers: Bool = false, screens: [ScreenDraft],
        uncheckedApps: [String] = []
    ) {
        self.name = name
        self.hotkey = hotkey
        self.hideOthers = hideOthers
        self.screens = screens
        self.uncheckedApps = uncheckedApps
    }

    public var itemCount: Int { screens.reduce(0) { $0 + $1.items.count } }

    public var configuration: DisplayConfiguration {
        DisplayConfiguration(kinds: screens.map(\.kind))
    }

    public var screenNames: [ScreenName] { ScreenName.names(for: screens.map(\.kind)) }
}

public struct ScreenDraft: Sendable, Equatable {
    public var kind: ScreenKind
    public var area: CGSize
    public var center: CGPoint
    public var items: [ItemDraft]
    public var mode: ScreenMode
    public var anchor: String?

    public init(
        kind: ScreenKind, area: CGSize, center: CGPoint, items: [ItemDraft],
        mode: ScreenMode = .desktop, anchor: String? = nil
    ) {
        self.kind = kind
        self.area = area
        self.center = center
        self.items = items
        self.mode = mode
        self.anchor = anchor
    }
}

public struct VersionDraft: Sendable, Equatable {
    public var editedAt: Date
    public var screens: [ScreenDraft]
    public var uncheckedApps: [String]

    public init(editedAt: Date, screens: [ScreenDraft], uncheckedApps: [String] = []) {
        self.editedAt = editedAt
        self.screens = screens
        self.uncheckedApps = uncheckedApps
    }

    public var configuration: DisplayConfiguration {
        DisplayConfiguration(kinds: screens.map(\.kind))
    }
}

public struct SettingDraft: Sendable, Equatable {
    public var name: String
    public var hotkey: String?
    public var hideOthers: Bool
    public var autoArrange: Bool
    public var createdAt: Date?
    public var versions: [VersionDraft]

    public init(
        name: String, hotkey: String?, hideOthers: Bool, autoArrange: Bool = false,
        createdAt: Date? = nil, versions: [VersionDraft]
    ) {
        self.name = name
        self.hotkey = hotkey
        self.hideOthers = hideOthers
        self.autoArrange = autoArrange
        self.createdAt = createdAt
        self.versions = versions
    }
}

public struct ItemDraft: Sendable, Equatable {
    public static let confidenceThreshold = 0.9

    public enum Kind: Sendable, Equatable {
        case app(title: String?)
        case browser(tabs: [String])
    }

    public var fullscreen = false
    public var open: String?
    public var window: BrowserWindowMode?
    public var profile: String?
    public var frame: RatioFrame?

    public var app: String
    public var slot: Slot?
    public var kind: Kind
    public var overlap: Double?
    public var wasOnCurrentSpace = true
    public var isMinimized = false
    public var isHidden = false
    public var sourceFrame: CGRect?
    public var sourceWindow: PlacedWindow?

    public init(
        app: String, slot: Slot?, kind: Kind, overlap: Double? = nil,
        wasOnCurrentSpace: Bool = true, fullscreen: Bool = false, open: String? = nil
    ) {
        self.app = app
        self.slot = slot
        self.kind = kind
        self.overlap = overlap
        self.wasOnCurrentSpace = wasOnCurrentSpace
        self.fullscreen = fullscreen
        self.open = open
    }

    public var isConfident: Bool {
        guard let overlap else { return true }
        return overlap >= Self.confidenceThreshold
    }

    public static func app(
        _ name: String, slot: Slot, title: String? = nil, overlap: Double? = nil,
        wasOnCurrentSpace: Bool = true, fullscreen: Bool = false
    ) -> ItemDraft {
        ItemDraft(
            app: name, slot: slot, kind: .app(title: title), overlap: overlap,
            wasOnCurrentSpace: wasOnCurrentSpace, fullscreen: fullscreen)
    }

    public static func browser(
        _ name: String, slot: Slot?, tabs: [String], overlap: Double? = nil,
        wasOnCurrentSpace: Bool = true, fullscreen: Bool = false
    ) -> ItemDraft {
        ItemDraft(
            app: name, slot: slot, kind: .browser(tabs: tabs), overlap: overlap,
            wasOnCurrentSpace: wasOnCurrentSpace, fullscreen: fullscreen)
    }

    public var titleHint: String? {
        if case .app(let title) = kind { return title }
        return nil
    }

    public var tabs: [String] {
        if case .browser(let tabs) = kind { return tabs }
        return []
    }

    public var isBrowser: Bool {
        if case .browser = kind { return true }
        return false
    }

    public var hasIdentity: Bool {
        switch kind {
        case .app(let title): return !(title ?? "").isEmpty || !(open ?? "").isEmpty
        case .browser(let tabs): return !tabs.isEmpty
        }
    }
}
