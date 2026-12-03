# Close Open Windows Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the user pick open windows from a list with a bottom-left panel button and close them. An app whose windows are all selected quits.

**Architecture:** Enumerate windows with CGWindowList (Task 9 replaced the Accessibility enumeration), and at close time look the Accessibility element up again by window number and press it. The pure classification and label logic lives in `RestageKit` (platform independent, tested). AX calls and app quitting live in `RestageKitDarwin`. The dialog and the panel button live in the `restage` executable target. When all windows of an app are selected, the app is asked to quit normally instead of closing its windows one by one.

**Tech Stack:** Swift 6, SwiftUI, AppKit, ApplicationServices(AXUIElement), swift-testing(`import Testing`, `@Test`, `#expect`)

Design doc: [docs/superpowers/specs/2026-08-31-close-running-programs-design.md](../specs/2026-08-31-close-running-programs-design.md)

---

## File layout

**New files**

| Path | Responsibility |
| --- | --- |
| `Sources/RestageKit/CloseSelection.swift` | Pure logic. Window list → row labels, selection → app quit / window close classification |
| `Tests/RestageKitTests/CloseSelectionTests.swift` | Tests for the logic above |
| `Sources/RestageKitDarwin/OpenWindows.swift` | Enumerates open windows with CGWindowList (Task 9). The `OpenWindow` value type |
| `Sources/RestageKitDarwin/WindowCloser.swift` | Executes the classification and reports what remains |
| `Sources/restage/CloseWindowsView.swift` | Checkbox list view and view model |
| `Sources/restage/CloseWindowsDialog.swift` | Dialog assembly, result alert |

**Changed files**

| Path | Change |
| --- | --- |
| `Sources/RestageKitDarwin/AXAttributes.swift` | `closeButton` constant |
| `Sources/RestageKitDarwin/AXWindow.swift` | `pressCloseButton()` |
| `Sources/restage/WorkspaceIcons.swift` | Look up an icon by bundleID |
| `Sources/restage/WorkspacePanel.swift` | Left/right layout for the bottom row, entry button |
| `Sources/RestageKit/Resources/en.lproj/Localizable.strings` | Strings |
| `Sources/RestageKit/Resources/ko.lproj/Localizable.strings` | Strings |

**Testing policy**

This repository unit-tests only pure functions and verifies AX and AppKit bridges by hand (the only things in `Tests/RestageKitDarwinTests` are pure helpers such as `WindowCensus` and `BrowserDialect`). This plan follows the same policy. Only Task 1 goes through TDD. Tasks 2 to 7 are checked by compiling, then by the manual checklist in Task 8.

---

## Task 1: CloseSelection — pure classification and label logic

**Files:**
- Create: `Sources/RestageKit/CloseSelection.swift`
- Test: `Tests/RestageKitTests/CloseSelectionTests.swift`

- [x] **Step 1: Write the failing tests**

Create `Tests/RestageKitTests/CloseSelectionTests.swift`.

```swift
import Testing
@testable import RestageKit

private func windows(_ triples: [(String, String, String)]) -> [CloseSelection.Candidate] {
    triples.map { CloseSelection.Candidate(app: $0.0, bundleID: $0.1, title: $0.2) }
}

private let cursorTwo = windows([
    ("Cursor", "com.todesktop.230313mzl4w4u92", "main.swift — restage"),
    ("Cursor", "com.todesktop.230313mzl4w4u92", "index.ts — internkim"),
])

@Test func closeRowLabelIsAppNameWhenAppHasOneWindow() {
    let rows = CloseSelection.rows(for: windows([("Safari", "com.apple.Safari", "시작 페이지")]))
    #expect(rows.map(\.label) == ["Safari"])
    #expect(rows.map(\.index) == [0])
    #expect(rows.map(\.startsApp) == [true])
}

@Test func closeRowLabelUsesTitleWhenWindowsAreDistinct() {
    let rows = CloseSelection.rows(for: cursorTwo)
    #expect(rows.map(\.label) == ["Cursor · restage", "Cursor · internkim"])
    #expect(rows.map(\.startsApp) == [true, false])
}

@Test func closeRowLabelFallsBackToOrdinalWhenTitlesCollide() {
    let rows = CloseSelection.rows(for: windows([
        ("Claude", "com.anthropic.claudefordesktop", ""),
        ("Claude", "com.anthropic.claudefordesktop", ""),
        ("Claude", "com.anthropic.claudefordesktop", "Claude"),
    ]))
    #expect(rows.map(\.label) == ["Claude 1", "Claude 2", "Claude · Claude"])
}

@Test func closeRowLabelShortensLongTitles() {
    let long = String(repeating: "가", count: 40)
    let rows = CloseSelection.rows(for: windows([
        ("Notion", "notion.id", long),
        ("Notion", "notion.id", "회의록"),
    ]))
    #expect(rows[0].label == "Notion · " + String(repeating: "가", count: 24) + "…")
    #expect(rows[1].label == "Notion · 회의록")
}

@Test func closeRowsGroupWindowsOfTheSameApp() {
    let rows = CloseSelection.rows(for: windows([
        ("Cursor", "cursor.id", "a — one"),
        ("Safari", "com.apple.Safari", "시작 페이지"),
        ("Cursor", "cursor.id", "b — two"),
    ]))
    #expect(rows.map(\.index) == [0, 2, 1])
    #expect(rows.map(\.startsApp) == [true, false, true])
    #expect(rows.map(\.bundleID) == ["cursor.id", "cursor.id", "com.apple.Safari"])
}

@Test func closePlanQuitsAppWhenEveryWindowIsSelected() {
    let plan = CloseSelection.plan(selected: [0, 1], among: cursorTwo)
    #expect(plan.quitting == ["com.todesktop.230313mzl4w4u92"])
    #expect(plan.closing.isEmpty)
}

@Test func closePlanClosesWindowsWhenOnlySomeAreSelected() {
    let plan = CloseSelection.plan(selected: [1], among: cursorTwo)
    #expect(plan.quitting.isEmpty)
    #expect(plan.closing == [1])
}

@Test func closePlanNeverQuitsFinder() {
    let plan = CloseSelection.plan(selected: [0, 1], among: windows([
        ("Finder", "com.apple.finder", "다운로드"),
        ("Finder", "com.apple.finder", "문서"),
    ]))
    #expect(plan.quitting.isEmpty)
    #expect(plan.closing == [0, 1])
}

@Test func closePlanIsEmptyWhenNothingIsSelected() {
    let plan = CloseSelection.plan(selected: [], among: cursorTwo)
    #expect(plan.quitting.isEmpty)
    #expect(plan.closing.isEmpty)
}

@Test func closePlanMixesQuittingAndClosing() {
    let plan = CloseSelection.plan(selected: [0, 1, 2], among: windows([
        ("Safari", "com.apple.Safari", "시작 페이지"),
        ("Cursor", "cursor.id", "a — one"),
        ("Cursor", "cursor.id", "b — two"),
        ("Cursor", "cursor.id", "c — three"),
    ]))
    #expect(plan.quitting == ["com.apple.Safari"])
    #expect(plan.closing == [1, 2])
}

@Test func closePlanSortsClosingIndicesAcrossInterleavedApps() {
    let plan = CloseSelection.plan(selected: [1, 2], among: windows([
        ("Safari", "com.apple.Safari", "시작 페이지"),
        ("Cursor", "cursor.id", "a — one"),
        ("Safari", "com.apple.Safari", "다른 페이지"),
        ("Cursor", "cursor.id", "b — two"),
    ]))
    #expect(plan.quitting.isEmpty)
    #expect(plan.closing == [1, 2])
}

@Test func closeRowLabelIsAppNameWhenOnlyOneWindowIsUnnamed() {
    let rows = CloseSelection.rows(for: windows([
        ("Cursor", "cursor.id", ""),
        ("Cursor", "cursor.id", "a — one"),
    ]))
    #expect(rows.map(\.label) == ["Cursor", "Cursor · one"])
}
```

