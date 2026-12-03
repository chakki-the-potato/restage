# Step 1 verification results — window placement

Measured: 2026-08-23
Target: 9 sample apps (cursor excluded from the sample)
Machine: built-in display `frame=(0,0,1728,1117)`, `visibleFrame=(0,57,1728,1027)`, `primaryMaxY=1117`
One external display connected, `frame=(-419,1117,2560,1440)`. This scope covers only the primary display.
Rectangle was quit during measurement.

## Results

I ran the whole set once for each of the two slots, `right-half` and `left-half`, and the results were identical. Running with the slot swapped makes the size the app remembers differ from the target, so a real resize is forced.

| App | Cold | Warm | Attempts | Note |
|---|---|---|---|---|
| safari | PASS | PASS | 1 | |
| iterm | PASS | PASS | 1 | |
| xcode | CONSTRAINED | CONSTRAINED | - | fixed-size window 740x460 |
| iina | CONSTRAINED | CONSTRAINED | - | fixed-size window 640x400 |
| chrome | PASS | PASS | 1 | |
| discord | PASS | PASS | 4 | Electron self-resize |
| notion | PASS | PASS | 1 | |
| claude | PASS | PASS | 1 | |
| kakaotalk | PASS | PASS | 1 | |

Totals: PASS 14 / CONSTRAINED 4 / FAIL 0 (18 cases). Identical for both slots.

Most runs took 30 to 60ms. Cold-start iterm and chrome took 110 to 190ms, and discord around 150ms.

## Why CONSTRAINED

In both cases the app's only window does not allow resizing. `AXUIElementIsAttributeSettable` returns false for `AXSize`. Position applies normally.

- **Xcode**: the "Welcome to Xcode" window. `role=AXWindow`, `subrole=AXUnknown`, fixed at 740x460. Opening a project creates a resizable window, but launching without a project leaves only this one.
- **IINA**: the start window. `role=AXWindow`, `subrole=AXStandardWindow`, fixed at 640x400. Opening a video creates a resizable window.

Both are app behavior that cannot be fixed, so they are classified as constraints, not failures.

## Found and fixed during verification

These did not show up from the plan document alone. They appeared only when running real apps.

### 1. Some apps build the AX window tree only when frontmost

Safari returns an empty array for `AXWindows` even when the window is visible on screen and AppleScript returns 1 for `count windows`. A cross-check with System Events gives the same result, so it is Safari's AX behavior, not a problem in our code.

`AppLauncher` launches apps with `configuration.activates = false`, which lands in this state. Once activated, the window shows up within 500ms.

The way to activate was also a problem. I compared the following.

| Method | Result |
|---|---|
| Do nothing | 0 AX windows even after 3 seconds |
| `NSRunningApplication.activate()` | 0 even after 3 seconds |
| AX `AXFrontmost = true` | 1 after 500ms |

macOS ignores `NSRunningApplication.activate()` if the caller is not a GUI app. This tool is a CLI, so that path has no effect. AX works because accessibility permission is already granted, and it does not require new Apple Events permission.

If `WindowWaiter` cannot find a window within 750ms, it sets `AXFrontmost` once and keeps polling.

### 2. A splash window in an Electron app mistaken for the main window

Discord shows a fixed-size 300x300 window right after launch and replaces it with the 1280x870 main window shortly after. The initial `waitForWindow` looked only at `role` and size, so it caught the splash. Position applied, but only the size failed.

Adding the condition that `AXSize` is settable skips the splash. But some apps, like Xcode and IINA, have only fixed-size windows. So if no resizable window appears for 4 seconds (`splashGrace`), it returns the fixed-size window as a fallback. That way the report gives the accurate reason, a size constraint, instead of the wrong "no window".

Before this check was added, both apps were classified as CONSTRAINED, and for Discord that covered a real bug with a constraint. I caught it by checking directly whether a separate main window existed.

### 3. The window element is invalidated during placement

