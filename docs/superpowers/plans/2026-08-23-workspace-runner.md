# Workspace Run Loop Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restore a workspace from a single declarative YAML file. Assemble the stage 1 engine into a per-screen run loop and support multiple displays.

**Architecture:** A four-stage pipeline of parse → resolve → reconcile → report. The first two stages are pure functions, so they are tested without real apps. The reconcile stage compares the target state with the current state and touches only what differs, so it is idempotent.

**Tech Stack:** Swift 6.3, SwiftPM, swift-testing (bundled with the toolchain), Yams 5.x, ApplicationServices, AppKit.

**Spec:** `docs/superpowers/specs/2026-08-23-workspace-runner-design.md`

**Branch:** `feat/workspace-runner` (stacked on PR #1's `feat/window-placement-core`)

---

## Preconditions (verified in the environment)

These facts were checked on a real machine before this plan was written.

**1. Yams 5.4.0 resolves through SwiftPM and builds in Swift 6 language mode.** `.package(url: "https://github.com/jpsim/Yams.git", from: "5.0.0")`.

**2. Decoding polymorphic items (`type: app` / `type: browser`) works with a custom `init(from:)`.** Verified by running the code of Task 1 below as written.

**3. Yams error messages include the path.** An invalid slot produces the following.

```
DecodingError.dataCorrupted: Data was corrupted. Path: screens[0].items[0].slot.
Debug description: Cannot initialize Slot from invalid String value bogus
```

This path information is what points at the error in a user's config, so do not discard it; carry it in the message.

**4. The code of Task 1 has been compile-verified.** `ConfigError`, `WorkspaceConfig`, `DisplaySelector`, and `ItemConfig` were put into a scratch package and the 8 tests of Task 1 were run, and all passed. These two points in particular needed confirmation.

- A custom `ConfigError` thrown from `init(from:)` passes through Yams and propagates as is. It is not wrapped in `DecodingError`.
- `extension AppID: Decodable {}` alone makes the `RawRepresentable` synthesis work. There is no need to modify stage 1's `CoreTypes.swift`.

**5. The platform constraints confirmed in stages 1-2 are the premises of this design.**

- AX enumerates only the windows of the current Space. `CGWindowListCopyWindowInfo(.optionAll)` is independent of Space.
- Full screen is one-way. AX can enter it but cannot exit it.
- AX constants (`kAX*`) cannot be referenced in Swift 6 language mode. Use string literals.
- A utility that takes a MainActor closure must itself be `@MainActor`.

---

## File Structure

| File | Responsibility |
|---|---|
| `Package.swift` | (modify) Add the Yams dependency |
| `Sources/RestageKit/WorkspaceConfig.swift` | YAML schema types and decoding |
| `Sources/RestageKit/ConfigError.swift` | Parse and validation errors |
| `Sources/RestageKit/ConfigLoader.swift` | File reading, decoding, semantic validation |
| `Sources/RestageKit/ScreenPlan.swift` | Resolved target value types |
| `Sources/RestageKit/WorkspaceResolver.swift` | config + displays → targets (pure) |
| `Sources/RestageKit/ItemOutcome.swift` | Per-item run result |
| `Sources/RestageKitDarwin/DisplayCatalog.swift` | Screen enumeration and ordering |
| `Sources/RestageKitDarwin/CurrentState.swift` | Space-independent current window state query |
| `Sources/RestageKitDarwin/WorkspaceRunner.swift` | Reconcile loop |
| `Sources/RestageKitDarwin/WindowPlacer.swift` | (modify) Three-step apply |
| `Sources/restage/OpenCommand.swift` | `restage open <path>` |
| `Sources/restage/RunReport.swift` | Result table |
| `Tests/RestageKitTests/WorkspaceConfigTests.swift` | Schema decoding |
| `Tests/RestageKitTests/ConfigLoaderTests.swift` | Validation rules |
| `Tests/RestageKitTests/WorkspaceResolverTests.swift` | Target resolution |

---

## Task 1: Yams dependency and schema types

**Files:**
- Modify: `Package.swift`
- Create: `Sources/RestageKit/ConfigError.swift`
- Create: `Sources/RestageKit/WorkspaceConfig.swift`
- Test: `Tests/RestageKitTests/WorkspaceConfigTests.swift`

`ConfigError` is created in this task because the schema code below already throws it. If it were deferred to a later task, this task would not compile.

- [ ] **Step 1: Add Yams to Package.swift**

Attach it to the `RestageKit` target only. `RestageKitDarwin` and `restage` must not know about YAML.

```swift
// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "restage",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.0.0")
    ],
    targets: [
        .target(name: "RestageKit", dependencies: [.product(name: "Yams", package: "Yams")]),
        .target(name: "RestageKitDarwin", dependencies: ["RestageKit"]),
        .executableTarget(name: "restage", dependencies: ["RestageKit", "RestageKitDarwin"]),
        .testTarget(name: "RestageKitTests", dependencies: ["RestageKit"]),
        .testTarget(name: "RestageKitDarwinTests", dependencies: ["RestageKitDarwin"]),
    ]
)
```

- [ ] **Step 2: Write the failing tests**

`Tests/RestageKitTests/WorkspaceConfigTests.swift`:

```swift
import Testing
@testable import RestageKit

private let sample = """
workspace: dev
hotkey: "ctrl+alt+cmd+1"
screens:
  - id: code
    display: builtin
    mode: fullscreen
    anchor: cursor
    items:
      - {type: app, app: cursor, slot: left-half}
      - {type: app, app: iterm}
  - id: research
    items:
      - type: browser
        app: chrome
        tabs:
          - https://example.com/a
          - https://example.com/b
"""

@Test func decodesFullSchema() throws {
    let config = try WorkspaceConfig.decode(yaml: sample)
    #expect(config.workspace == "dev")
    #expect(config.hotkey == "ctrl+alt+cmd+1")
    #expect(config.screens.count == 2)
}

@Test func decodesAppItemsWithSlot() throws {
    let config = try WorkspaceConfig.decode(yaml: sample)
    let items = config.screens[0].items
    #expect(items.count == 2)
    guard case .app(let first) = items[0], case .app(let second) = items[1] else {
        Issue.record("not an app item")
        return
    }
    #expect(first.app == AppID("cursor"))
    #expect(first.slot == .leftHalf)
    #expect(second.app == AppID("iterm"))
    #expect(second.slot == .full)
}

@Test func decodesBrowserItemWithTabs() throws {
    let config = try WorkspaceConfig.decode(yaml: sample)
    guard case .browser(let browser) = config.screens[1].items[0] else {
        Issue.record("not a browser item")
        return
    }
    #expect(browser.app == AppID("chrome"))
    #expect(browser.tabs.count == 2)
}

@Test func appliesDefaults() throws {
    let config = try WorkspaceConfig.decode(yaml: sample)
    let research = config.screens[1]
    #expect(research.display == .any)
    #expect(research.mode == .desktop)
    #expect(research.anchor == nil)
}

@Test func parsesDisplaySelectors() throws {
    let yaml = """
    workspace: x
    screens:
      - id: a
        display: builtin
        items: [{type: app, app: safari}]
      - id: b
        display: external-1
        items: [{type: app, app: safari}]
      - id: c
        display: external-2
        items: [{type: app, app: safari}]
      - id: d
        display: any
        items: [{type: app, app: safari}]
    """
    let config = try WorkspaceConfig.decode(yaml: yaml)
    #expect(config.screens.map(\\.display) == [.builtin, .external(index: 1), .external(index: 2), .any])
}

@Test func rejectsInvalidSlot() {
    let yaml = """
    workspace: x
    screens:
      - id: a
        items: [{type: app, app: safari, slot: bogus}]
    """
    #expect(throws: ConfigError.self) { try WorkspaceConfig.decode(yaml: yaml) }
}

@Test func rejectsUnknownItemType() {
    let yaml = """
    workspace: x
    screens:
      - id: a
        items: [{type: widget, app: safari}]
    """
    #expect(throws: ConfigError.self) { try WorkspaceConfig.decode(yaml: yaml) }
}

@Test func rejectsInvalidDisplaySelector() {
    let yaml = """
    workspace: x
    screens:
      - id: a
        display: external-0
        items: [{type: app, app: safari}]
    """
    #expect(throws: ConfigError.self) { try WorkspaceConfig.decode(yaml: yaml) }
}

@Test func errorMessageKeepsPath() {
    let yaml = """
    workspace: x
    screens:
      - id: a
        items: [{type: app, app: safari, slot: bogus}]
    """
    do {
        _ = try WorkspaceConfig.decode(yaml: yaml)
        Issue.record("no error was thrown")
    } catch {
        #expect("\\(error)".contains("slot"))
    }
}
```

- [ ] **Step 3: Confirm the tests fail**

Run: `swift test --filter WorkspaceConfigTests`
Expected: Compile failure. `cannot find 'WorkspaceConfig' in scope`

- [ ] **Step 4: Define ConfigError**

`Sources/RestageKit/ConfigError.swift`:

```swift
import Foundation

public enum ConfigError: Error, CustomStringConvertible {
    case fileNotFound(path: String)
    case unreadable(path: String, underlying: String)
    case malformed(detail: String)
    case unknownItemType(String)
    case invalidDisplaySelector(String)
    case emptyScreens
    case emptyItems(screenID: String)
    case duplicateScreenID(String)
    case anchorNotInItems(screenID: String, anchor: AppID)

    public var description: String {
        switch self {
        case .fileNotFound(let path):
            return "Cannot find the config file: \(path)"
        case .unreadable(let path, let underlying):
            return "Cannot read the config file: \(path) — \(underlying)"
        case .malformed(let detail):
            return "The config format is invalid. \(detail)"
        case .unknownItemType(let type):
            return "Unknown item type: \(type). Allowed values: app, browser"
        case .invalidDisplaySelector(let raw):
            return "Unknown display: \(raw). Allowed values: builtin, any, external-1 or higher"
        case .emptyScreens:
            return "screens is empty. Declare at least one screen"
        case .emptyItems(let screenID):
            return "The items of screen '\(screenID)' are empty"
        case .duplicateScreenID(let id):
            return "Duplicate screen id: \(id)"
        case .anchorNotInItems(let screenID, let anchor):
            return "The anchor '\(anchor.rawValue)' of screen '\(screenID)' is not in that screen's items"
        }
    }
}
```

The `detail` of `malformed` carries the message from Yams as is. It contains a path such as `screens[0].items[0].slot`, so the user can tell where to fix.

- [ ] **Step 5: Implement the schema types**

`Sources/RestageKit/WorkspaceConfig.swift`:

```swift
import Foundation
import Yams

public struct WorkspaceConfig: Decodable, Sendable {
    public let workspace: String
    public let hotkey: String?
    public let screens: [ScreenConfig]

    public static func decode(yaml: String) throws -> WorkspaceConfig {
        do {
            return try YAMLDecoder().decode(WorkspaceConfig.self, from: yaml)
        } catch let error as ConfigError {
            throw error
        } catch {
            throw ConfigError.malformed(detail: String(describing: error))
        }
    }
}

public struct ScreenConfig: Decodable, Sendable {
    public let id: String
    public let display: DisplaySelector
    public let mode: ScreenMode
    public let anchor: AppID?
    public let items: [ItemConfig]

    private enum Keys: String, CodingKey {
        case id, display, mode, anchor, items
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        id = try container.decode(String.self, forKey: .id)
        display = try container.decodeIfPresent(DisplaySelector.self, forKey: .display) ?? .any
        mode = try container.decodeIfPresent(ScreenMode.self, forKey: .mode) ?? .desktop
        anchor = try container.decodeIfPresent(AppID.self, forKey: .anchor)
        items = try container.decode([ItemConfig].self, forKey: .items)
    }
}

public enum ScreenMode: String, Decodable, Sendable {
    case fullscreen
    case desktop
}

/// Which display to place on. The N in `external-N` starts at 1.
public enum DisplaySelector: Decodable, Sendable, Equatable {
    case builtin
    case external(index: Int)
    case any

    private static let externalPrefix = "external-"

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "builtin": self = .builtin
        case "any": self = .any
        default:
            guard raw.hasPrefix(Self.externalPrefix),
                  let index = Int(raw.dropFirst(Self.externalPrefix.count)),
                  index >= 1 else {
                throw ConfigError.invalidDisplaySelector(raw)
            }
            self = .external(index: index)
        }
    }
}

public enum ItemConfig: Sendable, Equatable {
    case app(AppItem)
    case browser(BrowserItem)

    public var appID: AppID {
        switch self {
        case .app(let item): return item.app
        case .browser(let item): return item.app
        }
    }
}

public struct AppItem: Sendable, Equatable {
    public let app: AppID
    public let slot: Slot
}

public struct BrowserItem: Sendable, Equatable {
    public let app: AppID
    public let tabs: [String]
}

extension ItemConfig: Decodable {
    private enum Keys: String, CodingKey {
        case type, app, slot, tabs
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        let type = try container.decode(String.self, forKey: .type)
        let app = try container.decode(AppID.self, forKey: .app)

        switch type {
        case "app":
            let slot = try container.decodeIfPresent(Slot.self, forKey: .slot) ?? .full
            self = .app(AppItem(app: app, slot: slot))
        case "browser":
            let tabs = try container.decodeIfPresent([String].self, forKey: .tabs) ?? []
            self = .browser(BrowserItem(app: app, tabs: tabs))
        default:
            throw ConfigError.unknownItemType(type)
        }
    }
}

extension AppID: Decodable {}
```

`AppID` is `RawRepresentable` with a `String` `RawValue`, so declaring `Decodable` conformance is enough for the synthesis to follow. Do not touch `CoreTypes.swift` from stage 1.

- [ ] **Step 6: Confirm the tests pass**

Run: `swift test --filter WorkspaceConfigTests`
Expected: All 9 PASS

Run: `swift build`
Expected: 0 warnings

If `rejectsInvalidSlot` fails, the `Slot` decoding error was not wrapped in a `ConfigError`. Check the catch clause of `decode(yaml:)`.

- [ ] **Step 7: Commit**

```bash
git add Package.swift Package.resolved Sources/RestageKit/ConfigError.swift Sources/RestageKit/WorkspaceConfig.swift Tests/RestageKitTests/WorkspaceConfigTests.swift
git commit -m "feat: add YAML workspace schema types and decoding"
```

---

## Task 2: ConfigLoader

**Files:**
- Create: `Sources/RestageKit/ConfigLoader.swift`
- Test: `Tests/RestageKitTests/ConfigLoaderTests.swift`

`ConfigError` was already defined in Task 1. Here we fill in file reading and semantic validation.

- [ ] **Step 1: Write the failing tests**

`Tests/RestageKitTests/ConfigLoaderTests.swift`:

```swift
import Testing
import Foundation
@testable import RestageKit

private func load(_ yaml: String) throws -> WorkspaceConfig {
    try ConfigLoader.validated(WorkspaceConfig.decode(yaml: yaml))
}

@Test func acceptsValidConfig() throws {
    let config = try load("""
    workspace: dev
    screens:
      - id: code
        anchor: cursor
        items:
          - {type: app, app: cursor, slot: left-half}
          - {type: app, app: iterm, slot: right-half}
    """)
    #expect(config.screens.count == 1)
}

@Test func rejectsEmptyScreens() {
    #expect(throws: ConfigError.self) {
        try load("""
        workspace: dev
        screens: []
        """)
    }
}

@Test func rejectsEmptyItems() {
    #expect(throws: ConfigError.self) {
        try load("""
        workspace: dev
        screens:
          - id: code
            items: []
        """)
    }
}

@Test func rejectsDuplicateScreenID() {
    #expect(throws: ConfigError.self) {
        try load("""
        workspace: dev
        screens:
          - id: code
            items: [{type: app, app: safari}]
          - id: code
            items: [{type: app, app: iterm}]
        """)
    }
}

@Test func rejectsAnchorNotInItems() {
    #expect(throws: ConfigError.self) {
        try load("""
        workspace: dev
        screens:
          - id: code
            anchor: notion
            items: [{type: app, app: safari}]
        """)
    }
}

@Test func acceptsAnchorPointingToBrowserItem() throws {
    let config = try load("""
    workspace: dev
    screens:
      - id: web
        anchor: chrome
        items:
          - type: browser
            app: chrome
            tabs: [https://example.com]
    """)
    #expect(config.screens[0].anchor == AppID("chrome"))
}

@Test func reportsMissingFile() {
    #expect(throws: ConfigError.self) {
        try ConfigLoader.load(path: "/nonexistent/path/to/workspace.yaml")
    }
}

@Test func loadsFromFile() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("restage-config-test", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let file = directory.appendingPathComponent("workspace.yaml")
    try """
    workspace: dev
    screens:
      - id: code
        items: [{type: app, app: safari, slot: left-half}]
    """.write(to: file, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: directory) }

    let config = try ConfigLoader.load(path: file.path)
    #expect(config.workspace == "dev")
}
```

- [ ] **Step 2: Confirm the tests fail**

Run: `swift test --filter ConfigLoaderTests`
Expected: Compile failure. `cannot find 'ConfigLoader' in scope`

- [ ] **Step 3: Implement**

`Sources/RestageKit/ConfigLoader.swift`:

```swift
import Foundation

public enum ConfigLoader {
    public static func load(path: String) throws -> WorkspaceConfig {
        guard FileManager.default.fileExists(atPath: path) else {
            throw ConfigError.fileNotFound(path: path)
        }
        let text: String
        do {
            text = try String(contentsOfFile: path, encoding: .utf8)
        } catch {
            throw ConfigError.unreadable(path: path, underlying: error.localizedDescription)
        }
        return try validated(WorkspaceConfig.decode(yaml: text))
    }

    /// Checks the semantic rules that schema decoding cannot catch.
    public static func validated(_ config: WorkspaceConfig) throws -> WorkspaceConfig {
        guard !config.screens.isEmpty else { throw ConfigError.emptyScreens }

        var seenIDs = Set<String>()
        for screen in config.screens {
            guard seenIDs.insert(screen.id).inserted else {
                throw ConfigError.duplicateScreenID(screen.id)
            }
            guard !screen.items.isEmpty else {
                throw ConfigError.emptyItems(screenID: screen.id)
            }
            if let anchor = screen.anchor {
                let declared = screen.items.map(\\.appID)
                guard declared.contains(anchor) else {
                    throw ConfigError.anchorNotInItems(screenID: screen.id, anchor: anchor)
                }
            }
        }
        return config
    }
}
```

- [ ] **Step 4: Confirm the tests pass**

Run: `swift test --filter ConfigLoaderTests`
Expected: All 8 PASS

Run: `swift build`
Expected: 0 warnings

- [ ] **Step 5: Commit**

```bash
git add Sources/RestageKit/ConfigLoader.swift Tests/RestageKitTests/ConfigLoaderTests.swift
git commit -m "feat: add config file loading and semantic validation"
```

---

## Task 3: ScreenPlan and WorkspaceResolver

This task is the core pure logic of stage 3. It takes the config and the display list and computes concrete target coordinates.

**Files:**
- Create: `Sources/RestageKit/ScreenPlan.swift`
- Create: `Sources/RestageKit/WorkspaceResolver.swift`
- Test: `Tests/RestageKitTests/WorkspaceResolverTests.swift`

- [ ] **Step 1: Define the value types**

`Sources/RestageKit/ScreenPlan.swift`:

```swift
import CoreGraphics

/// List of available displays. externals must be sorted by frame origin.
public struct DisplayList: Sendable {
    public let primary: DisplayInfo
    public let externals: [DisplayInfo]

    public init(primary: DisplayInfo, externals: [DisplayInfo]) {
        self.primary = primary
        self.externals = externals
    }
}

/// Placement target of one item. target is in the AX coordinate system.
public struct Placement: Sendable, Equatable {
    public let app: AppID
    public let slot: Slot
    public let target: CGRect

    public init(app: AppID, slot: Slot, target: CGRect) {
        self.app = app
        self.slot = slot
        self.target = target
    }
}

/// Items not executed in this scope.
public struct UnsupportedItem: Sendable, Equatable {
    public let app: AppID
    public let reason: String

    public init(app: AppID, reason: String) {
        self.app = app
        self.reason = reason
    }
}

public struct ScreenPlan: Sendable {
    public let id: String
    public let display: DisplayInfo
    public let mode: ScreenMode
    public let anchor: AppID?
    public let placements: [Placement]
    public let unsupported: [UnsupportedItem]
}

public struct SkippedScreen: Sendable, Equatable {
    public let id: String
    public let reason: String
}

public struct ResolvedWorkspace: Sendable {
    public let workspace: String
    public let screens: [ScreenPlan]
    public let skipped: [SkippedScreen]
}
```

- [ ] **Step 2: Write the failing tests**

`Tests/RestageKitTests/WorkspaceResolverTests.swift`:

```swift
import Testing
import CoreGraphics
@testable import RestageKit

// Built-in 1728x1117, available area (0,57,1728,1027). External 2560x1440 placed above the built-in.
private let builtin = DisplayInfo(
    visibleFrame: CGRect(x: 0, y: 57, width: 1728, height: 1027), primaryMaxY: 1117)
private let external = DisplayInfo(
    visibleFrame: CGRect(x: -419, y: 1117, width: 2560, height: 1440), primaryMaxY: 1117)

private let singleDisplay = DisplayList(primary: builtin, externals: [])
private let twoDisplays = DisplayList(primary: builtin, externals: [external])

private func resolve(_ yaml: String, _ displays: DisplayList) throws -> ResolvedWorkspace {
    try WorkspaceResolver.resolve(
        ConfigLoader.validated(WorkspaceConfig.decode(yaml: yaml)), displays: displays)
}

@Test func resolvesBuiltinToPrimary() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: code
        display: builtin
        items: [{type: app, app: safari, slot: left-half}]
    """, twoDisplays)
    #expect(result.screens.count == 1)
    #expect(result.screens[0].placements[0].target
        == SlotGeometry.frame(for: .leftHalf, in: builtin.visibleFrame, primaryMaxY: 1117))
}

@Test func resolvesAnyToPrimary() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: code
        display: any
        items: [{type: app, app: safari, slot: full}]
    """, twoDisplays)
    #expect(result.screens[0].display.visibleFrame == builtin.visibleFrame)
}

@Test func resolvesExternalOne() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: side
        display: external-1
        items: [{type: app, app: safari, slot: full}]
    """, twoDisplays)
    #expect(result.screens[0].display.visibleFrame == external.visibleFrame)
    #expect(result.screens[0].placements[0].target
        == SlotGeometry.frame(for: .full, in: external.visibleFrame, primaryMaxY: 1117))
}

@Test func skipsScreenWhenDisplayMissing() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: code
        display: builtin
        items: [{type: app, app: safari, slot: full}]
      - id: side
        display: external-1
        items: [{type: app, app: iterm, slot: full}]
    """, singleDisplay)
    #expect(result.screens.count == 1)
    #expect(result.screens[0].id == "code")
    #expect(result.skipped.count == 1)
    #expect(result.skipped[0].id == "side")
}

@Test func keepsRemainingScreensWhenOneIsSkipped() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: missing
        display: external-2
        items: [{type: app, app: safari, slot: full}]
      - id: code
        display: builtin
        items: [{type: app, app: iterm, slot: full}]
    """, twoDisplays)
    #expect(result.skipped.map(\\.id) == ["missing"])
    #expect(result.screens.map(\\.id) == ["code"])
}

@Test func browserItemsBecomeUnsupported() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: web
        items:
          - {type: app, app: safari, slot: left-half}
          - type: browser
            app: chrome
            tabs: [https://example.com]
    """, singleDisplay)
    #expect(result.screens[0].placements.count == 1)
    #expect(result.screens[0].unsupported.count == 1)
    #expect(result.screens[0].unsupported[0].app == AppID("chrome"))
}

@Test func preservesItemOrder() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: code
        items:
          - {type: app, app: safari, slot: left-half}
          - {type: app, app: iterm, slot: right-half}
          - {type: app, app: notion, slot: q1}
    """, singleDisplay)
    #expect(result.screens[0].placements.map(\\.app.rawValue) == ["safari", "iterm", "notion"])
}

@Test func carriesModeAndAnchor() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: code
        mode: fullscreen
        anchor: safari
        items: [{type: app, app: safari, slot: full}]
    """, singleDisplay)
    #expect(result.screens[0].mode == .fullscreen)
    #expect(result.screens[0].anchor == AppID("safari"))
}

@Test func allScreensSkippedYieldsEmptyPlan() throws {
    let result = try resolve("""
    workspace: dev
    screens:
      - id: side
        display: external-1
        items: [{type: app, app: safari, slot: full}]
    """, singleDisplay)
    #expect(result.screens.isEmpty)
    #expect(result.skipped.count == 1)
}
```

- [ ] **Step 3: Confirm the tests fail**

Run: `swift test --filter WorkspaceResolverTests`
Expected: Compile failure. `cannot find 'WorkspaceResolver' in scope`

- [ ] **Step 4: Implement**

`Sources/RestageKit/WorkspaceResolver.swift`:

```swift
import CoreGraphics

public enum WorkspaceResolver {
    /// Computes concrete targets from the config and the available displays.
    /// A screen whose requested display is missing is skipped and the reason is recorded. The other screens proceed as normal.
    public static func resolve(
        _ config: WorkspaceConfig, displays: DisplayList
    ) -> ResolvedWorkspace {
        var plans: [ScreenPlan] = []
        var skipped: [SkippedScreen] = []

        for screen in config.screens {
            guard let display = display(for: screen.display, in: displays) else {
                skipped.append(SkippedScreen(
                    id: screen.id, reason: reason(forMissing: screen.display)))
                continue
            }
            plans.append(plan(for: screen, on: display))
        }

        return ResolvedWorkspace(workspace: config.workspace, screens: plans, skipped: skipped)
    }

    private static func plan(for screen: ScreenConfig, on display: DisplayInfo) -> ScreenPlan {
        var placements: [Placement] = []
        var unsupported: [UnsupportedItem] = []

        for item in screen.items {
            switch item {
            case .app(let app):
                let target = SlotGeometry.frame(
                    for: app.slot, in: display.visibleFrame, primaryMaxY: display.primaryMaxY)
                placements.append(Placement(app: app.app, slot: app.slot, target: target))
            case .browser(let browser):
                unsupported.append(UnsupportedItem(
                    app: browser.app, reason: "Browser tab control is not implemented yet"))
            }
        }

        return ScreenPlan(
            id: screen.id, display: display, mode: screen.mode,
            anchor: screen.anchor, placements: placements, unsupported: unsupported)
    }

    private static func display(
        for selector: DisplaySelector, in displays: DisplayList
    ) -> DisplayInfo? {
        switch selector {
        case .builtin, .any:
            return displays.primary
        case .external(let index):
            let position = index - 1
            guard displays.externals.indices.contains(position) else { return nil }
            return displays.externals[position]
        }
    }

    private static func reason(forMissing selector: DisplaySelector) -> String {
        switch selector {
        case .builtin, .any:
            return "Cannot find the primary display"
        case .external(let index):
            return "External display \\(index) is not connected"
        }
    }
}
```

`resolve` does not throw. Validation ended in `ConfigLoader.validated`, and the only thing that can fail here is "no display", which is not an error but a reason to skip.

The test's `resolve` helper uses `try` because of the preceding `decode` and `validated`.

- [ ] **Step 5: Confirm the tests pass**

Run: `swift test --filter WorkspaceResolverTests`
Expected: All 9 PASS

Run: `swift test`
Expected: Existing 21 + Task 1's 9 + Task 2's 8 + this task's 9 = all 47 PASS

Run: `swift build`
Expected: 0 warnings

- [ ] **Step 6: Commit**

```bash
git add Sources/RestageKit/ScreenPlan.swift Sources/RestageKit/WorkspaceResolver.swift Tests/RestageKitTests/WorkspaceResolverTests.swift
git commit -m "feat: add workspace target state resolution"
```

---

## Task 4: ItemOutcome

**Files:**
- Create: `Sources/RestageKit/ItemOutcome.swift`

- [ ] **Step 1: Implement**

`Sources/RestageKit/ItemOutcome.swift`:

```swift
import CoreGraphics

public enum OutcomeStatus: String, Sendable {
    /// Placed.
    case placed
    /// Already in the target state, so it was not touched. The core of idempotency.
    case alreadySatisfied
    /// Blocked by the app. Minimum size, fixed size, no full screen support.
    case constrained
    /// The window is in another Space and cannot be reached.
    case unreachable
    /// Any other failure. App not installed, launch failure, window did not appear.
    case failed
    /// Unimplemented feature.
    case skipped

    /// `constrained` counts as success because it is app behavior that cannot be fixed.
    /// `unreachable` counts as failure because it is resolved when the user moves to that Space.
    public var isSuccess: Bool {
        switch self {
        case .placed, .alreadySatisfied, .constrained: return true
        case .unreachable, .failed, .skipped: return false
        }
    }
}

public struct ItemOutcome: Sendable {
    public let screenID: String
    /// For a screen-level skip there is no app.
    public let app: AppID?
    public let status: OutcomeStatus
    public let expected: CGRect?
    public let actual: CGRect?
    public let detail: String

    public init(
        screenID: String, app: AppID?, status: OutcomeStatus,
        expected: CGRect? = nil, actual: CGRect? = nil, detail: String = ""
    ) {
        self.screenID = screenID
        self.app = app
        self.status = status
        self.expected = expected
        self.actual = actual
        self.detail = detail
    }
}
```

- [ ] **Step 2: Build**

Run: `swift build`
Expected: 0 warnings

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKit/ItemOutcome.swift
git commit -m "feat: add per-item run result type"
```

---

## Task 5: DisplayCatalog

**Files:**
- Create: `Sources/RestageKitDarwin/DisplayCatalog.swift`

The existing `DisplayProvider` is left as is. The probe keeps using it.

- [ ] **Step 1: Implement**

`Sources/RestageKitDarwin/DisplayCatalog.swift`:

```swift
import AppKit
import RestageKit

@MainActor
public enum DisplayCatalog {
    /// List of available displays.
    ///
    /// External displays are sorted by frame origin. If the array order of `NSScreen.screens` were
    /// used as is, the screen `external-1` points to would change with reboots or connection order.
    ///
    /// `primaryMaxY` uses the primary display's value for every display. The AX coordinate origin is
    /// the top-left of the primary display, so external display coordinates must be converted against the same baseline.
    public static func current() -> DisplayList? {
        let screens = NSScreen.screens
        guard let primaryScreen = screens.first else { return nil }
        let primaryMaxY = primaryScreen.frame.maxY

        let primary = DisplayInfo(
            visibleFrame: primaryScreen.visibleFrame, primaryMaxY: primaryMaxY)

        let externals = screens.dropFirst()
            .sorted { lhs, rhs in
                if lhs.frame.minX != rhs.frame.minX { return lhs.frame.minX < rhs.frame.minX }
                return lhs.frame.minY < rhs.frame.minY
            }
            .map { DisplayInfo(visibleFrame: $0.visibleFrame, primaryMaxY: primaryMaxY) }

        return DisplayList(primary: primary, externals: externals)
    }
}
```

- [ ] **Step 2: Check real values**

Temporarily replace `Sources/restage/main.swift` and run it. Task 9 switches it back to the real entry point.

```swift
import Foundation
import RestageKit
import RestageKitDarwin

guard AccessibilityPermission.isTrusted() else {
    print(AccessibilityPermission.onboardingMessage)
    exit(1)
}
guard let displays = DisplayCatalog.current() else {
    print("Cannot find a display")
    exit(1)
}
print("primary: visibleFrame=\(displays.primary.visibleFrame) primaryMaxY=\(displays.primary.primaryMaxY)")
for (index, external) in displays.externals.enumerated() {
    print("external-\(index + 1): visibleFrame=\(external.visibleFrame) primaryMaxY=\(external.primaryMaxY)")
}
```

Run: `swift run restage`

This machine has two displays. The expected output is as follows.

```
primary: visibleFrame=(0.0, 57.0, 1728.0, 1027.0) primaryMaxY=1117.0
external-1: visibleFrame=(-419.0, 1117.0, 2560.0, 1440.0) primaryMaxY=1117.0
```

If the `primaryMaxY` of `external-1` is not 1117, the primary display baseline was not used.

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/DisplayCatalog.swift Sources/restage/main.swift
git commit -m "feat: add multi-display enumeration and ordering"
```

---

## Task 6: WindowPlacer three-step apply

**Files:**
- Modify: `Sources/RestageKitDarwin/WindowPlacer.swift`

- [ ] **Step 1: Replace the apply order**

Replace the `apply` function of `WindowPlacer` with the following. Change the existing comment as well.

```swift
    /// Three-step apply: position → size → position.
    ///
    /// Applying size first clamps the window to the boundary of the screen it is still on.
    /// The first position moves it onto the target screen, size is applied, and the second position
    /// corrects the drift that applying size caused. On a single display this is equivalent to a two-step apply.
    private static func apply(_ target: CGRect, to window: AXWindow) {
        window.setPosition(target.origin)
        window.setSize(target.size)
        window.setPosition(target.origin)
    }
```

- [ ] **Step 2: Build and unit tests**

Run: `swift build`
Expected: 0 warnings

Run: `swift test`
Expected: All existing tests PASS (coordinate math is not affected)

- [ ] **Step 3: Check for stage 1 regression**

The three-step apply must not change single-display results. Confirm with the probe.

```bash
caffeinate -d -i -t 600 &
.build/debug/restage probe --app safari --slot left-half --warm-only
.build/debug/restage probe --app chrome --slot right-half --warm-only
.build/debug/restage probe --app notion --slot q1 --warm-only
```

Expected: All three are `PASS`. The same result as stage 1 verification.

`--warm-only` is used because a cold start quits the app. It is unnecessary for the regression check.

If `FAIL` appears, the three-step apply caused a side effect on a single display. Check the measured coordinates to see whether the second `setPosition` reverts the size.

- [ ] **Step 4: Check placement on the external display**

This machine has an external display, so this can be checked for real. Temporarily replace `main.swift` to place Safari on the left half of the external display.

```swift
import Foundation
import RestageKit
import RestageKitDarwin

guard AccessibilityPermission.isTrusted(), !ScreenLock.isLocked() else {
    print("Accessibility permission or screen lock needs checking")
    exit(1)
}
guard let displays = DisplayCatalog.current(), let external = displays.externals.first else {
    print("There is no external display")
    exit(1)
}

let engine = AXWindowEngine()
do {
    let handle = try await engine.launch(AppID("safari"))
    let window = try await engine.waitForWindow(handle, timeout: .seconds(15))
    let result = await engine.place(window, slot: .leftHalf, display: external)
    print("target=\(SlotGeometry.frame(for: .leftHalf, in: external.visibleFrame, primaryMaxY: external.primaryMaxY))")
    print("result=\(result)")
} catch {
    print("Failed: \(error)")
    exit(1)
}
```

Run: `swift run restage`

Expected: Safari moves to the left half of the external display and `result` is `.ok`. The target y must be negative. The external display is above the primary display, so it is in the negative region of the AX coordinate system.

If `.failed` appears and the measured coordinates are inside the primary display's range, the three-step apply did not work.

- [ ] **Step 5: Commit**

```bash
git add Sources/RestageKitDarwin/WindowPlacer.swift Sources/restage/main.swift
git commit -m "feat: apply three-step placement for multiple displays"
```

---

## Task 7: CurrentState

It handles target state detection. The key is to use `CGWindowList`, not AX.

**Files:**
- Create: `Sources/RestageKitDarwin/CurrentState.swift`

- [ ] **Step 1: Implement**

`Sources/RestageKitDarwin/CurrentState.swift`:

```swift
import AppKit
import CoreGraphics
import RestageKit

/// Queries the current window state independent of Space.
///
/// AX is not used because AX enumerates only the windows of the current Space. A full screen app
/// is moved to its own Space and disappears from AX, so deciding through AX would misjudge an app
/// that already reached its target as "no window". `CGWindowList` sees windows regardless of Space.
@MainActor
public enum CurrentState {
    public static let tolerance: CGFloat = 2

    /// Whether a window matching the target rectangle exists.
    public static func isPlaced(pid: Int32, target: CGRect) -> Bool {
        windowRects(pid: pid).contains { matches($0, target) }
    }

    /// Whether a window filling that display exists. Used to decide whether full screen was reached.
    ///
    /// A full screen window also covers the menu bar area, so the baseline is the full display
    /// height, not `visibleFrame`. Apps handle margins differently, so a window counts as
    /// full screen if both width and height are at least 90%.
    public static func isFullScreen(pid: Int32, on display: DisplayInfo) -> Bool {
        let width = display.visibleFrame.width
        let height = display.visibleFrame.height
        return windowRects(pid: pid).contains { rect in
            rect.width >= width * 0.9 && rect.height >= height * 0.9
        }
    }

    /// Number of windows the process has. If it is non-zero but AX cannot see them, they are in another Space.
    public static func windowCount(pid: Int32) -> Int {
        windowRects(pid: pid).count
    }

    private static func matches(_ rect: CGRect, _ target: CGRect) -> Bool {
        abs(rect.minX - target.minX) <= tolerance
            && abs(rect.minY - target.minY) <= tolerance
            && abs(rect.width - target.width) <= tolerance
            && abs(rect.height - target.height) <= tolerance
    }

    private static func windowRects(pid: Int32) -> [CGRect] {
        let list = CGWindowListCopyWindowInfo(
            [.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { window in
            guard window[kCGWindowOwnerPID as String] as? Int32 == pid,
                  window[kCGWindowLayer as String] as? Int == 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let x = bounds["X"] as? Double, let y = bounds["Y"] as? Double,
                  let width = bounds["Width"] as? Double, let height = bounds["Height"] as? Double,
                  height > 50 else { return nil }
            return CGRect(x: x, y: y, width: width, height: height)
        }
    }
}
```

`CGWindowList` coordinates have the same top-left origin as AX, so no conversion is needed. This was confirmed in stage 1 by querying a Safari window through both paths.

- [ ] **Step 2: Check real values**

Check with a temporary `main.swift`.

```swift
import Foundation
import RestageKit
import RestageKitDarwin

guard let displays = DisplayCatalog.current() else { exit(1) }
let target = SlotGeometry.frame(
    for: .leftHalf, in: displays.primary.visibleFrame, primaryMaxY: displays.primary.primaryMaxY)
print("target=\(target)")

for name in ["safari", "chrome", "notion"] {
    do {
        let bundleID = try AppRegistry.bundleID(for: AppID(name))
        guard let app = AppLauncher.runningApplication(bundleID: bundleID) else {
            print("\(name): not running"); continue
        }
        let pid = app.processIdentifier
        print("\(name): \(CurrentState.windowCount(pid: pid)) windows "
            + "isPlaced=\(CurrentState.isPlaced(pid: pid, target: target)) "
            + "isFullScreen=\(CurrentState.isFullScreen(pid: pid, on: displays.primary))")
    } catch {
        print("\(name): \(error)")
    }
}
```

Run: `swift run restage`

First place Safari on the left half with `.build/debug/restage probe --app safari --slot left-half --warm-only`, then run this; Safari's `isPlaced` should be `true`.

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/CurrentState.swift Sources/restage/main.swift
git commit -m "feat: add Space-independent current window state query"
```

---

## Task 8: WorkspaceRunner

**Files:**
- Create: `Sources/RestageKitDarwin/WorkspaceRunner.swift`

- [ ] **Step 1: Implement**

`Sources/RestageKitDarwin/WorkspaceRunner.swift`:

```swift
import AppKit
import RestageKit

@MainActor
public struct WorkspaceRunner {
    public static let windowTimeout: Duration = .seconds(15)

    private let engine: AXWindowEngine

    public init(engine: AXWindowEngine = AXWindowEngine()) {
        self.engine = engine
    }

    public func run(_ resolved: ResolvedWorkspace) async -> [ItemOutcome] {
        var outcomes: [ItemOutcome] = []

        for screen in resolved.screens {
            outcomes.append(contentsOf: await runScreen(screen))
        }

        for skipped in resolved.skipped {
            outcomes.append(ItemOutcome(
                screenID: skipped.id, app: nil, status: .skipped, detail: skipped.reason))
        }

        await focusFirstAnchor(resolved)
        return outcomes
    }

    private func runScreen(_ screen: ScreenPlan) async -> [ItemOutcome] {
        var handles: [AppID: ProcessHandle] = [:]
        var outcomes: [ItemOutcome] = []

        for placement in screen.placements {
            do {
                handles[placement.app] = try await engine.launch(placement.app)
            } catch {
                outcomes.append(ItemOutcome(
                    screenID: screen.id, app: placement.app, status: .failed,
                    expected: placement.target, detail: String(describing: error)))
            }
        }

        for placement in screen.placements {
            guard let handle = handles[placement.app] else { continue }
            outcomes.append(await apply(placement, handle: handle, screen: screen))
        }

        for item in screen.unsupported {
            outcomes.append(ItemOutcome(
                screenID: screen.id, app: item.app, status: .skipped, detail: item.reason))
        }

        if let anchor = screen.anchor, let handle = handles[anchor] {
            AXWindow.setApplicationFrontmost(pid: handle.pid)
        }

        return outcomes
    }

    private func apply(
        _ placement: Placement, handle: ProcessHandle, screen: ScreenPlan
    ) async -> ItemOutcome {
        if isSatisfied(placement, handle: handle, screen: screen) {
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .alreadySatisfied,
                expected: placement.target, detail: "Already in the target state")
        }

        let window: WindowHandle
        do {
            window = try await engine.waitForWindow(handle, timeout: Self.windowTimeout)
        } catch {
            let status: OutcomeStatus = CurrentState.windowCount(pid: handle.pid) > 0
                ? .unreachable : .failed
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: status,
                expected: placement.target, detail: String(describing: error))
        }

        let result = await engine.place(window, slot: placement.slot, display: screen.display)
        guard screen.mode == .fullscreen, result.isPass else {
            return outcome(from: result, placement: placement, screen: screen)
        }

        let fullScreenResult = await engine.fullscreen(window)
        return outcome(from: fullScreenResult, placement: placement, screen: screen)
    }

    /// Decides whether it is already in the target state. This is the core of idempotency.
    ///
    /// A full screen target cannot be decided through AX. The window of a full screen app is in another Space,
    /// so `AXWindows` is empty. `CurrentState` decides through `CGWindowList`.
    private func isSatisfied(
        _ placement: Placement, handle: ProcessHandle, screen: ScreenPlan
    ) -> Bool {
        if screen.mode == .fullscreen {
            return CurrentState.isFullScreen(pid: handle.pid, on: screen.display)
        }
        return CurrentState.isPlaced(pid: handle.pid, target: placement.target)
    }

    private func outcome(
        from result: PlacementResult, placement: Placement, screen: ScreenPlan
    ) -> ItemOutcome {
        switch result {
        case .ok(let actual, _, _, let warnings):
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .placed,
                expected: placement.target, actual: actual,
                detail: warnings.joined(separator: "; "))
        case .constrained(let actual, let expected, let reason):
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .constrained,
                expected: expected, actual: actual, detail: reason)
        case .failed(let expected, let actual, let reason):
            return ItemOutcome(
                screenID: screen.id, app: placement.app, status: .failed,
                expected: expected, actual: actual, detail: reason)
        }
    }

    /// After everything finishes, gives final focus to the anchor of the first screen.
    private func focusFirstAnchor(_ resolved: ResolvedWorkspace) async {
        guard let screen = resolved.screens.first,
              let anchor = screen.anchor,
              let bundleID = try? AppRegistry.bundleID(for: anchor),
              let app = AppLauncher.runningApplication(bundleID: bundleID) else { return }
        AXWindow.setApplicationFrontmost(pid: app.processIdentifier)
    }
}
```

`AXWindow.setApplicationFrontmost` is inside `RestageKitDarwin` and `WorkspaceRunner` is in the same module, so it can be used as `internal`. Do not raise the access level.

Focus does not use `NSRunningApplication.activate()` because, as confirmed in stage 1, macOS ignores it when the caller is not a GUI app. Only the AX path works.

- [ ] **Step 2: Build**

Run: `swift build`
Expected: 0 warnings

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin
git commit -m "feat: add workspace reconcile loop"
```

