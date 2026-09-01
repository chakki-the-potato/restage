# 열린 창 닫기 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 패널 왼쪽 하단 버튼으로 지금 열린 창을 목록에서 골라 닫고, 창이 전부 선택된 앱은 종료한다.

**Architecture:** 접근성(AX) API로 창을 열거하고 같은 AX 요소로 창을 닫는다. 순수 분류·라벨 로직은 `RestageKit`(플랫폼 무관, 테스트 대상), AX 호출과 앱 종료는 `RestageKitDarwin`, 다이얼로그와 패널 버튼은 `restage` 실행 타깃에 둔다. 앱의 창이 전부 선택되면 창을 하나씩 닫는 대신 앱에 일반 종료를 요청한다.

**Tech Stack:** Swift 6, SwiftUI, AppKit, ApplicationServices(AXUIElement), swift-testing(`import Testing`, `@Test`, `#expect`)

설계 문서: [docs/superpowers/specs/2026-08-31-close-running-programs-design.md](../specs/2026-08-31-close-running-programs-design.md)

---

## 파일 구성

**새로 만들 것**

| 경로 | 책임 |
| --- | --- |
| `Sources/RestageKit/CloseSelection.swift` | 순수 로직. 창 목록 → 행 라벨, 선택 → 앱 종료 / 창 닫기 분류 |
| `Tests/RestageKitTests/CloseSelectionTests.swift` | 위 로직의 테스트 |
| `Sources/RestageKitDarwin/OpenWindows.swift` | AX로 열린 창 열거. `OpenWindow` 값 타입 |
| `Sources/RestageKitDarwin/WindowCloser.swift` | 분류 결과 실행과 남은 것 보고 |
| `Sources/restage/CloseWindowsView.swift` | 체크박스 목록 뷰와 뷰모델 |
| `Sources/restage/CloseWindowsDialog.swift` | 다이얼로그 조립, 결과 알림 |

**고칠 것**

| 경로 | 변경 |
| --- | --- |
| `Sources/RestageKitDarwin/AXAttributes.swift` | `closeButton` 상수 |
| `Sources/RestageKitDarwin/AXWindow.swift` | `pressCloseButton()` |
| `Sources/restage/WorkspaceIcons.swift` | bundleID로 아이콘 찾기 |
| `Sources/restage/WorkspacePanel.swift` | 하단 행 좌우 배치, 진입 버튼 |
| `Sources/RestageKit/Resources/en.lproj/Localizable.strings` | 문자열 |
| `Sources/RestageKit/Resources/ko.lproj/Localizable.strings` | 문자열 |

**테스트 방침**

이 저장소는 순수 함수만 유닛 테스트하고, AX·AppKit 브리지는 수동 검증한다 (`Tests/RestageKitDarwinTests`에 있는 것은 `WindowCensus`, `BrowserDialect` 같은 순수 헬퍼뿐이다). 이 계획도 같은 방침을 따른다. Task 1만 TDD로 가고, Task 2~7은 컴파일 통과 후 Task 8의 수동 검증 체크리스트로 확인한다.

---

## Task 1: CloseSelection — 순수 분류·라벨 로직

**Files:**
- Create: `Sources/RestageKit/CloseSelection.swift`
- Test: `Tests/RestageKitTests/CloseSelectionTests.swift`

- [x] **Step 1: 실패하는 테스트를 쓴다**

`Tests/RestageKitTests/CloseSelectionTests.swift` 를 새로 만든다.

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

- [x] **Step 2: 실패를 확인한다**

Run: `swift test --filter CloseSelection`
Expected: 컴파일 실패. `cannot find 'CloseSelection' in scope`

- [x] **Step 3: CloseSelection을 구현한다**

`Sources/RestageKit/CloseSelection.swift` 를 새로 만든다.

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

- [x] **Step 4: 통과를 확인한다**

Run: `swift test --filter CloseSelection`
Expected: 위 12개 테스트 전부 PASS

- [x] **Step 5: 커밋**

```bash
git add Sources/RestageKit/CloseSelection.swift Tests/RestageKitTests/CloseSelectionTests.swift
git commit -m "feat: 닫을 창을 고르는 순수 로직을 추가한다"
```

---

## Task 2: AXWindow.pressCloseButton()

**Files:**
- Modify: `Sources/RestageKitDarwin/AXAttributes.swift`
- Modify: `Sources/RestageKitDarwin/AXWindow.swift`

AX 브리지라 유닛 테스트를 붙이지 않는다. Task 8의 수동 검증에서 확인한다.

