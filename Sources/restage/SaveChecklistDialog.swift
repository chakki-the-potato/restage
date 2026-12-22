import AppKit
import RestageKit
import RestageKitDarwin
import SwiftUI

@MainActor
enum SaveChecklistDialog {
    enum Outcome {
        case saved(WorkspaceDraft)
        case reload
        case cancelled
        case displayChanged
    }

    static func run(
        _ captured: WorkspaceDraft, rows: [ChecklistRow], title: String, notes: [String]
    ) -> Outcome {
        let model = SaveChecklistModel(captured: captured, rows: rows)
        let gate = SaveGate(isOpen: model.canSave)
        let hosting = NSHostingView(
            rootView: SaveChecklistView(model: model, onCanSaveChange: { gate.isOpen = $0 }))
        hosting.frame = NSRect(x: 0, y: 0, width: 460, height: 340)

        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = ([L10n.string("checklist.pick_windows"), L10n.string("draft.stale_note")]
            + notes).joined(separator: "\n")
        gate.button = alert.addButton(withTitle: L10n.string("common.save"))
        alert.addButton(withTitle: L10n.string("draft.reload"))
        alert.addButton(withTitle: L10n.string("common.cancel"))
        alert.accessoryView = hosting

        let monitor = DisplayChangeMonitor(
            onChange: {
                model.isWaitingForDisplays = true
                gate.isOpen = false
            },
            onSettle: {
                guard DisplayCatalog.current()?.configuration == captured.configuration else {
                    model.didChangeConfiguration = true
                    NSApp.abortModal()
                    return
                }
                model.isWaitingForDisplays = false
                gate.isOpen = model.canSave
            })
        monitor.start()
        let response: NSApplication.ModalResponse = alert.runModal()
        monitor.stop()
        alert.window.orderOut(nil)

        if model.didChangeConfiguration { return .displayChanged }
        switch response {
        case .alertFirstButtonReturn:
            let result: WorkspaceDraft = model.result
            guard result.itemCount > 0 else {
                Prompt.message(
                    L10n.string("draft.nothing_selected.title"),
                    L10n.string("draft.nothing_selected.body"))
                return .cancelled
            }
            return .saved(result)
        case .alertSecondButtonReturn:
            return .reload
        default:
            return .cancelled
        }
    }
}