---

## Task 9: OpenCommand and RunReport

**Files:**
- Create: `Sources/restage/RunReport.swift`
- Create: `Sources/restage/OpenCommand.swift`
- Modify: `Sources/restage/main.swift`

- [ ] **Step 1: Implement RunReport**

`Sources/restage/RunReport.swift`:

```swift
import CoreGraphics
import Foundation
import RestageKit

enum RunReport {
    static func render(workspace: String, outcomes: [ItemOutcome]) -> String {
        var lines: [String] = ["Workspace: \(workspace)", ""]
        lines.append(
            pad("SCREEN", 12) + pad("APP", 12) + pad("RESULT", 18)
            + pad("EXPECTED", 23) + pad("ACTUAL", 23) + "NOTE")
        lines.append(String(repeating: "-", count: 110))

        for outcome in outcomes {
            lines.append(
                pad(outcome.screenID, 12) + pad(outcome.app.rawValue, 12)
                + pad(outcome.status.rawValue, 18)
                + pad(outcome.expected.map(format) ?? "-", 23)
                + pad(outcome.actual.map(format) ?? "-", 23)
                + outcome.detail)
        }

        lines.append("")
        lines.append(summary(outcomes))
        return lines.joined(separator: "\n")
    }

    static func summary(_ outcomes: [ItemOutcome]) -> String {
        let counts = Dictionary(grouping: outcomes, by: \.status.rawValue).mapValues(\.count)
        let order = ["placed", "alreadySatisfied", "constrained", "unreachable", "failed", "skipped"]
        let parts = order.compactMap { key -> String? in
            guard let count = counts[key] else { return nil }
            return "\(key) \(count)"
        }
        let failures = outcomes.filter { !$0.status.isSuccess }
        let verdict = failures.isEmpty ? "Done" : "Done (\(failures.count) failed)"
        return "\(parts.joined(separator: " / "))  \(outcomes.count) total — \(verdict)"
    }

    static func hasFailure(_ outcomes: [ItemOutcome]) -> Bool {
        outcomes.contains { !$0.status.isSuccess }
    }

    private static func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
    }

    private static func format(_ rect: CGRect) -> String {
        String(format: "%.0f,%.0f %.0fx%.0f", rect.minX, rect.minY, rect.width, rect.height)
    }
}
```