- [x] **Step 2: Confirm the failure**

Run: `swift test --filter CloseSelection`
Expected: compile failure. `cannot find 'CloseSelection' in scope`

- [x] **Step 3: Implement CloseSelection**

Create `Sources/RestageKit/CloseSelection.swift`.

```swift
public enum CloseSelection {
    public static let finderBundleID = "com.apple.finder"

    private static let titleLimit = 24

    public struct Candidate: Sendable, Equatable {
        public let app: String
        public let bundleID: String
        public let title: String

        public init(app: String, bundleID: String, title: String) {
            self.app = app
            self.bundleID = bundleID
            self.title = title
        }
    }

    public struct Row: Sendable, Equatable, Identifiable {
        public let index: Int
        public let app: String
        public let bundleID: String
        public let label: String
        public let startsApp: Bool

        public var id: Int { index }
    }

    public struct Plan: Sendable, Equatable {
        public let quitting: [String]
        public let closing: [Int]
    }

    public static func rows(for windows: [Candidate]) -> [Row] {
        var result: [Row] = []
        for group in groups(in: windows) {
            let labels = labels(in: group)
            for (position, index) in group.indices.enumerated() {
                result.append(
                    Row(
                        index: index, app: group.app, bundleID: group.bundleID,
                        label: labels[position], startsApp: position == 0))
            }
        }
        return result
    }

    public static func plan(selected: Set<Int>, among windows: [Candidate]) -> Plan {
        var quitting: [String] = []
        var closing: [Int] = []

        for group in groups(in: windows) {
            let chosen = group.indices.filter { selected.contains($0) }
            guard !chosen.isEmpty else { continue }
            if chosen.count == group.indices.count, group.bundleID != finderBundleID {
                quitting.append(group.bundleID)
            } else {
                closing.append(contentsOf: chosen)
            }
        }
        return Plan(quitting: quitting, closing: closing.sorted())
    }

    private struct Group {
        let bundleID: String
        let app: String
        var indices: [Int]
        var titles: [String]
    }

    private static func groups(in windows: [Candidate]) -> [Group] {
        var result: [Group] = []
        var position: [String: Int] = [:]

        for (index, window) in windows.enumerated() {
            let title = WindowIdentity.stableTitle(window.title)
            if let at = position[window.bundleID] {
                result[at].indices.append(index)
                result[at].titles.append(title)
            } else {
                position[window.bundleID] = result.count
                result.append(
                    Group(
                        bundleID: window.bundleID, app: window.app,
                        indices: [index], titles: [title]))
            }
        }
        return result
    }

    private static func labels(in group: Group) -> [String] {
        guard group.titles.count > 1 else { return group.titles.map { _ in group.app } }

        var counts: [String: Int] = [:]
        for title in group.titles { counts[title, default: 0] += 1 }

        let isNamed = group.titles.map { !$0.isEmpty && counts[$0] == 1 }
        let unnamedCount = isNamed.filter { !$0 }.count

        var result: [String] = []
        var ordinal = 0
        for (position, title) in group.titles.enumerated() {
            if isNamed[position] {
                result.append("\(group.app) · \(shorten(title))")
            } else if unnamedCount > 1 {
                ordinal += 1
                result.append("\(group.app) \(ordinal)")
            } else {
                result.append(group.app)
            }
        }
        return result
    }

    private static func shorten(_ title: String) -> String {
        title.count > titleLimit ? String(title.prefix(titleLimit)) + "…" : title
    }
}
```

- [x] **Step 4: Confirm the tests pass**

Run: `swift test --filter CloseSelection`
Expected: all 12 tests above PASS

- [x] **Step 5: Commit**

```bash
git add Sources/RestageKit/CloseSelection.swift Tests/RestageKitTests/CloseSelectionTests.swift
git commit -m "feat: add pure logic for choosing windows to close"
```

---

## Task 2: AXWindow.pressCloseButton()

**Files:**
- Modify: `Sources/RestageKitDarwin/AXAttributes.swift`
- Modify: `Sources/RestageKitDarwin/AXWindow.swift`

This is an AX bridge, so no unit test is attached. It is verified by hand in Task 8.

- [x] **Step 1: Add the constant**

In `Sources/RestageKitDarwin/AXAttributes.swift`, add one line directly below the `fullScreenButton` line.

```swift
    static let fullScreenButton = "AXFullScreenButton"
    static let closeButton = "AXCloseButton"
```

- [x] **Step 2: Add the action that presses the close button**

`Sources/RestageKitDarwin/AXWindow.swift`. `AXWindow` holds the messaging timeout from the time it was created, so that the value can be reused when a button is pressed.

```swift
    let element: AXUIElement
    public let pid: Int32
    public var wasOpened = false
    let messagingTimeout: Float?

    init(element: AXUIElement, pid: Int32, messagingTimeout: Float? = nil) {
        self.element = element
        self.pid = pid
        self.messagingTimeout = messagingTimeout
    }
```

`windows(ofPID:)` takes an optional messaging timeout passed in by `OpenWindows` (Task 3). It is set separately on the app element, on each window element, and on the button element derived from that window, because the documentation does not guarantee that a timeout set on a parent reaches its child elements.

