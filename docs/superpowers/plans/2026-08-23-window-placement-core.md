# Window Placement Engine Core Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build an engine core that places a given app in a given slot and switches it to native full screen, and pass both cold and warm start on 10 verification samples.

**Architecture:** Swift Package with three layers. `RestageKit` holds OS-agnostic interfaces and pure coordinate math, `RestageKitDarwin` holds the AX/NSWorkspace implementation, and `restage` is the executable entry point with the probe harness. Verification runs through the shipped binary's own `probe` subcommand, not XCTest.

**Tech Stack:** Swift 6.3, SwiftPM, swift-testing (bundled with the toolchain), ApplicationServices (AXUIElement), AppKit (NSWorkspace/NSScreen). No external package dependencies.

**Spec:** `docs/superpowers/specs/2026-08-23-window-placement-core-design.md`

---

## Preconditions (verified in the environment)

These facts were checked on a real machine before this plan was written. They are recorded so you do not lose time on them during implementation.

**1. swift-testing works without external dependencies.** The combination of `// swift-tools-version:6.0`, `import Testing`, and `@Test` / `#expect` passes under `swift test`. There is no reason to use XCTest.

**2. AX constants cannot be used under Swift 6 strict concurrency.** `kAXTrustedCheckOptionPrompt`, `kAXPositionAttribute`, and the like are declared as `extern CFStringRef` in the C headers and imported into Swift as global `var`s. Referencing them in Swift 6 language mode produces the following **error**.

```
error: reference to var 'kAXTrustedCheckOptionPrompt' is not concurrency-safe
       because it involves shared mutable state
```

So **write every AX attribute name as a string literal.** The `AXAttributes` enum in this plan collects those literals in one place.

**3. Do not wrap `AXValueGetValue` in a generic `inout T`.** It produces the following warning.

```
warning: forming 'UnsafeMutableRawPointer' to a variable of type 'T';
         this is likely incorrect because 'T' may contain an object reference
```

Write separate concrete-type accessors for `CGPoint` and `CGSize`.

**4. Accessibility permission is currently not granted.** At check time `AXIsProcessTrustedWithOptions` returned `false`, and `AXUIElementCopyAttributeValue` returned `-25211` (`kAXErrorAPIDisabled`). Task 1 must resolve this first, or every later verification is meaningless.

**5. Permission is attributed to the app that started the process.** An unsigned binary built with SwiftPM gets a new code-signing hash on every rebuild, so a per-binary approval does not persist. A binary run from a terminal instead inherits that **terminal app's** approval. During development, grant Accessibility permission to iTerm and make `swift run` from iTerm the default path.

**6. The name `WindowRef` cannot be used.** Carbon (HIToolbox) defines a type with the same name, so any file that imports `ApplicationServices` fails with the following error.

```
error: 'WindowRef' is ambiguous for type lookup in this context
```

This plan uses the name `WindowHandle`.

**7. `Polling` must be `@MainActor`.** All callers are MainActor-isolated types, so passing a closure to a non-isolated utility produces the following error.

```
error: sending value of non-Sendable type '() -> CGRect?' risks causing data races
```

**8. The code in this plan has been compile-verified.** All Swift code in Tasks 1-12 and 14 was put into a scratch package and built with `swift build`, with **0 errors and 0 warnings**. The 11 tests in Task 2 were also run and all passed. So if you hit a compile problem other than items 5-7 above, you did not copy the plan as written.

---

## File Structure

| File | Responsibility |
|---|---|
| `Package.swift` | Target definitions, deployment target macOS 13 |
| `Sources/RestageKit/Slot.swift` | slot enum |
| `Sources/RestageKit/SlotGeometry.swift` | slot to coordinate math and coordinate-system conversion (pure functions) |
| `Sources/RestageKit/CoreTypes.swift` | `AppID`, `ProcessHandle`, `DisplayInfo`, `WindowHandle` |
| `Sources/RestageKit/PlacementResult.swift` | Placement result value type |
| `Sources/RestageKit/EngineError.swift` | Engine error type |
| `Sources/RestageKit/WindowEngine.swift` | Engine protocol |
| `Sources/RestageKitDarwin/AXAttributes.swift` | AX attribute name string constants |
| `Sources/RestageKitDarwin/AXWindow.swift` | Wrapper for `AXUIElement` attribute access |
| `Sources/RestageKitDarwin/AccessibilityPermission.swift` | Permission check and onboarding message |
| `Sources/RestageKitDarwin/AppRegistry.swift` | Logical app name to bundle ID |
| `Sources/RestageKitDarwin/Polling.swift` | Shared polling utility |
| `Sources/RestageKitDarwin/AppLauncher.swift` | App launch and existing-process detection |
| `Sources/RestageKitDarwin/DisplayProvider.swift` | `NSScreen` → `DisplayInfo` |
| `Sources/RestageKitDarwin/WindowWaiter.swift` | Polling wait for a window to appear |
| `Sources/RestageKitDarwin/WindowPlacer.swift` | Placement convergence loop |
| `Sources/RestageKitDarwin/FullScreenController.swift` | Enter/exit full screen |
| `Sources/RestageKitDarwin/AXWindowEngine.swift` | Assembles the components above |
| `Sources/restage/ProbeReport.swift` | Result table assembly and output |
| `Sources/restage/ProbeCommand.swift` | Probe run flow and argument parsing |
| `Sources/restage/main.swift` | Entry point |
| `Tests/RestageKitTests/SlotGeometryTests.swift` | Coordinate math verification |
| `Tests/RestageKitDarwinTests/AppRegistryTests.swift` | bundle ID mapping verification |

---

## Task 1: Package scaffolding and Accessibility permission

**Files:**
- Create: `Package.swift`
- Create: `Sources/RestageKit/Placeholder.swift`
- Create: `Sources/RestageKitDarwin/AccessibilityPermission.swift`
- Create: `Sources/restage/main.swift`

- [ ] **Step 1: Write Package.swift**

```swift
// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "restage",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "RestageKit"),
        .target(name: "RestageKitDarwin", dependencies: ["RestageKit"]),
        .executableTarget(name: "restage", dependencies: ["RestageKit", "RestageKitDarwin"]),
        .testTarget(name: "RestageKitTests", dependencies: ["RestageKit"]),
        .testTarget(name: "RestageKitDarwinTests", dependencies: ["RestageKitDarwin"]),
    ]
)
```

- [ ] **Step 2: Add minimal files so the empty targets build**

`Sources/RestageKit/Placeholder.swift`:

```swift
public enum RestageKit {
    public static let version = "0.1.0"
}
```

- [ ] **Step 3: Implement AccessibilityPermission**

`Sources/RestageKitDarwin/AccessibilityPermission.swift`:

```swift
import ApplicationServices

public enum AccessibilityPermission {
    public static let settingsDeepLink =
        "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

    public static func isTrusted() -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": false] as CFDictionary)
    }

    public static func requestIfNeeded() -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    public static var onboardingMessage: String {
        """
        Accessibility permission is required.

        Open System Settings > Privacy & Security > Accessibility,
        add the terminal app that ran this command (for example iTerm), and turn it on.

        \(settingsDeepLink)
        """
    }
}
```

`AXTrustedCheckOptionPrompt` is written as a literal because of precondition 2. Using the `kAXTrustedCheckOptionPrompt` constant does not compile.

- [ ] **Step 4: Put only the permission check in main.swift**

`Sources/restage/main.swift`:

```swift
import RestageKitDarwin

if AccessibilityPermission.isTrusted() {
    print("accessibility: granted")
} else {
    print(AccessibilityPermission.onboardingMessage)
    _ = AccessibilityPermission.requestIfNeeded()
}
```

- [ ] **Step 5: Build and run**

Run: `swift run restage`
Expected (permission not granted): The onboarding message is printed and the system prompt appears.

- [ ] **Step 6: Re-run after granting permission**

In System Settings > Privacy & Security > Accessibility, add the running terminal app and turn it on. Quit the terminal app completely and reopen it (TCC changes take effect after a process restart).

Run: `swift run restage`
Expected: `accessibility: granted`

**Do not move to the next task until this output appears.** Without permission every later AX call returns `-25211`, and debugging in that state means chasing bugs that do not exist.

