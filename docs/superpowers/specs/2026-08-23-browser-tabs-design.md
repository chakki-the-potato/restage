# restage Stage 4 Design — Browser Tab Control

Date: 2026-08-23
Scope: Stage 4 of the work order in section 8 of the full spec
Prerequisite: `2026-08-23-workspace-runner-design.md` (Stage 3, PR #2)
Status: Approved

## 1. Goal

Run the `type: browser` items in the config. Open the declared URLs as browser tabs and, if requested, place that window too.

Completion criteria:

- The URLs declared in the config open as browser tabs.
- Running the same command twice does not add windows or duplicate tabs.
- Tabs that were already open and tabs the user opened separately stay as they are.
- If the Apple Events permission is missing, report that as the reason and continue with the remaining items.

## 2. Scope

**Included**

- Opening tabs in Chrome and Safari
- Handling `window: shared | separate`
- Optional placement of the browser window
- Detecting and explaining Apple Events permission errors

**Excluded**

- Other browsers (Firefox, Arc, and so on). Their AppleScript dialects differ, so we do not add them without verification.
- Fixing tab order after the fact. See section 4 below.
- Workspace name registry (Stage 5), menu bar UI (Stage 6), hotkeys (Stage 7)

## 3. Schema changes

Add two fields to `BrowserItem`.

```yaml
- type: browser
  app: chrome
  window: separate      # shared | separate. Default is separate
  slot: right-half      # Optional. If absent, window size and position are left alone
  tabs:
    - https://example.com/a
    - https://example.com/b
```

`slot` is optional so that a user's window is not resized without asking when `window: shared`. Defaulting it to `full`, as app items do, would resize a window we are only borrowing.

## 4. Non-destructive principle

**Nothing is closed.** Tabs already open, tabs the user opened separately, and other windows all stay as they are.

The behavior is as follows.

1. Find the target window.
2. Read the URLs already open in that window.
3. Add as new tabs only the URLs that are in the config but not in the window.
4. If there is no target window, create one and open the config's tabs in order.

The cost of this decision is that **tab order is correct only on the first run**. Tabs added later are appended to the end of the window. Guaranteeing order would require closing the existing tabs and rebuilding them, which would destroy work the user has open. We chose protecting the user's work over order.

This extends the rule in the full spec that "anything not in the config is left alone". It applies to tabs the same principle Stage 1 set: "apps not declared in the config are never hidden or quit".

## 5. Identifying the target window

It depends on the `window` value.

**`separate` (default)** — A dedicated workspace window. Find the window whose first tab is the config's first URL. If none exists, create a new window.

The first tab URL serves as the marker because the browser offers no way to attach an arbitrary marker to a window. Window ids become invalid when the browser restarts, and window titles change with tab content. The first tab URL stays stable in a window we created.

The limitation is clear. If two workspaces share the same first URL, each mistakes the other's window for its own. This is a constraint config authors need to know, so we document it.

**`shared`** — Borrow the user's window. Target the frontmost browser window, and create a new window if there is none.

## 6. URL comparison

Deciding "is it already open" requires comparing URLs, and the URL the browser returns may differ as a string from what the config says.

The normalization rules are:

- If there is no scheme, prepend `https://`. The config may say `example.com`.
- Remove a trailing `/`. The browser returns `https://example.com` as `https://example.com/`.
- Lowercase the host.
- Leave the query and fragment untouched. They may identify different pages.

This normalization is a pure function and is covered by unit tests.

## 7. Module boundaries

```
Sources/
  RestageKit/
    WorkspaceConfig.swift     (modified) add window and slot to BrowserItem
    ScreenPlan.swift          (modified) add TabPlan
    URLNormalizer.swift       URL normalization (pure)
    WorkspaceResolver.swift   (modified) resolve browser items into TabPlan

  RestageKitDarwin/
    AppleScriptRunner.swift   Runs NSAppleScript and classifies permission errors
    BrowserDialect.swift      AppleScript syntax differences between Chrome and Safari
    TabController.swift       Tab lookup, window identification, tab insertion
    WorkspaceRunner.swift     (modified) handle browser items
```

Per-browser dialect differences are confined to `BrowserDialect`. The vocabulary differs, for example Safari uses `current tab` and Chrome uses `active tab`. Adding a new browser touches only this file.

`AppleScriptRunner` runs scripts through `NSAppleScript` and returns the result or error. We do not use ScriptingBridge because each browser needs generated headers, and we use only a few operations, so it gains nothing.

## 8. Execution flow

For each browser item:

1. Launch the app or find the existing process. Use Stage 3's `AppLauncher` as is.
2. Wait for a window to appear. Use Stage 3's `WindowWaiter`.
3. Identify the target window. By first URL for `separate`, by frontmost window for `shared`.
4. Read the current tab URL list of that window.
5. Open, in order, only the URLs that are in the config but not in the window, as new tabs.
6. If `slot` is present, place that window.

`slot` placement uses Stage 3's `WindowPlacer` as is. However, the window to place must be **the one we did the tab work in**, not the first entry of the AX window list. The window identified through AppleScript has to be matched with an AX window, so after the tab work we raise that window to the front and then use the first entry of the AX window list.

## 9. Failure handling

Use Stage 3's `OutcomeStatus` as is and fill in the reason in a browser context.

| Situation | Result | Reason |
|---|---|---|
| All tabs already open | `alreadySatisfied` | Already in the target state |
| Some tabs newly opened | `placed` | Number of tabs opened |
| No Apple Events permission | `failed` | Automation permission guidance |
| Unsupported browser | `skipped` | Supported list guidance |
| App launch failed | `failed` | Same as Stage 3 |

An Apple Events permission denial arrives as AppleScript error `-1743`. We detect it separately and show the following.

```
Allow restage to control <browser> in
System Settings > Privacy & Security > Automation.
```

The reason is the same as for detecting a locked screen separately in Stage 3. If we hide the reason, the user cannot fix it.

Other items continue even when a permission denial occurs.

## 10. Tests

### 10.1 Unit tests (pure functions)

`URLNormalizer`

- Add `https://` to a URL without a scheme
- Remove the trailing slash
- Lowercase the host
- Preserve the query and fragment
- Leave an already normalized URL unchanged

`BrowserDialect`

- The AppleScript string generated for each of Chrome and Safari
- Escaping when a URL contains a quote

`WorkspaceResolver`

- A browser item is resolved into a `TabPlan`
- Defaults for `window` and `slot`
- Order of multiple browser items is preserved

### 10.2 Integration verification

Use Safari only. The user is working in Chrome.

- New workspace → tabs are created in order in a dedicated window
- Run twice → no new windows and no duplicate tabs, `alreadySatisfied`
- Re-run after the user adds a tab → the added tab stays
- Add one URL to the config and re-run → only that one opens
- `window: shared` → added to the frontmost window
- With `slot` set, the window is placed

During verification, use `caffeinate` to prevent the screen from locking. As confirmed in Stage 3, AX sees no windows on a locked screen.

## 11. Known limitations

- Tab order is correct only on the first run. Tabs added later are appended to the end of the window.
- If two workspaces share the same first URL, in `separate` mode each mistakes the other's window for its own.
- Browsers other than Chrome and Safari are not supported.
- The Apple Events permission shows a one-time popup per target app. There is no way to auto-approve it.

## 12. Left for follow-up cycles

- Workspace name registry, `ws open <name>`, and `ws list` (Stage 5)
- Menu bar UI (Stage 6) and hotkeys (Stage 7)
- Space assignment. Optional yabai dependency.
