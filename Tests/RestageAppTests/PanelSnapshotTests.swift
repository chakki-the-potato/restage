import AppKit
import RestageKit
import SwiftUI
import Testing

@testable import restage

private let snapshotDirectory = ProcessInfo.processInfo.environment["RESTAGE_SNAPSHOT_DIR"]
private let snapshotLanguage: AppLanguage =
    ProcessInfo.processInfo.environment["RESTAGE_SNAPSHOT_LANG"] == "ko" ? .korean : .english

@MainActor
@Test(.enabled(if: snapshotDirectory != nil))
func renderPanelForReview() throws {
    let out = try #require(snapshotDirectory)
    let original = L10n.language
    defer { L10n.language = original }
    L10n.language = snapshotLanguage

    func item(
        _ name: String, apps: [String], shape: LayoutShape, screens: Int = 1, hotkey: String? = nil
    ) -> PanelStore.Item {
        PanelStore.Item(
            name: name,
            summary: WorkspaceSummary(
                apps: apps.map { AppID($0) }, shape: shape,
                screenCount: screens, itemCount: apps.count),
            error: nil, hotkey: hotkey, hotkeySpec: nil, hotkeyWarning: nil)
    }

    let dev = item("dev", apps: ["Safari", "Notion"], shape: .leftRight)
    let research = item("research", apps: ["Music"], shape: .fullScreen, hotkey: "⌃⌥⌘2")
    let design = item(
        "design", apps: ["Safari", "Notion", "Music", "Mail", "Calendar"],
        shape: .leftRight, screens: 3, hotkey: "⌃⌥⌘4")
    let missing = item("planning", apps: ["Zed"], shape: .single(.leftHalf))
    let writing = item(
        "writing", apps: ["Notion", "Safari", "Music"], shape: .panes(3), hotkey: "⌃⌥⌘3")

    func card(
        _ value: PanelStore.Item, running: Bool = false, progress: RunProgress? = nil,
        message: RunMessage? = nil
    ) -> some View {
        WorkspaceCard(
            item: value, isRunning: running, isBusy: false, progress: progress, message: message,
            list: nil, onRun: {}, onAccept: {}, onEdit: {}, onToggleActions: {}, onDismissMessage: {}, onShowVersion: { _ in },
            onEditVersion: { _ in }, onDeleteVersion: { _ in }, onUpdate: {},
            isAutoArrange: value.name == "dev", canUndo: false, onToggleAutoArrange: { _ in },
            onUndo: {})
    }

    let sheet = VStack(alignment: .leading, spacing: 6) {
        card(dev)
        card(research)
        card(design)
        card(missing)
        card(
            dev, running: true,
            progress: RunProgress(
                phase: .launching, app: AppID("Notion"), completed: 1, total: 2))
        card(research, message: RunMessage(text: L10n.string("error.engine.no_windows_open")))
        card(
            design,
            message: RunMessage(
                text: L10n.string("run.no_version.title") + "\n" + L10n.string("run.no_version.body"),
                offersSave: true))
        HStack {
            Spacer()
            LanguagePill(setting: LanguageSetting())
        }
    }
    .padding(12)
    .frame(width: 320)
    .background(Color(nsColor: .windowBackgroundColor))

    let empty = WorkspacePanel(
        store: PanelStore(), dismiss: {}, reopen: {}, presentMenu: { _, _ in }, onQuit: {})
    let filled = WorkspacePanel(
        store: PanelStore(items: [dev, research, writing]),
        dismiss: {}, reopen: {}, presentMenu: { _, _ in }, onQuit: {})

    try write(sheet, to: out + "/cards-light.png", dark: false)
    try write(sheet, to: out + "/cards-dark.png", dark: true)
    try writeHosted(empty, width: 320, to: out + "/empty-light.png", dark: false)
    try writeHosted(empty, width: 320, to: out + "/empty-dark.png", dark: true)
    try writeHosted(filled, width: 320, to: out + "/panel-light.png", dark: false)
    try writeHosted(filled, width: 320, to: out + "/panel-dark.png", dark: true)

    let draft = WorkspaceDraft(
        name: "w",
        screens: [
            ScreenDraft(
                kind: .laptop, area: CGSize(width: 1512, height: 982),
                center: CGPoint(x: 756, y: 491),
                items: [
                    .app("Cursor", slot: .q1, title: "restage"),
                    .app("Cursor", slot: .q2),
                    .app("Cursor", slot: .q3),
                    .browser("Safari", slot: .leftHalf, tabs: []),
                    .browser("Google Chrome", slot: .rightHalf,
                             tabs: ["https://github.com/", "https://example.com/"]),
                ]),
        ])
    let editorView = DraftEditorView(
        rows: DraftEditorView.rows(for: draft), editor: DraftEditor(draft: draft))
        .background(Color(nsColor: .windowBackgroundColor))
    try writeHosted(
        editorView, size: NSSize(width: 460, height: 340), to: out + "/editor-light.png", dark: false)
    try writeHosted(
        editorView, size: NSSize(width: 460, height: 340), to: out + "/editor-dark.png", dark: true)
}

@MainActor
private func writeHosted(
    _ view: some View, width: CGFloat, to path: String, dark: Bool
) throws {
    let hosting = NSHostingView(rootView: view)
    hosting.frame = NSRect(x: 0, y: 0, width: width, height: 10)
    let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    hosting.appearance = appearance
    hosting.layoutSubtreeIfNeeded()
    let fitting = hosting.fittingSize
    let size = NSSize(width: width, height: max(fitting.height, 10))
    try writeHosted(view, size: size, to: path, dark: dark)
}

@MainActor
private func writeHosted(
    _ view: some View, size: NSSize, to path: String, dark: Bool = false
) throws {
    let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let themed = view.environment(\.colorScheme, dark ? .dark : .light)
    let hosting = NSHostingView(rootView: themed)
    hosting.frame = NSRect(origin: .zero, size: size)
    hosting.appearance = appearance
    let window = NSWindow(
        contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    window.appearance = appearance
    window.backgroundColor = dark ? NSColor(white: 0.14, alpha: 1) : .windowBackgroundColor
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    let bitmap = try #require(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
    hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
    let png = try #require(bitmap.representation(using: NSBitmapImageRep.FileType.png, properties: [:]))
    try png.write(to: URL(fileURLWithPath: path))
}

@MainActor
private func write(_ view: some View, to path: String, dark: Bool) throws {
    let appearance = try #require(NSAppearance(named: dark ? .darkAqua : .aqua))
    var png: Data?
    appearance.performAsCurrentDrawingAppearance {
        let renderer = ImageRenderer(
            content: view.environment(\.colorScheme, dark ? .dark : .light))
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff)
        else { return }
        png = bitmap.representation(using: .png, properties: [:])
    }
    try #require(png).write(to: URL(fileURLWithPath: path))
}