- [x] **Step 1: 상수를 추가한다**

`Sources/RestageKitDarwin/AXAttributes.swift` 에서 `fullScreenButton` 줄 바로 아래에 한 줄을 넣는다.

```swift
    static let fullScreenButton = "AXFullScreenButton"
    static let closeButton = "AXCloseButton"
```

- [x] **Step 2: 닫기 버튼을 누르는 동작을 추가한다**

`Sources/RestageKitDarwin/AXWindow.swift`. `AXWindow`는 생성 시점의 메시징 타임아웃을 들고 있는다 — 버튼을 누를 때 그 값을 다시 쓰기 위해서다.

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

`windows(ofPID:)`는 `OpenWindows`(Task 3)가 넘기는 선택적 메시징 타임아웃을 받는다. 앱 요소, 각 창 요소, 그리고 그 창에서 파생되는 버튼 요소까지 — 문서상 부모에 건 타임아웃이 자식 요소까지 미친다는 보장이 없어서, 셋 다 따로 건다.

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

버튼을 누르는 동작은 `pressFullScreenButton()`과 같은 방식이라 `press(_:)` 공용 private 헬퍼로 묶는다. 버튼 요소는 창과 별개의 객체라 메시징 타임아웃을 물려받지 않으므로, `press(_:)`가 `AXWindow`에 저장된 타임아웃을 버튼에 직접 건다.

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

- [x] **Step 3: 빌드를 확인한다**

Run: `swift build`
Expected: 오류 없이 빌드 성공

- [x] **Step 4: 커밋**

```bash
git add Sources/RestageKitDarwin/AXAttributes.swift Sources/RestageKitDarwin/AXWindow.swift
git commit -m "feat: 접근성 API로 창을 닫는 동작을 추가한다"
```

---

## Task 3: OpenWindows — 열린 창 열거

**Files:**
- Create: `Sources/RestageKitDarwin/OpenWindows.swift`

`OpenWindow`는 닫을 때 쓸 `AXWindow`를 그대로 들고 있어야 하므로 `Sendable`이 아니고 `@MainActor`다. `AXWindow`가 이미 `@MainActor public struct`라 같은 규칙을 따른다.

- [x] **Step 1: 파일을 만든다**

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

`isOpen(_:)`은 창이 아직 열려 있는지 판정하는 내부 API다. `number`가 있으면 창 번호로, 없으면 제목으로 판정하고, 둘 다 없으면 "아직 열려 있다"로 본다 — 닫힘을 잘못 보고하는 쪽보다 안전하다. Task 4의 `WindowCloser`가 닫기 시도 후 이 함수로 폴링한다.

- [x] **Step 2: 빌드를 확인한다**

Run: `swift build`
Expected: 오류 없이 빌드 성공

- [x] **Step 3: 커밋**

```bash
git add Sources/RestageKitDarwin/OpenWindows.swift
git commit -m "feat: 접근성 API로 열린 창을 열거한다"
```

---

## Task 4: WindowCloser — 실행

**Files:**
- Create: `Sources/RestageKitDarwin/WindowCloser.swift`

- [x] **Step 1: 파일을 만든다**

`Sources/RestageKitDarwin/WindowCloser.swift`

앱 전체 선택은 `NSRunningApplication.terminate()`로 일반 종료를 요청한다. 시간이 지나도 살아 있으면 강제 종료하지 않고 남은 것으로 기록한다. 기존 `AppLauncher.terminate`는 `forceTerminate`로 넘어가므로 여기서 쓰지 않는다.

종료 요청은 앱을 하나씩 순서대로 처리하지 않고, 창이 전부 선택된 앱 전체에 한 번에 보낸다. `OtherAppsHider.hide()`가 모든 대상에 `hide()`를 먼저 보내고 `settle`을 한 번만 부르는 방식과 같다. 대기 한도는 둘로 나뉜다. 종료는 3초(`WindowWaiter`가 쓰는 값과 같다), 창 닫기는 1.5초다. 종료는 프로세스 하나를 통째로 정리하는 무거운 동작이라 더 길게 잡았고, 창 닫기는 닫힐 창이면 거의 즉시 닫히고 저장 대화상자가 뜬 창은 아무리 기다려도 안 닫히므로 짧게 잡아도 충분하다.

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

- [x] **Step 2: 빌드를 확인한다**

Run: `swift build`
Expected: 오류 없이 빌드 성공

- [x] **Step 3: 커밋**