```swift
    public static func windows(ofPID pid: Int32, timeout: Float? = nil) throws -> [AXWindow] {
        let app = AXUIElementCreateApplication(pid)
        if let timeout { AXUIElementSetMessagingTimeout(app, timeout) }
        var raw: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, AXAttributes.windows as CFString, &raw)

        if status == .apiDisabled { throw EngineError.axDisabled }
        guard status == .success, let list = raw as? [AXUIElement] else { return [] }
        return list.map { element in
            if let timeout { AXUIElementSetMessagingTimeout(element, timeout) }
            return AXWindow(element: element, pid: pid, messagingTimeout: timeout)
        }
    }
```

Pressing a button works the same way as `pressFullScreenButton()`, so both share a private `press(_:)` helper. A button element is a separate object from its window and does not inherit the messaging timeout, so `press(_:)` sets the timeout stored in `AXWindow` directly on the button.

```swift
    @discardableResult
    func pressFullScreenButton() -> Bool {
        press(AXAttributes.fullScreenButton)
    }

    @discardableResult
    func pressCloseButton() -> Bool {
        press(AXAttributes.closeButton)
    }

    private func press(_ attribute: String) -> Bool {
        guard let raw = rawAttribute(attribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return false }
        let button = unsafeDowncast(raw, to: AXUIElement.self)
        if let messagingTimeout { AXUIElementSetMessagingTimeout(button, messagingTimeout) }
        return AXUIElementPerformAction(button, AXAttributes.pressAction as CFString) == .success
    }
```

- [x] **Step 3: Confirm the build**

Run: `swift build`
Expected: build succeeds with no errors

- [x] **Step 4: Commit**

```bash
git add Sources/RestageKitDarwin/AXAttributes.swift Sources/RestageKitDarwin/AXWindow.swift
git commit -m "feat: add closing a window through the Accessibility API"
```

---

## Task 3: OpenWindows — enumerate open windows

**Files:**
- Create: `Sources/RestageKitDarwin/OpenWindows.swift`

`OpenWindow` must hold the `AXWindow` it uses to close, so it is not `Sendable` and is `@MainActor`. `AXWindow` is already a `@MainActor public struct`, so it follows the same rule.

- [x] **Step 1: Create the file**

`Sources/RestageKitDarwin/OpenWindows.swift`

```swift
import AppKit

@MainActor
public struct OpenWindow {
    public let app: String
    public let bundleID: String
    public let pid: Int32
    public let title: String
    public let isMinimized: Bool
    public let isOnCurrentSpace: Bool

    let number: Int?
    let window: AXWindow
}

@MainActor
public enum OpenWindows {
    private static let messagingTimeout: Float = 1.0

    public static func current() -> [OpenWindow] {
        let map = SpaceInventory.map()
        var result: [OpenWindow] = []

        for app in regularApps() {
            let windows = (try? AXWindow.windows(ofPID: app.pid, timeout: messagingTimeout)) ?? []
            for window in windows where window.role == AXAttributes.windowRole {
                let title = window.title ?? ""
                guard !title.isEmpty || window.currentFrame != nil else { continue }
                let number = window.windowNumber
                result.append(
                    OpenWindow(
                        app: app.name, bundleID: app.bundleID, pid: app.pid, title: title,
                        isMinimized: window.isMinimized,
                        isOnCurrentSpace: isCurrent(number: number, map: map),
                        number: number, window: window))
            }
        }
        return result
    }

    static func isOpen(_ target: OpenWindow) -> Bool {
        let windows = (try? AXWindow.windows(ofPID: target.pid, timeout: messagingTimeout)) ?? []
        if let number = target.number {
            return windows.contains { $0.windowNumber == number }
        }
        guard !target.title.isEmpty else { return true }
        return windows.contains { $0.title == target.title }
    }

    private struct AppInfo {
        let name: String
        let bundleID: String
        let pid: Int32
    }

    private static func regularApps() -> [AppInfo] {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        var result: [AppInfo] = []
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular
            && !app.isTerminated
            && app.processIdentifier != selfPID {
            guard let bundleID = app.bundleIdentifier else { continue }
            let name = InstalledApps.displayName(bundleID: bundleID)
                ?? app.localizedName ?? bundleID
            result.append(AppInfo(name: name, bundleID: bundleID, pid: app.processIdentifier))
        }
        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func isCurrent(number: Int?, map: SpaceMap?) -> Bool {
        guard let map, let number, let spaces = SpaceInventory.spaces(ofWindow: number),
              !spaces.isEmpty else { return true }
        return map.isCurrent(spaces)
    }
}
```

`isOpen(_:)` is an internal API that decides whether a window is still open. It uses the window number if there is one, otherwise the title, and if neither exists it treats the window as "still open", which is safer than wrongly reporting it closed. `WindowCloser` in Task 4 polls it after a close attempt.

- [x] **Step 2: Confirm the build**

Run: `swift build`
Expected: build succeeds with no errors

- [x] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/OpenWindows.swift
git commit -m "feat: enumerate open windows through the Accessibility API"
```

---

## Task 4: WindowCloser — execution

**Files:**
- Create: `Sources/RestageKitDarwin/WindowCloser.swift`

- [x] **Step 1: Create the file**

`Sources/RestageKitDarwin/WindowCloser.swift`

Selecting every window of an app requests a normal quit with `NSRunningApplication.terminate()`. If the app is still alive after the wait, it is recorded as remaining and is not force quit. The existing `AppLauncher.terminate` falls through to `forceTerminate`, so it is not used here.

Quit requests are not handled app by app in sequence. They go out to every fully selected app at once. This matches how `OtherAppsHider.hide()` sends `hide()` to every target first and calls `settle` only once. The wait limit is split in two: 3 seconds for quitting (the same value `WindowWaiter` uses) and 1.5 seconds for closing a window. Quitting tears down a whole process, which is heavy, so it gets the longer limit. A window that is going to close does so almost immediately, and a window with a save dialog never closes however long the wait, so a short limit is enough for closing.

```swift
import AppKit
import RestageKit

@MainActor
public enum WindowCloser {
    public struct Report: Sendable, Equatable {
        public let remainingApps: [String]
        public let remainingWindows: [Int]

        public var isClean: Bool { remainingApps.isEmpty && remainingWindows.isEmpty }
    }

    private static let quitTimeout: Duration = .seconds(3)
    private static let closeTimeout: Duration = .milliseconds(1500)
    private static let pollInterval: Duration = .milliseconds(100)

