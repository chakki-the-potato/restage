# restage Stage 1 Design — Window Placement Engine Core

Date: 2026-08-23
Scope: Stages 1 and 2 of the work order in section 8 of the full spec
Status: Approved

> **Later change (2026-08-24)**
> `AppRegistry` was deleted and `InstalledApps` took its place. Instead of a fixed mapping, it
> searches the installed apps to resolve names. `probeSample` and `protected` are also gone. The reasons and measurements are in
> [dynamic-apps-and-new-command-results](../plans/2026-08-24-dynamic-apps-and-new-command-results.md).
> The rule that "a bundle ID exists in only one file" still holds, and that file moved to `InstalledApps.swift`.

## 1. Goal

Build the engine core that, after a single Accessibility permission approval, places a given app in a given slot and switches it to native full screen.

The completion criteria split into two stages.

- Stage 1: 9 validation samples × (cold start, warm start) × `left-half` = 18 cases, all `PASS` or `CONSTRAINED` with an explicit reason.
- Stage 2: 18 additional `fullscreen` cases pass for the same 9 samples.

This scope **does not include** the YAML parser, the per-screen execution loop, browser tab control, the menu bar UI, or hotkeys. Those are covered by separate specs in follow-up cycles.

## 2. Technology choices

### 2.1 Language: Swift only

The deciding factor is the TCC permission model. The Accessibility permission is granted per signed binary, so with one binary there is one approval, and as long as the signature is kept, the approval survives updates. Inserting a Node runtime or a separate helper process would split the permission subject, and the approval would reset on every re-signing or update. Without the Accessibility permission this tool can do nothing, so we cannot afford a leak there.

Supporting reasons:

- The core APIs, `AXUIElement` and `NSWorkspace`, are Cocoa APIs with no workaround. Whatever language we pick ends up calling them, and Swift has zero bridging layers.
- Notarization and Homebrew cask distribution are already set in section 7 of the full spec, and a single Swift binary is the standard path for that.
- The follow-up cycle's menu bar UI can be handled in the same target with SwiftUI `MenuBarExtra`.

We do not adopt Rust because its accessibility crates are immature and we would end up handling `CFTypeRef` directly with unsafe code, which does the same work as Swift with more friction.

### 2.2 Permission model summary

This is an easy point to confuse, so we state it explicitly.

- **Accessibility permission**: Granted to the restage binary alone. The controlled apps approve nothing, and there is no concept of a registration list. From the moment it is approved, the windows of every installed app can be manipulated. This is the only permission Stages 1 and 2 need.
- **App launch**: `NSWorkspace.openApplication` needs no permission.
- **Apple Events**: A one-time approval popup appears per target app. It occurs only in browser tab control (Stage 4) and is outside this scope.

### 2.3 Deployment target

The minimum supported version is macOS 13 (Ventura). The `Duration` type and `MenuBarExtra` are available from 13, and the latter is needed for the follow-up cycle's menu bar UI. Going lower would mean reverting time expressions to `TimeInterval` and gains nothing.

## 3. Module boundaries

Structure it as a Swift Package. Cut it into 3 layers so OS-dependent concepts do not leak to upper layers.

```
Package.swift
Sources/
  restage/                    Executable entry point
    main.swift
    ProbeCommand.swift        probe subcommand definition and execution
    ProbeReport.swift         Result table assembly and output
  RestageKit/                 OS-independent interfaces and pure logic
    WindowEngine.swift        protocol definition
    Slot.swift                slot enum and frame calculation
    PlacementResult.swift     Result value type
  RestageKitDarwin/           macOS implementation
    AXWindowEngine.swift      WindowEngine implementation. Only assembles the sub-components
    AppLauncher.swift         App launch and existing process detection
    WindowWaiter.swift        waitForWindow polling
    WindowPlacer.swift        place and the convergence loop
    FullScreenController.swift Enter and exit full screen
    AXWindow.swift            AXUIElement attribute access wrapper
    Polling.swift             Shared polling utility
    AppRegistry.swift         Logical app name → bundle ID resolution
    AccessibilityPermission.swift Permission check and onboarding guidance
Tests/
  RestageKitTests/
    SlotFrameTests.swift      Slot.frame coordinate calculation checks
```

There are two boundary rules.

- Direct `AXUIElement` calls exist only inside `AXWindow.swift`. Other files use only the type-safe accessors that `AXWindow` exposes.
- Bundle ID strings exist only inside `AppRegistry.swift`. Upper layers handle only `AppID` (the logical name).

This enforces, through file boundaries, section 1 of the full spec: "OS-dependent concepts must not leak into the schema or UI".

