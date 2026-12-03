# restage Stage 7 Design — Global Hotkeys

Date: 2026-08-23
Scope: Stage 7 of the work order in section 8 of the full spec
Prerequisite: `2026-08-23-menubar-ui-design.md` (Stage 6)
Status: Approved

## 1. Goal

Register the `hotkey` field in the config so one key restores a workspace.

```yaml
workspace: dev
hotkey: "ctrl+alt+cmd+1"
```

Completion criteria:

- Registered hotkeys work while the menu bar is running.
- An invalid `hotkey` string is reported as an error, not silently ignored.
- If registration fails because of a conflict with another app, only that workspace is skipped and the reason is recorded.
- The menu shows the registered hotkey.

## 2. Why Carbon

Register with `RegisterEventHotKey` (Carbon HIToolbox). We confirmed this on this machine.

```
InstallEventHandler status=0
RegisterEventHotKey status=0 ref=true
>>> hotkey pressed! id=1
```

**No extra permission is needed.** It works regardless of the Accessibility permission.

Alternatives we did not adopt:

- `NSEvent.addGlobalMonitorForEvents` needs the Accessibility permission and cannot consume events. The key is also delivered to other apps.
- A `CGEvent` tap needs the Accessibility permission and intercepts all system-wide key input, which is excessive permission.

The Carbon API is old, but it is still the standard path for global hotkeys, and there is no public replacement.

### 2.1 Synthetic key input fires it

We confirmed this during verification. Synthetic key input (`osascript key code`) also fired the Carbon hotkey.

In Stage 3, the Space switch shortcut did not work with synthetic input. That is a system-handled shortcut, so it ignores synthetic events. A Carbon hotkey is an app-level registration, so it goes through the normal event path.

As a result, **Stage 7 can be verified automatically.** There is no part that can only be confirmed by a person clicking, as with the Stage 6 menu bar.

## 3. Scope of validity

Hotkeys are valid only while the menu bar is running. `restage menubar` must be running.

The CLI (`restage open dev`) does not register hotkeys. The process exits when the command finishes, so registering would be pointless.

## 4. String format

```
ctrl+alt+cmd+1
cmd+shift+d
opt+f5
```

**Modifiers** — Order and case do not matter.

| Notation | Meaning |
|---|---|
| `cmd`, `command` | Command |
| `ctrl`, `control` | Control |
| `alt`, `opt`, `option` | Option |
| `shift` | Shift |

**Key** — The last component.

- `0` to `9`, `a` to `z`
- `f1` to `f12`
- `space`, `return`, `tab`, `escape`

No modifier at all is an error. A global hotkey without a modifier would intercept normal typing, so we do not allow it.

## 5. Layer separation

The parse result is represented in a form that does not depend on the OS. Carbon constants exist only inside `RestageKitDarwin`.

```swift
public struct HotkeySpec: Equatable, Sendable {
    public let modifiers: Set<HotkeyModifier>
    /// Normalized key name. "1", "a", "f1", "space", and so on.
    public let key: String

    public static func parse(_ raw: String) throws -> HotkeySpec
    public var displayString: String   // "⌃⌥⌘1"
}

public enum HotkeyModifier: String, Sendable, CaseIterable {
    case command, control, option, shift
}
```

`displayString` is the symbol string shown in the menu. The order follows the macOS convention, `⌃⌥⇧⌘`.

## 6. Registration and conflicts

At menu bar startup, iterate over the registered workspaces and register only those that have a `hotkey`.

Registration results fall into three cases.

| Result | Meaning |
|---|---|
| Registered | Show the hotkey symbols on the right of the menu item |
| Format error | The config needs fixing. Put the reason in the menu tooltip |
| Conflict | Another app already uses the combination. Put the reason in the tooltip |

**One workspace's registration failure does not block the rest.** This is the same principle we have kept since Stages 1 to 6.

If several workspaces use the same hotkey, only the first one is registered and the rest are reported as conflicts.

## 7. Reflecting config changes

The menu is rebuilt every time it opens, but hotkeys cannot be. Registration is a resource tied to the process lifetime.

The config list is re-read when the menu opens, so at that point we **compare the registered state with the config and re-register if they differ**. Edit the file and open the menu once, and the change takes effect.

We unregister everything and register again. There are never more than a few dozen workspaces, so there is no reason to compute a diff.

## 8. Module boundaries

```
Sources/
  RestageKit/
    HotkeySpec.swift          String parsing and display string (pure)
    ConfigError.swift         (modified) add invalidHotkey

  restage/
    HotkeyRegistry.swift      Carbon register and unregister, callback delivery
    MenuBarController.swift   (modified) register at startup, show in the menu
```

`RestageKitDarwin` is not modified. Hotkeys are needed only by the menu bar and are unrelated to the engine.

`HotkeyRegistry` lives in the `restage` target because it is menu-bar-only. Putting it in the library layer would make the CLI link it, and the CLI does not use it.

## 9. Verification

### 9.1 Unit tests

`HotkeySpec.parse`

- Modifier order and case do not matter
- Aliases (`cmd`/`command`, `alt`/`opt`/`option`)
- Digits, letters, function keys, special keys
- No modifier → error
- Unknown modifier → error
- Unknown key → error
- Empty string → error

`displayString`

- `ctrl+alt+cmd+1` → `⌃⌥⌘1`
- Sorted in `⌃⌥⇧⌘` order even if the input order differs

### 9.2 Integration verification

Launch the menu bar and confirm firing with synthetic key input. No human hands are needed.

- Whether registration succeeds
- Whether the workspace runs after synthetic key input
- When a conflicting combination is put in two workspaces, only one is registered and the other gets a reason
- Whether an invalid format shows up in the menu tooltip

## 10. Left for follow-up cycles

- Edit screen. App picker, slot selection, drag reordering.
- App bundle, launch at login, notarization, Homebrew cask distribution.
- A way to specify which window to move for apps with several windows.
- Space assignment. Optional yabai dependency.
