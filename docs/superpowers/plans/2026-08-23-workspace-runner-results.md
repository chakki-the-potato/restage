# Step 3 verification results — workspace run loop

Measured: 2026-08-23
Machine: built-in `visibleFrame=(0,57,1728,1027)`, external `visibleFrame=(-419,1117,2560,1410)`, `primaryMaxY=1117`
Apps verified: safari, notion, iterm
Rectangle was quit, and `caffeinate` blocked the screen lock.

## Results

### Two-screen placement

`examples/two-screens.yaml` — two side-by-side splits on the built-in display, one full-screen on the external.

```
SCREEN      APP         RESULT            EXPECTED               ACTUAL
main        safari      placed            0,33 864x1027          0,33 864x1027
main        notion      placed            864,33 864x1027        864,33 864x1026
side        iterm       placed            -419,-1410 2560x1410   -419,-1410 2560x1410
```

The external display target has a negative y because that screen sits above the primary display and occupies a negative region of the AX coordinate system. The measurement matches the target exactly.

### Idempotency

I ran the same command two and three times.

```
main        safari      alreadySatisfied
main        notion      alreadySatisfied
side        iterm       alreadySatisfied
```

No window moves at all. Notion settled 1pt smaller than requested on the first run (`864x1026`), and the 2pt tolerance absorbed it.

### Partial failure

I mixed a nonexistent app with a display that is not connected.

```
main        safari          alreadySatisfied
main        nonexistent-app failed            App not in registry: nonexistent-app
missing     -               skipped           External display 9 is not connected
exit code 1
```

A failure in one item does not block the rest.

### Browser item

```
web         safari      placed
web         chrome      skipped   Browser tab control is not implemented yet
exit code 1
```

It is not silently ignored. It shows in the result.

### Config error

```
restage open /tmp/restage-bad.yaml
Invalid config format. DecodingError.dataCorrupted: Data was corrupted.
Path: screens[0].items[0].slot. Debug description: Cannot initialize Slot from invalid String value nonsense
exit code 2
```

The error message keeps the path, so it shows right away which field of which item is wrong. The exit code is 2 because the file needs fixing, which distinguishes it from environment problems (1).

## Found and fixed during verification

### 1. `NSScreen.visibleFrame` does not report the menu bar of a secondary display

Placing with `slot: full` on the external display failed with the height 30px short. `visibleFrame` reports the external display's `topInset` as 0, but the OS actually reserves 30px.

At first I almost concluded: "each display has its own Space, so the external has a menu bar, and the OS does not reflect it in `visibleFrame`". The plan was to estimate the menu bar thickness and subtract it.

The real cause was different. **If the process is not initialized as a GUI app, AppKit does not compute the exact usable area of secondary displays.** I confirmed this by measuring inside the same process.

```
Before NSApplication init: [1] visible=(-419,1117,2560,1440) topInset=0
After init (.accessory):   [1] visible=(-419,1117,2560,1410) topInset=30
The primary display has topInset=33 in both cases
```

`NSWindow.constrainFrameRect(_:to:)` also returns `topInset=30` after initialization. `NSStatusBar.system.thickness` returns 22, which has nothing to do with this value. So it was a value that estimation could not produce.

`AppKitBootstrap.ensureGUIApplication()` creates `NSApplication.shared` and switches the policy to `.accessory` only when it is `.prohibited`. It does not overwrite an already set policy. When the menu bar UI in a later cycle uses `.regular`, that setting must be preserved.

After the fix, external placement is exact on the first try.

### 2. `isFullScreen` did not check which display the window is on

It judged by size alone, so a normal window filling the external display (2560x1410) was misjudged as full screen relative to the primary display (1728x1027).

It is the core of the idempotency check, so left as is, it would have assumed the window was already full screen and skipped placement. The fix also checks whether the window center is inside that display's AX region.

### 3. The report broke declaration order

It collected execution failures first and emitted them, so failed items came before successful ones. The report was breaking this project's convention that config array order is the order.

Execution still tries everything first (so the startup times of several apps overlap), but reporting is now separated and follows declaration order.

### 4. Long app names broke the table

The next column was attached directly after a value that exceeded the column width. The fix leaves at least one space.

## probe-protected apps

The apps the verification harness must never touch are kept in code as `AppRegistry.protected`.

> On 2026-08-24 this approach was dropped. Instead of keeping a protection list in code, the forced quit in probe became opt-in. App names baked into a list apply only to this computer.

- `cursor` — this repository is developed inside Cursor. Quitting it would cut the session.
- `chrome` — the user is working in it.

`probe --app chrome` is refused before running. Previously this was blocked by writing "do not touch" in the subagent instructions, and it failed once, quitting Cursor and cutting the session. It is blocked by code, not by instructions.

`restage open` is not affected. If an app is declared in a config, it is placed normally. The protection covers only quitting apps for a cold start.

## Why full screen is excluded from integration verification

As step 2 confirmed, full screen is one-way. AX can enter it but cannot leave it, and each verification leaves a dedicated Space behind. In an earlier cycle this left 6 desktops on the user's machine.

Entering full screen itself was verified in step 2 for 7 kinds of apps. What step 3 newly needs to confirm is the idempotency check through `CurrentState.isFullScreen`. That was handled by fix 2 above, and I judged repeating destructive verification not worth it.

It works if you use a `mode: fullscreen` config. After running, though, you must exit manually with `ctrl+cmd+F`.

## Remaining items

- IINA and Xcode were not included among the verified apps this time. The size constraints confirmed in step 2 still apply (Xcode minimum width 940, IINA fixed-size window).
- Discord warm start fails the full screen transition 1 in 3 to 4 times. Observed in step 2, and the cause is not determined.