    public static func run(
        _ plan: CloseSelection.Plan, among windows: [OpenWindow]
    ) async -> Report {
        let remainingApps = await quit(plan.quitting)

        var remainingWindows: [Int] = []
        for index in plan.closing {
            let gone = await close(windows[index])
            if !gone { remainingWindows.append(index) }
        }

        return Report(remainingApps: remainingApps, remainingWindows: remainingWindows)
    }

    private static func quit(_ bundleIDs: [String]) async -> [String] {
        let asked = bundleIDs.filter { AppLauncher.isRunning(bundleID: $0) }
        guard !asked.isEmpty else { return [] }

        for bundleID in asked {
            AppLauncher.runningApplications(bundleID: bundleID).forEach { $0.terminate() }
        }
        _ = await Polling.poll(interval: pollInterval, timeout: quitTimeout) {
            asked.allSatisfy { !AppLauncher.isRunning(bundleID: $0) } ? true : nil
        }
        return asked.filter { AppLauncher.isRunning(bundleID: $0) }
    }

    private static func close(_ target: OpenWindow) async -> Bool {
        guard target.window.pressCloseButton() else { return !OpenWindows.isOpen(target) }
        let gone = await Polling.poll(interval: pollInterval, timeout: closeTimeout) {
            OpenWindows.isOpen(target) ? nil : true
        }
        return gone == true
    }
}
```

- [x] **Step 2: Confirm the build**

Run: `swift build`
Expected: build succeeds with no errors

- [x] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/WindowCloser.swift
git commit -m "feat: close the chosen windows and quit apps left with none"
```

---

## Task 5: Strings

**Files:**
- Modify: `Sources/RestageKit/Resources/en.lproj/Localizable.strings`
- Modify: `Sources/RestageKit/Resources/ko.lproj/Localizable.strings`

Both files are 343 lines, and the last block is the single `cli.usage` line under `/* Usage */`. Insert the new block before it, after the `/* Draft editing */` block.

- [x] **Step 1: Add the English strings**

Append to `Sources/RestageKit/Resources/en.lproj/Localizable.strings`, directly before the `/* Usage */` line.

```
/* Close open windows */
"close.button" = "Close Open Windows";
"close.help" = "Close the windows that are open right now";
"close.title" = "Close Open Windows";
"close.body" = "Uncheck the windows you want to keep open.\nAn app whose windows are all checked will quit.\nClose All ignores the checkboxes and closes everything listed.";
"close.confirm" = "Close";
"close.all" = "Close All";
"close.selected" = "%d selected";
"close.select_all" = "Select All";
"close.select_none" = "Deselect All";
"close.minimized" = "Minimized";
"close.will_quit" = "Quits";
"close.none.title" = "No open windows";
"close.none.body" = "There is nothing to close right now.";
"close.remaining.title" = "Some windows may still be open";
"close.remaining.body" = "restage could not confirm these closed. An app may be asking you to save, or may still be quitting.\n\n%@";

```

- [x] **Step 2: Add the Korean strings**

Append to `Sources/RestageKit/Resources/ko.lproj/Localizable.strings`, directly before the `/* Usage */` line.

```
/* 열린 창 닫기 */
"close.button" = "열린 창 닫기";
"close.help" = "지금 열려 있는 창을 닫습니다";
"close.title" = "열린 창 닫기";
"close.body" = "열어 둘 창은 체크를 해제하세요.\n창이 전부 체크된 앱은 종료됩니다.\n전부 닫기는 체크와 무관하게 목록 전체를 닫습니다.";
"close.confirm" = "닫기";
"close.all" = "전부 닫기";
"close.selected" = "%d개 선택됨";
"close.select_all" = "전체 선택";
"close.select_none" = "전체 해제";
"close.minimized" = "최소화됨";
"close.will_quit" = "종료됨";
"close.none.title" = "열린 창이 없습니다";
"close.none.body" = "지금 닫을 창이 없습니다.";
"close.remaining.title" = "아직 열려 있을 수 있는 창";
"close.remaining.body" = "다음은 닫힌 것을 확인하지 못했습니다. 앱이 저장 여부를 묻고 있거나, 아직 종료 중일 수 있습니다.\n\n%@";

```

`draft.other_desktop` ("Another desktop") already exists, so it is reused instead of creating a new key.

- [x] **Step 3: Check that both files have the same keys**

Run:
```bash
diff <(grep -o '^"[^"]*"' Sources/RestageKit/Resources/en.lproj/Localizable.strings | sort) <(grep -o '^"[^"]*"' Sources/RestageKit/Resources/ko.lproj/Localizable.strings | sort)
```
Expected: no output (the two files have the same key set)

- [x] **Step 4: Commit**

```bash
git add Sources/RestageKit/Resources/en.lproj/Localizable.strings Sources/RestageKit/Resources/ko.lproj/Localizable.strings
git commit -m "feat: add strings for closing open windows"
```

---

## Task 6: Dialog view

**Files:**
- Modify: `Sources/restage/WorkspaceIcons.swift`
- Create: `Sources/restage/CloseWindowsView.swift`

- [x] **Step 1: Add a path that finds an icon by bundleID**

Below `private static var icons: [AppID: NSImage] = [:]` in `Sources/restage/WorkspaceIcons.swift`, add one more cache, and add a function below `mark(for:)`.

```swift
    private static var icons: [AppID: NSImage] = [:]
    private static var iconsByBundleID: [String: NSImage] = [:]
```

```swift
    static func mark(bundleID: String, name: String) -> Mark {
        if let cached = iconsByBundleID[bundleID] { return .icon(cached) }

        let letter = String(name.prefix(1)).uppercased()
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return .monogram(letter)
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        iconsByBundleID[bundleID] = icon
        return .icon(icon)
    }
```

- [x] **Step 2: Create the view and view model**

`Sources/restage/CloseWindowsView.swift`

`details` holds the per-index extra markers (`Minimized`, `Another desktop`), computed in advance and passed in. It is a dictionary rather than a closure so the view does not need to know about `OpenWindow`.