```bash
git add Sources/RestageKitDarwin/WindowCloser.swift
git commit -m "feat: 고른 창을 닫고 비게 된 앱을 종료한다"
```

---

## Task 5: 문자열

**Files:**
- Modify: `Sources/RestageKit/Resources/en.lproj/Localizable.strings`
- Modify: `Sources/RestageKit/Resources/ko.lproj/Localizable.strings`

두 파일 모두 343줄이고 마지막 블록이 `/* 사용법 */`의 `cli.usage` 한 줄이다. 그 앞, `/* 초안 편집 */` 블록 다음에 새 블록을 넣는다.

- [x] **Step 1: 영어 문자열을 넣는다**

`Sources/RestageKit/Resources/en.lproj/Localizable.strings` 의 `/* 사용법 */` 줄 바로 앞에 붙인다.

```
/* 열린 창 닫기 */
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

- [x] **Step 2: 한국어 문자열을 넣는다**

`Sources/RestageKit/Resources/ko.lproj/Localizable.strings` 의 `/* 사용법 */` 줄 바로 앞에 붙인다.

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

`draft.other_desktop`("Another desktop" / "다른 데스크탑")은 이미 있으므로 새로 만들지 않고 재사용한다.

- [x] **Step 3: 두 파일의 키가 같은지 확인한다**

Run:
```bash
diff <(grep -o '^"[^"]*"' Sources/RestageKit/Resources/en.lproj/Localizable.strings | sort) <(grep -o '^"[^"]*"' Sources/RestageKit/Resources/ko.lproj/Localizable.strings | sort)
```
Expected: 출력 없음 (두 파일의 키 집합이 동일)

- [x] **Step 4: 커밋**

```bash
git add Sources/RestageKit/Resources/en.lproj/Localizable.strings Sources/RestageKit/Resources/ko.lproj/Localizable.strings
git commit -m "feat: 열린 창 닫기 문자열을 추가한다"
```

---

## Task 6: 다이얼로그 뷰

**Files:**
- Modify: `Sources/restage/WorkspaceIcons.swift`
- Create: `Sources/restage/CloseWindowsView.swift`

- [x] **Step 1: bundleID로 아이콘을 찾는 경로를 추가한다**

`Sources/restage/WorkspaceIcons.swift` 의 `private static var icons: [AppID: NSImage] = [:]` 바로 아래에 캐시를 하나 더 두고, `mark(for:)` 아래에 함수를 추가한다.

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

- [x] **Step 2: 뷰와 뷰모델을 만든다**

`Sources/restage/CloseWindowsView.swift`

`details`는 인덱스별 부가 표시(`최소화됨`, `다른 데스크탑`)를 미리 계산해 넘긴 값이다. 뷰가 `OpenWindow`를 몰라도 되게 하기 위해 클로저 대신 딕셔너리로 받는다.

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

- [x] **Step 3: 빌드를 확인한다**

Run: `swift build`
Expected: 오류 없이 빌드 성공

- [x] **Step 4: 커밋**

```bash
git add Sources/restage/WorkspaceIcons.swift Sources/restage/CloseWindowsView.swift
git commit -m "feat: 닫을 창을 고르는 목록 뷰를 추가한다"
```

---

## Task 7: 다이얼로그 조립과 패널 버튼

**Files:**
- Create: `Sources/restage/CloseWindowsDialog.swift`
- Modify: `Sources/restage/WorkspacePanel.swift`
- Modify: `Sources/restage/Prompt.swift`
- Modify: `Sources/restage/PanelStore.swift`

- [x] **Step 1: 다이얼로그를 만든다**

`Sources/restage/CloseWindowsDialog.swift`

`Prompt.confirm`은 `확인 / 대체 / 취소` 세 버튼을 이미 지원한다. 대체 버튼이 "전부 닫기"다.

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

- [x] **Step 2: Prompt.swift에 destructive 옵션을 추가한다**

`닫기`는 파괴적 동작인데 `Prompt.confirm`은 첫 버튼을 기본 버튼(Return에 반응)으로 둔 채였다. 이 다이얼로그는 목록이 전부 체크된 채로 뜨므로, Return 한 번으로 전체가 닫힐 위험이 있다. `Prompt.confirmDestructive`가 이미 쓰는 방식을 `confirm`에도 적용한다. 기본값은 `false`라 기존 호출자(`DraftDialog`)는 그대로 컴파일된다.

`Sources/restage/Prompt.swift` 의 `confirm` 함수. 지금 코드는 이렇다.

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

이렇게 바꾼다.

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

`CloseWindowsDialog.run()`은 이미 Step 1에서 `destructive: true`를 넘긴다.

- [x] **Step 3: PanelStore.swift에 실행 중 플래그를 추가한다**

패널을 닫고 `CloseWindowsDialog.run()`을 기다리는 동안 `WindowCloser.run`이 폴링하며 메인 런루프를 놓아준다. 그 틈에 메뉴바 아이콘으로 패널을 다시 열고 버튼을 한 번 더 누르면 두 번째 실행이 겹칠 수 있다. `PanelStore.run(_:)`이 `runningName`으로 같은 문제를 막는 것과 같은 방식으로 막는다.

`Sources/restage/PanelStore.swift` 의 `cycleWarning` 선언 바로 아래에 한 줄을 추가한다.

```swift
    @Published private(set) var cycleWarning: String?
    @Published var isClosingWindows = false
