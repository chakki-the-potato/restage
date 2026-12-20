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
    private static let mousePollInterval: Duration = .milliseconds(50)

    @Published private(set) var owner: String?
    @Published private(set) var undo: UndoOffer?

    private let runs: RunCoordinator
    private let mover = WindowMover()
    private let positions = AutoArrangePositions()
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
    private var askSnapshot: PositionSnapshot?
    private var restoreSnapshot: PositionSnapshot?
    private var undoNotice: String?

    init(runs: RunCoordinator) {
        self.runs = runs
    }

    static func record(_ name: String, _ use: Use) {
        let seesDisplays: Bool = use == .run || use == .save
        do {
            try RestageStateStore.standard().update { state in
                let used: RestageState = state.using(name, at: Date())
                return seesDisplays ? used.seeing(name, connectedDisplays()) : used
            }
        } catch {
            report("last use not saved", detail: "setting=\(name) error=\(error)")
        }
        guard seesDisplays else { return }
        NotificationCenter.default.post(name: runOrSaveNotification, object: nil)
    }

    static func recordSeenDisplays(_ name: String) {
        do {
            try RestageStateStore.standard().update { $0.seeing(name, connectedDisplays()) }
        } catch {
            report("seen displays not saved", detail: "setting=\(name) error=\(error)")
        }
    }

    private static func connectedDisplays() -> [DisplayIdentity] {
        DisplayFacts.online().compactMap(\.identity)
    }

    private static func currentSetup() -> DisplaySetup? {
        guard let configuration = DisplayCatalog.current()?.configuration else { return nil }
        return DisplaySetup(configuration: configuration, online: DisplayFacts.online())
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
        policy = AutoArrangePolicy(launchedAt: Date(), setup: Self.currentSetup())
        if Notifier.isAvailable {
            Notifier.shared.removeDelivered(thread: Self.askThread)
            Notifier.shared.removeDelivered(thread: Self.undoThread)
        }

        let display = DisplayChangeMonitor(
            onBegin: { [weak self] in self?.displayChangeBegan() },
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
        positions.ownerChanged(to: owner)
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

    private func displayChangeBegan() {
        positions.changeBegan(
            isRunning: runs.runningName != nil, isArranging: policy?.arranging != nil)
    }

    private func displayChanged() {
        guard policy?.displayChanged(isRunning: runs.runningName != nil, at: Date()) == true
        else { return }
        task?.cancel()
    }

    private func displaysSettled() {
        guard policy?.isPaused == false, let setup = Self.currentSetup() else { return }
        let now = Date()
        let snapshot: PositionSnapshot? = positions.beforeChange
        positions.settled(
            to: setup.configuration, hasBaseline: policy?.baseline != nil,
            isArranging: policy?.arranging != nil, ownerConfig: ownerConfig())
        let outcome: AutoArrangeOutcome = policy?.settled(
            setup, at: now, candidate: candidate(for: setup.configuration, at: now))
            ?? AutoArrangeOutcome(decision: .nothing)
        if let ended = outcome.ended {
            runs.endArranging()
            announce(ended)
        }
        switch outcome.decision {
        case .apply(let job):
            if job.placement == .restoring { restoreSnapshot = snapshot }
            arrange(job)
        case .ask(let pending):
            ask(pending, snapshot: snapshot)
        case .nothing:
            break
        }
        if policy?.arranging == nil { positions.releaseBeforeChange() }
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

    private func ownerConfig() -> WorkspaceConfig? {
        guard let owner = AutoArrangeSetting.owner() else { return nil }
        do {
            return try ConfigLoader.load(path: try WorkspaceRegistry().resolve(owner))
        } catch {
            Self.report("setting unreadable", detail: "setting=\(owner) error=\(error)")
            return nil
        }
    }

    private func candidate(
        for configuration: DisplayConfiguration, at date: Date
    ) -> AutoArrangeCandidate? {
        guard let owner = AutoArrangeSetting.owner() else { return nil }
        let config: WorkspaceConfig
        let state: RestageState
        do {
            config = try ConfigLoader.load(path: try WorkspaceRegistry().resolve(owner))
            state = try RestageStateStore.standard().load()
        } catch {
            Self.report("setting unreadable", detail: "setting=\(owner) error=\(error)")
            return nil
        }
        return AutoArrangeCandidate(
            setting: owner,
            hasVersion: VersionPicker.pick(from: config, for: configuration) != nil,
            lastUsed: state.lastUse[owner],
            hasUnseenDisplay: state.hasUnseenDisplay(owner, among: Self.connectedDisplays()),
            canReturn: positions.departure(
                returningTo: configuration, owner: owner, config: config, at: date) != nil)
    }

    private func arrange(_ job: ArrangeJob) {
        guard runs.beginArranging(job.setting) else {
            policy?.abandonArranging()
            return
        }
        if !job.continuing, job.placement != .restoring { moved = [] }
        arrangementID += 1
        let id: Int = arrangementID
        let previous: Task<Void, Never>? = task
        task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled else { return }
            await waitForMouseRelease()
            guard !Task.isCancelled else { return }
            await move(job, id: id)
        }
    }

    private func waitForMouseRelease() async {
        var gate = MouseGate()
        while !Task.isCancelled {
            let now = Date()
            let movesAt: Date? = gate.movesAt(isHeld: NSEvent.pressedMouseButtons != 0, at: now)
            if let movesAt, movesAt <= now { return }
            do {
                try await Task.sleep(
                    for: movesAt.map { .seconds($0.timeIntervalSince(now)) } ?? Self.mousePollInterval)
            } catch {
                return
            }
        }
    }

    private func resolve(
        _ job: ArrangeJob, displays: DisplayList, snapshot: PositionSnapshot?
    ) -> (resolved: ResolvedWorkspace, targets: MoveTargets)? {
        let config: WorkspaceConfig
        do {
            config = try ConfigLoader.load(path: try WorkspaceRegistry().resolve(job.setting))
        } catch {
            Self.report("setting unreadable", detail: "setting=\(job.setting) error=\(error)")
            return nil
        }
        guard let picked = VersionPicker.pick(from: config, for: displays.configuration) else {
            return nil
        }
        let resolved: ResolvedWorkspace = WorkspaceResolver.resolve(
            picked.version, workspace: config.workspace, displays: displays)
        switch job.placement {
        case .version:
            return (resolved, .version)
        case .returning:
            guard let departure = positions.departure(
                returningTo: displays.configuration, owner: job.setting, config: config, at: Date())
            else { return (resolved, .version) }
            return (resolved, .preferring(departure.snapshot.targets(on: displays.screens)))
        case .restoring:
            guard let snapshot else { return nil }
            return (resolved, .only(snapshot.targets(on: displays.screens)))
        }
    }

    private func move(_ job: ArrangeJob, id: Int) async {
        let setting: String = job.setting
        guard AccessibilityPermission.isTrusted() else {
            Self.report("not trusted", detail: "setting=\(setting)")
            endWithoutMoving()
            return
        }
        guard let displays = DisplayCatalog.current(),
              let (resolved, targets) = resolve(job, displays: displays, snapshot: restoreSnapshot)
        else {
            endWithoutMoving()
            return
        }

        let result: WindowMover.Result
        do {
            result = try await mover.move(resolved, targets: targets)
        } catch {
            Self.report("move failed", detail: "setting=\(setting) error=\(error)")
            endWithoutMoving()
            return
        }
        guard id == arrangementID else { return }
        let offersUndo: Bool = policy?.arranging?.offersUndo == true
        if offersUndo { moved.append(contentsOf: result.moved) }
        for failure in result.failures {
            Self.report("move incomplete", detail: "setting=\(setting) reason=\(failure)")
        }
        guard !Task.isCancelled else { return }
        finish(restoredAny: !offersUndo && !result.moved.isEmpty)
    }

    private func endWithoutMoving() {
        guard moved.isEmpty || policy?.arranging?.offersUndo != true else {
            finish(restoredAny: false)
            return
        }
        runs.endArranging()
        policy?.abandonArranging()
        restoreSnapshot = nil
        sync()
    }

    private func finish(restoredAny: Bool) {
        runs.endArranging()
        guard let ended = policy?.finishArranging(at: Date()) else { return }
        positions.releaseBeforeChange()
        announce(ended, restoredAny: restoredAny)
    }

    private func announce(_ ended: ArrangementEnd, restoredAny: Bool = false) {
        restoreSnapshot = nil
        guard let offer = ended.undo else {
            sync()
            guard restoredAny, Notifier.isAvailable else { return }
            _ = Notifier.shared.post(
                title: L10n.string("auto_arrange.restored.title", ended.setting),
                body: L10n.string("auto_arrange.restored.body"),
                thread: Self.undoThread)
            return
        }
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

    private func ask(_ pending: PendingAsk, snapshot: PositionSnapshot?) {
        askSnapshot = pending.placement == .restoring ? snapshot : nil
        if pending.placement == .restoring, !hasDrifted(pending, snapshot: snapshot) {
            policy?.dropPending()
            askSnapshot = nil
            return
        }
        askedVersions = try? ConfigLoader.load(
            path: try WorkspaceRegistry().resolve(pending.setting)).versions
        guard Notifier.isAvailable else { return }
        if let previous = askNotice { Notifier.shared.remove(previous) }
        askNotice = Notifier.shared.post(
            title: L10n.string("auto_arrange.ask.title", pending.setting),
            body: L10n.string(
                pending.placement == .restoring ? "auto_arrange.ask.restore_body" : "auto_arrange.ask.body",
                pending.configuration.description),
            action: Notifier.Action(title: L10n.string("auto_arrange.apply")) { [weak self] in
                self?.acceptAsk()
            },
            thread: Self.askThread)
    }

    private func hasDrifted(_ pending: PendingAsk, snapshot: PositionSnapshot?) -> Bool {
        guard let snapshot, AccessibilityPermission.isTrusted(),
              let displays = DisplayCatalog.current() else { return false }
        guard let (resolved, targets) = resolve(
            ArrangeJob(setting: pending.setting, configuration: pending.configuration,
                       placement: .restoring),
            displays: displays, snapshot: snapshot) else { return false }
        do {
            return try mover.needsMoving(resolved, targets: targets)
        } catch {
            Self.report("move check failed", detail: "setting=\(pending.setting) error=\(error)")
            return false
        }
    }

    private func acceptAsk() {
        guard let configuration = DisplayCatalog.current()?.configuration,
              let job = policy?.acceptAsk(
                current: configuration, isRunning: runs.runningName != nil)
        else { return }
        askNotice = nil
        Self.recordSeenDisplays(job.setting)
        restoreSnapshot = job.placement == .restoring ? askSnapshot : nil
        askSnapshot = nil
        arrange(job)
        sync()
    }

    private func stopForRun() {
        guard runs.arrangingName != nil else {
            positions.noteIdle()
            return
        }
        task?.cancel()
        arrangementID += 1
        policy?.abandonArranging()
        runs.endArranging()
        moved = []
        restoreSnapshot = nil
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
        if policy?.pending == nil {
            askSnapshot = nil
            if let notice = askNotice {
                Notifier.shared.remove(notice)
                askNotice = nil
                askedVersions = nil
            }
        }
        guard undo == nil, policy?.arranging == nil else { return }
        if let notice = undoNotice {
            Notifier.shared.remove(notice)
            undoNotice = nil
        }
        moved = []
    }
}