Discord sometimes destroys and recreates its window while starting, so the `AXUIElement` we hold becomes invalid midway. Then the `AXPosition` query fails and it ends with "cannot query window coordinates".

`AXWindow` now carries the owning process's pid, and if placement fails and the element is invalid, it finds the window again and retries once.

### 4. The convergence loop was capped by count

The initial values were 3 attempts / 3 seconds. A Discord cold start uses 4 to 7 attempts, and since one attempt takes 30 to 40ms, the count ran out first with plenty of time left. I changed the limit to 40 attempts / 8 seconds so time is the main constraint. The loop exits immediately on convergence, so fast apps pay no cost.

In addition, before placement starts it waits up to 2 seconds for the window size to stabilize. Placing before the app finishes its own layout leads to overwriting each other repeatedly.

### 5. `waitForWindow` timeout

The recommended 5 seconds catches Xcode. Measured, Xcode takes 3.5 seconds to show a window on a cold start, and AX calls themselves are delayed during startup and eat more of the budget. I raised it to 15 seconds. It returns immediately once a window is found, so the normal case pays no cost.

## Limits of the verification method

Cold-start verification gets weaker if the app remembers its previous placement. If it launches at the same size as the target, no resize happens, so effectively nothing is verified. I actually observed this with Claude.

So the final measurement alternated `right-half` and `left-half`. The slot the app remembers always differs from the target slot, so a real resize is forced every time.

## Why cursor is excluded from the sample

A probe cold start quits the target app. This repository is developed inside Cursor, so keeping cursor in the sample would make the verification kill itself. It actually cut the session once during work.

It is removed from `AppRegistry.probeSample` but kept in the mapping, so querying it individually with `--app cursor` still works. Electron self-resize is covered by discord, notion, and claude, so there is no loss of coverage.

For reference, during Tasks 8 and 9, I confirmed that single-window placement succeeded in Cursor. It moved a window from the external monitor to the left half of the built-in screen on the first try, in 105ms. This is not a formal two-case cold/warm verification.

## Desktop (Space) targeting — verification result and direction for the next cycle

The user actually spreads apps across several desktops, so I revisited Space placement, which the full spec had excluded.

### Workaround verification

I tested the workaround "switch to the target desktop first, then launch the app there so its new window is created there". I injected the desktop switch shortcut through two paths, and **neither one switched.**

| Method | Result |
|---|---|
| Inject `ctrl+→` with `CGEvent` (`.cghidEventTap`) | No switch |
| System Events `key code 124 using control down` | No switch |

I judged by the set of window-owning apps in `CGWindowListCopyWindowInfo(.optionOnScreenOnly)`. This list contains only windows of the current Space, so it must change if the switch happens. `Current Space` in the `com.apple.spaces` plist is written late and could not be used for the judgment.

The Mission Control shortcut settings were active (`AppleSymbolicHotKeys` ids 79 to 82 all `enabled=1`). So it is not a settings problem. macOS does not change Space from synthetic key input.

`ApplicationServices` has 0 public symbols related to Spaces. SIP is enabled on this machine.

Conclusion: within the current permission model, desktop targeting is impossible.

### Direction for the next cycle: optional yabai dependency

Instead of injecting the private SkyLight API directly, call yabai only when it is installed.

```
yabai -m window --space 2
```

The reasons are as follows.

- Partially disabling SIP is unavoidable whichever way we go. Rather than take on that risk and the burden of keeping up with macOS updates, we delegate to a tool that has already solved the problem.
- The restage core uses only public APIs, so the notarization and Homebrew cask distribution path stays intact.
- Without yabai, only that item falls back to full screen and the rest of the placement works as before. It is an optional dependency, so default users are unaffected.

Alternatives considered and not adopted.

- **restage injects directly**: the result is the same, but we take on all the maintenance and lose the distribution path.
- **The Dock's per-app "Assign To Desktop"**: the only method that does not touch SIP, but the setting is manual and restage cannot read or write it. It is documented only as supplementary guidance.