```

다른 `@Published` 필드와 달리 `private(set)`을 붙이지 않는다. `WorkspacePanel`이 이 값을 직접 켜고 끄기 때문이다.

- [x] **Step 4: 패널 하단을 좌우 배치로 바꾼다**

`Sources/restage/WorkspacePanel.swift` 의 `isBusy`가 닫기 실행 중도 바쁜 것으로 보게 한다. 지금 코드는 이렇다.

```swift
    private var isBusy: Bool { store.runningName != nil }
```

이렇게 바꾼다.

```swift
    private var isBusy: Bool { store.runningName != nil || store.isClosingWindows }
```

`languageRow`는 통째로 아래 세 조각으로 바꾼다. 지금 코드는 이렇다.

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

이렇게 바꾼다.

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

`store.reload()`는 부르지 않는다. 창을 닫아도 디스크의 워크스페이스 설정은 바뀌지 않는데, `reload()`는 레지스트리를 다시 읽고 전역 단축키를 전부 재등록한다. 창 닫기의 부수효과로 단축키를 다시 등록할 이유가 없다. `closeWindowsButton`은 이미 `isBusy`로 비활성화되고 `isClosingWindows`가 `@Published`라, 실행 중 패널이 다시 열려도 버튼은 비활성 상태로 그려진다 — `closeWindows()` 안에 별도의 재진입 방지 `guard`를 추가하지 않는다.

- [x] **Step 5: content가 새 이름을 쓰게 한다**

같은 파일의 `content` 안, `ForEach`/`createButton` 아래 줄을 바꾼다.

바꾸기 전.

```swift
            languageRow
        }
        .padding(12)
```

바꾼 뒤.

```swift
            bottomRow
        }
        .padding(12)
