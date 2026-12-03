# Step 4 verification results — browser tab control

Measured: 2026-08-23
Browser verified: Safari only. Chrome was excluded because the user was working in it and had YouTube open.
Rectangle was quit, and `caffeinate` blocked the screen lock.

## Results

### Opening tabs and placing the window

`examples/research.yaml` — `window: separate`, `slot: right-half`, 2 tabs.

```
web  safari  placed  864,33 864x1027  864,33 864x1027  1 tab added.
```

A dedicated window is placed on the right half and the tabs open. The user's existing Safari window (start page) is left alone.

### Idempotency

```
web  safari  alreadySatisfied  864,33 864x1027  -  2 tabs and window position already at target
```

Repeated runs add no windows and no duplicate tabs.

### Preserving user tabs

I manually added `https://example.net` to the dedicated window and ran again.

```
tabs: https://example.com/  https://example.org/  https://example.net/
```

The manually added tab stayed. The non-destructive principle holds in practice.

### Incremental additions

I added `https://example.edu/` to the config and ran again.

```
web  safari  placed  ...  1 tab added.
tabs: https://example.com/  https://example.org/  https://example.net/  https://example.edu/
```

Only the new URL opens, and existing tabs stay.

### Unsupported browser

```
web  notion  skipped  Unsupported browser. Supported: safari, chrome
```

## Found and fixed during verification

### 1. Inside a `tell` block, `tab` resolves to the browser class

This is the most important finding. The script that reads the window list used AppleScript's `tab` constant as a field separator, but inside a `tell application "Safari"` block it resolves to Safari's `tab` class.

I caught it by checking the actual output at the byte level.

```
16522tabfavorites://
16524tabhttps://example.com/
```

The output contains the string `tab`, not a tab character (`\t`). Parsing failed everywhere, so the window list was always empty, and the run failed with an unrelated reason: the new window did not appear. The window had in fact been created correctly.

The fix builds the separator outside the `tell` block with `character id 9`. The line separator is built outside for the same reason.

This kind of error is invisible from the code alone. The generated script is syntactically fine and runs successfully. Only the result string is silently wrong.

### 2. The browser item had no idempotency check

The window was re-placed on every run even when no tab was added. App items check current state with `isSatisfied`, but the browser item had no such step.

It showed in the result table too. The second run came out as `placed` instead of `alreadySatisfied`, with an empty note, so the report did not record that nothing was done.

It now reports `alreadySatisfied` when zero tabs are added and the window is already at the target position.

## Environment problem during verification

The first run failed with `unreachable`. Safari's windows were on another Space, so AX could not query them. That state was left over from the verification of earlier steps.

The report itself was accurate. It distinguished that `CGWindowList` showed 2 windows while AX showed 0, and said that 2 windows are on another Space and cannot be accessed. The distinction added in step 3 paid off here.

I quit Safari so it would relaunch on the current Space, and continued verifying.

This is also a real limit of the product. If the user uses several Spaces, windows on other Spaces cannot even be queried. It will be handled in a later cycle together with Space targeting.

## Known limits

- Tab order is correct only on the first run. Tabs added later go to the end of the window. Guaranteeing order would mean closing existing tabs, which erases user work, so I did not choose that.
- If two workspaces have the same first URL, they mistake each other's windows for their own in `separate` mode.
- The Chrome path is covered only by unit tests on the generated script string. Real execution was not verified.
- The Apple Events permission denial (-1743) path could not be reproduced because permission was already granted on this machine. It was confirmed by code review only.
