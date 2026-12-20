import CoreGraphics

public struct ActiveScreen: Sendable {
    public let kind: ScreenKind
    public let display: DisplayInfo
    public let frame: CGRect

    public init(kind: ScreenKind, display: DisplayInfo, frame: CGRect) {
        self.kind = kind
        self.display = display
        self.frame = frame
    }
}

public struct DisplayList: Sendable {
    public let screens: [ActiveScreen]

    public init(screens: [ActiveScreen]) {
        self.screens = screens.sorted { lhs, rhs in
            if lhs.kind != rhs.kind { return lhs.kind < rhs.kind }
            if lhs.frame.minX != rhs.frame.minX { return lhs.frame.minX < rhs.frame.minX }
            return lhs.frame.minY < rhs.frame.minY
        }
    }

    public var configuration: DisplayConfiguration {
        DisplayConfiguration(kinds: screens.map(\.kind))
    }

    public func screens(of kind: ScreenKind) -> [ActiveScreen] {
        screens.filter { $0.kind == kind }
    }

    public func index(containing frame: CGRect) -> Int? {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        return screens.firstIndex { $0.display.axBounds.contains(center) }
    }
}

extension PlannedItem {
    public var hasTitle: Bool {
        if case .place(let placement) = self { return placement.selector.titleContains != nil }
        return false
    }
}

public struct Placement: Sendable, Equatable {
    public let app: AppID
    public let slot: Slot
    public let target: CGRect
    public let selector: WindowSelector
    public let open: String?
    public let fullscreen: Bool

    public init(
        app: AppID, slot: Slot, target: CGRect,
        selector: WindowSelector = .mostRecentlyActive,
        open: String? = nil,
        fullscreen: Bool = false
    ) {
        self.app = app
        self.slot = slot
        self.target = target
        self.selector = selector
        self.open = open
        self.fullscreen = fullscreen
    }
}

public struct WindowSelector: Sendable, Equatable {
    public let titleContains: String?

    public static let mostRecentlyActive = WindowSelector(titleContains: nil)

    public init(titleContains: String?) {
        self.titleContains = titleContains
    }
}

public struct TabPlan: Sendable, Equatable {
    public let app: AppID
    public let window: BrowserWindowMode
    public let slot: Slot?
    public let target: CGRect?
    public let tabs: [String]
    public let fullscreen: Bool

    public init(
        app: AppID, window: BrowserWindowMode, slot: Slot?, target: CGRect?, tabs: [String],
        fullscreen: Bool = false
    ) {
        self.app = app
        self.window = window
        self.slot = slot
        self.target = target
        self.tabs = tabs
        self.fullscreen = fullscreen
    }
}

extension TabPlan {
    public func resolvingWindowMode(wasLaunched: Bool) -> TabPlan {
        guard window == .existing else { return self }
        return TabPlan(
            app: app, window: wasLaunched ? .separate : .shared, slot: slot, target: target,
            tabs: tabs, fullscreen: fullscreen)
    }
}

public enum PlannedItem: Sendable, Equatable {
    case place(Placement)
    case tabs(TabPlan)

    public var app: AppID {
        switch self {
        case .place(let placement): return placement.app
        case .tabs(let plan): return plan.app
        }
    }
}

public struct ScreenPlan: Sendable {
    public let id: String
    public let display: DisplayInfo
    public let mode: ScreenMode
    public let anchor: AppID?
    public let items: [PlannedItem]
}

public struct SkippedScreen: Sendable, Equatable {
    public let id: String
    public let reason: String
}

public struct ResolvedWorkspace: Sendable {
    public let workspace: String
    public let screens: [ScreenPlan]
    public let skipped: [SkippedScreen]
}
