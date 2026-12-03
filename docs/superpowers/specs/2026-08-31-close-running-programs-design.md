# restage design — close open windows

Written: 2026-08-31
Status: approved

## 1. Goal

One button at the bottom left of the panel lists the windows that are open right now. The user unchecks a few to keep them, then closes the rest in one step. When every window of an app is selected, that app quits.

Done when all of the following hold.

- Pressing the bottom-left panel button shows the open windows grouped by app, all checked at first.
- Unchecked windows stay open. Only checked windows close.
- If every window of an app is checked at confirmation, that app quits. If only some are checked, just those windows close and the app stays running.
- The dialog's "Close All" button ignores the checkboxes and closes the whole list.
- If an app has unsaved documents, the app asks about saving itself. If the user cancels, the app survives. No path discards data by force.
- Windows that did not close are reported as a list after the run.

## 2. Scope

**Included**

- Enumerating open windows with CGWindowList (all Spaces)
- Window label generation (app name, disambiguated by title, numbered when names repeat)
- Checkbox list dialog
- Classifying and executing the selection as app quit / window close
- Result report
- Entry button at the bottom left of the panel
- Korean and English strings

**Excluded**

- Remembering apps to exclude (for example, always skipping Music)
- Hooking into automatic cleanup before a workspace launch
- Force quit (`forceTerminate`)
- A dedicated global shortcut for this feature
- A CLI subcommand

## 3. How windows are read

Windows are enumerated with `CGWindowListCopyWindowInfo(.optionAll)`. Only entries whose pid belongs to a running regular app (`activationPolicy == .regular`) are kept. The window number (`kCGWindowNumber`) is the identity of a window.

There is one reason not to enumerate through the Accessibility API. **`kAXWindows` does not return windows on other Spaces at all.** It is not an error: the call succeeds (`AXError` 0) and the list is empty. An app with no window on the current Space reports a window count of 0. In measurements, Claude (3 windows), Google Chrome (3), and KakaoTalk (1) all returned 0 from `kAXWindows`. Asking the same process again after moving to that Space showed them. `docs/findings.md`, under "Accessibility API and Spaces", records that `NSRunningApplication.isHidden` and the messaging timeout were ruled out as causes.

The first design chose Accessibility enumeration and accepted "apps that expose no accessibility windows do not appear in the list" as a rare exception. It was not rare. Every window outside the current Space falls under it. So enumeration moves to CGWindowList.

The cost of the switch is this. **Reading a window title (`kCGWindowName`) from CGWindowList requires the Screen Recording permission.** Without it, an empty string comes back with no error, and the `CloseSelection` label rule (section 5) falls back to numbering, so rows read `App 1`, `App 2`. The app name and icon still appear, so the list stays usable. The Accessibility element used to close a window is not held at enumeration time. At close time it is looked up again by pid and matched by window number (section 8).

The following are excluded.

- restage itself (self pid)
- Windows whose `kCGWindowLayer` is not 0 (system layers such as the menu bar, Dock, and panels)
- Windows smaller than 100pt in width or height

The last item replaces the old "window with no title and no size" rule. There is no Accessibility element to ask, so size is the filter. `WindowSnapshot` already uses the same 100pt threshold.

Finder is included in the list. Its windows close but the app does not quit (section 4).

## 4. Closing rules

The selection is grouped by app and split three ways.

| Case | Action |
| --- | --- |
| **All** windows of the app are selected | `NSRunningApplication.terminate()` — a normal quit request |
| A single window is on the **current Space** | Press `AXCloseButton`. The app keeps running |
| A single window is on **another Space** | Move to that Space, close it, and return to the original Space |
| Finder (even if all are selected) | Close the windows only. Do not quit |

The first path, quitting the whole app, is independent of Spaces. `NSRunningApplication.terminate()` works per process, so it behaves the same wherever the windows are. Only the second and third paths, which close individual windows, involve Spaces. As measured in section 3, a window on another Space has no Accessibility element at all, so the press has to wait until the element exists after moving to that Space.

**Windows on the current Space go first.** In the common case, where every window to close is on the current Space, the screen never moves. If work on another Space fails midway, the user is not left with nothing done. Windows on other Spaces are grouped by Space, and each Space is visited once. After the move, the code polls until the Accessibility element appears (about a second in measurements). That is faster than a fixed wait when the element appears quickly and safe when it is slow. The starting Space is captured with `HomeSpace.capture()` and restored with `defer`. Workspace launch already uses this pair, and the user returns to the original Space even if something fails midway.

When an app is fully selected, the code asks the app to quit instead of closing windows one by one, because that is the normal macOS quit path. The save dialog appears once, in the app's own way, and there are fewer Accessibility calls that can fail.

`AppLauncher.terminate` is not reused. It falls back to `forceTerminate` if the app does not die in time, and this feature does not force quit.

