# Window selection — design and verification results

Measured: 2026-08-23

## Problem

It surfaced in step 6 real use. `{type: app, app: safari, slot: left-half}` moved Safari's **start page window**. At that moment Safari had two windows (the start page and a workspace-only one).

The step 1 rule, "if there are several windows, place the most recently active one", worked as written. But for apps like browsers that use many windows, **it is unpredictable which window will move.**

## Solution

App items get an optional `title`. Give part of a window title and only that window is targeted.

```yaml
items:
  - {type: app, app: safari, slot: left-half, title: 시작 페이지}
  - {type: app, app: safari, slot: right-half, title: Example}
```

Without it, the most recently active window is chosen as before. Existing configs work unchanged.

Matching is a case-insensitive substring match. If several match, the most recently active of them is used.

The key is named separately from `window: shared | separate` on `BrowserItem` because the two are different concepts. For a browser it decides which window gets the tabs. For an app it decides which window to move.

## Layers

The parse result is expressed as an OS-independent `WindowSelector`. AX calls live only inside `WindowWaiter`.

```swift
public struct WindowSelector: Sendable, Equatable {
    public let titleContains: String?
    public static let mostRecentlyActive = WindowSelector(titleContains: nil)
}
```

`WindowEngine.waitForWindow` now takes a `selector`. There is only one implementation and four call sites, so the protocol change is cheap.

## Verification

### Unit tests

Six were added, bringing the total to 97. They cover the default when `title` is absent, independence between items, and that the error message contains the real window list.

### Integration verification

I **forced the two windows into each other's positions** and checked that they were restored.

```
run after forced move → placed 2
after restore:
  시작 페이지    -> 0,33 864x1060
  Example Domain -> 864,33 1728x1060
```

Each window found its own place by title. The second run gives `alreadySatisfied 2` and no window moves.

## Found and fixed during verification

### 1. The idempotency check passed by looking at the wrong window

In the first verification, both items came out `alreadySatisfied`. It was not because the windows were actually in place.

`CurrentState.isPlaced(pid:target:)` returns true if **any window of that app** is at the target. Safari already had one window on each side, so both checks passed no matter which window was where. Even with the windows swapped, it would have answered "already at target".

For items with a title, the fix skips this fast check. It finds the window first and then compares **that window's coordinates** directly.

The result table exposed this misjudgment. It was odd that `alreadySatisfied` appeared even though I had swapped the windows, so I looked into it.

### 2. "No open windows" was not true

When I specified a title that does not exist, it printed this.

```
No window with a title containing '존재하지않는창' was found. No open windows
```

Safari had two windows. After the timeout the window list is queried again, and at that moment Safari was not frontmost, so AX returned an empty array. This behavior has been known since step 1 and I stepped on it again here.

The fix remembers the titles seen while polling.

```
No window with a title containing '존재하지않는창' was found. Open windows: Example Domain, 시작 페이지
```

The real window titles appear, so the user can fix it right away.

### 3. The classification was wrong

A title mismatch was reported as `unreachable`. This happened because anything with `CurrentState.windowCount > 0` was classified that way.

`unreachable` should mean only "it is on another Space and cannot be touched". A title that does not match is fixed by editing the config, so `failed` is correct.

## Known limits

- The app changes the title. A browser window title changes with the active tab, so switching tabs can break the match. Choosing a stable substring is up to the user.
- If several windows have the same title, the most recently active one is used. No more precise way to specify is provided.
