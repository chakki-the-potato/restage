# Browser tab control implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Run a `type: browser` item from the config, open the declared URLs as tabs, and place that window if needed.

**Architecture:** Nothing is ever closed. Find the target window and add only the missing tabs. The window is identified by looking for a window whose first tab is the config's first URL. Differences between browsers' AppleScript dialects are confined to one file.

**Tech Stack:** Swift 6.3, SwiftPM, swift-testing, Yams, NSAppleScript, ApplicationServices, AppKit.

**Spec:** `docs/superpowers/specs/2026-08-23-browser-tabs-design.md`

**Branch:** `feat/browser-tabs` (stacked on `feat/workspace-runner` from PR #2)

---

## Preflight checks (environment verified)

These are facts I actually confirmed.

**1. Both Safari and Chrome can read tabs through AppleScript.** On this machine, Apple Events permission is already granted, so I could not reproduce the permission denial (-1743) path myself. The code handles that path, but verification is replaced by code review.

**2. A Safari window made with `make new document` does not come to the front.** This is the most important trap in this task. This is what I actually observed.

```
after make new document with properties {URL:"https://example.com/a"}
  front window        → the user's existing window (favorites://)
  newly created window → index 2
```

If you trust `front window` and add tabs, **the tabs go into the user's window.** That actually happened during verification. After creating a window, you must always find it again by its first tab URL.

**3. Identifying the window by its first tab URL works.** Even in the situation above, iterating with `URL of tab 1 of w` found the new window exactly.

**4. Safari's start page URL is `favorites://`.** The user's default window has this value. It will never collide with our URLs.

**5. Vocabulary differences**

| Action | Safari | Chrome |
|---|---|---|
| Tab list of a window | `tabs of w` | `tabs of w` |
| Tab URL | `URL of tab 1 of w` | `URL of tab 1 of w` |
| New window + first URL | `make new document with properties {URL:…}` | `make new window`, then set the first tab URL |
| Add a tab | `make new tab at end of tabs of w with properties {URL:…}` | same |

**6. The user is working in Chrome.** Integration verification uses Safari only. The Chrome path is covered only by unit tests (the generated script string).

---

## File structure

| File | Responsibility |
|---|---|
| `Sources/RestageKit/URLNormalizer.swift` | URL normalization (pure) |
| `Sources/RestageKit/WorkspaceConfig.swift` | (modify) add `window` and `slot` to `BrowserItem` |
| `Sources/RestageKit/ScreenPlan.swift` | (modify) add `PlannedItem` and `TabPlan`, remove `UnsupportedItem` |
| `Sources/RestageKit/WorkspaceResolver.swift` | (modify) resolve browser items into `TabPlan` |
| `Sources/RestageKitDarwin/AppleScriptRunner.swift` | Run `NSAppleScript` and detect permission errors |
| `Sources/RestageKitDarwin/BrowserDialect.swift` | Generate per-browser AppleScript |
| `Sources/RestageKitDarwin/TabController.swift` | Identify the window, query tabs, add tabs |
| `Sources/RestageKitDarwin/WorkspaceRunner.swift` | (modify) handle browser items |

---

## Task 1: URLNormalizer

**Files:** create `Sources/RestageKit/URLNormalizer.swift`, `Tests/RestageKitTests/URLNormalizerTests.swift`.

- [ ] **Step 1: Write the failing tests**

```swift
import Testing
@testable import RestageKit

@Test func addsHTTPSWhenSchemeMissing() {
    #expect(URLNormalizer.normalize("example.com") == "https://example.com")
    #expect(URLNormalizer.normalize("example.com/path") == "https://example.com/path")
}

@Test func keepsExistingScheme() {
    #expect(URLNormalizer.normalize("http://example.com") == "http://example.com")
    #expect(URLNormalizer.normalize("https://example.com") == "https://example.com")
}

@Test func stripsTrailingSlash() {
    #expect(URLNormalizer.normalize("https://example.com/") == "https://example.com")
    #expect(URLNormalizer.normalize("https://example.com/path/") == "https://example.com/path")
}

@Test func lowercasesHostOnly() {
    #expect(URLNormalizer.normalize("https://Example.COM/Path") == "https://example.com/Path")
}

@Test func preservesQueryAndFragment() {
    #expect(URLNormalizer.normalize("https://example.com/a?x=1") == "https://example.com/a?x=1")
    #expect(URLNormalizer.normalize("https://example.com/a#top") == "https://example.com/a#top")
}

@Test func trailingSlashOnRootWithQueryIsKept() {
    #expect(URLNormalizer.normalize("https://example.com/?x=1") == "https://example.com/?x=1")
}

@Test func nonHTTPSchemesPassThrough() {
    #expect(URLNormalizer.normalize("favorites://") == "favorites://")
    #expect(URLNormalizer.normalize("file:///tmp/a.html") == "file:///tmp/a.html")
}

@Test func equalityIgnoresIncidentalDifferences() {
    #expect(URLNormalizer.normalize("Example.com/") == URLNormalizer.normalize("https://example.com"))
}
```

- [ ] **Step 2: Confirm the tests fail**

Run: `swift test --filter URLNormalizerTests`
Expected: `cannot find 'URLNormalizer' in scope`

- [ ] **Step 3: Implement**

```swift
import Foundation

/// Puts the URLs a browser returns and the URLs written in the config into a comparable form.
///
/// A browser returns `https://example.com` as `https://example.com/`,
/// and the config may say just `example.com` with no scheme. Without absorbing these differences,
/// a tab that is already open is treated as missing and opened again every time.
public enum URLNormalizer {
    private static let defaultScheme = "https://"

    public static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let withScheme = hasScheme(trimmed) ? trimmed : defaultScheme + trimmed

        guard var components = URLComponents(string: withScheme) else { return withScheme }
        components.host = components.host?.lowercased()

        if components.path.hasSuffix("/"), components.path.count > 1 {
            components.path = String(components.path.dropLast())
        } else if components.path == "/", components.query == nil, components.fragment == nil {
            components.path = ""
        }

        return components.string ?? withScheme
    }

    private static func hasScheme(_ text: String) -> Bool {
        guard let range = text.range(of: "://") else { return false }
        let scheme = text[text.startIndex..<range.lowerBound]
        return !scheme.isEmpty && scheme.allSatisfy { $0.isLetter || $0.isNumber || $0 == "+" || $0 == "-" || $0 == "." }
    }
}
```

- [ ] **Step 4: Confirm the tests pass**

Run: `swift test --filter URLNormalizerTests`
Expected: 8 PASS

If an expected value does not match, fix the implementation, not the expected value. `trailingSlashOnRootWithQueryIsKept` is the tricky one, so check it first.

- [ ] **Step 5: Commit**

```bash
git add Sources/RestageKit/URLNormalizer.swift Tests/RestageKitTests/URLNormalizerTests.swift
git commit -m "feat: add URL normalization"
```

---

## Task 2: Extend the schema and resolver

Browser items are no longer "unsupported", so remove `UnsupportedItem` and merge `ScreenPlan`'s arrays into one to keep item order.

In step 3, collecting execution failures separately made the report break declaration order. Splitting into two arrays would bring back the same problem, so keep a single one from the start.

**Files:** modify `Sources/RestageKit/WorkspaceConfig.swift`, `Sources/RestageKit/ScreenPlan.swift`, `Sources/RestageKit/WorkspaceResolver.swift`; modify `Tests/RestageKitTests/WorkspaceResolverTests.swift`.

- [ ] **Step 1: Extend the schema**

In `WorkspaceConfig.swift`, replace `BrowserItem` and add `BrowserWindowMode`.

```swift
public enum BrowserWindowMode: String, Decodable, Sendable {
    /// A window dedicated to the workspace. Finds the window whose first tab is the config's first URL.
    case separate
    /// Borrows the user's window. Adds only the tabs missing from the frontmost window.
    case shared
}

