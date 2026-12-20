import AppKit
import RestageKit
import RestageKitDarwin

@MainActor
final class AutoArrangeController: ObservableObject {
    enum Use {
        case run
        case save
        case enabled
        case arranged
    }

    private static let runOrSaveNotification = Notification.Name("restage.runOrSave")
    private static let askThread: String = "restage.autoArrange.ask"
    private static let undoThread: String = "restage.autoArrange.undo"

    @Published private(set) var owner: String?
    @Published private(set) var undo: UndoOffer?

    private let runs: RunCoordinator
    private let mover = WindowMover()
    private var policy: AutoArrangePolicy?
    private var displayMonitor: DisplayChangeMonitor?
    private var sessionMonitor: SessionMonitor?
    private var runOrSaveObserver: NSObjectProtocol?
    private var task: Task<Void, Never>?
    private var startupTick: Task<Void, Never>?
    private var undoExpiry: Task<Void, Never>?
    private var arrangementID = 0
    private var moved: [MovedWindow] = []
    private var askNotice: String?
    private var askedVersions: [LayoutVersion]?
    private var undoNotice: String?

    init(runs: RunCoordinator) {
        self.runs = runs
    }

    static func record(_ name: String, _ use: Use) {
        do {
            try RestageStateStore.standard().update { $0.using(name, at: Date()) }
        } catch {
            report("last use not saved", detail: "setting=\(name) error=\(error)")
        }
        guard use == .run || use == .save else { return }
        NotificationCenter.default.post(name: runOrSaveNotification, object: nil)
    }

    static func forget(_ name: String) {
        do {
            try RestageStateStore.standard().update { $0.forgetting(name) }
        } catch {
            report("last use not removed", detail: "setting=\(name) error=\(error)")
        }
    }

    static func rename(_ name: String, to newName: String) {
        do {
            try RestageStateStore.standard().update { $0.renaming(name, to: newName) }
        } catch {
            report("last use not renamed", detail: "setting=\(name) newName=\(newName) error=\(error)")
        }
    }

    nonisolated static func report(_ reason: String, detail: String) {
        let line: String = "auto arrange \(reason): \(detail)\n"
        FileHandle.standardError.write(Data(line.utf8))
    }