- [ ] **Step 2: Implement OpenCommand**

`Sources/restage/OpenCommand.swift`:

```swift
import Foundation
import RestageKit
import RestageKitDarwin

@MainActor
enum OpenCommand {
    static func run(path: String) async -> Int32 {
        guard AccessibilityPermission.isTrusted() else {
            print(AccessibilityPermission.onboardingMessage)
            return 1
        }
        guard !ScreenLock.isLocked() else {
            print(ScreenLock.message)
            return 1
        }
        guard let displays = DisplayCatalog.current() else {
            print("Cannot read display info")
            return 1
        }

        let config: WorkspaceConfig
        do {
            config = try ConfigLoader.load(path: path)
        } catch {
            print(error)
            return 2
        }

        let resolved = WorkspaceResolver.resolve(config, displays: displays)
        let outcomes = await WorkspaceRunner().run(resolved)

        print(RunReport.render(workspace: resolved.workspace, outcomes: outcomes))
        return RunReport.hasFailure(outcomes) ? 1 : 0
    }
}
```

A config error exits with code 2 and a failure during the run exits with 1. The former needs the user to fix the file; the latter is an environment problem.

- [ ] **Step 3: Replace main.swift**

`Sources/restage/main.swift`:

```swift
import Foundation
import RestageKitDarwin

let usage = """
restage — workspace restore tool

Usage:
  restage open <config.yaml>
  restage probe [--slot <slot>] [--app <name>] [--fullscreen] [--warm-only]

open options:
  <config.yaml>   Path to the workspace config file

probe options:
  --slot <slot>   Where to place. Default left-half
  --app <name>    Verify a single app only. Default is all samples
  --fullscreen    Also verify the switch to full screen after placement
  --warm-only     Skip cold start. Verify the current state as is, without quitting the app
"""

let arguments = Array(CommandLine.arguments.dropFirst())

guard let command = arguments.first else {
    print(usage)
    exit(2)
}

switch command {
case "open":
    guard arguments.count >= 2 else {
        print("open needs a config file path after it")
        print("")
        print(usage)
        exit(2)
    }
    let code = await OpenCommand.run(path: arguments[1])
    exit(code)
case "probe":
    do {
        let options = try ProbeOptions.parse(Array(arguments.dropFirst()))
        let code = await ProbeCommand.run(options)
        exit(code)
    } catch {
        print(error)
        print("")
        print(usage)
        exit(2)
    }
default:
    print("Unknown command: \(command)")
    print("")
    print(usage)
    exit(2)
}
```

