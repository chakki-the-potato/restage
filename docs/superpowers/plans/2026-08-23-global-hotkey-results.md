# Step 7 verification results — global hotkeys

Measured: 2026-08-23

## Results

### Registration and firing

I put `ctrl+alt+cmd+1` in `dev.yaml` and `ctrl+alt+cmd+2` in `research.yaml`, launched the menu bar app, and sent synthetic keys.

```
2 registered: dev=registered(key: "1"), research=registered(key: "2")
>>> hotkey fired: dev
>>> hotkey fired: research
```

Both registered and both fired.

### Duplicate conflict

I gave two workspaces the same combination.

```
2 registered: research=conflicted(key: "1"), dev=registered(key: "1")
```

Only one registers and the other is reported as `conflicted`. A failure on one side does not block registration of the other.

### Format error

I set `hotkey: "hyper+9"`.

```
2 registered: dev=registered(key: "1"),
              research=invalid(reason: "Invalid hotkey format: 'hyper+9'.
                               Unknown modifier: hyper. Allowed: cmd, ctrl, alt, shift")
```

It is not silently ignored. The output says which value is wrong and why. Registration of the other workspace proceeds.

### Unit tests

Eight tests cover `HotkeySpec.parse` and `displayString`. They cover modifier order, case, aliases, the supported key list, no modifier, an unknown modifier, an unknown key, and display string alignment.

## Why automatic verification was possible

The step 6 menu bar needed a human to look at click results. Step 7 does not.

**Synthetic key input fires Carbon hotkeys.** In step 3, the Space switch shortcut did not work with synthetic input, because it is a system-handled shortcut that ignores synthetic events. Carbon `RegisterEventHotKey` is an app-level registration, so it goes through the normal event path.

That let me confirm all three paths (registration, conflict, format error) with no human involved.

## Corrected during verification

### Wrong verification method

At first I tried to confirm the position after a hotkey fired with `probe --app safari --slot left-half --warm-only`. But that command **moves Safari to the left half itself.** The check could not tell whether the hotkey or probe did the move.

I switched to a read-only position query. Safari then had 3 windows, and one of them was already at the target position, so again the result was not decisive.

In the end I settled it by logging the firing itself. **Use a method that does not change the observed target, or observe the cause point directly.**

### `NSMenuItemBadge` is macOS 14 and later

I tried to attach the hotkey to the menu item as a badge, but the deployment target is macOS 13, so it cannot be used. I switched to appending symbols after the title.

## Known limits

- Hotkeys work only while `restage menubar` is running. The CLI does not register them. The process exits when the command ends, so registering would be pointless.
- A combination already used by another app does not register. There is no way to find out which app uses it, so the reason cannot name it.
- There is no launch at login yet, so after a reboot you must run `restage menubar` yourself. It will be handled in the distribution cycle together with the app bundle.
