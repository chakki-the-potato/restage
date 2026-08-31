import AppKit
import RestageKit
import RestageKitDarwin
import SwiftUI

@MainActor
enum CloseWindowsDialog {
    static func run() async {
        guard AccessibilityPermission.isTrusted() else {
            Prompt.message(
                L10n.string("panel.permission.title"), AccessibilityPermission.onboardingMessage)
            return
        }

        let windows = OpenWindows.current()
        guard !windows.isEmpty else {
            Prompt.message(L10n.string("close.none.title"), L10n.string("close.none.body"))
            return
        }

        let candidates = windows.map {
            CloseSelection.Candidate(app: $0.app, bundleID: $0.bundleID, title: $0.title)
        }
        let rows = CloseSelection.rows(for: candidates)
        let model = CloseWindowsModel(rows: rows, candidates: candidates)
        let view = CloseWindowsView(model: model, details: details(of: windows))
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(
            x: 0, y: 0, width: CloseWindowsView.width, height: CloseWindowsView.height)

        let chosen: Set<Int>
        switch Prompt.confirm(
            title: L10n.string("close.title"),
            body: L10n.string("close.body"),
            accessory: hosting,
            confirmTitle: L10n.string("close.confirm"),
            alternateTitle: L10n.string("close.all"),
            destructive: true
        ) {
        case .confirmed: chosen = model.selected
        case .alternate: chosen = model.everything
        case .cancelled: return
        }
        guard !chosen.isEmpty else { return }

        let report = await WindowCloser.run(
            CloseSelection.plan(selected: chosen, among: candidates), among: windows)
        announce(report, rows: rows, windows: windows)
    }

    private static func details(of windows: [OpenWindow]) -> [Int: String] {
        var result: [Int: String] = [:]
        for (index, window) in windows.enumerated() {
            if window.isMinimized {
                result[index] = L10n.string("close.minimized")
            } else if !window.isOnCurrentSpace {
                result[index] = L10n.string("draft.other_desktop")
            }
        }
        return result
    }

    private static func announce(
        _ report: WindowCloser.Report, rows: [CloseSelection.Row], windows: [OpenWindow]
    ) {
        guard !report.isClean else { return }

        var lines = report.remainingApps.map { bundleID in
            windows.first { $0.bundleID == bundleID }?.app ?? bundleID
        }
        lines += report.remainingWindows.compactMap { index in
            rows.first { $0.index == index }?.label
        }

        Prompt.message(
            L10n.string("close.remaining.title"),
            L10n.string("close.remaining.body", lines.joined(separator: "\n")))
    }
}
