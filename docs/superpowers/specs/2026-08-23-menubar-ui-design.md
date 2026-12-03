# restage Stage 6 Design — Menu Bar UI

Date: 2026-08-23
Scope: The menu bar part of Stage 6 of the work order in section 8 of the full spec
Prerequisite: `2026-08-23-workspace-registry-design.md` (Stage 5)
Status: Approved

## 1. Goal

Click a workspace in the menu bar to run it.

Completion criteria:

- `restage menubar` shows a menu bar icon.
- The menu lists the registered workspaces, and clicking one runs it.
- Editing a config file is reflected in the menu without a restart.
- A broken config is shown with its reason instead of being hidden.
- Failures are reported.

## 2. Scope

**Included** — Menu bar icon, workspace list, click to run, failure alert, opening the config folder.

**Excluded**

- Edit screen. It is part of Stage 6 in the full spec, but we left it out of this cycle. It is a schema CRUD form with an app picker, slot selection, and drag reordering, so its size is a separate matter, and writing YAML by hand is faster for now.
- Hotkey binding (Stage 7).
- Launch at login. It needs an app bundle, so the distribution cycle covers it.

## 3. Structure — one binary with a subcommand

`restage menubar` shows the menu bar. With any other arguments, it behaves as the CLI, as before.

We do not build a separate executable because of the Accessibility permission. Stage 1 chose a single Swift binary on the grounds that "one binary means one approval". A separate menu bar binary would make the user approve twice and re-approve both on every update. There is no reason to break that rationale here.

### 3.1 Why not SwiftUI

A SwiftPM executable target cannot have both `main.swift` and `@main`. `main.swift` currently dispatches the CLI commands, so we cannot use SwiftUI's `App` lifecycle (`MenuBarExtra`).

Building directly with `NSStatusItem` removes this constraint. We confirmed that it works together with `main.swift` in a SwiftPM executable. The status item was created, and both `button` and `isVisible` were true.

The menu is only a list and a few actions, so SwiftUI would give no benefit anyway.

## 4. Menu layout

```
dev
research
broken            (disabled, error reason in tooltip)
─────────────
Open Config Folder
Quit
```

If there are no workspaces, put a disabled notice item where the list would be.

```
No workspaces saved yet
─────────────
Open Config Folder
Quit
```

If the directory itself does not exist, change the notice text to match.

## 5. Rebuild every time

In `NSMenuDelegate.menuWillOpen`, clear the menu, call `WorkspaceRegistry.list()` again, and fill it.

If the menu were built only once, the app would need a restart after a config file is edited. Editing files directly is how this tool is edited, so needing a restart would make it hard to use.

Listing only parses a few files, so doing it at the moment the menu opens is not noticeable.

## 6. Broken config

Follow the same principle as the CLI's `restage list`. Do not remove it from the list. Keep it as a disabled item and put the error reason in the tooltip.

If it is missing from the list, the user assumes the file does not exist and looks in the wrong place. We confirmed this failure mode repeatedly in Stages 1 to 5.

## 7. Running and feedback

Clicking a menu item runs that workspace. The flow is the same as `restage open <name>` and uses `WorkspaceRunner` as is.

**Alert only on failure.** Because this is a GUI process, stdout is not visible, so show which item failed and why with an `NSAlert`. If everything succeeds, show nothing. The workspace being placed in front of the user is itself the feedback.

The items to report are those where `OutcomeStatus.isSuccess` is false. `constrained` and `alreadySatisfied` count as success, so they are not reported.

While a run is in progress, block duplicate runs. If another item is clicked before the run finishes, ignore it.

## 8. Accessibility permission

At menu bar startup, check the Accessibility permission. If it is missing, show a guidance alert and then open System Settings. Use the CLI's onboarding message as is.

The menu bar appears even without the permission. After the user grants it, clicking again works.

## 9. Module boundaries

```
Sources/restage/
  MenuBarCommand.swift     Entry point for restage menubar
  MenuBarController.swift  NSStatusItem, menu construction, running and alerts
  main.swift               (modified) add the menubar branch
```

`RestageKit` and `RestageKitDarwin` are not modified. The menu bar is a thin shell that calls the existing `WorkspaceRegistry`, `WorkspaceResolver`, `WorkspaceRunner`, and `DisplayCatalog`.

We do not share the run flow with `OpenCommand`. `OpenCommand` is CLI behavior that returns an exit code and prints a table to stdout, while the menu bar is GUI behavior that shows alerts, so the output differs. The flows look the same, but merging them by force would make both awkward.

## 10. Verification

### 10.1 Automated verification

Only what can be checked inside the process is checked automatically.

- The status item is created, `button` is not nil, and `isVisible` is true
- After `menuWillOpen`, the number and titles of menu items match the registered workspaces
- A broken config item is disabled and its tooltip carries the error
- When there are no workspaces, the notice item appears

We do not add a flag like `--selftest` for verification. Instead, we split the part where `MenuBarController` builds the menu into a pure function and unit test it. Creating and inspecting an `NSMenu` is possible in a `@MainActor` test.

### 10.2 What a person must check

Whether a click actually places the workspace cannot be confirmed automatically. The user must look at the following directly.

- Whether the icon appears in the menu bar
- Whether clicking it shows the list
- Whether clicking an item places the workspace
- Whether an alert appears when there is a failure

Through Stage 5 we proceeded with automated verification throughout, but that approach does not work for a GUI. We state this limitation openly.

## 11. Left for follow-up cycles

- Edit screen. App picker, slot selection, drag reordering.
- Hotkey binding (Stage 7). Uses the config's `hotkey` field.
- App bundle and launch at login. Notarization and Homebrew cask distribution come with them.
- Space assignment. Optional yabai dependency.