public struct BrowserItem: Sendable, Equatable {
    public let app: AppID
    public let window: BrowserWindowMode
    /// If absent, the window size and position are left alone.
    public let slot: Slot?
    public let tabs: [String]
}
```

Replace the browser branch in `ItemConfig`'s `init(from:)`.

```swift
        case "browser":
            let tabs = try container.decodeIfPresent([String].self, forKey: .tabs) ?? []
            let window = try container.decodeIfPresent(
                BrowserWindowMode.self, forKey: .window) ?? .separate
            let slot = try container.decodeIfPresent(Slot.self, forKey: .slot)
            self = .browser(BrowserItem(app: app, window: window, slot: slot, tabs: tabs))
```

Add `window` to `Keys`.

```swift
    private enum Keys: String, CodingKey {
        case type, app, slot, tabs, window
    }
```

- [ ] **Step 2: Replace ScreenPlan**

In `ScreenPlan.swift`, delete `UnsupportedItem` and add the following.

```swift
/// The resolved form of a browser item. tabs are normalized.
public struct TabPlan: Sendable, Equatable {
    public let app: AppID
    public let window: BrowserWindowMode
    public let slot: Slot?
    /// Has a value only when slot is present.
    public let target: CGRect?
    public let tabs: [String]

    public init(app: AppID, window: BrowserWindowMode, slot: Slot?, target: CGRect?, tabs: [String]) {
        self.app = app
        self.window = window
        self.slot = slot
        self.target = target
        self.tabs = tabs
    }
}