## 4. Interface

Defined in `RestageKit/WindowEngine.swift`. This scope implements the first four; the rest are added in follow-up cycles.

```swift
protocol WindowEngine {
    func launch(_ app: AppID) throws -> ProcessHandle
    func waitForWindow(_ handle: ProcessHandle, timeout: Duration) throws -> WindowRef
    func place(_ window: WindowRef, slot: Slot, display: DisplayRef) -> PlacementResult
    func fullscreen(_ window: WindowRef) -> PlacementResult
}
```

`AppID` is a value type wrapping the logical app name, `ProcessHandle` is a pid wrapper, and `WindowRef` and `DisplayRef` are opaque references to a window and a display. All four are defined in `RestageKit` and expose no OS-specific types internally.

`place` and `fullscreen` return a result value instead of throwing. This lets them extend as-is to the follow-up cycle's behavior: on timeout, skip that item, continue with the rest, and report the list of failures at the end.

### 4.1 Result type

```swift
enum PlacementResult {
    case ok(actual: CGRect, attempts: Int, elapsed: Duration)
    case constrained(actual: CGRect, expected: CGRect, minSize: CGSize, reason: String)
    case failed(expected: CGRect, actual: CGRect?, reason: String)
}
```

`constrained` is a separate state for this reason. Some apps physically cannot fit into a narrow slot because of the `AXMinSize` constraint. Lumping this into `failed` would make us mistake an unfixable target for a bug and keep chasing it. We classify as `constrained` only when the minimum size constraint is confirmed as the cause, and the completion criteria treat it as a pass.

Warning situations are also distinguished from failures. If the target window is on another Space, the placement itself succeeds but it is not visible on screen. Moving Spaces is outside the full spec, so we cannot touch it. In this case we return `ok` and mark a warning in the report.

## 5. Execution flow

```
AccessibilityPermission.ensure()
  → AppRegistry.resolve(AppID) → bundle ID
  → AppLauncher.launch(bundleID) → ProcessHandle
  → WindowWaiter.wait(handle, timeout: 5s) → WindowRef
  → Slot.frame(slot, in: display.visibleFrame) → CGRect (AX coordinate system)
  → WindowPlacer.place(window, target: rect) → PlacementResult
  → [Stage 2] FullScreenController.enter(window) → PlacementResult
```

### 5.1 AppLauncher

First look in `NSWorkspace.shared.runningApplications` for a process with a matching bundle ID. If there is one, return its pid (warm start). If not, launch it with `NSWorkspace.openApplication` (cold start). The default behavior is to rearrange the existing window instead of launching an already running app twice.

### 5.2 WindowWaiter

We do not use a fixed sleep. Poll until all of the following conditions hold.

- A window exists in the AX tree of that process.
- `AXRole == kAXWindowRole`. This excludes splash screens and modals.
- Both the width and height of `AXSize` are greater than 0.

In addition, clean up two states and then recheck the conditions.

- If `AXMinimized` is true, set it to false. A minimized window cannot have its position and size written.
- If `AXFullScreen` is true and the target is a desktop placement, set it to false. There is a transition animation, so poll until the size stabilizes.

The return value is the first element of the AX window list. macOS provides this list in most-recently-active order, so when there are several windows, the one the user last looked at is selected. The other windows are not touched.

The timeout is 5 seconds. If exceeded, record that item as a failure and move on to the next.

### 5.3 Slot and coordinate system

`Slot.frame(_ slot: Slot, in visibleFrame: CGRect) -> CGRect` is a pure function.

The input is `NSScreen.visibleFrame`. It is the rectangle with the area taken by the menu bar and Dock excluded, so the placed window is not hidden by the Dock.

Coordinate conversion is this function's key responsibility. `NSScreen` has a bottom-left origin with y increasing upward, while AX has a top-left origin relative to the primary display with y increasing downward. The conversion formula lives only inside this function and is not repeated anywhere else.

The slots implemented in this scope are `full`, `left-half`, `right-half`, `top-half`, `bottom-half`, `q1` to `q4`, and `centered`. When splitting by an odd number of pixels, the left and top regions take the leftover 1pt.

Only the primary display is handled. Multi-display selection logic is added in a follow-up cycle.

### 5.4 WindowPlacer convergence loop

The principle of not using a fixed wait time applies equally to the verification step.