- [ ] **Step 7: Commit**

```bash
git add Package.swift Sources
git commit -m "feat: add package scaffolding and accessibility permission check"
```

---

## Task 2: Slot coordinate math

Only this task uses true TDD. It is a pure function and boundary conditions are easy to get wrong.

**Files:**
- Create: `Sources/RestageKit/Slot.swift`
- Create: `Sources/RestageKit/SlotGeometry.swift`
- Test: `Tests/RestageKitTests/SlotGeometryTests.swift`

**Coordinate system conventions** (understand these before implementing):

- The input `visibleFrame` is `NSScreen.visibleFrame`. It has a **bottom-left origin** and y increases upward. The menu bar and Dock areas are already excluded.
- The input `primaryMaxY` is `NSScreen.screens[0].frame.maxY`, the top edge of the primary display.
- The output is in the **AX coordinate system**: top-left origin, y increases downward. The conversion is `axY = primaryMaxY - cocoaRect.maxY`.
- Quadrant names follow reading order. `q1` top-left, `q2` top-right, `q3` bottom-left, `q4` bottom-right.
- When a split has an odd size, the leftover 1pt goes to the left and top.
- `centered` places the window in the center at 2/3 of the `visibleFrame` width and height.

- [ ] **Step 1: Write the failing tests**

`Tests/RestageKitTests/SlotGeometryTests.swift`:

```swift
import Testing
import CoreGraphics
@testable import RestageKit

// Assumes one primary display, 1440x900, Dock 70pt at the bottom, menu bar 25pt at the top.
// frame       = (0, 0, 1440, 900)   Cocoa coordinates
// visibleFrame = (0, 70, 1440, 805) Cocoa coordinates
private let vf = CGRect(x: 0, y: 70, width: 1440, height: 805)
private let primaryMaxY: CGFloat = 900

@Test func fullFillsVisibleFrameInAXCoordinates() {
    let r = SlotGeometry.frame(for: .full, in: vf, primaryMaxY: primaryMaxY)
    #expect(r == CGRect(x: 0, y: 25, width: 1440, height: 805))
}

@Test func leftHalfTakesLeftSide() {
    let r = SlotGeometry.frame(for: .leftHalf, in: vf, primaryMaxY: primaryMaxY)
    #expect(r == CGRect(x: 0, y: 25, width: 720, height: 805))
}

@Test func rightHalfStartsAtMidpoint() {
    let r = SlotGeometry.frame(for: .rightHalf, in: vf, primaryMaxY: primaryMaxY)
    #expect(r == CGRect(x: 720, y: 25, width: 720, height: 805))
}

@Test func oddWidthGivesExtraPixelToLeft() {
    let odd = CGRect(x: 0, y: 70, width: 1441, height: 805)
    let left = SlotGeometry.frame(for: .leftHalf, in: odd, primaryMaxY: primaryMaxY)
    let right = SlotGeometry.frame(for: .rightHalf, in: odd, primaryMaxY: primaryMaxY)
    #expect(left.width == 721)
    #expect(right.width == 720)
    #expect(left.maxX == right.minX)
}

@Test func topHalfIsAtSmallerAXY() {
    let r = SlotGeometry.frame(for: .topHalf, in: vf, primaryMaxY: primaryMaxY)
    #expect(r == CGRect(x: 0, y: 25, width: 1440, height: 403))
}

@Test func bottomHalfFollowsTopHalf() {
    let top = SlotGeometry.frame(for: .topHalf, in: vf, primaryMaxY: primaryMaxY)
    let bottom = SlotGeometry.frame(for: .bottomHalf, in: vf, primaryMaxY: primaryMaxY)
    #expect(bottom.minY == top.maxY)
    #expect(top.height + bottom.height == vf.height)
}

@Test func oddHeightGivesExtraPixelToTop() {
    let odd = CGRect(x: 0, y: 70, width: 1440, height: 805)
    let top = SlotGeometry.frame(for: .topHalf, in: odd, primaryMaxY: primaryMaxY)
    let bottom = SlotGeometry.frame(for: .bottomHalf, in: odd, primaryMaxY: primaryMaxY)
    #expect(top.height == 403)
    #expect(bottom.height == 402)
}

@Test func quadrantsTileTheVisibleFrame() {
    let q1 = SlotGeometry.frame(for: .q1, in: vf, primaryMaxY: primaryMaxY)
    let q2 = SlotGeometry.frame(for: .q2, in: vf, primaryMaxY: primaryMaxY)
    let q3 = SlotGeometry.frame(for: .q3, in: vf, primaryMaxY: primaryMaxY)
    let q4 = SlotGeometry.frame(for: .q4, in: vf, primaryMaxY: primaryMaxY)

    #expect(q1.minX == 0 && q1.minY == 25)          // top-left
    #expect(q2.minX == 720 && q2.minY == 25)        // top-right
    #expect(q3.minX == 0 && q3.minY == q1.maxY)     // bottom-left
    #expect(q4.minX == 720 && q4.minY == q2.maxY)   // bottom-right

    let area = q1.width * q1.height + q2.width * q2.height
             + q3.width * q3.height + q4.width * q4.height
    #expect(area == vf.width * vf.height)
}

@Test func centeredIsTwoThirdsAndCentered() {
    let r = SlotGeometry.frame(for: .centered, in: vf, primaryMaxY: primaryMaxY)
    #expect(r.width == 960)
    #expect(r.height == 537)
    #expect(r.midX == vf.midX)
}

@Test func dockOnLeftShiftsOrigin() {
    // Dock on the left, 80pt: visibleFrame starts at x=80 and only the menu bar is excluded at the top
    let leftDock = CGRect(x: 80, y: 0, width: 1360, height: 875)
    let r = SlotGeometry.frame(for: .leftHalf, in: leftDock, primaryMaxY: primaryMaxY)
    #expect(r.minX == 80)
    #expect(r.width == 680)
    #expect(r.minY == 25)
}

@Test func secondaryDisplayAboveOriginGetsNegativeAXY() {
    // External monitor placed above the primary display: Cocoa y is 900 or more
    let above = CGRect(x: 0, y: 900, width: 1920, height: 1080)
    let r = SlotGeometry.frame(for: .full, in: above, primaryMaxY: primaryMaxY)
    #expect(r.minY == -1080)
}
```

- [ ] **Step 2: Confirm the tests fail**

Run: `swift test --filter SlotGeometryTests`
Expected: Compile failure. `cannot find 'SlotGeometry' in scope`

- [ ] **Step 3: Implement the Slot enum**

`Sources/RestageKit/Slot.swift`:

```swift
public enum Slot: String, CaseIterable, Sendable {
    case full
    case leftHalf = "left-half"
    case rightHalf = "right-half"
    case topHalf = "top-half"
    case bottomHalf = "bottom-half"
    case q1
    case q2
    case q3
    case q4
    case centered
}
```

- [ ] **Step 4: Implement SlotGeometry**

`Sources/RestageKit/SlotGeometry.swift`:

```swift
import CoreGraphics

public enum SlotGeometry {
    private static let centeredRatio: CGFloat = 2.0 / 3.0

    /// Converts a slot to a rectangle in the AX coordinate system (top-left origin).
    /// - Parameters:
    ///   - visibleFrame: `NSScreen.visibleFrame`. Cocoa coordinate system (bottom-left origin).
    ///   - primaryMaxY: `NSScreen.screens[0].frame.maxY`. Baseline for the coordinate conversion.
    public static func frame(for slot: Slot, in visibleFrame: CGRect, primaryMaxY: CGFloat) -> CGRect {
        toAX(cocoaFrame(for: slot, in: visibleFrame), primaryMaxY: primaryMaxY)
    }

    private static func cocoaFrame(for slot: Slot, in vf: CGRect) -> CGRect {
        let leftWidth = (vf.width / 2).rounded(.up)
        let rightWidth = vf.width - leftWidth
        let topHeight = (vf.height / 2).rounded(.up)
        let bottomHeight = vf.height - topHeight
        let topY = vf.maxY - topHeight

        switch slot {
        case .full:
            return vf
        case .leftHalf:
            return CGRect(x: vf.minX, y: vf.minY, width: leftWidth, height: vf.height)
        case .rightHalf:
            return CGRect(x: vf.minX + leftWidth, y: vf.minY, width: rightWidth, height: vf.height)
        case .topHalf:
            return CGRect(x: vf.minX, y: topY, width: vf.width, height: topHeight)
        case .bottomHalf:
            return CGRect(x: vf.minX, y: vf.minY, width: vf.width, height: bottomHeight)
        case .q1:
            return CGRect(x: vf.minX, y: topY, width: leftWidth, height: topHeight)
        case .q2:
            return CGRect(x: vf.minX + leftWidth, y: topY, width: rightWidth, height: topHeight)
        case .q3:
            return CGRect(x: vf.minX, y: vf.minY, width: leftWidth, height: bottomHeight)
        case .q4:
            return CGRect(x: vf.minX + leftWidth, y: vf.minY, width: rightWidth, height: bottomHeight)
        case .centered:
            let width = (vf.width * centeredRatio).rounded()
            let height = (vf.height * centeredRatio).rounded()
            return CGRect(
                x: vf.minX + ((vf.width - width) / 2).rounded(),
                y: vf.minY + ((vf.height - height) / 2).rounded(),
                width: width,
                height: height)
        }
    }

    /// Converts the Cocoa coordinate system (bottom-left origin, y up) to the AX coordinate system (top-left origin, y down).
    /// This conversion formula must exist only in this function across the whole project.
    private static func toAX(_ rect: CGRect, primaryMaxY: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryMaxY - rect.maxY, width: rect.width, height: rect.height)
    }
}
```

- [ ] **Step 5: Confirm the tests pass**

Run: `swift test --filter SlotGeometryTests`
Expected: All 11 tests PASS

If a test fails, fix the formula, not the expected values. The expected values above are derived directly from the coordinate conventions.

- [ ] **Step 6: Commit**

```bash
git add Sources/RestageKit/Slot.swift Sources/RestageKit/SlotGeometry.swift Tests/RestageKitTests
git commit -m "feat: add slot coordinate math and AX coordinate conversion"
```

---

## Task 3: Core value types and engine protocol

**Files:**
- Create: `Sources/RestageKit/CoreTypes.swift`
- Create: `Sources/RestageKit/PlacementResult.swift`
- Create: `Sources/RestageKit/EngineError.swift`
- Create: `Sources/RestageKit/WindowEngine.swift`
- Delete: `Sources/RestageKit/Placeholder.swift`

- [ ] **Step 1: Define the value types**

`Sources/RestageKit/CoreTypes.swift`:

```swift
import CoreGraphics

/// Logical app identifier. OS-specific values such as a bundle ID do not belong here.
public struct AppID: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
}

public struct ProcessHandle: Sendable {
    public let pid: Int32
    /// true if launched fresh in this run, false if an existing process was found.
    public let wasLaunched: Bool

    public init(pid: Int32, wasLaunched: Bool) {
        self.pid = pid
        self.wasLaunched = wasLaunched
    }
}

public struct DisplayInfo: Sendable {
    /// Available area in the Cocoa coordinate system (bottom-left origin). Excludes the menu bar and Dock.
    public let visibleFrame: CGRect
    /// Top edge of the primary display. Baseline for the AX coordinate conversion.
    public let primaryMaxY: CGFloat

    public init(visibleFrame: CGRect, primaryMaxY: CGFloat) {
        self.visibleFrame = visibleFrame
        self.primaryMaxY = primaryMaxY
    }
}

/// Opaque reference to a window. The implementation hides the OS-specific handle.
///
/// Why the name is not `WindowRef`: Carbon (HIToolbox) defines a type with the same name,
/// and files that import ApplicationServices get the error 'WindowRef is ambiguous for type lookup'.
///
/// Why `@MainActor`: the implementation holds an AXUIElement, which cannot cross an actor boundary.
/// Leaving the protocol non-isolated makes the AXWindow conformance fail with an isolation mismatch error.
@MainActor
public protocol WindowHandle {
    /// Current rectangle in the AX coordinate system. nil if the query fails.
    var currentFrame: CGRect? { get }
    /// Whether the window is visible in the primary display's current Space.
    var isOnActiveSpace: Bool { get }
}
```

- [ ] **Step 2: Define the result types**

`Sources/RestageKit/PlacementResult.swift`:

```swift
import CoreGraphics

public enum PlacementResult: Sendable {
    /// The target coordinates were reached. If warnings is non-empty, attention is needed but it is not a failure.
    case ok(actual: CGRect, attempts: Int, elapsed: Duration, warnings: [String])

    /// The target cannot be reached because of the app's minimum size constraint. Counted as a pass.
    case constrained(actual: CGRect, expected: CGRect, minSize: CGSize)

    /// The target was not reached and the cause is not a minimum size constraint.
    case failed(expected: CGRect, actual: CGRect?, reason: String)

    public var isPass: Bool {
        switch self {
        case .ok, .constrained: return true
        case .failed: return false
        }
    }

    public var label: String {
        switch self {
        case .ok(_, _, _, let warnings): return warnings.isEmpty ? "PASS" : "WARN"
        case .constrained: return "CONSTRAINED"
        case .failed: return "FAIL"
        }
    }
}
```

- [ ] **Step 3: Define the error type**

`Sources/RestageKit/EngineError.swift`:

```swift
public enum EngineError: Error, CustomStringConvertible {
    case accessibilityNotTrusted
    case unknownApp(AppID)
    case applicationNotFound(bundleID: String)
    case launchFailed(bundleID: String, underlying: String)
    case windowTimeout(pid: Int32, seconds: Double)
    case axDisabled

    public var description: String {
        switch self {
        case .accessibilityNotTrusted:
            return "Accessibility permission is missing. Approve this terminal app in System Settings."
        case .unknownApp(let id):
            return "App is not in the registry: \(id.rawValue)"
        case .applicationNotFound(let bundleID):
            return "App is not installed: \(bundleID)"
        case .launchFailed(let bundleID, let underlying):
            return "Launch failed: \(bundleID) — \(underlying)"
        case .windowTimeout(let pid, let seconds):
            return "No window appeared within \(seconds) seconds (pid \(pid))"
        case .axDisabled:
            return "The AX API is disabled (kAXErrorAPIDisabled). Check the Accessibility permission."
        }
    }
}
```

- [ ] **Step 4: Define the engine protocol**

`Sources/RestageKit/WindowEngine.swift`:

```swift
@MainActor
public protocol WindowEngine {
    func launch(_ app: AppID) async throws -> ProcessHandle
    func waitForWindow(_ handle: ProcessHandle, timeout: Duration) async throws -> WindowHandle
    func place(_ window: WindowHandle, slot: Slot, display: DisplayInfo) async -> PlacementResult
    func fullscreen(_ window: WindowHandle) async -> PlacementResult
}
```

`launch` is `async` because `NSWorkspace.openApplication` is an asynchronous API. The synchronous variant is completion-handler based, and waiting for it on the MainActor with a semaphore deadlocks.

`@MainActor` is applied so that AX and AppKit calls are tied to one actor and pass Swift 6's Sendable checks without workarounds. `AXUIElement` is not Sendable, so passing it across an actor boundary does not compile.

- [ ] **Step 5: Remove placeholders and build**

```bash
rm Sources/RestageKit/Placeholder.swift
swift build
```

Expected: Build succeeds

- [ ] **Step 6: Commit**

```bash
git add -A Sources/RestageKit
git commit -m "feat: define engine protocol and core value types"
```

---

## Task 4: AXWindow wrapper

Direct `AXUIElement` calls exist only in this file.

**Files:**
- Create: `Sources/RestageKitDarwin/AXAttributes.swift`
- Create: `Sources/RestageKitDarwin/AXWindow.swift`

- [ ] **Step 1: Define the attribute name constants**

`Sources/RestageKitDarwin/AXAttributes.swift`:

```swift
/// AX attribute names. Under Swift 6 strict concurrency the `kAX*` global constants
/// produce a 'not concurrency-safe' error, so they are defined as literals.
enum AXAttributes {
    static let windows = "AXWindows"
    static let role = "AXRole"
    static let position = "AXPosition"
    static let size = "AXSize"
    static let minSize = "AXMinSize"
    static let minimized = "AXMinimized"
    static let fullScreen = "AXFullScreen"
    static let fullScreenButton = "AXFullScreenButton"
    static let windowRole = "AXWindow"
    static let pressAction = "AXPress"
}
```

- [ ] **Step 2: Implement AXWindow**

`Sources/RestageKitDarwin/AXWindow.swift`:

```swift
import ApplicationServices
import CoreGraphics
import RestageKit

@MainActor
public struct AXWindow: WindowHandle {
    let element: AXUIElement

    init(element: AXUIElement) {
        self.element = element
    }

    /// The process's window list. The first entry is the most recently active window.
    /// Throws EngineError.axDisabled if AX is disabled.
    static func windows(ofPID pid: Int32) throws -> [AXWindow] {
        let app = AXUIElementCreateApplication(pid)
        var raw: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, AXAttributes.windows as CFString, &raw)

        if status == .apiDisabled { throw EngineError.axDisabled }
        guard status == .success, let list = raw as? [AXUIElement] else { return [] }
        return list.map(AXWindow.init(element:))
    }

    // MARK: Queries

    public var currentFrame: CGRect? {
        guard let origin = point(AXAttributes.position),
              let extent = size(AXAttributes.size) else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    public var isOnActiveSpace: Bool {
        // A window that appears in the AX tree and whose size can be read is treated as being in the current Space.
        // For a window in another Space, the AXPosition query fails or returns off-screen coordinates.
        currentFrame != nil
    }

    var role: String? { string(AXAttributes.role) }
    var minSize: CGSize? { size(AXAttributes.minSize) }
    var isMinimized: Bool { bool(AXAttributes.minimized) ?? false }
    var isFullScreen: Bool { bool(AXAttributes.fullScreen) ?? false }
    var hasFullScreenButton: Bool { rawAttribute(AXAttributes.fullScreenButton) != nil }

    // MARK: Setters

    @discardableResult
    func setPosition(_ value: CGPoint) -> Bool {
        var mutable = value
        guard let axValue = AXValueCreate(.cgPoint, &mutable) else { return false }
        return AXUIElementSetAttributeValue(
            element, AXAttributes.position as CFString, axValue) == .success
    }

    @discardableResult
    func setSize(_ value: CGSize) -> Bool {
        var mutable = value
        guard let axValue = AXValueCreate(.cgSize, &mutable) else { return false }
        return AXUIElementSetAttributeValue(
            element, AXAttributes.size as CFString, axValue) == .success
    }

    @discardableResult
    func setMinimized(_ value: Bool) -> Bool {
        AXUIElementSetAttributeValue(
            element, AXAttributes.minimized as CFString, value as CFTypeRef) == .success
    }

    @discardableResult
    func setFullScreen(_ value: Bool) -> Bool {
        AXUIElementSetAttributeValue(
            element, AXAttributes.fullScreen as CFString, value as CFTypeRef) == .success
    }

    @discardableResult
    func pressFullScreenButton() -> Bool {
        guard let raw = rawAttribute(AXAttributes.fullScreenButton),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return false }
        let button = unsafeDowncast(raw, to: AXUIElement.self)
        return AXUIElementPerformAction(button, AXAttributes.pressAction as CFString) == .success
    }

    // MARK: Low-level accessors
    // Wrapping AXValueGetValue in a generic inout produces the warning 'forming UnsafeMutableRawPointer to
    // a variable of type T', so the accessors are split by concrete type.

    private func rawAttribute(_ attribute: String) -> CFTypeRef? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &raw) == .success
        else { return nil }
        return raw
    }

    private func axValue(_ attribute: String) -> AXValue? {
        guard let raw = rawAttribute(attribute),
              CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        return unsafeDowncast(raw, to: AXValue.self)
    }

    private func point(_ attribute: String) -> CGPoint? {
        guard let value = axValue(attribute) else { return nil }
        var result = CGPoint.zero
        guard AXValueGetValue(value, .cgPoint, &result) else { return nil }
        return result
    }

    private func size(_ attribute: String) -> CGSize? {
        guard let value = axValue(attribute) else { return nil }
        var result = CGSize.zero
        guard AXValueGetValue(value, .cgSize, &result) else { return nil }
        return result
    }

    private func string(_ attribute: String) -> String? {
        rawAttribute(attribute) as? String
    }

    private func bool(_ attribute: String) -> Bool? {
        rawAttribute(attribute) as? Bool
    }
}
```

- [ ] **Step 3: Build**

Run: `swift build`
Expected: Build succeeds with no warnings

If a warning appears, do not move on; fix it. In particular, if you see the warning `forming 'UnsafeMutableRawPointer' to a variable of type 'T'`, a generic accessor is still left.

- [ ] **Step 4: Verify with temporary manual-check code**

Replace `Sources/restage/main.swift` with the following:

```swift
import AppKit
import RestageKit
import RestageKitDarwin

guard AccessibilityPermission.isTrusted() else {
    print(AccessibilityPermission.onboardingMessage)
    exit(1)
}

guard let finder = NSWorkspace.shared.runningApplications
        .first(where: { $0.bundleIdentifier == "com.apple.finder" }) else {
    print("Cannot find Finder")
    exit(1)
}

let windows = try AXWindow.windows(ofPID: finder.processIdentifier)
print("Finder window count: \(windows.count)")
for window in windows {
    print("  role=\(window.role ?? "?") frame=\(window.currentFrame.map(String.init(describing:)) ?? "n/a") minSize=\(window.minSize.map(String.init(describing:)) ?? "n/a")")
}
```

Run: `swift run restage`

Expected: If at least one Finder window is open, `role=AXWindow` and a valid frame are printed. If there is no window, open a new window in Finder and run again.

If `Finder window count: 0` keeps appearing or `axDisabled` is thrown, the permission grant from Task 1 did not actually take effect. Quit the terminal app completely and run again.

- [ ] **Step 5: Commit**

```bash
git add Sources/RestageKitDarwin Sources/restage
git commit -m "feat: add AXUIElement attribute access wrapper"
```

---

## Task 5: AppRegistry

**Files:**
- Create: `Sources/RestageKitDarwin/AppRegistry.swift`
- Test: `Tests/RestageKitDarwinTests/AppRegistryTests.swift`

- [ ] **Step 1: Write the failing tests**

`Tests/RestageKitDarwinTests/AppRegistryTests.swift`:

```swift
import Testing
import RestageKit
@testable import RestageKitDarwin

@Test func resolvesKnownApps() throws {
    #expect(try AppRegistry.bundleID(for: AppID("safari")) == "com.apple.Safari")
    #expect(try AppRegistry.bundleID(for: AppID("cursor")) == "com.todesktop.230313mzl4w4u92")
    #expect(try AppRegistry.bundleID(for: AppID("kakaotalk")) == "com.kakao.KakaoTalkMac")
}

@Test func rejectsUnknownApp() {
    #expect(throws: EngineError.self) {
        try AppRegistry.bundleID(for: AppID("nonexistent-app"))
    }
}

@Test func sampleSetHasTenApps() {
    #expect(AppRegistry.probeSample.count == 10)
}

@Test func everySampleAppResolves() throws {
    for app in AppRegistry.probeSample {
        _ = try AppRegistry.bundleID(for: app)
    }
}
```

- [ ] **Step 2: Confirm the tests fail**

Run: `swift test --filter AppRegistryTests`
Expected: Compile failure. `cannot find 'AppRegistry' in scope`

- [ ] **Step 3: Implement**

`Sources/RestageKitDarwin/AppRegistry.swift`:

```swift
import RestageKit

/// Resolves a logical app name to a macOS bundle ID.
/// Bundle ID strings must exist only in this file across the whole project.
public enum AppRegistry {
    private static let mapping: [String: String] = [
        "safari": "com.apple.Safari",
        "iterm": "com.googlecode.iterm2",
        "xcode": "com.apple.dt.Xcode",
        "iina": "com.colliderli.iina",
        "chrome": "com.google.Chrome",
        "cursor": "com.todesktop.230313mzl4w4u92",
        "discord": "com.hnc.Discord",
        "notion": "notion.id",
        "claude": "com.anthropic.claudefordesktop",
        "kakaotalk": "com.kakao.KakaoTalkMac",
    ]

    /// Stage 1 verification samples. Chosen to cover groups with different failure types.
    public static let probeSample: [AppID] = [
        AppID("safari"),
        AppID("iterm"),
        AppID("xcode"),
        AppID("iina"),
        AppID("chrome"),
        AppID("cursor"),
        AppID("discord"),
        AppID("notion"),
        AppID("claude"),
        AppID("kakaotalk"),
    ]

    public static func bundleID(for app: AppID) throws -> String {
        guard let id = mapping[app.rawValue.lowercased()] else {
            throw EngineError.unknownApp(app)
        }
        return id
    }

    public static var knownApps: [AppID] {
        mapping.keys.sorted().map { AppID($0) }
    }
}
```

- [ ] **Step 4: Confirm the tests pass**

Run: `swift test --filter AppRegistryTests`
Expected: All 4 tests PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/RestageKitDarwin/AppRegistry.swift Tests/RestageKitDarwinTests
git commit -m "feat: add logical app name to bundle ID registry"
```

---

## Task 6: Polling utility

This implements the principle of never using a fixed sleep in one place.

**Files:**
- Create: `Sources/RestageKitDarwin/Polling.swift`

- [ ] **Step 1: Implement**

`Sources/RestageKitDarwin/Polling.swift`:

```swift
import Foundation

/// Why `@MainActor`: all callers are MainActor-isolated types,
/// so leaving it non-isolated makes passing a closure produce the error 'sending value of non-Sendable type'.
@MainActor
enum Polling {
    static let defaultInterval: Duration = .milliseconds(25)

    /// Polls until body returns a non-nil value. Returns nil on timeout.
    static func poll<T>(
        interval: Duration = defaultInterval,
        timeout: Duration,
        body: () throws -> T?
    ) async rethrows -> T? {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)

        while true {
            if let value = try body() { return value }
            if clock.now >= deadline { return nil }
            try? await Task.sleep(for: interval)
        }
    }

    /// Polls until sample returns the same value twice in a row.
    /// Catches the moment an Electron app finishes reverting its own size right after placement.
    /// On timeout, returns the last observed value (nil if the observation itself failed).
    static func settle<T: Equatable>(
        interval: Duration = defaultInterval,
        timeout: Duration,
        sample: () -> T?
    ) async -> T? {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        var previous: T? = sample()

        while clock.now < deadline {
            try? await Task.sleep(for: interval)
            let current = sample()
            if let current, current == previous { return current }
            previous = current
        }
        return previous
    }
}
```

- [ ] **Step 2: Build**

Run: `swift build`
Expected: Build succeeds

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/Polling.swift
git commit -m "feat: add polling utility with stable-state detection"
```

---

## Task 7: AppLauncher and DisplayProvider

**Files:**
- Create: `Sources/RestageKitDarwin/AppLauncher.swift`
- Create: `Sources/RestageKitDarwin/DisplayProvider.swift`

- [ ] **Step 1: Implement AppLauncher**

`Sources/RestageKitDarwin/AppLauncher.swift`:

```swift
import AppKit
import RestageKit

// public because the probe (executable target) calls terminate for cold start.
@MainActor
public enum AppLauncher {
    /// If the app is already running, returns that process; otherwise launches it.
    public static func launch(bundleID: String) async throws -> ProcessHandle {
        if let running = runningApplication(bundleID: bundleID) {
            return ProcessHandle(pid: running.processIdentifier, wasLaunched: false)
        }

        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            throw EngineError.applicationNotFound(bundleID: bundleID)
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false

        do {
            let app = try await NSWorkspace.shared.openApplication(
                at: url, configuration: configuration)
            return ProcessHandle(pid: app.processIdentifier, wasLaunched: true)
        } catch {
            throw EngineError.launchFailed(
                bundleID: bundleID, underlying: error.localizedDescription)
        }
    }

    public static func runningApplication(bundleID: String) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications
            .first { $0.bundleIdentifier == bundleID && !$0.isTerminated }
    }

    public static func isRunning(bundleID: String) -> Bool {
        runningApplication(bundleID: bundleID) != nil
    }

    /// Only for the probe's cold start case. Terminates the app and waits until it is gone.
    public static func terminate(bundleID: String, timeout: Duration) async -> Bool {
        guard let app = runningApplication(bundleID: bundleID) else { return true }
        app.terminate()

        let gone = await Polling.poll(interval: .milliseconds(100), timeout: timeout) {
            isRunning(bundleID: bundleID) ? nil : true
        }
        if gone == true { return true }

        app.forceTerminate()
        let forced = await Polling.poll(interval: .milliseconds(100), timeout: .seconds(3)) {
            isRunning(bundleID: bundleID) ? nil : true
        }
        return forced == true
    }
}
```

`configuration.activates = false` is set because, if each app took focus in launch order, it would conflict with giving focus to the anchor at the end (a later cycle).

- [ ] **Step 2: Implement DisplayProvider**

`Sources/RestageKitDarwin/DisplayProvider.swift`:

```swift
import AppKit
import RestageKit

@MainActor
public enum DisplayProvider {
    /// Primary display info. Multi-display selection is added in a later cycle.
    public static func primary() -> DisplayInfo? {
        guard let main = NSScreen.main, let first = NSScreen.screens.first else { return nil }
        return DisplayInfo(visibleFrame: main.visibleFrame, primaryMaxY: first.frame.maxY)
    }
}
```

- [ ] **Step 3: Build**

Run: `swift build`
Expected: Build succeeds

- [ ] **Step 4: Commit**

```bash
git add Sources/RestageKitDarwin/AppLauncher.swift Sources/RestageKitDarwin/DisplayProvider.swift
git commit -m "feat: add app launch detection and display info lookup"
```

---

## Task 8: WindowWaiter

**Files:**
- Create: `Sources/RestageKitDarwin/WindowWaiter.swift`

- [ ] **Step 1: Implement**

`Sources/RestageKitDarwin/WindowWaiter.swift`:

```swift
import RestageKit

@MainActor
enum WindowWaiter {
    /// Polls until a placeable window appears.
    /// Conditions: AXRole == AXWindow, size greater than 0, not minimized.
    /// Returns the first entry in the AX window list, which is the most recently active window.
    static func wait(pid: Int32, timeout: Duration) async throws -> AXWindow {
        var lastError: Error?

        let found = await Polling.poll(timeout: timeout) { () -> AXWindow? in
            do {
                let windows = try AXWindow.windows(ofPID: pid)
                return windows.first(where: isPlaceable)
            } catch {
                lastError = error
                return nil
            }
        }

        if let found { return found }
        if let lastError { throw lastError }
        throw EngineError.windowTimeout(pid: pid, seconds: seconds(of: timeout))
    }

    /// Cleans up window state before placement. Unminimizes, and exits full screen if needed.
    /// Returns after waiting for the size to stabilize.
    static func prepareForDesktopPlacement(_ window: AXWindow) async {
        if window.isMinimized {
            window.setMinimized(false)
            _ = await Polling.settle(timeout: .seconds(2)) { window.currentFrame }
        }
        if window.isFullScreen {
            window.setFullScreen(false)
            _ = await Polling.settle(timeout: .seconds(3)) { window.currentFrame }
        }
    }

    private static func isPlaceable(_ window: AXWindow) -> Bool {
        guard window.role == AXAttributes.windowRole else { return false }
        guard !window.isMinimized else { return false }
        guard let frame = window.currentFrame else { return false }
        return frame.width > 0 && frame.height > 0
    }

    private static func seconds(of duration: Duration) -> Double {
        let components = duration.components
        return Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
```

It may look contradictory that a minimized window is excluded in `isPlaceable` yet unminimized in `prepareForDesktopPlacement`. The intent is this. If an app has several windows and only one is minimized, picking a non-minimized window is correct. If every window is minimized, `wait` times out. Check in Task 13 whether this actually happens, and add a fallback if needed. Do not add it in advance.

- [ ] **Step 2: Build**