/// One item on a screen. Keeps the config array order as is.
public enum PlannedItem: Sendable, Equatable {
    case place(Placement)
    case tabs(TabPlan)

    public var app: AppID {
        switch self {
        case .place(let placement): return placement.app
        case .tabs(let plan): return plan.app
        }
    }
}
```

Replace `ScreenPlan`.

```swift
public struct ScreenPlan: Sendable {
    public let id: String
    public let display: DisplayInfo
    public let mode: ScreenMode
    public let anchor: AppID?
    public let items: [PlannedItem]
}
```

- [ ] **Step 3: Replace the resolver**

Replace `plan(for:on:)` in `WorkspaceResolver.swift`.

```swift
    private static func plan(for screen: ScreenConfig, on display: DisplayInfo) -> ScreenPlan {
        let items = screen.items.map { item -> PlannedItem in
            switch item {
            case .app(let app):
                let target = SlotGeometry.frame(
                    for: app.slot, in: display.visibleFrame, primaryMaxY: display.primaryMaxY)
                return .place(Placement(app: app.app, slot: app.slot, target: target))
            case .browser(let browser):
                let target = browser.slot.map {
                    SlotGeometry.frame(
                        for: $0, in: display.visibleFrame, primaryMaxY: display.primaryMaxY)
                }
                return .tabs(TabPlan(
                    app: browser.app, window: browser.window, slot: browser.slot,
                    target: target, tabs: browser.tabs.map(URLNormalizer.normalize)))
            }
        }

        return ScreenPlan(
            id: screen.id, display: display, mode: screen.mode,
            anchor: screen.anchor, items: items)
    }
```

- [ ] **Step 4: Update the existing tests**

In `WorkspaceResolverTests.swift`, replace `browserItemsBecomeUnsupported` with the following.

```swift
@Test func browserItemsBecomeTabPlans() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: web
        items:
          - {type: app, app: safari, slot: left-half}
          - type: browser
            app: chrome
            tabs: [example.com/a, https://example.com/b/]
    """, singleDisplay)
    #expect(result.screens[0].items.count == 2)
    guard case .tabs(let plan) = result.screens[0].items[1] else {
        Issue.record("not a tabs item")
        return
    }
    #expect(plan.app == AppID("chrome"))
    #expect(plan.window == .separate)
    #expect(plan.slot == nil)
    #expect(plan.target == nil)
    #expect(plan.tabs == ["https://example.com/a", "https://example.com/b"])
}

@Test func browserSlotProducesTarget() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: web
        items:
          - type: browser
            app: safari
            window: shared
            slot: right-half
            tabs: [https://example.com]
    """, singleDisplay)
    guard case .tabs(let plan) = result.screens[0].items[0] else {
        Issue.record("not a tabs item")
        return
    }
    #expect(plan.window == .shared)
    #expect(plan.slot == .rightHalf)
    #expect(plan.target
        == SlotGeometry.frame(for: .rightHalf, in: builtin.visibleFrame, primaryMaxY: 1117))
}
```

Adjust the assertion in `preservesItemOrder` to the new structure.

```swift
    #expect(result.screens[0].items.map(\.app.rawValue) == ["safari", "iterm", "notion"])