Quit requests are not sent app by app in sequence. The code picks every fully selected app, requests `terminate()` on all of them at once, then checks whether the whole batch is gone against a single 3-second budget. This matches how `OtherAppsHider.hide()` sends `hide()` to every target first and calls `settle` only once. Window closing is the opposite and runs one window at a time. Asking an app to close several of its windows at once races with the order in which that app shows its save dialogs.

The wait limit is also split in two. Quitting an app tears down a whole process, which is heavy, so it uses the 3 seconds that `WindowWaiter` uses. Closing a window is lighter. A window that is going to close does so almost immediately, and a window with a save dialog never closes however long the wait, so 1.5 seconds is enough. Either way, when the limit passes, the item is recorded as remaining and the run moves on.

## 5. List and labels

Rows are shown grouped by app. The label rule follows the same shape as the existing `DraftSelection.label`.

- An app with one window shows only the app name. `Cursor`
- With several windows distinguishable by title, `App name · title`. `Cursor · restage`
- If two or more windows have no title or share a title, a number. `Cursor 1`, `Cursor 2`
- If only one such window exists, the app name without a number. This is the same rule as the existing `DraftSelection`

Titles pass through `WindowIdentity.stableTitle`. That logic already extracts `restage` from Cursor's `main.swift — restage`. Long titles are cut at 24 characters.

Each row gets the app icon (`WorkspaceIcons.mark`). Minimized windows and windows on another desktop get a small marker. Minimized state is read from `AXMinimized`. Whether a window is on another desktop is read from the CGWindowList window number plus `SpaceInventory`. Neither needs the Screen Recording permission. Because minimized state is read through Accessibility, it is accurate only for windows on the current Space. Windows on other Spaces get the "other desktop" marker anyway, and the two markers are mutually exclusive, so this is not a problem.

If all windows of an app are checked and the app would quit as a whole, every row belonging to that app gets an extra small marker ("Quits"). This is decided by asking the section 4 rule (`CloseSelection.plan`) again, and it updates each time a checkbox is toggled.

## 6. Flow

1. Click the bottom-left panel button → the panel closes
2. If Accessibility permission is missing, show the same guidance as the existing permission banner and stop
3. Enumerate open windows. If there are none, show a "No open windows" alert, then return to the panel
4. Show the dialog
   - Header: `%d selected` count, `Select All` / `Deselect All` links
   - Body: checkbox list grouped by app (all checked at first)
   - Buttons: `Close` / `Close All` / `Cancel`
5. `Close` targets only checked windows. `Close All` ignores the checked state and targets the whole list. Pressing `Close` with nothing checked does nothing and dismisses the dialog
6. After the run, if any windows did not close, show that list in an alert. If everything closed, return to the panel quietly

The dialog is a modal `NSAlert`, so progress cannot be drawn inside it during the run. `Prompt.confirm(confirmTitle:alternateTitle:)` already supports the three-button layout.

`Close` is a destructive action, so it is not the default button. Passing `Prompt.confirm(destructive:)` as `true` removes the `NSAlert` default-button designation. The list opens fully checked, so pressing Return right after the dialog opens closes nothing.

The entry button at the bottom of the panel cannot be pressed again until the run finishes. `PanelStore.isClosingWindows` marks the run in progress, and even if the panel reopens in the meantime, the button is drawn disabled.

## 7. File layout

**New files**

| Path | Responsibility |
| --- | --- |
| `Sources/RestageKit/CloseSelection.swift` | Pure logic. Label generation, classifying a selection as app quit / window close |
| `Sources/RestageKitDarwin/OpenWindows.swift` | Enumerates open windows with CGWindowList |
| `Sources/RestageKitDarwin/WindowCloser.swift` | Runs the close and reports the result |
| `Sources/restage/CloseWindowsView.swift` | Checkbox list SwiftUI view and view model |
| `Sources/restage/CloseWindowsDialog.swift` | Dialog assembly and result summary |

**Changed files**

| Path | Change |
| --- | --- |
| `Sources/RestageKitDarwin/AXAttributes.swift` | Add the `AXCloseButton` constant |
| `Sources/RestageKitDarwin/AXWindow.swift` | Add `pressCloseButton()` (shares `press(_:)` with `pressFullScreenButton`). Add a messaging-timeout argument to `windows(ofPID:)` |
| `Sources/restage/WorkspacePanel.swift` | Change the bottom row to a left/right layout and add the button on the left |
| `Sources/RestageKit/Resources/en.lproj/Localizable.strings` | Strings |
| `Sources/RestageKit/Resources/ko.lproj/Localizable.strings` | Strings |

`WorkspacePanel.swift` is 391 lines and already carries several responsibilities: workspace cards, the options menu, rename, shortcuts, and update checks. It gets only the button placement and the `CloseWindowsDialog` call. Enumeration, classification, and execution live in the new files above.

## 8. Types

