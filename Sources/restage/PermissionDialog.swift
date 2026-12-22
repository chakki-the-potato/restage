import AppKit
import RestageKit
import RestageKitDarwin

@MainActor
enum PermissionDialog {
    static func run() {
        let alert = NSAlert()
        alert.messageText = L10n.string("panel.permission.title")
        alert.informativeText = L10n.string("permission.dialog.body")
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.string("permission.dialog.open_settings"))
        alert.addButton(withTitle: L10n.string("common.cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        openSettings()
    }

    static func openSettings() {
        _ = AccessibilityPermission.requestIfNeeded()
        if let url = URL(string: AccessibilityPermission.settingsDeepLink) {
            NSWorkspace.shared.open(url)
        }
    }
}