Run: `swift build`
Expected: Build succeeds

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/WindowWaiter.swift
git commit -m "feat: add window appearance polling and pre-placement cleanup"
```

---

## Task 9: WindowPlacer convergence loop

This is the most important file in the project.

**Files:**
- Create: `Sources/RestageKitDarwin/WindowPlacer.swift`

- [ ] **Step 1: Implement**

`Sources/RestageKitDarwin/WindowPlacer.swift`:

```swift
import CoreGraphics
import Foundation
import RestageKit

@MainActor
enum WindowPlacer {
    static let tolerance: CGFloat = 2
    static let maxAttempts = 3
    static let totalTimeout: Duration = .seconds(3)
    static let settleTimeout: Duration = .milliseconds(800)

    static func place(_ window: AXWindow, target: CGRect) async -> PlacementResult {
        let clock = ContinuousClock()
        let start = clock.now
        let deadline = start.advanced(by: totalTimeout)
        var lastObserved: CGRect?

        for attempt in 1...maxAttempts {
            apply(target, to: window)

            let settled = await Polling.settle(timeout: settleTimeout) { window.currentFrame }
            lastObserved = settled

            guard let settled else {
                if clock.now >= deadline { break }
                continue
            }

            if matches(settled, target) {
                var warnings: [String] = []
                if !window.isOnActiveSpace {
                    warnings.append("The window is in another Space and is not visible on screen")
                }
                return .ok(
                    actual: settled,
                    attempts: attempt,
                    elapsed: start.duration(to: clock.now),
                    warnings: warnings)
            }

            if clock.now >= deadline { break }
        }

        return classifyFailure(window, target: target, observed: lastObserved)
    }

    /// Apply order. When multi-display support lands, replace with the three-step position → size → position.
    /// For now only the primary display is handled, so no clamping to a screen boundary occurs.
    private static func apply(_ target: CGRect, to window: AXWindow) {
        window.setPosition(target.origin)
        window.setSize(target.size)
    }

    private static func matches(_ actual: CGRect, _ target: CGRect) -> Bool {
        abs(actual.minX - target.minX) <= tolerance
            && abs(actual.minY - target.minY) <= tolerance
            && abs(actual.width - target.width) <= tolerance
            && abs(actual.height - target.height) <= tolerance
    }

    /// Determines whether a failure to reach the target is caused by the app's minimum size constraint.
    /// A constraint cannot be fixed, so it is classified as constrained, not as a failure.
    private static func classifyFailure(
        _ window: AXWindow, target: CGRect, observed: CGRect?
    ) -> PlacementResult {
        guard let observed else {
            return .failed(expected: target, actual: nil, reason: "Cannot read the window coordinates")
        }

        if let minSize = window.minSize {
            let widthBlocked = target.width < minSize.width - tolerance
            let heightBlocked = target.height < minSize.height - tolerance
            let widthSettledAtMin = abs(observed.width - minSize.width) <= tolerance
            let heightSettledAtMin = abs(observed.height - minSize.height) <= tolerance

            if (widthBlocked && widthSettledAtMin) || (heightBlocked && heightSettledAtMin) {
                return .constrained(actual: observed, expected: target, minSize: minSize)
            }
        }

        return .failed(
            expected: target,
            actual: observed,
            reason: "Did not reach the target coordinates after \(maxAttempts) attempts")
    }
}
```

- [ ] **Step 2: Build**

Run: `swift build`
Expected: Build succeeds

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKitDarwin/WindowPlacer.swift
git commit -m "feat: add placement convergence loop and minimum-size constraint detection"
```

---

## Task 10: Assemble AXWindowEngine

**Files:**
- Create: `Sources/RestageKitDarwin/AXWindowEngine.swift`

- [ ] **Step 1: Implement**

`fullscreen` is filled in by Task 14. For now it returns an explicit not-implemented result so the code compiles.

`Sources/RestageKitDarwin/AXWindowEngine.swift`:

```swift
import CoreGraphics
import RestageKit

@MainActor
public struct AXWindowEngine: WindowEngine {
    public init() {}

    public func launch(_ app: AppID) async throws -> ProcessHandle {
        guard AccessibilityPermission.isTrusted() else {
            throw EngineError.accessibilityNotTrusted
        }
        let bundleID = try AppRegistry.bundleID(for: app)
        return try await AppLauncher.launch(bundleID: bundleID)
    }

    public func waitForWindow(
        _ handle: ProcessHandle, timeout: Duration
    ) async throws -> WindowHandle {
        try await WindowWaiter.wait(pid: handle.pid, timeout: timeout)
    }

    public func place(
        _ window: WindowHandle, slot: Slot, display: DisplayInfo
    ) async -> PlacementResult {
        guard let axWindow = window as? AXWindow else {
            return .failed(expected: .zero, actual: nil, reason: "Unsupported WindowHandle implementation")
        }
        await WindowWaiter.prepareForDesktopPlacement(axWindow)
        let target = SlotGeometry.frame(
            for: slot, in: display.visibleFrame, primaryMaxY: display.primaryMaxY)
        return await WindowPlacer.place(axWindow, target: target)
    }

    public func fullscreen(_ window: WindowHandle) async -> PlacementResult {
        .failed(expected: .zero, actual: nil, reason: "Not implemented")
    }
}
```

- [ ] **Step 2: Build**

Run: `swift build`
Expected: Build succeeds

If the downcast from `AXWindow` to `WindowHandle` errors, the `@MainActor` from Task 3's `WindowHandle` is missing.

- [ ] **Step 3: Commit**

```bash
git add Sources/RestageKit/WindowEngine.swift Sources/RestageKitDarwin/AXWindowEngine.swift
git commit -m "feat: assemble AX-based WindowEngine implementation"
```

---

## Task 11: ProbeReport

**Files:**
- Create: `Sources/restage/ProbeReport.swift`

- [ ] **Step 1: Implement**

`Sources/restage/ProbeReport.swift`:

```swift
import CoreGraphics
import Foundation
import RestageKit

struct ProbeRow {
    let app: String
    let start: String       // "cold" or "warm"
    let label: String
    let expected: CGRect?
    let actual: CGRect?
    let attempts: Int?
    let elapsedMS: Int?
    let note: String
}

enum ProbeReport {
    static func row(app: AppID, start: String, result: PlacementResult) -> ProbeRow {
        switch result {
        case .ok(let actual, let attempts, let elapsed, let warnings):
            return ProbeRow(
                app: app.rawValue, start: start, label: result.label,
                expected: nil, actual: actual, attempts: attempts,
                elapsedMS: milliseconds(elapsed), note: warnings.joined(separator: "; "))
        case .constrained(let actual, let expected, let minSize):
            return ProbeRow(
                app: app.rawValue, start: start, label: result.label,
                expected: expected, actual: actual, attempts: nil, elapsedMS: nil,
                note: "Minimum size \(fmt(minSize))")
        case .failed(let expected, let actual, let reason):
            return ProbeRow(
                app: app.rawValue, start: start, label: result.label,
                expected: expected, actual: actual, attempts: nil, elapsedMS: nil,
                note: reason)
        }
    }

    static func errorRow(app: AppID, start: String, error: Error) -> ProbeRow {
        ProbeRow(
            app: app.rawValue, start: start, label: "FAIL",
            expected: nil, actual: nil, attempts: nil, elapsedMS: nil,
            note: String(describing: error))
    }

    // Table alignment does not use String(format:) with %s. %s expects a C string,
    // so passing a Swift String garbles the output at runtime. Padding is done by hand.
    private static func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
    }

    private static func padLeft(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : String(repeating: " ", count: width - text.count) + text
    }

    static func render(_ rows: [ProbeRow]) -> String {
        var lines: [String] = []
        lines.append(
            pad("APP", 12) + pad("START", 8) + pad("RESULT", 13)
            + pad("EXPECTED", 23) + pad("ACTUAL", 23)
            + padLeft("TRY", 4) + padLeft("MS", 8) + "  NOTE")
        lines.append(String(repeating: "-", count: 110))

        for row in rows {
            lines.append(
                pad(row.app, 12) + pad(row.start, 8) + pad(row.label, 13)
                + pad(row.expected.map(fmt) ?? "-", 23)
                + pad(row.actual.map(fmt) ?? "-", 23)
                + padLeft(row.attempts.map(String.init) ?? "-", 4)
                + padLeft(row.elapsedMS.map(String.init) ?? "-", 8)
                + "  " + row.note)
        }

        lines.append("")
        lines.append(summary(rows))
        return lines.joined(separator: "\n")
    }

    static func summary(_ rows: [ProbeRow]) -> String {
        let counts = Dictionary(grouping: rows, by: \.label).mapValues(\.count)
        let order = ["PASS", "WARN", "CONSTRAINED", "FAIL"]
        let parts = order.compactMap { key -> String? in
            guard let count = counts[key] else { return nil }
            return "\(key) \(count)"
        }
        let failed = counts["FAIL"] ?? 0
        let verdict = failed == 0 ? "GATE PASSED" : "GATE FAILED"
        return "\(parts.joined(separator: " / "))  \(rows.count) total — \(verdict)"
    }

    static func hasFailure(_ rows: [ProbeRow]) -> Bool {
        rows.contains { $0.label == "FAIL" }
    }

    private static func fmt(_ rect: CGRect) -> String {
        String(format: "%.0f,%.0f %.0fx%.0f",
               rect.minX, rect.minY, rect.width, rect.height)
    }

    private static func fmt(_ size: CGSize) -> String {
        String(format: "%.0fx%.0f", size.width, size.height)
    }

    private static func milliseconds(_ duration: Duration) -> Int {
        let components = duration.components
        return Int(components.seconds) * 1000 + Int(components.attoseconds / 1_000_000_000_000_000)
    }
}
```