## Step 2 full-screen verification — results and limits

### Results

On the 7 apps that support full screen (safari, iterm, chrome, discord, notion, claude, kakaotalk), **entering the transition always succeeds.** The measured coordinates are `0,33 1728x1084`, and only iTerm differs, at `0,69 1728x1048`, because of its own margin handling.

Before the `setMain` fix, Claude and Notion failed on warm start. Bringing the app to front is not enough. The target window must be set as the main window for the transition to apply.

The remaining transition failure is one discord warm case, with a low reproduction rate (1 in 3 to 4). It looks like the Electron app drops the transition request right after placement.

Exiting full screen is a separate problem. See "Full screen is one-way" below.

Xcode and IINA have no full screen button, so they are classified as `CONSTRAINED`. The welcome window, with no project or video open, does not support full screen.

The iTerm full screen size is `0,69 1728x1048`, different from the other apps (`0,33 1728x1084`). That is iTerm's own margin handling, and the transition itself is fine.

### Two false passes caught in full screen

Both looked like passes by the verdict alone, and only checking the measured coordinates exposed them.

**1. No transition happens unless the app is frontmost.** Setting `AXFullScreen = true` while the app is not frontmost reports success and the attribute becomes true, but the window size stays the same. Cold start passed by accident thanks to the activation fallback in the window wait step, and only warm start failed, so it showed up in a form that makes it easy to look for the cause in the wrong place.

Before the transition, bring the app to front, wait until it has actually come up, then set the target window as `AXMain`. Bringing up only the app without setting the window still failed in Claude.

**2. A value that went back after the transition was taken as the stable value.** It confirmed only that `AXFullScreen` became true and did not look at the size change. Discord sometimes starts the transition and then reverts, and then `settle` returned the reverted size as the stable value, producing the contradictory report "full screen succeeded, measured 864x1027".

Now it checks that `AXFullScreen` becomes true → the size actually differs from the previous value → it stabilizes → the final size is still not the previous value.

Also, a window with no full screen button is classified `CONSTRAINED` right away, without even trying to set `AXFullScreen`. That is better than poking an unsupported action and then reverting.

### Decisive constraint 1: full screen is one-way

With AX alone, you **can put an app into full screen but cannot take it out.**

When an app goes full screen, macOS moves it to a dedicated Space. The screen does not switch to that Space, and AX enumerates only windows of the current Space, so there is no way to reach the window to exit. Setting `AXFrontmost` to bring the app to front does not change the Space. `NSWorkspace.frontmostApplication` points to that app, while `AXWindows` keeps returning an empty array. AppleScript `activate` is the same.

It took two stages to confirm this.

At first I judged the cause to be that the exit code was not symmetric with entry. Only on entry did I bring the app to front and set the target window as `AXMain`, and on exit I only turned the attribute off. I made them symmetric, but the result was the same. I was trying to fix something that cannot be fixed.

**There was a bigger flaw in the verification design.** The gate measured only entering the transition and did not put the restore result in the table. So while probe printed `PASS`, a full screen Space piled up for each app behind the scenes, and the table showed no trace. I found it only after 6 desktops had accumulated on the user's machine. Only after I changed it to reflect the restore result in the output did the Space count growing 2→3→4→5→6→7 show up in the table.

The lesson is that undo actions must also be measured. Whatever is not measured is invisible when it fails.

Currently an exit failure is shown as `WARN` with the reason recorded. It is not turned into a failure because it is a platform limit, not an implementation defect. The user has to exit with `ctrl+cmd+F` themselves.

From a product view this is tolerable. The purpose of restoring a workspace is to **make** the app full screen, and that works. But two things follow.

- Full screen verification is destructive by nature. Each run leaves as many Spaces as there are apps. It cannot be made a repeatable gate.
- If the same workspace is run twice, an app that is already full screen must be left as is. Exiting and re-placing is not possible.