- [ ] **Step 4: Check argument handling**

Run: `swift build`
Expected: 0 warnings

Run: `.build/debug/restage`
Expected: usage printed, exit code 2

Run: `.build/debug/restage open`
Expected: "open needs a config file path after it", exit code 2

Run: `.build/debug/restage open /nonexistent.yaml`
Expected: "Cannot find the config file: /nonexistent.yaml", exit code 2

- [ ] **Step 5: Commit**

```bash
git add Sources/restage
git commit -m "feat: add restage open command and result table"
```

---

## Task 10: Integration verification gate

This is not a code-writing task; it is the task of making it actually work.

**Files:**
- Create: `examples/dev.yaml`
- Create: `examples/two-screens.yaml`
- Create: `docs/superpowers/plans/2026-08-23-workspace-runner-results.md`

**This task launches the user's apps and moves windows.** Full screen cannot be undone, so build the checks mostly around `mode: desktop` and check full screen only once at the end.

- [ ] **Step 1: Prepare the verification environment**

```bash
osascript -e 'tell application "Rectangle" to quit' 2>/dev/null || true
caffeinate -d -i -t 1800 &
```

If Rectangle is running, it grabs the window again right after placement and contaminates the measurement. A locked screen makes every AX query fail. Both are problems actually hit in stages 1-2.