- [ ] **Step 2: Build**

Run: `swift build`
Expected: Build succeeds

- [ ] **Step 3: Commit**

```bash
git add Sources/restage/ProbeReport.swift
git commit -m "feat: add probe result table output"
```

---

## Task 12: ProbeCommand and entry point

**Files:**
- Create: `Sources/restage/ProbeCommand.swift`
- Modify: `Sources/restage/main.swift` (replace all of Task 4's temporary code)

Argument parsing is written by hand. There are only three flags, so there is no reason to add a `swift-argument-parser` dependency. Consider adopting it in a later cycle that builds the full CLI (`ws open`, `ws list`).

- [ ] **Step 1: Implement ProbeCommand**

`Sources/restage/ProbeCommand.swift`:

```swift
import Foundation
import RestageKit
import RestageKitDarwin

struct ProbeOptions {
    var slot: Slot = .leftHalf
    var apps: [AppID] = AppRegistry.probeSample
    var includeFullScreen = false

    static func parse(_ arguments: [String]) throws -> ProbeOptions {
        var options = ProbeOptions()
        var index = 0

        while index < arguments.count {
            switch arguments[index] {
            case "--slot":
                index += 1
                guard index < arguments.count, let slot = Slot(rawValue: arguments[index]) else {
                    throw ProbeError.usage("Invalid --slot value. Allowed values: "
                        + Slot.allCases.map(\.rawValue).joined(separator: ", "))
                }
                options.slot = slot
            case "--app":
                index += 1
                guard index < arguments.count else {
                    throw ProbeError.usage("--app needs an app name after it")
                }
                options.apps = [AppID(arguments[index])]
            case "--fullscreen":
                options.includeFullScreen = true
            default:
                throw ProbeError.usage("Unknown argument: \(arguments[index])")
            }
            index += 1
        }
        return options
    }
}

enum ProbeError: Error, CustomStringConvertible {
    case usage(String)
    var description: String {
        switch self { case .usage(let message): return message }
    }
}

@MainActor
enum ProbeCommand {
    static let windowTimeout: Duration = .seconds(5)
    static let terminateTimeout: Duration = .seconds(5)

    static func run(_ options: ProbeOptions) async -> Int32 {
        guard AccessibilityPermission.isTrusted() else {
            print(AccessibilityPermission.onboardingMessage)
            return 1
        }
        guard let display = DisplayProvider.primary() else {
            print("Cannot read display info")
            return 1
        }

        let engine = AXWindowEngine()
        var rows: [ProbeRow] = []

        for app in options.apps {
            rows.append(await coldStart(app, engine: engine, display: display, options: options))
            rows.append(await warmStart(app, engine: engine, display: display, options: options))
        }

        print(ProbeReport.render(rows))
        return ProbeReport.hasFailure(rows) ? 1 : 0
    }

    private static func coldStart(
        _ app: AppID, engine: AXWindowEngine, display: DisplayInfo, options: ProbeOptions
    ) async -> ProbeRow {
        do {
            let bundleID = try AppRegistry.bundleID(for: app)
            _ = await AppLauncher.terminate(bundleID: bundleID, timeout: terminateTimeout)
            return await placeOnce(app, start: "cold", engine: engine, display: display, options: options)
        } catch {
            return ProbeReport.errorRow(app: app, start: "cold", error: error)
        }
    }

    private static func warmStart(
        _ app: AppID, engine: AXWindowEngine, display: DisplayInfo, options: ProbeOptions
    ) async -> ProbeRow {
        await placeOnce(app, start: "warm", engine: engine, display: display, options: options)
    }

    private static func placeOnce(
        _ app: AppID, start: String, engine: AXWindowEngine,
        display: DisplayInfo, options: ProbeOptions
    ) async -> ProbeRow {
        do {
            let handle = try await engine.launch(app)
            let window = try await engine.waitForWindow(handle, timeout: windowTimeout)
            let result = await engine.place(window, slot: options.slot, display: display)

            guard options.includeFullScreen, result.isPass else {
                return ProbeReport.row(app: app, start: start, result: result)
            }
            let fullScreenResult = await engine.fullscreen(window)
            return ProbeReport.row(app: app, start: start + "+fs", result: fullScreenResult)
        } catch {
            return ProbeReport.errorRow(app: app, start: start, error: error)
        }
    }
}
```

- [ ] **Step 2: Replace main.swift**

`Sources/restage/main.swift`:

```swift
import Foundation
import RestageKitDarwin

let usage = """
restage — workspace restore tool

Usage:
  restage probe [--slot <slot>] [--app <name>] [--fullscreen]

Options:
  --slot <slot>   Where to place. Default left-half
  --app <name>    Verify a single app only. Default is all 10 samples
  --fullscreen    Also verify the switch to full screen after placement
"""

let arguments = Array(CommandLine.arguments.dropFirst())

guard let command = arguments.first else {
    print(usage)
    exit(2)
}

switch command {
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

- [ ] **Step 3: Build and run a single app**

Run: `swift run restage probe --app safari --slot left-half`

Expected: Safari quits and relaunches, is placed on the left half, and the table prints two rows (cold, warm).

If the placement is visible but the table shows FAIL, compare the `EXPECTED` and `ACTUAL` values. If y is far off, it is a coordinate conversion problem, so revisit Task 2's tests.

- [ ] **Step 4: Commit**

```bash
git add Sources/restage
git commit -m "feat: add probe subcommand and CLI entry point"
```

---

## Task 13: Stage 1 verification gate

This is not a code-writing task; it is the task of **raising the success rate to 100%**. Fixing the failures found here is the real work of this cycle.

**Files:**
- Modify: `WindowWaiter.swift`, `WindowPlacer.swift`, `AXWindow.swift` depending on the failure cause
- Create: `docs/superpowers/plans/2026-08-23-probe-results.md`

- [ ] **Step 1: Clean up the measurement environment**

Quit Rectangle. If a window manager grabs the window again right after placement, the measurement is contaminated.

```bash
osascript -e 'tell application "Rectangle" to quit' 2>/dev/null || true
pgrep -x Rectangle || echo "Rectangle quit"
```

Expected: `Rectangle quit`

- [ ] **Step 2: Run the full sample set**

Run: `swift run restage probe --slot left-half 2>&1 | tee /tmp/probe-left-half.txt`

Expected: 20 rows (10 apps × cold/warm) and one summary line.

- [ ] **Step 3: Classify failures**

Classify each `FAIL` row into one of the following three causes and respond accordingly.

| Symptom | Cause | Response |
|---|---|---|
| `No window appeared` (slow apps such as Xcode) | `windowTimeout` of 5 seconds is too short | Measure the real startup time and raise the timeout. Adjust it as a global value, not a per-app exception |
| `ACTUAL` differs from the target and is not `minSize` either (Electron) | The revert comes later than the `settleTimeout` of 800ms | Raise `settleTimeout`. If that is not enough, raise `maxAttempts` |
| `role` is not `AXWindow` (KakaoTalk and others) | The real window has a non-standard role | Dump that app's AX tree to confirm the real role, then extend the `isPlaceable` condition |
| `Cannot read the window coordinates` | It is in another Space | Check that it is classified as `WARN`. If not, fix the `isOnActiveSpace` check |

If you need an AX tree dump, temporarily put the following in `main.swift` and run it (remove it after checking).

```swift
// Debug: dump the role and frame of every window of a given app.
// Top-level code in main.swift cannot throw, so wrap it in do/catch.
do {
    let bundleID = try AppRegistry.bundleID(for: AppID("kakaotalk"))
    if let app = AppLauncher.runningApplication(bundleID: bundleID) {
        for window in try AXWindow.windows(ofPID: app.processIdentifier) {
            let frame = window.currentFrame.map(String.init(describing:)) ?? "nil"
            let min = window.minSize.map(String.init(describing:)) ?? "nil"
            print("role=\(window.role ?? "nil") frame=\(frame) min=\(min)")
        }
    }
} catch {
    print("Dump failed: \(error)")
}
```

`AppLauncher` and `AXWindow` are currently internal, so to use this snippet either temporarily add `public`, or put the dump code in a temporary function inside `RestageKitDarwin` and expose only that. Revert after you are done.

- [ ] **Step 4: Fix and re-run repeatedly**

Repeat Steps 2-3 until `FAIL 0`. `CONSTRAINED` and `WARN` count as passes.

Run: `swift run restage probe --slot left-half`
Expected last line: `... — GATE PASSED`

- [ ] **Step 5: Cross-check with another slot**

Run: `swift run restage probe --slot q1`
Run: `swift run restage probe --slot centered`

Expected: Both `GATE PASSED`

If only `left-half` passes and `q1` fails, the problem is not the coordinate math but something that shows up only at a specific size. Compare the `EXPECTED` of the two cases to see which axis is off.

- [ ] **Step 6: Record the results**

Paste the full table of the final run into `docs/superpowers/plans/2026-08-23-probe-results.md`, and add one line for each `CONSTRAINED` entry giving which app's minimum size is what. Also record the adjusted timeout values and their basis (measured startup times).

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "fix: pass left-half placement for all 10 samples at 100%"
```

---

## Task 14: FullScreenController

**Files:**
- Create: `Sources/RestageKitDarwin/FullScreenController.swift`
- Modify: `Sources/RestageKitDarwin/AXWindowEngine.swift` (replace the `fullscreen` not-implemented return)

- [ ] **Step 1: Implement**

`Sources/RestageKitDarwin/FullScreenController.swift`:

```swift
import CoreGraphics
import Foundation
import RestageKit

@MainActor
enum FullScreenController {
    static let transitionTimeout: Duration = .seconds(3)

    static func enter(_ window: AXWindow) async -> PlacementResult {
        let before = window.currentFrame

        if window.isFullScreen {
            return .ok(actual: before ?? .zero, attempts: 0, elapsed: .zero, warnings: [])
        }

        let clock = ContinuousClock()
        let start = clock.now

        // Attempt 1: set the AXFullScreen attribute directly
        if window.setFullScreen(true), await confirmed(window) {
            return success(window, start: start, attempts: 1)
        }

        // Attempt 2: AXPress on the green button
        guard window.hasFullScreenButton else {
            return .failed(
                expected: before ?? .zero, actual: window.currentFrame,
                reason: "Setting AXFullScreen failed and there is no AXFullScreenButton either")
        }
        if window.pressFullScreenButton(), await confirmed(window) {
            return success(window, start: start, attempts: 2)
        }

        return .failed(
            expected: before ?? .zero, actual: window.currentFrame,
            reason: "Full screen transition did not complete within \(transitionTimeout)")
    }

    static func exit(_ window: AXWindow) async {
        guard window.isFullScreen else { return }
        window.setFullScreen(false)
        _ = await Polling.settle(timeout: transitionTimeout) { window.currentFrame }
    }

    /// Waits until AXFullScreen becomes true and the window size stabilizes.
    private static func confirmed(_ window: AXWindow) async -> Bool {
        let flagged = await Polling.poll(timeout: transitionTimeout) {
            window.isFullScreen ? true : nil
        }
        guard flagged == true else { return false }
        _ = await Polling.settle(timeout: transitionTimeout) { window.currentFrame }
        return true
    }

    private static func success(
        _ window: AXWindow, start: ContinuousClock.Instant, attempts: Int
    ) -> PlacementResult {
        .ok(
            actual: window.currentFrame ?? .zero,
            attempts: attempts,
            elapsed: start.duration(to: ContinuousClock().now),
            warnings: [])
    }
}
```

- [ ] **Step 2: Wire into the engine**

Replace `AXWindowEngine.fullscreen` with the following:

```swift
    public func fullscreen(_ window: WindowHandle) async -> PlacementResult {
        guard let axWindow = window as? AXWindow else {
            return .failed(expected: .zero, actual: nil, reason: "Unsupported WindowHandle implementation")
        }
        return await FullScreenController.enter(axWindow)
    }
```

- [ ] **Step 3: Verify with a single app**

Run: `swift run restage probe --app safari --slot left-half --fullscreen`

Expected: Safari is placed on the left half and then switched to full screen, and the table shows `cold+fs` and `warm+fs` rows as `PASS`.

Exit Safari's full screen state manually (`ctrl+cmd+F`).

- [ ] **Step 4: Commit**

```bash
git add Sources/RestageKitDarwin
git commit -m "feat: add native full screen transition"
```

---

## Task 15: Stage 2 verification gate

- [ ] **Step 1: Verify full screen on the whole sample set**

Run: `swift run restage probe --slot left-half --fullscreen 2>&1 | tee /tmp/probe-fullscreen.txt`

Expected: All 20 rows are `PASS` or `CONSTRAINED`.

- [ ] **Step 2: Classify failures**

| Symptom | Cause | Response |
|---|---|---|
| `Setting AXFullScreen failed and there is no AXFullScreenButton either` | A window that does not support full screen | Check by eye whether the app really has a green button. If it does not, extend `FullScreenController` to classify it as `CONSTRAINED` |
| Transition timeout | 3 seconds is too short | Measure the real transition time and raise it |
| The transition happened but `isFullScreen` is false | The app uses its own (non-native) full screen | Add a fallback check on whether the window size matches the whole screen |

- [ ] **Step 3: Verify idempotency with repeated runs**

Run the same command once more while in the full screen state.

Run: `swift run restage probe --slot left-half --fullscreen`

Expected: The result is identical to the first run. `WindowWaiter.prepareForDesktopPlacement` must exit full screen, place the window again, and return to full screen.

This is the check that corresponds to "run the same workspace twice in a row → same result (idempotent)" in section 9 of the full spec.

- [ ] **Step 4: Record results and commit**

Add the full screen verification table to `docs/superpowers/plans/2026-08-23-probe-results.md`.

```bash
git add -A
git commit -m "fix: pass full screen transition for all 10 samples at 100%"
```

- [ ] **Step 5: Push**

```bash
git push
```

---

## State after completion

- `swift run restage probe --slot <slot> [--fullscreen]` can re-verify placement and full screen of the 10 samples at any time.
- The four verbs of `WindowEngine` work for real. The YAML execution loop in a later cycle only has to call this protocol.
- Multi-display attaches by changing just one place, `DisplayProvider.primary()`, and one strategy, `WindowPlacer.apply`.

## Deferred to later cycles

These are steps 3-7 of section 8 of the full spec. Each gets its own spec and plan.

- YAML parser and per-screen execution loop (adding a Yams dependency needs review)
- Browser tab control (Apple Events permission, AppleScript)
- Full CLI (`ws open`, `ws list`) — consider adopting swift-argument-parser at that point
- Menu bar UI and edit screen
- Hotkey bindings
