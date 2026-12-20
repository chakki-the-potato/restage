import Combine
import Foundation
import RestageKit
import RestageKitDarwin
import SwiftUI

@MainActor
final class PanelStore: ObservableObject {
    struct Item: Identifiable, Equatable {
        var id: String { name }
        let name: String
        let summary: WorkspaceSummary?
        let error: String?
        let hotkey: String?
        let hotkeySpec: HotkeySpec?
        let hotkeyWarning: String?
        var isLastOpened = false
        var versions: [PickedVersion] = []
        var current: PickedVersion?

        var isRunnable: Bool { error == nil }

        var subtitle: String {
            if let error { return firstLine(of: error) }
            guard let summary else { return L10n.string("run.no_version.title") }
            return LayoutSummaryLabel.text(summary)
        }

        private func firstLine(of text: String) -> String {
            text.split(separator: "\n").first.map(String.init) ?? text
        }
    }

    @Published private(set) var items: [Item] = []
    @Published private(set) var accessibilityGranted = true
    @Published private(set) var listError: String?
    @Published private(set) var loginItemEnabled = false
    @Published private(set) var cycleWarning: String?
    @Published var isClosingWindows = false

    let loginItemSupported = LoginItem.isSupported
    let runs = RunCoordinator()
    lazy var autoArrange = AutoArrangeController(runs: runs)
    private var runsObserver: AnyCancellable?
    private var autoArrangeObserver: AnyCancellable?

    init() {
        observeRuns()
    }

    init(items: [Item]) {
        self.items = items
        observeRuns()
    }

    private func observeRuns() {
        runsObserver = runs.objectWillChange.sink { [weak self] _ in
            MainActor.assumeIsolated {
                self?.objectWillChange.send()
            }
        }
        runs.onSettingsChanged = { [weak self] in self?.reload() }
        autoArrangeObserver = autoArrange.objectWillChange.sink { [weak self] _ in
            MainActor.assumeIsolated {
                self?.objectWillChange.send()
            }
        }
    }

    private let hotkeys = HotkeyRegistry()
    private var registrations: [String: HotkeyRegistry.Registration] = [:]

    static let cycleIdentifier = "restage/cycle"

    func installHotkeys() {
        hotkeys.install { [weak self] identifier in
            guard let self else { return }
            if identifier == Self.cycleIdentifier {
                runNext()
            } else {
                run(identifier, source: .hotkey)
            }
        }
        runs.startMonitoring()
        autoArrange.start()
        reload()
    }

    func runNext() {
        let names = items.filter(\.isRunnable).map(\.name).sorted()
        guard let next = WorkspaceCycle.next(after: CycleSettings.lastOpened, in: names)
        else { return }
        run(next, source: .hotkey)
    }

    func reload() {
        accessibilityGranted = AccessibilityPermission.isTrusted()
        loginItemEnabled = LoginItem.isEnabled

        let entries: [WorkspaceEntry]
        do {
            entries = try WorkspaceRegistry().list(current: DisplayCatalog.current()?.configuration)
            listError = nil
            runs.retain(Set(entries.map(\.name)))
        } catch {
            entries = []
            listError = "\(error)".split(separator: "\n").first.map(String.init) ?? "\(error)"
        }

        var declared = declaredHotkeys(in: entries)
        if let cycle = CycleSettings.hotkey {
            declared.append((Self.cycleIdentifier, cycle))
        }
        autoArrange.refresh()
        registrations = hotkeys.reload(declared)
        cycleWarning = hotkeyWarning(for: Self.cycleIdentifier)
        let specs = Dictionary(
            uniqueKeysWithValues: declared.compactMap { entry -> (String, HotkeySpec)? in
                guard let spec = try? HotkeySpec.parse(entry.raw) else { return nil }
                return (entry.workspace, spec)
            })
        items = entries.map { entry in
            Item(
                name: entry.name,
                summary: entry.summary,
                error: entry.error,
                hotkey: hotkeyLabel(for: entry.name),
                hotkeySpec: specs[entry.name],
                hotkeyWarning: hotkeyWarning(for: entry.name),
                isLastOpened: entry.name == CycleSettings.lastOpened,
                versions: entry.versions,
                current: entry.current)
        }
    }

    func run(_ name: String, source: RunCoordinator.Source = .panel) {
        runs.press(name, source: source)
    }

    func toggleLoginItem() {
        if let reason = LoginItem.toggle() {
            Prompt.message(L10n.string("error.login_item"), reason)
        }
        loginItemEnabled = LoginItem.isEnabled
    }

    private func declaredHotkeys(
        in entries: [WorkspaceEntry]
    ) -> [(workspace: String, raw: String)] {
        entries.compactMap { entry in
            guard entry.error == nil,
                  let config = try? ConfigLoader.load(path: entry.path),
                  let raw = config.hotkey else { return nil }
            return (entry.name, raw)
        }
    }

    private func hotkeyLabel(for workspace: String) -> String? {
        guard case .registered(let spec) = registrations[workspace] else { return nil }
        return spec.displayString
    }

    private func hotkeyWarning(for workspace: String) -> String? {
        switch registrations[workspace] {
        case .invalid(let reason):
            return reason
        case .conflicted(let spec):
            return L10n.string("error.hotkey.conflict", spec.displayString)
        case .registered, nil:
            return nil
        }
    }
}