```

- [x] **Step 6: 빌드와 전체 테스트를 돌린다**

Run: `swift build && swift test`
Expected: 빌드 성공, 모든 테스트 PASS

- [x] **Step 7: CI가 도는 검사를 미리 돌린다**

`.github/workflows/ci.yml`이 이 스크립트를 돌린다. 화면에 보이는 문구가 Swift 소스에 박히면 실패한다. 이 계획의 사용자 문구는 전부 `L10n.string`을 거치므로 통과해야 한다.

Run: `scripts/check-hardcoded-strings.sh`
Expected: 종료 코드 0, 위반 목록 없음

- [x] **Step 8: 커밋**

```bash
git add Sources/restage/CloseWindowsDialog.swift Sources/restage/WorkspacePanel.swift
git commit -m "feat: 패널에서 열린 창 닫기를 실행한다"
```

---

## Task 8: 실제 앱으로 검증

**Files:** 없음. 실행과 확인만 한다.

- [ ] **Step 1: 앱 번들을 만들어 실행한다**

`scripts/make-app.sh`가 `build/restage.app`을 조립한다. 접근성 권한은 번들 단위로 붙으므로 번들로 실행해야 실제 동작과 같다.

```bash
scripts/make-app.sh && open build/restage.app
```

메뉴바에 아이콘이 뜬다. 접근성 권한을 아직 안 줬으면 시스템 설정에서 `build/restage.app`을 추가한다.

- [ ] **Step 2: 창을 준비한다**

Cursor 창 2개(서로 다른 프로젝트), Safari 창 1개, 저장하지 않은 내용이 있는 메모(TextEdit) 창 1개를 열어둔다. 창 하나는 다른 데스크탑에, 창 하나는 최소화해 둔다.

- [ ] **Step 3: 목록을 확인한다**

메뉴바 아이콘 → 패널 왼쪽 하단 "열린 창 닫기" 클릭.

확인할 것.
- 목록에 `Cursor · <프로젝트A>`, `Cursor · <프로젝트B>` 두 줄이 서로 다른 이름으로 보인다
- 각 줄에 앱 아이콘이 있다
- 최소화한 창에 "최소화됨", 다른 데스크탑의 창에 "다른 데스크탑"이 붙는다
- 헤더 카운트가 전체 개수와 같고, 체크를 해제하면 줄어든다
- restage 자신의 창은 목록에 없다

- [ ] **Step 4: 일부만 닫는다**

Safari 줄의 체크를 해제하고 "닫기"를 누른다.

확인할 것.
- Safari는 그대로 살아 있다
- Cursor는 창 두 개가 모두 선택됐으므로 앱이 종료된다
- TextEdit이 저장 여부를 묻는 대화상자를 띄운다

- [ ] **Step 5: 저장 대화상자에서 취소한다**

TextEdit 대화상자에서 취소를 누른다.

확인할 것.
- TextEdit이 살아 있고 내용이 그대로다
- restage가 "닫히지 않은 창이 있습니다" 알림에 TextEdit을 보여준다
- 패널이 다시 열린다

- [ ] **Step 6: 전체화면 창으로 반복한다**

앱 하나를 전체화면으로 만든 뒤 Step 3~4를 다시 한다. 전체화면 창도 닫히는지 확인한다.

- [ ] **Step 7: "전부 닫기"를 확인한다**

목록에서 몇 개의 체크를 해제한 뒤 "전부 닫기"를 누른다. 체크 해제와 무관하게 전부 닫히는지 확인한다.

- [ ] **Step 8: Finder를 확인한다**

Finder 창을 두 개 열고 둘 다 체크한 채로 닫는다. 창은 닫히고 Finder는 계속 실행 중인지 확인한다.

- [ ] **Step 9: 최소화된 창을 확인한다**

아무 앱의 창 하나를 최소화한 채로 목록을 연다. 그 창을 체크한 채로 닫는다.

확인할 것.
- `AXCloseButton`을 눌렀을 때 최소화된 창이 실제로 닫히는지, 반응 없이 그대로 남는지
- 남아 있다면 "닫히지 않은 창이 있습니다" 알림에 그 창이 나오는지

- [ ] **Step 10: 보조 창을 확인한다**

인스펙터 팔레트, 정보 보기(Get Info), 정보 패널(About) 같은 보조 창을 하나 띄운 채로 목록을 연다.

확인할 것.
- `AXRole`이 `AXWindow`라 그 창도 목록에 행으로 나오는지
- 나온다면 사용자 입장에서 이상하게 보이는지

- [ ] **Step 11: 빈 목록을 확인한다**

모든 앱을 닫은 상태에서 버튼을 누른다. "열린 창이 없습니다" 알림이 뜨는지 확인한다.

- [ ] **Step 12: 알림이 앞에 뜨는지 확인한다**

실행이 끝나면 macOS가 그 시점에 맨 앞에 있던 앱을 활성화한다. 닫히지 않은 창이 있어 "닫히지 않은 창이 있습니다" 알림이 뜨는 경우, 그 알림이 다른 앱의 창 뒤에 가려지지 않고 실제로 화면 맨 앞에 뜨는지 확인한다.

- [ ] **Step 13: Escape로 다이얼로그가 취소되는지 확인한다**

`NSAlert`는 버튼 제목이 "Cancel"일 때 Escape 키를 그 버튼에 자동으로 묶는다. 한국어에서는 버튼 제목이 "취소"라 이 자동 바인딩이 적용되지 않을 수 있다. 두 언어 모두에서 다이얼로그가 뜬 상태로 Escape를 눌러 취소되는지 확인한다.

- [ ] **Step 14: 결과를 기록하고 커밋한다**

Step 3~13에서 어긋난 동작이 있으면 고치고 그 커밋을 남긴다. 전부 맞으면 커밋할 것이 없다.

```bash
git status --short
```

---

## 남은 제안 (이번 범위 밖)

- `OpenWindows.regularApps()`와 `WindowSnapshot.regularApps()`가 실행 중인 일반 앱을 각자 훑는다. `WindowSnapshot`쪽이 private이고 반환 모양이 달라 이번에는 합치지 않았다. 캡처 동작을 건드릴 위험이 있어 따로 다루는 편이 낫다.
- 자주 남기는 앱을 기억해 두는 기능(예: Music은 항상 체크 해제)은 이번 범위에서 뺐다.