```swift
import AppKit
import RestageKit
import SwiftUI

@MainActor
final class CloseWindowsModel: ObservableObject {
    @Published var selected: Set<Int>

    let rows: [CloseSelection.Row]

    private let candidates: [CloseSelection.Candidate]

    init(rows: [CloseSelection.Row], candidates: [CloseSelection.Candidate]) {
        self.rows = rows
        self.candidates = candidates
        self.selected = Set(rows.map(\.index))
    }

    var everything: Set<Int> { Set(rows.map(\.index)) }

    var quitting: Set<String> {
        Set(CloseSelection.plan(selected: selected, among: candidates).quitting)
    }

    func toggle(_ index: Int) {
        if selected.contains(index) { selected.remove(index) } else { selected.insert(index) }
    }

    func setAll(_ chosen: Bool) {
        selected = chosen ? everything : []
    }
}

struct CloseWindowsView: View {
    @ObservedObject var model: CloseWindowsModel
    let details: [Int: String]

    static let width: CGFloat = 420
    static let height: CGFloat = 320

    var body: some View {
        let quitting = model.quitting
        return VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.rows) { row in line(row, quitting: quitting) }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(width: Self.width, height: Self.height)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(L10n.string("close.selected", model.selected.count))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Button(L10n.string("close.select_all")) { model.setAll(true) }
                .buttonStyle(.link)
                .font(.system(size: 11))
            Button(L10n.string("close.select_none")) { model.setAll(false) }
                .buttonStyle(.link)
                .font(.system(size: 11))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func line(_ row: CloseSelection.Row, quitting: Set<String>) -> some View {
        let isChosen = model.selected.contains(row.index)
        return HStack(spacing: 8) {
            Toggle("", isOn: Binding(
                get: { isChosen },
                set: { _ in model.toggle(row.index) }))
                .toggleStyle(.checkbox)
                .labelsHidden()

            icon(row)

            Text(row.label)
                .font(.system(size: 12))
                .lineLimit(1)

            if let detail = details[row.index] {
                Text(detail)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if quitting.contains(row.bundleID) {
                Text(L10n.string("close.will_quit"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PanelPalette.warning)
            }
        }
        .opacity(isChosen ? 1 : 0.45)
        .padding(.horizontal, 10)
        .padding(.top, row.startsApp ? 6 : 2)
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private func icon(_ row: CloseSelection.Row) -> some View {
        switch WorkspaceIcons.mark(bundleID: row.bundleID, name: row.app) {
        case .icon(let image):
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: 16, height: 16)
        case .monogram(let letter), .missing(let letter):
            Text(letter)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 16, height: 16)
        }
    }
}
```

- [x] **Step 3: Confirm the build**

Run: `swift build`
Expected: build succeeds with no errors

- [x] **Step 4: Commit**

```bash
git add Sources/restage/WorkspaceIcons.swift Sources/restage/CloseWindowsView.swift
git commit -m "feat: add the list view for choosing windows to close"
```

---

## Task 7: Dialog assembly and panel button

**Files:**
- Create: `Sources/restage/CloseWindowsDialog.swift`
- Modify: `Sources/restage/WorkspacePanel.swift`
- Modify: `Sources/restage/Prompt.swift`
- Modify: `Sources/restage/PanelStore.swift`

- [x] **Step 1: Create the dialog**

`Sources/restage/CloseWindowsDialog.swift`

`Prompt.confirm` already supports three buttons: confirm / alternate / cancel. The alternate button is "Close All".

```swift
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
```

- [x] **Step 2: Add a destructive option to Prompt.swift**

`Close` is a destructive action, but `Prompt.confirm` made the first button the default button (it responds to Return). This dialog opens with the whole list checked, so a single Return could close everything. Apply to `confirm` the approach `Prompt.confirmDestructive` already uses. The default is `false`, so the existing caller (`DraftDialog`) still compiles unchanged.

The `confirm` function in `Sources/restage/Prompt.swift`. The current code is this.

```swift
    static func confirm(
        title: String, body: String, accessory: NSView, confirmTitle: String,
        alternateTitle: String? = nil
    ) -> Choice {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = body
        alert.addButton(withTitle: confirmTitle)
        if let alternateTitle { alert.addButton(withTitle: alternateTitle) }
        alert.addButton(withTitle: L10n.string("common.cancel"))
        alert.accessoryView = accessory

        switch alert.runModal() {
```

Change it to this.

```swift
    static func confirm(
        title: String, body: String, accessory: NSView, confirmTitle: String,
        alternateTitle: String? = nil, destructive: Bool = false
    ) -> Choice {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = body
        let confirm = alert.addButton(withTitle: confirmTitle)
        if let alternateTitle { alert.addButton(withTitle: alternateTitle) }
        alert.addButton(withTitle: L10n.string("common.cancel"))
        alert.accessoryView = accessory
        if destructive {
            confirm.hasDestructiveAction = true
            alert.window.defaultButtonCell = nil
        }

        switch alert.runModal() {
```

`CloseWindowsDialog.run()` already passes `destructive: true` in Step 1.

- [x] **Step 3: Add a running flag to PanelStore.swift**

While the panel is closed and `CloseWindowsDialog.run()` is awaited, `WindowCloser.run` polls and yields the main run loop. In that gap, the user could reopen the panel from the menu bar icon and press the button again, and a second run could overlap the first. Block it the same way `PanelStore.run(_:)` blocks the same problem with `runningName`.

Add one line directly below the `cycleWarning` declaration in `Sources/restage/PanelStore.swift`.

```swift
    @Published private(set) var cycleWarning: String?
    @Published var isClosingWindows = false
```

Unlike the other `@Published` fields, do not add `private(set)`, because `WorkspacePanel` turns this value on and off directly.

- [x] **Step 4: Change the bottom of the panel to a left/right layout**

In `Sources/restage/WorkspacePanel.swift`, make `isBusy` treat a running close as busy too. The current code is this.

```swift
    private var isBusy: Bool { store.runningName != nil }
```

Change it to this.

```swift
    private var isBusy: Bool { store.runningName != nil || store.isClosingWindows }
```

Replace `languageRow` as a whole with the three pieces below. The current code is this.

```swift
    private var languageRow: some View {
        HStack {
            Spacer()
            LanguagePill(setting: language)
                .disabled(isBusy)
        }
        .padding(.top, 2)
    }
```

Change it to this.

```swift
    private var bottomRow: some View {
        HStack {
            closeWindowsButton
            Spacer()
            LanguagePill(setting: language)
                .disabled(isBusy)
        }
        .padding(.top, 2)
    }

    private var closeWindowsButton: some View {
        Button(action: closeWindows) {
            HStack(spacing: 5) {
                Image(systemName: "xmark.circle")
                    .font(.system(size: 11))
                Text(L10n.string("close.button"))
                    .font(.system(size: 11))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .help(L10n.string("close.help"))
    }

    private func closeWindows() {
        dismiss()
        store.isClosingWindows = true
        Task { @MainActor in
            await CloseWindowsDialog.run()
            store.isClosingWindows = false
            reopen()
        }
    }
```

`store.reload()` is not called. Closing windows does not change the workspace configuration on disk, but `reload()` re-reads the registry and re-registers every global shortcut. There is no reason to re-register shortcuts as a side effect of closing windows. `closeWindowsButton` is already disabled by `isBusy` and `isClosingWindows` is `@Published`, so even if the panel reopens during a run, the button is drawn disabled. No separate re-entry `guard` is added inside `closeWindows()`.

