import AppKit
import RestageKit
import SwiftUI

@MainActor
enum DraftDialog {
    enum Outcome {
        case saved(WorkspaceDraft)
        case cancelled
    }

    static func edit(_ draft: WorkspaceDraft, title: String) -> Outcome {
        let editor = DraftEditor(draft: draft)
        let gate = SaveGate(isOpen: editor.canSave)
        let view = DraftEditorView(
            rows: DraftEditorView.rows(for: draft), editor: editor,
            onCanSaveChange: { gate.isOpen = $0 })
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(x: 0, y: 0, width: 460, height: 340)

        switch Prompt.confirm(
            title: title,
            body: L10n.string("draft.pick_windows"),
            accessory: hosting,
            confirmTitle: L10n.string("common.save"),
            gate: gate
        ) {
        case .alternate, .cancelled:
            return .cancelled
        case .confirmed:
            let result = editor.result
            guard result.itemCount > 0 else {
                Prompt.message(
                    L10n.string("draft.nothing_selected.title"),
                    L10n.string("draft.nothing_selected.body"))
                return .cancelled
            }
            return .saved(result)
        }
    }
}