    func start() {
        guard policy == nil else { return }
        policy = AutoArrangePolicy(
            launchedAt: Date(), configuration: DisplayCatalog.current()?.configuration)
        if Notifier.isAvailable {
            Notifier.shared.removeDelivered(thread: Self.askThread)
            Notifier.shared.removeDelivered(thread: Self.undoThread)
        }

        let display = DisplayChangeMonitor(
            onChange: { [weak self] in self?.displayChanged() },
            onSettle: { [weak self] in self?.displaysSettled() })
        display.start()
        displayMonitor = display

        let session = SessionMonitor { [weak self] event in self?.handle(event) }
        session.start()
        sessionMonitor = session

        runOrSaveObserver = NotificationCenter.default.addObserver(
            forName: Self.runOrSaveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.policy?.runOrSaveHappened()
                self?.sync()
            }
        }
        runs.onRunPressed = { [weak self] in self?.stopForRun() }
        scheduleStartupTick()
        refresh()
    }

    func refresh() {
        owner = AutoArrangeSetting.owner()
        if let pending = policy?.pending {
            let versions: [LayoutVersion]? = try? ConfigLoader.load(
                path: try WorkspaceRegistry().resolve(pending.setting)).versions
            if owner != pending.setting || versions == nil || versions != askedVersions {
                policy?.dropPending()
            }
        }
        sync()
    }

    func undoLast() {
        guard runs.runningName == nil, runs.arrangingName == nil,
              policy?.takeUndo(at: Date()) != nil else { return }
        let records: [MovedWindow] = moved
        moved = []
        sync()
        Task { @MainActor [mover] in
            await mover.restore(records)
        }
    }

    private func displayChanged() {
        guard policy?.displayChanged(isRunning: runs.runningName != nil) == true else { return }
        task?.cancel()
    }

    private func displaysSettled() {
        guard policy?.isPaused == false,
              let configuration = DisplayCatalog.current()?.configuration else { return }
        let wasInterrupted: Bool = policy?.arranging?.isInterrupted == true
        let decision: AutoArrangeDecision = policy?.settled(
            configuration, at: Date(), candidate: candidate(for: configuration)) ?? .nothing
        switch decision {
        case .apply(let setting, _):
            arrange(setting, continuing: wasInterrupted)
        case .ask(let setting, let configuration):
            if wasInterrupted { finish() }
            ask(setting, configuration: configuration)
        case .nothing:
            if wasInterrupted { finish() }
        }
        sync()
    }

    private func handle(_ event: SessionEvent) {
        switch event {
        case .screenLocked: pause(.locked)
        case .screenSaverStarted: pause(.screenSaver)
        case .displaysSlept: pause(.displaysAsleep)
        case .systemWillSleep: pause(.systemAsleep)
        case .screenUnlocked: resume([.locked, .screenSaver])
        case .screenSaverStopped: resume([.screenSaver])
        case .displaysWoke: resume([.displaysAsleep])
        case .systemDidWake: resume([.systemAsleep, .displaysAsleep])
        }
    }

    private func pause(_ reason: SessionPause) {
        guard policy?.paused(reason) == true else { return }
        task?.cancel()
    }

    private func resume(_ reasons: Set<SessionPause>) {
        guard policy?.resumed(reasons, at: Date()) == true else { return }
        displayMonitor?.restart()
        scheduleStartupTick()
    }

    private func scheduleStartupTick() {
        startupTick?.cancel()
        guard let ends = policy?.startupEndsAt else { return }
        startupTick = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .seconds(max(0, ends.timeIntervalSinceNow)))
            } catch {
                return
            }
            self?.policy?.tick(at: Date())
        }
    }

    private func candidate(for configuration: DisplayConfiguration) -> AutoArrangeCandidate? {
        guard let owner = AutoArrangeSetting.owner() else { return nil }
        let config: WorkspaceConfig
        let lastUsed: Date?
        do {
            config = try ConfigLoader.load(path: try WorkspaceRegistry().resolve(owner))
            lastUsed = try RestageStateStore.standard().load().lastUse[owner]
        } catch {
            Self.report("setting unreadable", detail: "setting=\(owner) error=\(error)")
            return nil
        }
        return AutoArrangeCandidate(
            setting: owner,
            hasVersion: VersionPicker.pick(from: config, for: configuration) != nil,
            lastUsed: lastUsed)
    }

    private func arrange(_ setting: String, continuing: Bool) {
        guard runs.beginArranging(setting) else {
            policy?.abandonArranging()
            return
        }
        if !continuing { moved = [] }
        arrangementID += 1
        let id: Int = arrangementID
        let previous: Task<Void, Never>? = task
        task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled else { return }
            await move(setting, id: id)
        }
    }

    private func move(_ setting: String, id: Int) async {
        guard AccessibilityPermission.isTrusted() else {
            Self.report("not trusted", detail: "setting=\(setting)")
            endWithoutMoving()
            return
        }
        guard let displays = DisplayCatalog.current() else {
            endWithoutMoving()
            return
        }
        let resolved: ResolvedWorkspace
        do {
            let config = try ConfigLoader.load(path: try WorkspaceRegistry().resolve(setting))
            guard let picked = VersionPicker.pick(from: config, for: displays.configuration) else {
                endWithoutMoving()
                return
            }
            resolved = WorkspaceResolver.resolve(
                picked.version, workspace: config.workspace, displays: displays)
        } catch {
            Self.report("setting unreadable", detail: "setting=\(setting) error=\(error)")
            endWithoutMoving()
            return
        }

        let result: WindowMover.Result
        do {
            result = try await mover.move(resolved)
        } catch {
            Self.report("move failed", detail: "setting=\(setting) error=\(error)")
            endWithoutMoving()
            return
        }
        guard id == arrangementID else { return }
        moved.append(contentsOf: result.moved)
        for failure in result.failures {
            Self.report("move incomplete", detail: "setting=\(setting) reason=\(failure)")
        }
        guard !Task.isCancelled else { return }
        finish()
    }

    private func endWithoutMoving() {
        guard moved.isEmpty else {
            finish()
            return
        }
        runs.endArranging()
        policy?.abandonArranging()
        sync()
    }

    private func finish() {
        runs.endArranging()
        guard let offer = policy?.finishArranging(at: Date()) else { return }
        Self.record(offer.setting, .arranged)
        scheduleUndoExpiry(offer)
        sync()
        guard Notifier.isAvailable else { return }
        if let previous = undoNotice { Notifier.shared.remove(previous) }
        undoNotice = Notifier.shared.post(
            title: L10n.string("auto_arrange.done.title", offer.setting),
            body: L10n.string("auto_arrange.done.body"),
            action: Notifier.Action(title: L10n.string("auto_arrange.undo")) { [weak self] in
                self?.undoLast()
            },
            thread: Self.undoThread)
    }

    private func ask(_ setting: String, configuration: DisplayConfiguration) {
        askedVersions = try? ConfigLoader.load(
            path: try WorkspaceRegistry().resolve(setting)).versions
        guard Notifier.isAvailable else { return }
        if let previous = askNotice { Notifier.shared.remove(previous) }
        askNotice = Notifier.shared.post(
            title: L10n.string("auto_arrange.ask.title", setting),
            body: L10n.string("auto_arrange.ask.body", configuration.description),
            action: Notifier.Action(title: L10n.string("auto_arrange.apply")) { [weak self] in
                self?.acceptAsk()
            },
            thread: Self.askThread)
    }

    private func acceptAsk() {
        guard let configuration = DisplayCatalog.current()?.configuration,
              let pending = policy?.acceptAsk(
                current: configuration, isRunning: runs.runningName != nil)
        else { return }
        askNotice = nil
        arrange(pending.setting, continuing: false)
        sync()
    }

    private func stopForRun() {
        guard runs.arrangingName != nil else { return }
        task?.cancel()
        arrangementID += 1
        policy?.abandonArranging()
        runs.endArranging()
        moved = []
    }

    private func scheduleUndoExpiry(_ offer: UndoOffer) {
        undoExpiry?.cancel()
        undoExpiry = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .seconds(max(0, offer.expiresAt.timeIntervalSinceNow)))
            } catch {
                return
            }
            self?.policy?.expireUndo(at: Date())
            self?.sync()
        }
    }

    private func sync() {
        undo = policy?.undoOffer(at: Date())
        if policy?.pending == nil, let notice = askNotice {
            Notifier.shared.remove(notice)
            askNotice = nil
            askedVersions = nil
        }
        guard undo == nil, policy?.arranging == nil else { return }
        if let notice = undoNotice {
            Notifier.shared.remove(notice)
            undoNotice = nil
        }
        moved = []
    }
}