- [x] **Step 5: Make content use the new names**

In `content` in the same file, change the line below `ForEach`/`createButton`.

Before.

```swift
            languageRow
        }
        .padding(12)
```

After.

```swift
            bottomRow
        }
        .padding(12)
```

- [x] **Step 6: Run the build and the full tests**

Run: `swift build && swift test`
Expected: build succeeds, all tests PASS

- [x] **Step 7: Run in advance the checks that CI runs**

`.github/workflows/ci.yml` runs this script. It fails if text shown on screen is hard-coded in Swift sources. All user-facing text in this plan goes through `L10n.string`, so it should pass.

Run: `scripts/check-hardcoded-strings.sh`
Expected: exit code 0, no violations listed

- [x] **Step 8: Commit**

```bash
git add Sources/restage/CloseWindowsDialog.swift Sources/restage/WorkspacePanel.swift
git commit -m "feat: run closing open windows from the panel"
```

---

## Task 8: Verify with the real app

**Files:** none. Run and check only.

> **Run again after Task 9.** Task 9 changed the enumeration method, so the windows that appear in the list are different. Windows on every other Space now enter the list, and titles are filled in only with the Screen Recording permission. Steps 3 to 13 below were written against Task 3, so they must be checked again against the new list. The checks involving other Spaces are taken over by the manual verification list in Task 9.

- [ ] **Step 1: Build the app bundle and run it**

`scripts/make-app.sh` assembles `build/restage.app`. Accessibility permission is attached per bundle, so run the bundle to match real behavior.

```bash
scripts/make-app.sh && open build/restage.app
```

An icon appears in the menu bar. If Accessibility permission has not been granted yet, add `build/restage.app` in System Settings.

- [ ] **Step 2: Prepare the windows**

Open 2 Cursor windows (different projects), 1 Safari window, and 1 Notes (TextEdit) window with unsaved content. Put one window on another desktop and minimize one.

- [ ] **Step 3: Check the list**

Menu bar icon → click "Close Open Windows" at the bottom left of the panel.

Check the following.
- The list shows two rows, `Cursor · <projectA>` and `Cursor · <projectB>`, with different names
- Each row has an app icon
- The minimized window is marked "Minimized" and the window on another desktop is marked "Another desktop"
- The header count equals the total number of windows and decreases when a box is unchecked
- restage's own window is not in the list

- [ ] **Step 4: Close only some**

Uncheck the Safari row and press "Close".

Check the following.
- Safari stays alive
- Cursor quits, because both of its windows were selected
- TextEdit shows a dialog asking whether to save

- [ ] **Step 5: Cancel in the save dialog**

Press Cancel in the TextEdit dialog.

Check the following.
- TextEdit is alive and its content is intact
- restage shows TextEdit in the "Some windows may still be open" alert
- The panel opens again

- [ ] **Step 6: Repeat with a full-screen window**

Put one app in full screen, then repeat Steps 3 and 4. Check that a full-screen window closes too.

- [ ] **Step 7: Check "Close All"**

Uncheck a few items in the list, then press "Close All". Check that everything closes regardless of the unchecked items.

- [ ] **Step 8: Check Finder**

Open two Finder windows and close them with both checked. Check that the windows close and Finder keeps running.

- [ ] **Step 9: Check a minimized window**

Open the list with one window of any app minimized. Close it while it is checked.

Check the following.
- Whether pressing `AXCloseButton` actually closes the minimized window, or it stays with no response
- If it stays, whether that window appears in the "Some windows may still be open" alert

- [ ] **Step 10: Check auxiliary windows**

Open the list with one auxiliary window up, such as an inspector palette, Get Info, or an About panel.

Check the following.
- Whether that window also appears as a row, since its `AXRole` is `AXWindow`
- If it does, whether it looks odd to the user

- [ ] **Step 11: Check the empty list**

Press the button with every app closed. Check that the "No open windows" alert appears.

- [ ] **Step 12: Check that the alert comes to the front**

When the run ends, macOS activates whichever app was frontmost at that moment. When some windows did not close and the "Some windows may still be open" alert appears, check that it actually comes to the front of the screen instead of being hidden behind another app's window.

- [ ] **Step 13: Check that Escape cancels the dialog**

`NSAlert` automatically binds the Escape key to a button whose title is "Cancel". In Korean the button title is not "Cancel", so this automatic binding may not apply. In both languages, check that pressing Escape with the dialog showing cancels it.

- [ ] **Step 14: Record the results and commit**

If any behavior is off in Steps 3 to 13, fix it and commit the fix. If everything is correct, there is nothing to commit.

```bash
git status --short
```

---

## Task 9: Handle windows on every Space

**Files:**
- Modify: `Sources/RestageKitDarwin/OpenWindows.swift`
- Modify: `Sources/RestageKitDarwin/WindowCloser.swift`
- Modify: `docs/superpowers/specs/2026-08-31-close-running-programs-design.md`

Running Task 8 by hand showed that a window placed on another desktop was missing from the list entirely. The cause is the enumeration method chosen in Task 3. **`kAXWindows` does not return windows on other Spaces.** The call succeeds (`AXError` 0) but the list is empty. The measurements were these.

| App | Hidden | CGWindowList total | Current Space | `kAXWindows` |
| --- | --- | --- | --- | --- |
| Buzz | false | 1 | 0 | 0 |
| Claude | false | 3 | 0 | 0 |
| Cursor | false | 1 | 1 | 2 |
| Docker Desktop | false | 1 | 0 | 0 |
| Finder | false | 2 | 0 | 1 |
| Google Chrome | false | 3 | 0 | 0 |
| KakaoTalk | false | 1 | 0 | 0 |

`NSRunningApplication.isHidden` is false for every app, so none is hidden with ⌘H, and raising the messaging timeout to 10 seconds gives the same result, so it is not a timeout. Moving to that Space makes them appear — the same Claude process had `axWindows=0` before the move and `axWindows=2` after it, with `AXCloseButton` present. The full record is in `docs/findings.md`, under "Accessibility API and Spaces".

The price Task 3 accepted when it chose Accessibility enumeration was "apps that expose no accessibility windows do not appear in the list", which it treated as a rare exception. It was not rare. Every window outside the current Space falls under it. So enumeration moves to CGWindowList, and in exchange we accept that titles come back empty without the Screen Recording permission (labels then fall back to `App 1`, `App 2`).