```

Fix tests that use `placements[0]`, such as `resolvesBuiltinToPrimary`, `resolvesExternalOne`, and `externalTargetHasNegativeAXY`, by adding the following helper at the top of the file.

```swift
private func firstPlacement(_ screen: ScreenPlan) -> Placement? {
    for item in screen.items {
        if case .place(let placement) = item { return placement }
    }
    return nil
}
```

Then change `result.screens[0].placements[0].target` to `firstPlacement(result.screens[0])!.target`.

- [ ] **Step 5: Update WorkspaceRunner**

`ScreenPlan.placements` and `.unsupported` are gone, so replace `runScreen`. Browser item handling is filled in at Task 6, and for now it is left as `skipped`.

```swift
    private func runScreen(_ screen: ScreenPlan) async -> [ItemOutcome] {
        var handles: [AppID: ProcessHandle] = [:]
        var launchFailures: [AppID: String] = [:]
        var outcomes: [ItemOutcome] = []

        for item in screen.items {
            guard handles[item.app] == nil, launchFailures[item.app] == nil else { continue }
            do {
                handles[item.app] = try await engine.launch(item.app)
            } catch {
                launchFailures[item.app] = String(describing: error)
            }
        }

        for item in screen.items {
            if let reason = launchFailures[item.app] {
                outcomes.append(ItemOutcome(
                    screenID: screen.id, app: item.app, status: .failed, detail: reason))
                continue
            }
            guard let handle = handles[item.app] else { continue }

            switch item {
            case .place(let placement):
                outcomes.append(await apply(placement, handle: handle, screen: screen))
            case .tabs(let plan):
                outcomes.append(ItemOutcome(
                    screenID: screen.id, app: plan.app, status: .skipped,
                    detail: "Browser tab control is not implemented yet"))
            }
        }

        if let anchor = screen.anchor, let handle = handles[anchor] {
            AXWindow.setApplicationFrontmost(pid: handle.pid)
        }

        return outcomes
    }
```

- [ ] **Step 6: Build and test**

Run: `swift build` — 0 warnings
Run: `swift test` — the existing 50, plus 8 from Task 1 and 1 from this task, makes 59 PASS

- [ ] **Step 7: Commit**

```bash
git add Sources/RestageKit Sources/RestageKitDarwin/WorkspaceRunner.swift Tests/RestageKitTests
git commit -m "feat: extend browser item schema and unify item order"
```

---

## Task 3: BrowserDialect

**Files:** create `Sources/RestageKitDarwin/BrowserDialect.swift`, `Tests/RestageKitDarwinTests/BrowserDialectTests.swift`.

- [ ] **Step 1: Write the failing tests**

```swift
import Testing
import RestageKit
@testable import RestageKitDarwin

@Test func recognizesSupportedBrowsers() {
    #expect(BrowserDialect.forApp(AppID("safari")) != nil)
    #expect(BrowserDialect.forApp(AppID("chrome")) != nil)
    #expect(BrowserDialect.forApp(AppID("notion")) == nil)
}

@Test func readTabsScriptNamesTheApplication() {
    let safari = BrowserDialect.forApp(AppID("safari"))!
    #expect(safari.readWindowsScript().contains(#"tell application "Safari""#))
    let chrome = BrowserDialect.forApp(AppID("chrome"))!
    #expect(chrome.readWindowsScript().contains(#"tell application "Google Chrome""#))
}

@Test func newWindowScriptDiffersByBrowser() {
    let safari = BrowserDialect.forApp(AppID("safari"))!
    #expect(safari.newWindowScript(url: "https://example.com").contains("make new document"))
    let chrome = BrowserDialect.forApp(AppID("chrome"))!
    #expect(chrome.newWindowScript(url: "https://example.com").contains("make new window"))
}