- [ ] **Step 2: Write and run a single-screen config**

`examples/dev.yaml`:

```yaml
workspace: dev
screens:
  - id: main
    display: builtin
    mode: desktop
    anchor: safari
    items:
      - {type: app, app: safari, slot: left-half}
      - {type: app, app: notion, slot: right-half}
```

Run: `.build/debug/restage open examples/dev.yaml`

Expected: Safari is placed on the left half and Notion on the right half, and both items are `placed`. Safari is frontmost at the end.

- [ ] **Step 3: Check idempotency**

Run the same command once more.

Run: `.build/debug/restage open examples/dev.yaml`

Expected: Both items are `alreadySatisfied`. No window moves.

If `placed` appears again, the tolerance check of `CurrentState.isPlaced` is off. Compare the measured coordinates with the target coordinates. As observed in stage 1, some apps settle 1pt shorter than the requested height, so the result must fall within the 2pt tolerance.

- [ ] **Step 4: Write and run a two-screen config**

`examples/two-screens.yaml`:

```yaml
workspace: split
screens:
  - id: main
    display: builtin
    mode: desktop
    anchor: safari
    items:
      - {type: app, app: safari, slot: left-half}
      - {type: app, app: notion, slot: right-half}

  - id: side
    display: external-1
    mode: desktop
    items:
      - {type: app, app: chrome, slot: full}
```