1. Set `AXPosition`.
2. Set `AXSize`.
3. Re-query the actual `AXPosition` and `AXSize` at 25ms intervals.
4. If the same value appears 2 times in a row, judge it stable.
5. If the stable value is within ±2pt of the target, return `ok`.
6. If it is off, go back to 1 and reapply. At most 3 attempts, with 3 seconds total as the cap.
7. At the cap, query `AXMinSize`. If the difference arises because the target size is smaller than the minimum size, return `constrained`; otherwise return `failed`.

Electron-based apps revert the size later through their own renderer after the set succeeds. We set the stability criterion as "the same 2 times in a row" to catch the point when this reversion has ended. Fast apps finish within 50ms, and only slow apps are waited on.

The order of application is kept as a swappable strategy. When we handle multiple displays, a 3-step `position → size → position` application will be needed to avoid clamping when crossing screen boundaries, and we want to swap only the strategy then. This is a path we cannot verify in this scope, so we do not implement it.

### 5.5 FullScreenController

Set the `AXFullScreen` attribute to true. If that fails, send the `AXPress` action to `AXFullScreenButton`. Both paths have a transition animation, so poll until `AXFullScreen` becomes true and the window size stabilizes. The timeout is 3 seconds.

## 6. The probe harness

Verification is done not with XCTest but with a subcommand of the shipped binary itself. XCTest is run by the `xctest` runner process, whose path and signature change with every build, so the TCC approval keeps being invalidated and we end up verifying under conditions different from the shipped product. With probe in the main binary, the permission is needed only once, and the verification code runs the same code as the real distribution path.

```
restage probe --slot left-half                    All 9 samples, cold and warm each
restage probe --app notion --slot q1              A single app
restage probe --slot left-half --fullscreen       Placement followed by full screen
```

The output fields are app name, start type (cold/warm), result (PASS/CONSTRAINED/FAIL/WARN), expected coordinates, measured coordinates, number of attempts, and elapsed time. An aggregate summary follows at the end.

A cold start case first quits the target app if it is running, then starts. A warm start case runs again on the same app right after the cold case, to confirm that the existing window is rearranged without launching a duplicate.

## 7. Validation samples

They were chosen to cover groups with different failure types. They are test targets, not a permission registration list, and apps not listed here behave the same way.

| App | bundle ID | Validation intent |
|---|---|---|
| Safari | `com.apple.Safari` | Standard Cocoa baseline |
| iTerm | `com.googlecode.iterm2` | Terminal, character-grid resize steps |
| Xcode | `com.apple.dt.Xcode` | Slow startup, waitForWindow timeout boundary |
| IINA | `com.colliderli.iina` | Media app, aspect ratio constraint |
| Google Chrome | `com.google.Chrome` | Chromium, window management different from Electron |
| Discord | `com.hnc.Discord` | Electron, minimum width constraint (CONSTRAINED candidate) |
| Notion | `notion.id` | Electron |
| Claude | `com.anthropic.claudefordesktop` | Electron |
| KakaoTalk | `com.kakao.KakaoTalkMac` | Non-standard window structure, AXRole filtering check |

`AppRegistry` holds this mapping and is queried by logical name (`safari`, `chrome`, and so on).

Cursor stays in the mapping but is excluded from the samples. The probe's cold start quits the target app, and development in this repository happens inside Cursor, so it would kill itself. The Electron self-resize case is covered by the three apps Discord, Notion, and Claude.

Disable Rectangle during measurement. If a window manager grabs the window again right after placement, the measurement results are contaminated.

## 8. Test strategy

Only `Slot.frame` is covered by unit tests. It is a pure function and easy to get wrong at boundary conditions. The checks are:

- Whether each slot divides `visibleFrame` exactly
- Distribution of the remainder pixels when splitting an odd width or height
- Coordinate conversion from bottom-left to top-left
- `visibleFrame` inputs that vary with the Dock position (bottom, left, right)

All other verification is done by the probe harness with real apps. We do not use mocks. What is worth verifying in this project is the real window behavior of real apps, and a mocked AX tree proves nothing.

## 9. Permission onboarding

On the first probe run, check the Accessibility permission with `AXIsProcessTrustedWithOptions`. If not approved, show the system prompt, print the System Settings deep link (`x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`), and exit. We do not proceed without the permission and produce failures we cannot interpret.

## 10. Directions set for follow-up cycles

These are not implemented in this scope, but their design direction is fixed.

- Apps not declared in the config are not touched. They are not hidden or quit, and the schema has no option for it. With no irreversible actions, there is no burden in running it, and nothing is lost if it is run by mistake.
- For an app with several windows, only the most recently active window is placed. No new window is created and the other windows are not touched.
- When multi-display support arrives, swap `WindowPlacer`'s application-order strategy for the 3-step application.
