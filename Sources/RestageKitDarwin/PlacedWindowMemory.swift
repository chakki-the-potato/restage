import RestageKit

@MainActor
public struct PlacedWindowMemory {
    private let store: RestageStateStore
    private let setting: String
    private let configuration: DisplayConfiguration
    private let loaded: Result<RestageState, Error>

    public init(store: RestageStateStore, setting: String, configuration: DisplayConfiguration) {
        self.store = store
        self.setting = setting
        self.configuration = configuration
        self.loaded = Result { try store.load() }
    }

    public static func marker(windowID: Int, pid: Int32) -> PlacedWindow? {
        guard windowID > 0, let session = ArrivedTabRecorder.session(pid: pid) else { return nil }
        return PlacedWindow(windowID: windowID, session: session)
    }

    public static func recordSaved(_ draft: WorkspaceDraft, store: RestageStateStore) throws {
        let entries: [(key: PlacedItemKey, window: PlacedWindow)] = PlacedItemKey.drafted(in: draft)
            .compactMap { entry in entry.item.sourceWindow.map { (key: entry.key, window: $0) } }
        guard !entries.isEmpty else { return }
        try store.update { state in
            entries.reduce(state) { $0.placing($1.window, for: $1.key, in: draft.name) }
        }
    }

    func target(at position: Int, on screen: ScreenPlan) -> PlacedWindowTarget? {
        PlacedItemKey.planned(
            at: position, in: screen.items, screen: screen.id, configuration: configuration
        ).map { PlacedWindowTarget(memory: self, key: $0) }
    }

    fileprivate func preferred(for key: PlacedItemKey, pid: Int32) -> Int? {
        guard case .success(let state) = loaded else { return nil }
        return LastPlacedOrder.remembered(
            state.placedWindow(for: key, in: setting), session: ArrivedTabRecorder.session(pid: pid))
    }

    fileprivate func record(_ window: WindowHandle, for key: PlacedItemKey) throws {
        _ = try loaded.get()
        guard let axWindow = window as? AXWindow, let windowID = axWindow.windowNumber,
              let marker = Self.marker(windowID: windowID, pid: axWindow.pid) else { return }
        try store.update { $0.placing(marker, for: key, in: setting) }
    }
}

@MainActor
struct PlacedWindowTarget {
    fileprivate let memory: PlacedWindowMemory
    fileprivate let key: PlacedItemKey

    func preferred(pid: Int32) -> Int? {
        memory.preferred(for: key, pid: pid)
    }

    func record(_ window: WindowHandle) throws {
        try memory.record(window, for: key)
    }

    func recording(_ window: WindowHandle, into outcome: ItemOutcome) -> ItemOutcome {
        guard outcome.status.isSuccess else { return outcome }
        do {
            try record(window)
            return outcome
        } catch {
            return outcome.noting(String(describing: error))
        }
    }
}

extension LastPlacedOrder {
    @MainActor
    static func ordered(_ windows: [AXWindow], preferring remembered: Int?) -> [AXWindow] {
        guard remembered != nil else { return windows }
        return ordered(windows.map(\.windowNumber), preferring: remembered).map { windows[$0] }
    }
}