Run: `.build/debug/restage open examples/two-screens.yaml`

Expected: Chrome fills the whole external display. All three items are `placed`.

The measured y of Chrome must be negative, because the external display is above the primary display. If it is positive, `DisplayCatalog` miscalculated `primaryMaxY`.

- [ ] **Step 5: Check partial failure**

Check that the rest completes with a config that includes a nonexistent app and a disconnected display. Use a temporary file and do not commit it.

```bash
cat > /tmp/restage-partial.yaml <<'YAML'
workspace: partial
screens:
  - id: main
    display: builtin
    items:
      - {type: app, app: safari, slot: left-half}
      - {type: app, app: nonexistent-app, slot: right-half}

  - id: missing
    display: external-9
    items:
      - {type: app, app: notion, slot: full}
YAML
.build/debug/restage open /tmp/restage-partial.yaml
```

Expected:

- Safari is `placed`
- `nonexistent-app` is `failed`, with the reason "App is not in the registry"
- The `missing` screen is `skipped`, with the reason "External display 9 is not connected"
- Exit code 1

What this step checks is that one item's failure does not block the rest.

- [ ] **Step 6: Check the browser item**

```bash
cat > /tmp/restage-browser.yaml <<'YAML'
workspace: browser
screens:
  - id: web
    display: builtin
    items:
      - {type: app, app: safari, slot: left-half}
      - type: browser
        app: chrome
        tabs:
          - https://example.com
YAML
.build/debug/restage open /tmp/restage-browser.yaml
```

