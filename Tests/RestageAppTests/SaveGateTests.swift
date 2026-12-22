import AppKit
import RestageKit
import SwiftUI
import Testing

@testable import restage

@MainActor
@Suite struct SaveGateTests {
    private func draft() -> WorkspaceDraft {
        WorkspaceDraft(
            name: "w",
            screens: [
                ScreenDraft(
                    kind: .laptop, area: CGSize(width: 1512, height: 982),
                    center: CGPoint(x: 756, y: 491),
                    items: [.app("Notes", slot: .leftHalf), .app("Mail", slot: .rightHalf)]),
            ])
    }

    private func host(_ view: some View) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 340),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        settle()
        return window
    }

    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    }

    @Test func theEditorSaveButtonFollowsTheSelection() {
        let editor = DraftEditor(draft: draft())
        let gate = SaveGate(isOpen: editor.canSave)
        let button = NSButton()
        gate.button = button
        let window = host(DraftEditorView(
            rows: DraftEditorView.rows(for: draft()), editor: editor,
            onCanSaveChange: { gate.isOpen = $0 }))
        defer { window.close() }
        #expect(button.isEnabled)

        editor.setAll(kept: false)
        settle()
        #expect(!button.isEnabled)

        editor.add(.app("Safari", slot: .full))
        settle()
        #expect(button.isEnabled)
    }

    @Test func theChecklistSaveButtonFollowsTheSelectionAndTheDisplays() {
        let captured = draft()
        let rows = captured.screens[0].items.map {
            ChecklistRow(
                screen: 0, item: $0, state: .open, isInVersion: true, isChecked: true, tabs: [])
        }
        let model = SaveChecklistModel(captured: captured, rows: rows)
        let gate = SaveGate(isOpen: model.canSave)
        let button = NSButton()
        gate.button = button
        let window = host(SaveChecklistView(model: model, onCanSaveChange: { gate.isOpen = $0 }))
        defer { window.close() }
        #expect(button.isEnabled)

        model.setAll(false)
        settle()
        #expect(!button.isEnabled)

        model.isWaitingForDisplays = true
        model.setAll(true)
        settle()
        #expect(!button.isEnabled)

        model.isWaitingForDisplays = false
        settle()
        #expect(button.isEnabled)
    }
}
