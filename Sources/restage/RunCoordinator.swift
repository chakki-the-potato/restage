import AppKit
import RestageKit
import RestageKitDarwin

@MainActor
final class RunCoordinator: ObservableObject {
    enum Source {
        case panel
        case hotkey
    }

    static let completionLinger: Duration = .seconds(2)

    @Published private(set) var board = RunBoard()
    @Published private(set) var progress: RunProgress?
    @Published private(set) var messages: [String: RunMessage] = [:]
    @Published private(set) var arrangingName: String?

    var onSettingsChanged: (() -> Void)?
    var onRunPressed: (() -> Void)?

    private var source: Source = .panel
    private var task: Task<Void, Never>?
    private var displayMonitor: DisplayChangeMonitor?
    private var sessionMonitor: SessionMonitor?

    var runningName: String? { board.runningName }

    func isBusy(_ name: String) -> Bool { board.isRunning(name) || arrangingName == name }

    func beginArranging(_ name: String) -> Bool {
        guard board.runningName == nil, arrangingName == nil || arrangingName == name else {
            return false
        }
        arrangingName = name
        return true
    }

    func endArranging() {
        arrangingName = nil
    }

    func list(for name: String) -> RunList? { board.lists[name] }

    func startMonitoring() {
        guard displayMonitor == nil else { return }
        let display = DisplayChangeMonitor(
            onChange: { [weak self] in
                guard let self else { return }
                perform(board.displayChanged())
            },
            onSettle: { [weak self] in
                guard let self else { return }
                perform(board.displaysSettled())
            })
        display.start()
        displayMonitor = display

        let session = SessionMonitor { [weak self] event in
            guard let self, event.stopsRun else { return }
            perform(board.sessionInterrupted())
        }
        session.start()
        sessionMonitor = session
    }

    func press(_ name: String, source: Source) {
        guard !board.isRunning(name) else { return }
        onRunPressed?()
        self.source = source
        messages[name] = nil
        CycleSettings.lastOpened = name
        perform(board.press(name))
    }

    func accept(_ name: String) {
        board.accept(name)
    }

    func dismissMessage(for name: String) {
        messages[name] = nil
    }

    func retain(_ names: Set<String>) {
        messages = messages.filter { names.contains($0.key) }
        perform(board.retain(names))
    }

    private func perform(_ commands: [RunBoard.Command]) {
        for command in commands {
            switch command {
            case .cancel:
                task?.cancel()
                progress = nil
            case .start(let name, let id):
                start(name, id: id)
            }
        }
    }

    private func start(_ name: String, id: Int) {
        let previous: Task<Void, Never>? = task
        task = Task { @MainActor [weak self] in
            await previous?.value
            guard !Task.isCancelled, let self else { return }
            await execute(name, id: id)
        }
    }

    private func execute(_ name: String, id: Int) async {
        switch RunPreparation.prepare(name) {
        case .blocked(let reason), .unreadable(let reason):
            board.abandon(id: id)
            messages[name] = RunMessage(text: reason)
        case .locked:
            board.abandon(id: id)
            announce(RunPreparation.lockedMessage, body: "", for: name, offersSave: false)
        case .noVersion:
            board.abandon(id: id)
            announce(
                L10n.string("run.no_version.title"), body: L10n.string("run.no_version.body"),
                for: name, offersSave: true)
        case .ready(let config, let resolved):
            AutoArrangeController.record(name, .run)
            board.start(id: id, rows: RunRow.rows(for: resolved))
            let result: WorkspaceLauncher.Result? = await WorkspaceLauncher.execute(
                config, resolved
            ) { [weak self] step in
                guard let self, step.phase == .placing else {
                    self?.progress = step
                    return
                }
                progress = step
                if let app = step.app { board.progress(id: id, app: app) }
            }
            guard let result, !Task.isCancelled else { return }
            progress = nil
            board.finish(id: id, results: result.results, note: result.note)
            closeWhenCompleted(runID: id)
        }
        onSettingsChanged?()
    }

    private func closeWhenCompleted(runID: Int) {
        guard board.lists.values.contains(where: { $0.runID == runID && $0.state == .completed })
        else { return }
        Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: Self.completionLinger)
            } catch {
                return
            }
            self?.board.closeCompleted(runID: runID)
        }
    }

    private func announce(_ title: String, body: String, for name: String, offersSave: Bool) {
        guard source == .hotkey, Notifier.isAvailable else {
            messages[name] = RunMessage(
                text: body.isEmpty ? title : title + "\n" + body, offersSave: offersSave)
            return
        }
        let action: Notifier.Action? = offersSave
            ? Notifier.Action(title: L10n.string("run.no_version.save")) { [weak self] in
                self?.saveNow(name)
            }
            : nil
        Notifier.shared.post(title: title, body: body, action: action)
    }

    private func saveNow(_ name: String) {
        NSApplication.shared.activate(ignoringOtherApps: true)
        NewWorkspaceDialog.update(name: name) { [weak self] in self?.isBusy(name) ?? false }
        onSettingsChanged?()
    }
}
