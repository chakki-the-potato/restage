# restage Stage 3 Design — YAML Parser and Workspace Run Loop

Date: 2026-08-23
Scope: Stage 3 of the work order in section 8 of the full spec
Prerequisite: `2026-08-23-window-placement-core-design.md` (Stages 1 and 2, PR #1)
Status: Approved

## 1. Goal

Restore a workspace from a single declarative YAML file. Assemble the engine built in Stage 1 into a per-screen run loop, and support multiple displays.

Completion criteria:

- Running `restage open <path>` with a real config file places the declared apps in the specified slots on the specified screens.
- Running the same command twice in a row gives the same result.
- If one item fails, the rest still complete, and the list of failures is reported with reasons at the end.

## 2. Scope

**Included**

- YAML parsing and validation
- Workspace run loop (per screen)
- Multi-display support
- The `restage open <path>` entry point

**Excluded**

- Browser tab control (Stage 4)
- Workspace name registry and `ws open <name>` (Stage 5)
- Menu bar UI (Stage 6)
- Hotkey binding (Stage 7)

The `hotkey` field and `type: browser` items are **parsed, but raise a not-implemented error at run time.** This keeps a config written to the full spec from dying on "unknown key", while also keeping it from being silently ignored.

## 3. Schema

We record here the schema defined in the full spec. Until now this schema existed only in conversation and was not in the repository.

```yaml
workspace: dev
hotkey: "ctrl+alt+cmd+1"
screens:
  - id: code
    display: builtin
    mode: fullscreen
    anchor: vscode
    items:
      - {type: app, app: vscode,   slot: left-half}
      - {type: app, app: terminal, slot: right-half}

  - id: research
    display: any
    mode: desktop
    items:
      - type: browser
        app: chrome
        window: shared
        tabs:
          - https://example.com/a
          - https://example.com/b
```

Rules per field.

| Field | Required | Value |
|---|---|---|
| `workspace` | Yes | Workspace name |
| `hotkey` | No | For Stage 7. Parsed only, not used |
| `screens` | Yes | Array of screens. An empty array is an error |
| `screens[].id` | Yes | Screen identifier. Used in the report |
| `screens[].display` | No | `builtin` / `external-N` / `any`. Default `any` |
| `screens[].mode` | No | `fullscreen` / `desktop`. Default `desktop` |
| `screens[].anchor` | No | Name of the app to focus when processing of this screen ends. Must be in that screen's items |
| `screens[].items` | Yes | Array of items. An empty array is an error |

An item's `type` is `app` or `browser`. An `app` item has `app` (the logical name) and `slot`. The default `slot` is `full`.

There is no `order` field. Array order is the order. This follows section 3 of the full spec, which says "do not ask the user to enter numbers".

## 4. Architecture — declarative reconciliation

Section 5 of the full spec is written as imperative sequential execution. This design changes it to a structure that computes the target state and compares it with the current state.

The reason is idempotence. Stage 1 and 2 verification confirmed that **full screen is one-way**. With AX you can put an app into full screen but you cannot take it out. A full-screen app is moved to its own Space, and the display does not switch to that Space, so there is no way to reach the window.

If written imperatively, the second run cannot find the window of an app that is already full screen and reports a failure. This collides head-on with the requirement in section 9 of the full spec: "run the same workspace twice in a row → same result".

If we see the goal as a state rather than an action, this problem disappears. An item already in the target state is left alone and treated as achieved.

There are four pipeline stages.

```
YAML  →  WorkspaceConfig   Parse and validate              (pure)
      →  [ScreenPlan]      Resolve: compute target frames  (pure)
      →  [ItemOutcome]     Reconcile: compare with current state, then execute
      →  RunReport         Aggregate and print
```

The first two stages are pure functions. Parsing, validation, and frame resolution can be tested without real apps. In Stage 1 only `SlotGeometry` could be covered by unit tests, but this time parsing, validation, and resolution are all verifiable.

## 5. Module boundaries

```
Sources/
  RestageKit/
    WorkspaceConfig.swift      Codable schema types
    ConfigLoader.swift         File reading and Yams decoding
    ConfigError.swift          Parse and validation errors
    ScreenPlan.swift           Resolved target value types
    WorkspaceResolver.swift    config + [DisplayInfo] → [ScreenPlan]

  RestageKitDarwin/
    DisplayCatalog.swift       Screen enumeration and display identifier mapping
    CurrentState.swift         Current window state lookup
    WorkspaceRunner.swift      Reconcile loop
    WindowPlacer.swift         (modified) multi-display 3-step application

  restage/
    OpenCommand.swift          restage open <path>
    RunReport.swift            Result table
```

Only two existing files are touched.

- `WindowPlacer` — Swap the order of application to 3 steps. This is the swap point Stage 1 left in place.
- `DisplayProvider` — Extend it into `DisplayCatalog` and keep the existing `primary()`. probe keeps using it.

The `Yams` dependency attaches only to `RestageKit`. `RestageKitDarwin` and `restage` know nothing about YAML.

## 6. Multiple displays

### 6.1 Resolving display identifiers

- `builtin` — `NSScreen.screens.first`. The primary display, which has the menu bar.
- `external-N` — Sort the displays other than the primary by frame origin, then take the Nth (from 1). Using the array order of `NSScreen.screens` without sorting would vary with reboots or connection order.
- `any` — The primary display.

The sort key is the frame origin's x, then y ascending if equal.

`external-0` or a negative number is an error at the validation stage. Two screens pointing at the same display is allowed. In that case the items are placed together on the same screen, and if they use overlapping slots, the later one comes to the front.

If the display does not exist, skip that whole screen and report the reason. The remaining screens continue.

### 6.2 Placement application order

Change `WindowPlacer`'s application to the 3 steps `position → size → position`.

The first position brings the window onto the target display, then size is applied, and then the position displaced while applying size is set again. If size is applied first, the window is still on its original display and is clamped to that display's bounds.

On a single display, the 3-step application gives the same result as 2 steps. The Stage 1 verification results must not regress.

## 7. Execution flow

Process one screen at a time, in order.

1. Resolve `display` to a real display. If it does not exist, skip the whole screen.
2. **Launch all** of that screen's apps **first**. This is the order set in section 5 of the full spec. Separating launch from window waiting overlaps the startup times of several apps and reduces the total time.
3. For each item, wait for the window and read its current state.
4. Compare with the target and place only those that differ.
5. If `mode: fullscreen`, switch to full screen. If already full screen, skip.
6. If that screen has an `anchor`, focus that app.
7. Move to the next screen.
8. After everything finishes, focus the first screen's `anchor` again. If there is no `anchor`, do nothing.

Applying `anchor` twice is intended. A screen's `anchor` decides which app comes to the front within that screen, and the final focus decides where the user will be looking when the work ends. This is the order set in section 5 of the full spec.

### 7.1 Judging the target state

Whether a placement target is achieved is judged by whether the window's current rectangle is within ±2pt of the target. This is the same tolerance as Stage 1.

Whether a full-screen target is achieved cannot be judged with AX. A full-screen app's window is on another Space, so `AXWindows` is empty. Instead we query that process's windows with `CGWindowListCopyWindowInfo(.optionAll)`, and if a window matching the full screen size exists, we count it as achieved.

This judgment rests on facts already verified in Stages 1 and 2. `CGWindowList` enumerates windows regardless of Space, and comparing it with the AX result lets us tell "no window" from "on another Space".

## 8. Failure handling

One item's failure does not block the rest. Each item returns a result value, and the loop runs to the end and then reports the list of failures with reasons.

Results are distinguished as follows.

| Result | Meaning |
|---|---|
| `placed` | Placed it |
| `alreadySatisfied` | Already in the target state, so left alone |
| `constrained` | The app blocked it. Minimum size, fixed size, full screen unsupported |
| `unreachable` | The window is on another Space and cannot be reached |
| `failed` | Any other failure. App not installed, launch failed, window did not appear |
| `skipped` | Unimplemented feature. `type: browser` |

`alreadySatisfied` and `constrained` are counted as success. The former is a state where the goal is achieved, and the latter is app behavior that cannot be fixed.

We keep `unreachable` as a separate state because in Stages 1 and 2 this case was reported as "the window did not appear", which hid the cause.

## 9. Tests

### 9.1 Unit tests (pure functions)

In this cycle a good part of the logic can be verified without real apps.

`ConfigLoader`

- Decoding a valid config
- An error and its message when a required field is missing
- Invalid `slot`, `display`, and `mode` values
- `screens` or `items` is an empty array
- A `type: browser` item is parsed but excluded from execution
- Defaults applied (`display: any`, `mode: desktop`, `slot: full`)

`WorkspaceResolver`

- Resolving `builtin` / `external-1` / `any` on 1 display and on 2 displays
- A screen is skipped when a nonexistent `external-2` is requested
- A validation error when `anchor` is not in that screen's items
- The resolved target frames match the `SlotGeometry` results

Target state comparison

- `alreadySatisfied` when the current rectangle equals the target
- Tolerance boundary values (±2pt)

### 9.2 Integration verification

Run `restage open` with a real config file.

**Full-screen verification is destructive.** Once an app is made full screen it cannot be undone and a Space is left behind. So build the integration verification mostly around `mode: desktop`, and check full screen only once with a single app.

The checks are:

- 2-screen config: 2 apps split left and right on the built-in display, 1 app full on the external display
- Running the same command twice in a row gives the same result (the second run is all `alreadySatisfied`)
- With a config that includes a nonexistent app, the rest complete and only that item is reported as failed
- A screen that specifies an unconnected `external-2` is skipped and the remaining screens complete

Prevent the screen from locking during verification. In Stages 1 and 2 there was a case where a locked screen made every item fail and hid the cause.

```
caffeinate -d -i -t 1200
```

## 10. Dependencies

Add `Yams`. It is the de facto standard YAML library in the Swift world and is MIT licensed. It wraps libYAML and supports `Codable`.

We do not write our own parser because YAML is more complex than it looks. Indentation, quoting, and nested lists risk silently misreading user configs, and that would spend time on something unrelated to the project's core.

We do not switch to JSON because the full spec sets YAML, and for a config people write by hand, JSON cannot have comments and its quotes and commas are irritating.

## 11. Left for follow-up cycles

- Browser tab control (Stage 4). The Apple Events permission is needed per target app.
- Workspace name registry and `ws open <name>`, `ws list` (Stage 5). The config file location convention is set then too.
- Space assignment. The direction is set as an optional yabai dependency. The constraint of not being able to reach windows on other Spaces is lifted then as well.