On the closing side, only one of the three paths was broken. Quitting a whole app (`NSRunningApplication.terminate()`) is a per-process API and independent of Spaces, and single windows on the current Space already closed fine. Only single windows on other Spaces are new work: move to that Space, close, and come back.

- [x] **Step 1: Switch the enumeration to CGWindowList**

Replace `Sources/RestageKitDarwin/OpenWindows.swift` as a whole. `OpenWindow` no longer holds an `AXWindow`, because a window on another Space has no element to hold. So it goes back to being a plain value type, and the Accessibility element is looked up again by window number at close time (Step 4).

```swift
import AppKit
import CoreGraphics
import RestageKit

public struct OpenWindow: Sendable, Equatable {
    public let app: String
    public let bundleID: String
    public let pid: Int32
    public let number: Int
    public let title: String
    public let isMinimized: Bool
    public let isOnCurrentSpace: Bool

    let space: Int?
}

@MainActor
public enum OpenWindows {
    static let messagingTimeout: Float = 1.0

    private static let minimumSide: Double = 100

    public static func current() -> [OpenWindow] {
        let apps = regularApps()
        let map = SpaceInventory.map()
        let minimized = minimizedNumbers(of: apps)

        var found: [(order: Int, window: OpenWindow)] = []
        for (order, entry) in entries().enumerated() {
            guard let pid = entry[kCGWindowOwnerPID as String] as? Int32,
                  let app = apps[pid],
                  let number = entry[kCGWindowNumber as String] as? Int else { continue }

            let spaces = SpaceInventory.spaces(ofWindow: number) ?? []
            found.append((
                order,
                OpenWindow(
                    app: app.name, bundleID: app.bundleID, pid: pid, number: number,
                    title: (entry[kCGWindowName as String] as? String) ?? "",
                    isMinimized: minimized.contains(number),
                    isOnCurrentSpace: isCurrent(spaces: spaces, map: map),
                    space: spaces.first)))
        }

        return found
            .sorted { lhs, rhs in
                if lhs.window.app != rhs.window.app {
                    return lhs.window.app.localizedStandardCompare(rhs.window.app)
                        == .orderedAscending
                }
                return lhs.order < rhs.order
            }
            .map(\.window)
    }

    static func isOpen(_ target: OpenWindow) -> Bool {
        entries().contains { $0[kCGWindowNumber as String] as? Int == target.number }
    }

    private struct AppInfo {
        let name: String
        let bundleID: String
    }

    private static func entries() -> [[String: Any]] {
        let list = CGWindowListCopyWindowInfo(
            [.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.filter { entry in
            guard entry[kCGWindowLayer as String] as? Int == 0,
                  let bounds = entry[kCGWindowBounds as String] as? [String: Any],
                  let width = bounds["Width"] as? Double,
                  let height = bounds["Height"] as? Double else { return false }
            return width >= minimumSide && height >= minimumSide
        }
    }

    private static func regularApps() -> [Int32: AppInfo] {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        var result: [Int32: AppInfo] = [:]
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular
            && !app.isTerminated
            && app.processIdentifier != selfPID {
            guard let bundleID = app.bundleIdentifier else { continue }
            let name = InstalledApps.displayName(bundleID: bundleID)
                ?? app.localizedName ?? bundleID
            result[app.processIdentifier] = AppInfo(name: name, bundleID: bundleID)
        }
        return result
    }

    private static func minimizedNumbers(of apps: [Int32: AppInfo]) -> Set<Int> {
        var result: Set<Int> = []
        for pid in apps.keys {
            let windows = (try? AXWindow.windows(ofPID: pid, timeout: messagingTimeout)) ?? []
            for window in windows where window.isMinimized {
                if let number = window.windowNumber { result.insert(number) }
            }
        }
        return result
    }

    private static func isCurrent(spaces: [Int], map: SpaceMap?) -> Bool {
        guard let map, !spaces.isEmpty else { return true }
        return map.isCurrent(spaces)
    }
}
```

Things to keep in mind.

`isOpen` is now a single lookup of the window number in CGWindowList. It sees every Space and needs no Accessibility at all, so the title-matching fallback and the "if unsure, assume open" safety rule are removed. The answer is exact now, so the fallback is not put back.

`isCurrent` still answers "current Space" when it does not know. That way, when the Space cannot be read, a healthy window is not wrongly marked "Another desktop".

`isMinimized` is read through Accessibility, so it is accurate only for windows on the current Space. Windows on other Spaces come back false and get "Another desktop" instead. In `CloseWindowsDialog.details(of:)` the two markers are mutually exclusive anyway, so this is correct as is.

Sorting is by app display name, and within the same app by CGWindowList order (front to back). Swift's `Array.sorted` is not stable, so the original index is carried along separately.

- [x] **Step 2: Confirm the build**

Run: `swift build`
Expected: build succeeds with no errors

- [x] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/OpenWindows.swift Sources/RestageKitDarwin/WindowCloser.swift
git commit -m "fix: switch to CGWindowList to enumerate windows on every Space"
```

`WindowCloser` goes in with it. Once `AXWindow` is removed from `OpenWindow`, `close(_:)` no longer compiles, so the minimum unit for this commit includes `element(for:)`, which looks the element up again by window number.

- [x] **Step 4: Add the path that closes windows on other Spaces**

`Sources/RestageKitDarwin/WindowCloser.swift`. Leave `Report` and `quit` alone, and add one constant, `run`, and `closeElsewhere`/`arrive`.

```swift
    private static let spaceSwitchTimeout: Duration = .seconds(2)