### Decisive constraint 2: AX enumerates only windows of the current Space

This is the result of tracing why several apps "lose their windows" during measurement.

| App | All windows | On current screen | AX |
|---|---|---|---|
| Notion | 2 | 0 | 0 |
| Xcode | 1 | 0 | 0 |
| IINA | 4 | 0 | 0 |
| Discord | 2 | 0 | 0 |
| Safari | 4 | 0 | 0 |
| Claude | 5 | 1 | 2 |

Counting with `CGWindowListCopyWindowInfo(.optionAll)`, the windows are alive, but with `.optionOnScreenOnly` it is 0, and the AX count matches the latter. The windows were not lost. They are on another Space.

Two things follow from this.

**For the verification method**: full screen verification pollutes its own measurement environment. Making an app full screen makes macOS create a dedicated Space and the system moves to it. Running the 7 apps in sequence scatters windows across several Spaces, and apps that come later vanish from AX. The mass failure I observed earlier was this phenomenon overlapping with the screen lock.

Full screen verification is valid only if each app runs independently and, between runs, the windows are confirmed to be on the same Space.

**For the product**: restage can place only windows that are on the current Space. If the user uses several desktops, apps on other desktops cannot even be queried. The earlier conclusion "desktop targeting is impossible" thus extends to selecting which windows to place. This constraint is resolved together with introducing the optional yabai dependency.

### Side finding: screen lock

On a locked screen, AX cannot enumerate any app's windows. The initial implementation reported every item as "window did not appear" at that point, completely hiding the cause. I changed probe to check the lock state before running and to stop with the reason.

When running long verification, block the lock.

```
caffeinate -d -i -t 1200
```

## Additional findings in follow-up verification

### An app that enforces a minimum size without exposing `AXMinSize`

To verify Xcode with a project open, I added a `--warm-only` option. Probe always started from a cold start, which quit the app, so there was no way to verify the state of real use.

With a project open, Xcode has a normal window (`1400x900`, `AXStandardWindow`, `sizeSettable=true`, with a full screen button). But when placed, the width stops at 940.

On direct checking, Xcode enforces a minimum width of 940 while the `AXMinSize` query returns `-25205` (attribute unsupported). Requesting 800x900 gives 940x900, and requesting 600x700 gives 940x700. The height changes as requested.

The existing constraint detection depended only on `AXMinSize`, so it missed this and reported `FAIL`. I extended it to judge by behavior. If one axis matched the request and only the other axis is pinned larger than requested, it means the app accepted the resize itself, so the remaining axis difference is something the app blocked.

The same detection also revealed KakaoTalk's minimum height of 640 (it appears only in the `q1` slot).

### A misdiagnosis caused by the inference, and its correction

As soon as I added this inference, it produced one wrong reason. It reported Claude, stuck in full screen, as "minimum size 1728x1084". That was the full screen size, not a minimum size.

I blocked it in two layers.

- If the window is full screen, report full screen as the reason before entering the minimum size check.
- The inference applies only when the position matches the target. If the position is off too, it is a different problem, not a size constraint, and reporting a minimum size then would hide the cause.

### Telling a window on another Space from no window

An app stuck in full screen showed 0 windows in AX and was reported as "window did not appear". The window existed fine, but the reason was untrue.

`CGWindowList` sees windows regardless of Space, so comparing against the AX result tells the two apart. It now reports "4 windows are on another Space and cannot be accessed".

### Final placement results (warm-only, `q1`)

| Result | Count | Details |
|---|---|---|
| PASS | 5 | safari, iterm, chrome, discord, notion |
| CONSTRAINED | 3 | xcode (minimum width 940), iina (fixed size), kakaotalk (minimum height 640) |
| FAIL | 0 | |

claude was excluded because it is stuck in full screen. The user must exit with `ctrl+cmd+F` themselves.
