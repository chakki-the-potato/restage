import Foundation
import RestageKit
import RestageKitDarwin

@MainActor
enum WorkspaceCapture {
    struct Result {
        let draft: WorkspaceDraft
        let browsersWithoutTabs: [SkippedBrowser]
        let browsersWithoutURLs: [String]
        let onOtherSpaceCount: Int
        let hasSharedFullScreen: Bool
        let byOrder: [String: Int]
    }

    struct SkippedBrowser {
        let app: String
        let reason: String
    }

    static func capture(name: String, displays: DisplayList) -> Result {
        let all = WindowSnapshot.current()
        let selection = WindowIdentity.select(
            all.map { WindowIdentity.Candidate(app: $0.appName, title: $0.title) })
        let windows = selection.kept.map { all[$0] }
        let needsTitle = Set(selection.kept.enumerated().compactMap { position, original in
            selection.needsTitle.contains(original) ? position : nil
        })

        var tabsByApp: [String: [CapturedBrowserWindow]] = [:]
        var itemsByScreen: [Int: [ItemDraft]] = [:]
        var withoutTabs: [String: String] = [:]
        var withoutURLs: [String] = []

        for (position, window) in windows.enumerated() {
            guard let index = displays.index(containing: window.frame)
                    ?? displays.screens.indices.first else { continue }
            let display = displays.screens[index].display

            guard let item = draft(
                for: window, position: WindowGeometry.position(of: window.frame, in: display),
                title: needsTitle.contains(position) ? WindowIdentity.stableTitle(window.title) : nil,
                tabsByApp: &tabsByApp, withoutTabs: &withoutTabs, withoutURLs: &withoutURLs)
            else { continue }
            itemsByScreen[index, default: []].append(item)
        }

        let screens = displays.screens.enumerated().map { index, screen in
            ScreenDraft(
                kind: screen.kind,
                area: screen.frame.size,
                center: CGPoint(x: screen.frame.midX, y: screen.frame.midY),
                items: itemsByScreen[index] ?? [])
        }
        return Result(
            draft: WorkspaceDraft(name: name, screens: screens),
            browsersWithoutTabs: withoutTabs.sorted { $0.key < $1.key }
                .map { SkippedBrowser(app: $0.key, reason: $0.value) },
            browsersWithoutURLs: Array(Set(withoutURLs)).sorted(),
            onOtherSpaceCount: windows.filter { !$0.isOnCurrentSpace }.count,
            hasSharedFullScreen: windows.contains { $0.isSharedFullScreen },
            byOrder: selection.byOrderByApp)
    }

    private static func draft(
        for window: CapturedWindow, position: WindowPosition, title: String?,
        tabsByApp: inout [String: [CapturedBrowserWindow]], withoutTabs: inout [String: String],
        withoutURLs: inout [String]
    ) -> ItemDraft? {
        let slot: Slot? = window.isFullScreen ? .full : position.slot
        let frame: RatioFrame? = window.isFullScreen ? nil : position.frame
        var asApp = ItemDraft(
            app: window.appName, slot: slot, kind: .app(title: title),
            wasOnCurrentSpace: window.isOnCurrentSpace, fullscreen: window.isFullScreen)
        asApp.frame = frame
        asApp.sourceFrame = window.frame
        asApp.sourceWindow = window.sourceWindow
        asApp.isMinimized = window.isMinimized
        asApp.isHidden = window.isHidden
        guard InstalledApps.isBrowser(bundleID: window.bundleID) else { return asApp }

        if tabsByApp[window.appName] == nil {
            do {
                tabsByApp[window.appName] = try BrowserSnapshot.windows(of: AppID(window.appName))
            } catch {
                tabsByApp[window.appName] = []
                withoutTabs[window.appName] = String(describing: error)
            }
        }
        guard let index = BrowserSnapshot.index(
                matching: window.frame, in: tabsByApp[window.appName] ?? []),
              let entry = tabsByApp[window.appName]?.remove(at: index) else {
            withoutTabs[window.appName] = withoutTabs[window.appName]
                ?? L10n.string("error.capture.window_not_in_browser", window.title)
            return asApp
        }
        guard !entry.isPrivate else { return nil }

        let tabs = entry.tabs.filter(URLNormalizer.isSavable)
        if tabs.isEmpty { withoutURLs.append(window.appName) }
        var browser = ItemDraft.browser(
            window.appName, slot: slot, tabs: tabs,
            wasOnCurrentSpace: window.isOnCurrentSpace, fullscreen: window.isFullScreen)
        browser.frame = frame
        browser.profile = entry.profile
        browser.sourceFrame = window.frame
        browser.isMinimized = window.isMinimized
        browser.isHidden = window.isHidden
        return browser
    }
}