```

```swift
    public static func run(
        _ plan: CloseSelection.Plan, among windows: [OpenWindow]
    ) async -> Report {
        let remainingApps = await quit(plan.quitting)

        var remainingWindows: [Int] = []
        for index in plan.closing where windows[index].isOnCurrentSpace {
            let gone = await close(windows[index])
            if !gone { remainingWindows.append(index) }
        }
        remainingWindows += await closeElsewhere(
            plan.closing.filter { !windows[$0].isOnCurrentSpace }, among: windows)

        return Report(remainingApps: remainingApps, remainingWindows: remainingWindows.sorted())
    }

    private static func closeElsewhere(
        _ indices: [Int], among windows: [OpenWindow]
    ) async -> [Int] {
        guard !indices.isEmpty else { return [] }

        let home = HomeSpace.capture()
        defer { home.restore() }

        var remaining: [Int] = []
        var grouped: [Int: [Int]] = [:]
        for index in indices {
            guard let space = windows[index].space else {
                remaining.append(index)
                continue
            }
            grouped[space, default: []].append(index)
        }

        for (space, group) in grouped.sorted(by: { $0.key < $1.key }) {
            guard let display = SpaceInventory.display(of: space),
                  SpaceInventory.show(space: space, on: display) else {
                remaining.append(contentsOf: group)
                continue
            }
            await arrive(at: windows[group[0]])
            for index in group {
                let gone = await close(windows[index])
                if !gone { remaining.append(index) }
            }
        }
        return remaining
    }

    private static func arrive(at target: OpenWindow) async {
        _ = await Polling.poll(interval: pollInterval, timeout: spaceSwitchTimeout) {
            element(for: target) != nil ? true : nil
        }
    }

    private static func close(_ target: OpenWindow) async -> Bool {
        guard let window = element(for: target), window.pressCloseButton() else {
            return !OpenWindows.isOpen(target)
        }
        let gone = await Polling.poll(interval: pollInterval, timeout: closeTimeout) {
            OpenWindows.isOpen(target) ? nil : true
        }
        return gone == true
    }

    private static func element(for target: OpenWindow) -> AXWindow? {
        let windows = (try? AXWindow.windows(
            ofPID: target.pid, timeout: OpenWindows.messagingTimeout)) ?? []
        return windows.first { $0.windowNumber == target.number }
    }
```

Things to keep in mind.

Windows on the current Space are closed **first**. That way the screen never moves in the common case, and if work on another Space fails midway, the run does not end with nothing done.

Windows on other Spaces are grouped by Space, and each Space is visited once.

`arrive(at:)` polls until the Accessibility element appears instead of sleeping for a fixed time. It took a bit over a second in measurements, and polling gains that much whenever it is faster.

`HomeSpace.capture()` / `restore()` is a pair this repository already uses (workspace launch). Because it is in a `defer`, the user returns to the original Space even if a move fails midway.

A window whose Space is unknown is not attempted and goes straight to `remaining`. Without knowing where to go, it cannot be reached.

`close` groups "no element" and "press failed" together and asks `isOpen`. A window that disappeared by itself in the meantime counts as success.

- [x] **Step 5: Run the build and the full tests**

Run: `swift build && swift test`
Expected: build succeeds, all 294 tests in 3 suites PASS. `CloseSelection` was not touched, so the 12 tests must still pass unchanged

- [x] **Step 6: Run in advance the checks that CI runs**

Run: `LC_ALL=en_US.UTF-8 scripts/check-hardcoded-strings.sh`
Expected: exit code 0

Run: `scripts/make-app.sh`
Expected: `build/restage.app` assembles successfully

- [x] **Step 7: Commit**

```bash
git add Sources/RestageKitDarwin/WindowCloser.swift
git commit -m "feat: close a window on another Space by moving to that Space"
```

- [x] **Step 8: Align the design doc with the new enumeration**

`docs/superpowers/specs/2026-08-31-close-running-programs-design.md`.

- Section 3 — rewrite the enumeration as CGWindowList. Base it on the measurement that `kAXWindows` cannot see windows on other Spaces and point to `docs/findings.md`. Record the new cost (titles need the Screen Recording permission, and without it labels fall back to `App 1`, `App 2`). In the exclusion list, replace "a window with no title and no size" with the minimum-size filter
- Section 4 — add the third close path. Current Space first, once per Space, return via `HomeSpace`
- Section 8 — change the `OpenWindow` sketch to `Sendable`/`Equatable`, non-optional `number`, and an added `space`, and rewrite the paragraph that explained why it was `@MainActor`
- Section 9 — add the line saying a window whose Space is unknown or cannot be moved to is not attempted and is recorded as "remaining"

The one-line statements that still said "enumerate through the Accessibility API" in sections 2, 5, and 7 are fixed too. The doc must not be left disagreeing with section 3.

- [x] **Step 9: Commit**

```bash
git add docs/superpowers/specs/2026-08-31-close-running-programs-design.md docs/superpowers/plans/2026-08-31-close-running-programs.md
git commit -m "docs: align the plan and design with the new enumeration"
```

**Manual verification**

AX and Space switching need a live window server, so they are checked by hand. Per this repository's policy, no new tests are added.

- [ ] **Step 10: Check that windows on other Spaces appear in the list**

Put one Chrome window on desktop 2 and one Claude window on desktop 3, and open the list from desktop 1.

Check the following.
- Both windows are in the list. They were not at the time of Task 8
- Both rows are marked "Another desktop"
- With the Screen Recording permission the titles show, and without it they fall back to numbers such as `Chrome 1`

- [ ] **Step 11: Check that windows on other Spaces actually close**

Check only the two windows from Step 10 and close them.

Check the following.
- The screen goes desktop 2 → 3 and then back to desktop 1
- Both windows actually closed
- The "Some windows may still be open" alert does not appear

- [ ] **Step 12: Check that the current Space goes first**

Check one window on the current Space and one on another Space, and close them. Watch whether the screen moves only after the window on the current Space has closed.

- [ ] **Step 13: Quit an app whose windows are all on other Spaces**

Check every window of an app that has windows only on another desktop, and close. Check that the app quits with no screen movement — the quit path must not involve Spaces.

- [ ] **Step 14: Check that a save dialog appearing on another Space is acceptable**

Put an unsaved TextEdit window on another desktop and close it.

Check the following.
- The save dialog appears on that Space
- It does not close within 1.5 seconds, so restage returns to the original Space
- The result alert shows that window as "remaining"
- The dialog stays on that Space

- [ ] **Step 15: Run Task 8 again**

The list contents changed, so check Steps 3 to 13 of Task 8 again against the new list.

---

## Remaining suggestions (outside this scope)

- The "layer 0 + minimum 100pt" window filter now exists in three places: `WindowInventory.isRealWindow` (private, also looks at alpha), `WindowSnapshot.current()` (layout capture), and `OpenWindows.entries()`. The criteria differ slightly across the three (`WindowInventory` uses `>`, the others `>=`), and the capture side also considers full-screen tiles and display bounds. Merging them risks breaking the shipped capture behavior, so it was left alone this time. If merged, the natural approach is to raise `WindowInventory.isRealWindow` to internal and use it as the shared criterion.
- `OpenWindows.regularApps()` and `WindowSnapshot.regularApps()` now even return the same shape, `[Int32: AppInfo]`. `AppInfo` is declared privately in each of the two files. Handle it together with the item above.
- A feature that remembers apps the user often keeps (for example, Music is always unchecked) was left out of this scope.
- The order in which other Spaces are visited is ascending `ManagedSpaceID`. That value is creation order, so it may differ from the desktop layout order the user sees. Sorting with `SpaceMap.position(of:)` would make the screen jump less.