```swift
// RestageKitDarwin
public struct OpenWindow: Sendable, Equatable {
    public let app: String          // display name
    public let bundleID: String
    public let pid: Int32
    public let number: Int          // CGWindowList window number. The identity of this window
    public let title: String
    public let isMinimized: Bool
    public let isOnCurrentSpace: Bool

    let space: Int?                 // the Space this window lives on. Used when moving
}

// RestageKit — pure logic
public enum CloseSelection {
    public struct Candidate: Sendable, Equatable {
        public let app: String
        public let bundleID: String
        public let title: String
    }

    public struct Row: Sendable, Equatable, Identifiable {
        public let index: Int       // position in the input array
        public let app: String
        public let bundleID: String // used to find the app icon drawn on the row
        public let label: String
        public let startsApp: Bool  // first row of an app group

        public var id: Int { index }
    }

    public struct Plan: Sendable, Equatable {
        public let quitting: [String]        // bundleID
        public let closing: [Int]            // indices into the input array
    }

    public static func rows(for windows: [Candidate]) -> [Row]
    public static func plan(selected: Set<Int>, among windows: [Candidate]) -> Plan
}
```

`CloseSelection` does not reference `OpenWindow` directly. It takes only `Candidate` values. This keeps RestageKit independent of the Darwin layer and lets tests run without real windows. The boundary is the same one `WindowIdentity` already uses.

`rows(for:)` keeps input order but emits windows of the same app together. App order is the order in which each app's first window appeared. `startsApp` marks the first row of an app group and is used only to widen the row spacing; no header is drawn. For an app with a single window, the row label is already the app name, so a header would only repeat it. Whether the app will quit is shown by the "Quits" marker instead (section 5).

`closing` in `plan(selected:among:)` does not include windows of fully selected apps (the apps that go into `quitting`), because the quit request handles those windows too. Finder is left out of `quitting`, so it goes to `closing` even when all its windows are selected.

`OpenWindow` does not hold an `AXWindow`. A window on another Space has no Accessibility element at enumeration time (section 3), so there is nothing to hold. It is therefore a plain value type, `Sendable` and `Equatable`. At close time, `WindowCloser` asks for the Accessibility windows again by `pid` and picks one by `number`. For a window on another Space, it is found only after arriving at that Space.

`OpenWindows.isOpen(_:)`, which decides whether a window is still open, is owned by the same file. The place that decides what enters the list is the place that knows what that check means. The check is a single lookup of the window number in CGWindowList. That lookup does not depend on the Space, so neither a title-matching fallback nor a "if unsure, assume open" safety rule is needed. The answer is now exact.

`WindowCloser` takes a `Plan`, executes it, and returns the list of windows that remain.

## 9. Error handling

- No Accessibility permission — enumeration is impossible, so guide the user at entry and stop
- Unresponsive app during enumeration — if it exceeds the messaging timeout (1 second), that app drops out of the list. It is not reported as an error
- Accessibility call fails (no `AXCloseButton`, press fails) — record the window as remaining. If the window is already gone at that point, count it as success, by the same rule as an app that is already gone.
- Timeout after a quit request — record that app's windows as remaining and move on. Do not force quit
- App already gone during the run — count it as success
- The Space of a window is unknown, or the move to that Space fails — do not try, and record the window as remaining. A window in a place that cannot be reached cannot be closed

A failure in one item does not block the rest. This is the same policy as the existing workspace launch loop.

## 10. Verification

**Unit tests** (`Tests/RestageKitTests/CloseSelectionTests.swift`)

`CloseSelection` is a pure function, so it is a unit-test target.

- An app with one window gets the app name as its label
- Several windows with distinct titles get `App · title`
- Several windows with shared titles, or two or more empty ones, get `App 1`, `App 2`
- If only one such window exists, the app name without a number
- A long title is cut at 24 characters
- Rows are grouped by app, and `startsApp` marks only the first row of each group
- Selecting every window of an app puts that app in `quitting`, and those windows are not in `closing`
- Selecting only some puts them in `closing` only, and `quitting` is empty
- Finder goes to `closing`, not `quitting`, even when all its windows are selected
- With nothing selected, both are empty
- With one app fully selected and another partly selected, `quitting` and `closing` are each filled
- When the windows of two apps interleave and both are only partly selected, `closing` comes out in ascending order

**Manual verification**

1. Open 2 Cursor windows, 1 Safari window, and 1 unsaved Notes document
2. Panel → Close Open Windows → confirm two `Cursor · <project>` rows appear, told apart
3. Uncheck Safari → Close → confirm only Safari stays, Cursor quits, and Notes shows a save dialog
4. Cancel in the Notes dialog → confirm Notes survives and the result alert reports it as a remaining window
5. Repeat step 3 with one full-screen window
6. With a window on another desktop, confirm the marker appears in the list
7. Confirm the `Close All` button ignores the checked state

**Build**

```
swift build
swift test
```

## 11. Name

The panel button label is "Close Open Windows" with the `xmark.circle` icon. Plain "Close" could be read as "close the panel."