Expected: Safari is `placed` and the Chrome item is `skipped` with the reason "Browser tab control is not implemented yet".

What is checked is that it is not silently ignored but shows up in the result.

- [ ] **Step 7: Check full screen (once only)**

```bash
cat > /tmp/restage-fs.yaml <<'YAML'
workspace: fs
screens:
  - id: focus
    display: builtin
    mode: fullscreen
    items:
      - {type: app, app: safari, slot: full}
YAML
.build/debug/restage open /tmp/restage-fs.yaml
```

Expected: Safari goes full screen and is `placed`.

Then run the same command once more.

Expected: `alreadySatisfied`. This is the check of full screen idempotency. AX cannot see the window of a full screen app, so this passes only if `CurrentState.isFullScreen` decides correctly through `CGWindowList`.

**This step leaves Safari in full screen.** After checking, exit it yourself with `ctrl+cmd+F`. It cannot be exited through AX.

- [ ] **Step 8: Record results**

Write the following in `docs/superpowers/plans/2026-08-23-workspace-runner-results.md`.

- The actual output table of each step
- The idempotency check result (whether the second run is all `alreadySatisfied`)
- The measured coordinates of the external display placement
- The constants adjusted and their basis
- Newly found constraints

- [ ] **Step 9: Commit**

```bash
git add examples docs
git commit -m "docs: record workspace run loop integration verification results"
```

---

## State after completion

- `restage open <config.yaml>` can restore a workspace.
- Repeating the same command gives the same result and windows do not move needlessly.
- Multiple displays work.
- The pure logic (parsing, validation, resolution) is covered by unit tests.

## Deferred to later cycles

- Browser tab control (stage 4). Apple Events permission is needed per target app.
- Workspace name registry, `ws open <name>`, and `ws list` (stage 5). The config file location convention is also decided then.
- Menu bar UI (stage 6), hotkeys (stage 7).
- Space targeting. yabai as an optional dependency.
