import AppKit
import Foundation
import RestageKit
import SwiftUI

@MainActor
enum VersionEditorDialog {
    private enum Outcome {
        case closed
        case startEditing
        case done([ScreenDraft])
        case delete
    }

    static func open(
        _ picked: PickedVersion, of name: String, editing: Bool, isRunning: @escaping () -> Bool
    ) -> String? {
        let config: WorkspaceConfig
        do {
            config = try ConfigLoader.load(path: try WorkspaceRegistry().resolve(name))
        } catch {
            return L10n.string("error.read_failed", name, "\(error)")
        }
        let screens: [ScreenDraft] = DraftFromConfig.draft(from: config, version: picked.version).screens
        var isEditing: Bool = editing
        while true {
            switch run(picked, of: name, screens: screens, isEditing: isEditing) {
            case .closed:
                return nil
            case .startEditing:
                isEditing = true
            case .done(let edited):
                guard edited != screens else { return nil }
                guard !isRunning() else { return L10n.string("run.busy") }
                return save(edited, editing: picked, in: config)
            case .delete:
                return SettingActions.deleteVersion(
                    picked.configuration, of: name, isRunning: isRunning())
            }
        }
    }

    private static func run(
        _ picked: PickedVersion, of name: String, screens: [ScreenDraft], isEditing: Bool
    ) -> Outcome {
        let model = VersionEditorModel(screens: screens, isEditable: isEditing)
        let hosting = NSHostingView(rootView: VersionEditorView(model: model))
        hosting.frame = NSRect(
            origin: .zero,
            size: CGSize(
                width: VersionEditorView.canvasSize.width,
                height: VersionEditorView.canvasSize.height + (isEditing ? 30 : 0)))

        let alert = NSAlert()
        alert.messageText = L10n.string("preview.title", name, picked.configuration.key)
        alert.informativeText = VersionChipLabel.text(picked)
        alert.accessoryView = hosting
        let canDelete: Bool = picked.origin == .manual
        if isEditing {
            alert.addButton(withTitle: L10n.string("version_editor.done"))
            alert.addButton(withTitle: L10n.string("common.cancel"))
        } else {
            alert.addButton(withTitle: L10n.string("common.close"))
            alert.addButton(withTitle: L10n.string("chip.edit"))
        }
        if canDelete {
            let delete: NSButton = alert.addButton(withTitle: L10n.string("delete_version.confirm"))
            delete.hasDestructiveAction = true
        }

        alert.window.isMovableByWindowBackground = false
        let response: NSApplication.ModalResponse = alert.runModal()
        alert.window.orderOut(nil)
        switch response {
        case .alertFirstButtonReturn:
            return isEditing ? .done(model.screens) : .closed
        case .alertSecondButtonReturn:
            return isEditing ? .closed : .startEditing
        case .alertThirdButtonReturn:
            return canDelete ? .delete : .closed
        default:
            return .closed
        }
    }

    private static func save(
        _ screens: [ScreenDraft], editing picked: PickedVersion, in config: WorkspaceConfig
    ) -> String? {
        let edit: VersionEdit = VersionEditing.applying(
            screens, editing: picked.origin, into: DraftFromConfig.setting(from: config), at: Date())
        var setting: SettingDraft = edit.setting
        if !edit.sharedRemovals.isEmpty, Prompt.choose(
            title: L10n.string(
                "save.remove_elsewhere.title", edit.sharedRemovals.joined(separator: ", ")),
            body: L10n.string("save.remove_elsewhere.body"),
            defaultTitle: L10n.string("save.remove_elsewhere.this_only"),
            otherTitle: L10n.string("save.remove_elsewhere.all")) {
            setting = VersionSaving.removing(
                edit.sharedRemovals, outside: picked.configuration, from: setting)
        }
        return WorkspaceFiles.save(setting)
    }
}