@Test func addTabScriptCarriesWindowIDAndURL() {
    let safari = BrowserDialect.forApp(AppID("safari"))!
    let script = safari.addTabScript(windowID: 42, url: "https://example.com/x")
    #expect(script.contains("42"))
    #expect(script.contains("https://example.com/x"))
}

@Test func escapesQuotesInURL() {
    let safari = BrowserDialect.forApp(AppID("safari"))!
    let script = safari.addTabScript(windowID: 1, url: #"https://example.com/"q""#)
    #expect(script.contains(#"https://example.com/\"q\""#))
}

- [ ] **Step 2: Confirm the tests fail**

Run: `swift test --filter BrowserDialectTests`
Expected: `cannot find 'BrowserDialect' in scope`

- [ ] **Step 3: Implement**

```swift
import Foundation
import RestageKit

/// Confines per-browser AppleScript vocabulary differences to this file.
/// To support a new browser, add an entry here.
struct BrowserDialect {
    let applicationName: String
    private let makesWindowWithURL: Bool

    private static let dialects: [String: BrowserDialect] = [
        "safari": BrowserDialect(applicationName: "Safari", makesWindowWithURL: true),
        "chrome": BrowserDialect(applicationName: "Google Chrome", makesWindowWithURL: false),
    ]

    static func forApp(_ app: AppID) -> BrowserDialect? {
        dialects[app.rawValue.lowercased()]
    }

    /// A script that returns the window id and each window's tab URLs, one window per line.
    /// Output format: `<windowID>\t<url>\t<url>...`, one window per line.
    func readWindowsScript() -> String {
        """
        tell application "\(applicationName)"
          set out to ""
          repeat with w in windows
            try
              set out to out & (id of w)
              repeat with t in tabs of w
                set out to out & tab & (URL of t)
              end repeat
              set out to out & linefeed
            end try
          end repeat
          return out
        end tell
        """
    }

    /// Creates a new window and opens the first URL.
    ///
    /// In Safari, `make new document` takes a URL. In Chrome, you create the window and then
    /// set the URL of the first tab. Either way there is no guarantee the new window comes to the front,
    /// so the caller must find the window again by its first tab URL.
    func newWindowScript(url: String) -> String {
        if makesWindowWithURL {
            return """
            tell application "\(applicationName)"
              make new document with properties {URL:"\(escape(url))"}
            end tell
            """
        }
        return """
        tell application "\(applicationName)"
          set w to make new window
          set URL of active tab of w to "\(escape(url))"
        end tell
        """
    }

    func addTabScript(windowID: Int, url: String) -> String {
        """
        tell application "\(applicationName)"
          repeat with w in windows
            if (id of w) is \(windowID) then
              make new tab at end of tabs of w with properties {URL:"\(escape(url))"}
              exit repeat
            end if
          end repeat
        end tell
        """
    }

    func frontWindowIDScript() -> String {
        """
        tell application "\(applicationName)"
          if (count of windows) is 0 then return ""
          return (id of window 1) as string
        end tell
        """
    }

    private func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
```

- [ ] **Step 4: Confirm the tests pass**

Run: `swift test --filter BrowserDialectTests`
Expected: 5 PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/RestageKitDarwin/BrowserDialect.swift Tests/RestageKitDarwinTests/BrowserDialectTests.swift
git commit -m "feat: add per-browser AppleScript dialects"
```

---

## Task 4: AppleScriptRunner

**Files:** create `Sources/RestageKitDarwin/AppleScriptRunner.swift`.

- [ ] **Step 1: Implement**

```swift
import Foundation

enum AppleScriptError: Error, CustomStringConvertible {
    case permissionDenied(applicationName: String)
    case compilationFailed(String)
    case executionFailed(code: Int, message: String)

    var description: String {
        switch self {
        case .permissionDenied(let name):
            return """
                No automation permission for \(name). In System Settings > Privacy & Security > \
                Automation, allow restage to control \(name)
                """
        case .compilationFailed(let message):
            return "AppleScript compilation failed: \(message)"
        case .executionFailed(let code, let message):
            return "AppleScript execution failed (\(code)): \(message)"
        }
    }
}

@MainActor
enum AppleScriptRunner {
    /// Apple Events permission denied. Comes when the user denied the popup or turned it off in settings.
    private static let permissionDeniedCode = -1743

    static func run(_ source: String, applicationName: String) throws -> String {
        guard let script = NSAppleScript(source: source) else {
            throw AppleScriptError.compilationFailed(source)
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)

        if let error {
            let code = error[NSAppleScript.errorNumber] as? Int ?? 0
            let message = error[NSAppleScript.errorMessage] as? String ?? "Unknown error"
            if code == permissionDeniedCode {
                throw AppleScriptError.permissionDenied(applicationName: applicationName)
            }
            throw AppleScriptError.executionFailed(code: code, message: message)
        }
        return result.stringValue ?? ""
    }
}
```

- [ ] **Step 2: Build**

Run: `swift build` — 0 warnings

If a warning says `NSAppleScript` is not `@MainActor`, it cannot be ignored, since `AppleScriptRunner` already has it. Report the actual warning text and stop.

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/AppleScriptRunner.swift
git commit -m "feat: add AppleScript execution and permission error detection"
```

---

## Task 5: TabController

**Files:** create `Sources/RestageKitDarwin/TabController.swift`.

- [ ] **Step 1: Implement**

```swift
import Foundation
import RestageKit

struct BrowserWindow {
    let id: Int
    let tabURLs: [String]
}

/// Finds the target window and adds only the missing tabs. Closes nothing.
@MainActor
enum TabController {
    /// How long to wait for a new window to appear in the list after creating it.
    static let windowAppearTimeout: Duration = .seconds(5)

    struct Result {
        let openedCount: Int
        let windowID: Int
    }

    static func apply(_ plan: TabPlan, dialect: BrowserDialect) async throws -> Result {
        guard let first = plan.tabs.first else {
            throw AppleScriptError.executionFailed(code: 0, message: "No tabs are given")
        }

        let windowID: Int
        switch plan.window {
        case .separate:
            windowID = try await resolveDedicatedWindow(firstURL: first, dialect: dialect)
        case .shared:
            windowID = try resolveFrontWindow(firstURL: first, dialect: dialect)
        }

        let existing = Set(try windows(dialect: dialect)
            .first { $0.id == windowID }?
            .tabURLs.map(URLNormalizer.normalize) ?? [])

        var opened = 0
        for url in plan.tabs where !existing.contains(url) {
            _ = try AppleScriptRunner.run(
                dialect.addTabScript(windowID: windowID, url: url),
                applicationName: dialect.applicationName)
            opened += 1
        }
        return Result(openedCount: opened, windowID: windowID)
    }

    /// Finds the window whose first tab is the config's first URL. Creates one if there is none.
    ///
    /// There is no guarantee that a newly created window comes to the front. I confirmed this in Safari.
    /// So even after creating it, find it again by the first tab URL, not by `front window`.
    private static func resolveDedicatedWindow(
        firstURL: String, dialect: BrowserDialect
    ) async throws -> Int {
        if let found = try findWindow(firstURL: firstURL, dialect: dialect) { return found }

        _ = try AppleScriptRunner.run(
            dialect.newWindowScript(url: firstURL),
            applicationName: dialect.applicationName)

        let appeared = await Polling.poll(timeout: windowAppearTimeout) {
            (try? findWindow(firstURL: firstURL, dialect: dialect)) ?? nil
        }
        guard let appeared else {
            throw AppleScriptError.executionFailed(
                code: 0, message: "The new window did not appear")
        }
        return appeared
    }

    private static func resolveFrontWindow(
        firstURL: String, dialect: BrowserDialect
    ) throws -> Int {
        let raw = try AppleScriptRunner.run(
            dialect.frontWindowIDScript(), applicationName: dialect.applicationName)
        if let id = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)) { return id }

        _ = try AppleScriptRunner.run(
            dialect.newWindowScript(url: firstURL),
            applicationName: dialect.applicationName)
        let retry = try AppleScriptRunner.run(
            dialect.frontWindowIDScript(), applicationName: dialect.applicationName)
        guard let id = Int(retry.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw AppleScriptError.executionFailed(code: 0, message: "Cannot find a window")
        }
        return id
    }

    private static func findWindow(firstURL: String, dialect: BrowserDialect) throws -> Int? {
        try windows(dialect: dialect).first {
            guard let first = $0.tabURLs.first else { return false }
            return URLNormalizer.normalize(first) == firstURL
        }?.id
    }

    private static func windows(dialect: BrowserDialect) throws -> [BrowserWindow] {
        let raw = try AppleScriptRunner.run(
            dialect.readWindowsScript(), applicationName: dialect.applicationName)
        return raw.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard let id = Int(fields.first ?? "") else { return nil }
            return BrowserWindow(id: id, tabURLs: fields.dropFirst().map(String.init))
        }
    }
}
```

- [ ] **Step 2: Build**

Run: `swift build` — 0 warnings

The closure of `Polling.poll` swallows throws (`(try? ...) ?? nil`) so that a transient error during polling does not fail the whole thing.

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/TabController.swift
git commit -m "feat: add browser window identification and tab adding"
```

---

## Task 6: Wire up WorkspaceRunner

**Files:** modify `Sources/RestageKitDarwin/WorkspaceRunner.swift`.

- [ ] **Step 1: Replace the browser branch**

Fill in the spot left as `skipped` in Task 2.

```swift
            case .tabs(let plan):
                outcomes.append(await applyTabs(plan, handle: handle, screen: screen))
```

Then add the following methods.

```swift
    private func applyTabs(
        _ plan: TabPlan, handle: ProcessHandle, screen: ScreenPlan
    ) async -> ItemOutcome {
        guard let dialect = BrowserDialect.forApp(plan.app) else {
            return ItemOutcome(
                screenID: screen.id, app: plan.app, status: .skipped,
                detail: "Unsupported browser. Supported: safari, chrome")
        }

        do {
            _ = try await engine.waitForWindow(handle, timeout: Self.windowTimeout)
        } catch {
            let status: OutcomeStatus = CurrentState.windowCount(pid: handle.pid) > 0
                ? .unreachable : .failed
            return ItemOutcome(
                screenID: screen.id, app: plan.app, status: status,
                detail: String(describing: error))
        }

        let result: TabController.Result
        do {
            result = try await TabController.apply(plan, dialect: dialect)
        } catch {
            return ItemOutcome(
                screenID: screen.id, app: plan.app, status: .failed,
                detail: String(describing: error))
        }

        guard let target = plan.target else {
            return tabOutcome(result, plan: plan, screen: screen)
        }
        return await placeBrowserWindow(target, plan: plan, handle: handle,
                                        screen: screen, tabs: result)
    }

    /// Places the window that the tab work was done on.
    ///
    /// There is no way to directly map the window identified through AppleScript to an AX window, so
    /// bring that window to the front and use the first of the AX window list. The AX list is in most-recently-active order.
    private func placeBrowserWindow(
        _ target: CGRect, plan: TabPlan, handle: ProcessHandle,
        screen: ScreenPlan, tabs: TabController.Result
    ) async -> ItemOutcome {
        AXWindow.setApplicationFrontmost(pid: handle.pid)
        guard let window = try? await engine.waitForWindow(handle, timeout: Self.windowTimeout),
              let slot = plan.slot else {
            return tabOutcome(tabs, plan: plan, screen: screen)
        }
        let result = await engine.place(window, slot: slot, display: screen.display)
        let placed = outcome(
            from: result,
            placement: Placement(app: plan.app, slot: slot, target: target),
            screen: screen)
        guard tabs.openedCount > 0 else { return placed }
        return ItemOutcome(
            screenID: placed.screenID, app: placed.app, status: placed.status,
            expected: placed.expected, actual: placed.actual,
            detail: "\(tabs.openedCount) tabs added. \(placed.detail)")
    }

    private func tabOutcome(
        _ result: TabController.Result, plan: TabPlan, screen: ScreenPlan
    ) -> ItemOutcome {
        guard result.openedCount > 0 else {
            return ItemOutcome(
                screenID: screen.id, app: plan.app, status: .alreadySatisfied,
                detail: "All \(plan.tabs.count) tabs already open")
        }
        return ItemOutcome(
            screenID: screen.id, app: plan.app, status: .placed,
            detail: "\(result.openedCount) tabs added")
    }
```

- [ ] **Step 2: Build and test**

Run: `swift build` — 0 warnings
Run: `swift test` — 64 PASS

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/WorkspaceRunner.swift
git commit -m "feat: wire browser tab handling into the workspace loop"
```

---

## Task 7: Integration verification

**Use Safari only. The user is working in Chrome and has YouTube open. Do not run against Chrome for any reason.**

**Files:** create `examples/research.yaml`, `docs/superpowers/plans/2026-08-23-browser-tabs-results.md`.

- [ ] **Step 1: Prepare the environment**

```bash
osascript -e 'tell application "Rectangle" to quit' 2>/dev/null || true
caffeinate -d -i -t 1800 &
```

- [ ] **Step 2: Write the config and run the first time**

`examples/research.yaml`:

```yaml
workspace: research
screens:
  - id: web
    display: builtin
    mode: desktop
    items:
      - type: browser
        app: safari
        window: separate
        slot: right-half
        tabs:
          - https://example.com/
          - https://example.org/
```

Run: `.build/debug/restage open examples/research.yaml`

Expected: a new window opens in Safari with the two tabs in order, and that window is placed on the right half. The result is `placed` and the note includes "2 tabs added".

**The user's existing Safari window (start page) must remain.** After running, check the Safari window list.

```bash
osascript -e 'tell application "Safari" to get (count of windows)'
```

- [ ] **Step 3: Confirm idempotency**

Run: `.build/debug/restage open examples/research.yaml`

Expected: `alreadySatisfied`, with the note "All 2 tabs already open". No window is added.

If a window is added, window identification failed. Check whether the first tab URL changed through a redirect.

- [ ] **Step 4: Confirm user tabs are preserved**

Manually add a tab to the dedicated window, then run again.

```bash
osascript <<'OSA'
tell application "Safari"
  repeat with w in windows
    if (URL of tab 1 of w) starts with "https://example.com" then
      make new tab at end of tabs of w with properties {URL:"https://example.net"}
      exit repeat
    end if
  end repeat
end tell
OSA
.build/debug/restage open examples/research.yaml
```

Expected: `alreadySatisfied`, and the manually added `example.net` tab is still there. This confirms the non-destructive principle.

- [ ] **Step 5: Confirm tab addition**

Add one more URL to the config and run.

```bash
cat > /tmp/restage-research2.yaml <<'YAML'
workspace: research
screens:
  - id: web
    display: builtin
    mode: desktop
    items:
      - type: browser
        app: safari
        window: separate
        slot: right-half
        tabs:
          - https://example.com/
          - https://example.org/
          - https://example.edu/
YAML
.build/debug/restage open /tmp/restage-research2.yaml
```

Expected: `placed`, with the note "1 tab added". Only the new URL opens and existing tabs stay.

- [ ] **Step 6: Confirm an unsupported browser**

```bash
cat > /tmp/restage-badbrowser.yaml <<'YAML'
workspace: bad
screens:
  - id: web
    display: builtin
    items:
      - type: browser
        app: notion
        tabs: [https://example.com]
YAML
.build/debug/restage open /tmp/restage-badbrowser.yaml
```

Expected: `skipped`, with the reason "Unsupported browser. Supported: safari, chrome".

- [ ] **Step 7: Record the results and commit**

In `docs/superpowers/plans/2026-08-23-browser-tabs-results.md`, write the actual output of each step, the values adjusted and why, and any newly found constraints.

```bash
git add examples docs
git commit -m "docs: record browser tab control integration verification results"
```

---

## State after completion

- URLs declared in the config open as browser tabs.
- Repeated runs add no windows and no duplicate tabs.
- Tabs the user opened separately stay.
- A browser window can also be placed by slot.

## Handed to follow-up cycles

- Workspace name registry and `ws open <name>`, `ws list` (step 5)
- Menu bar UI (step 6), hotkeys (step 7)
- Space targeting. Optional yabai dependency.
