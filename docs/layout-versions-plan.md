# Layout Versions per Display Configuration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan stage by stage. Each stage is one pull request. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One workspace ("setting") holds one layout version per display configuration (count and kinds of displays: L, H, V). Saving writes the version for the current configuration; running restores the version that matches the current configuration. Later stages add auto versions, the lid-closed temporary version, the save checklist, version editing, run robustness, tab identity, and automatic placement on display change.

**Rules:** `restage-rules-v12.md` (R1.1 to R8.2). The rules are settled and are not redesigned here. Unclear spots are listed in `restage-rules-v12-notes.md` section (b) and repeated under "Open questions" where they block a stage.

**Architecture:** Display facts are read in `RestageKitDarwin` and reduced to a pure `DisplayConfiguration` in `RestageKit`. Version choice, auto version derivation, screen ordering and matching, tab identity, and the automatic placement policy are pure functions in `RestageKit` with unit tests. The existing runner keeps executing a `ResolvedWorkspace`; version choice happens before it. Move-only placement (R6.4) gets its own executor instead of a mode flag in the runner.

**Tech Stack:** Swift 6, SwiftUI, AppKit, CoreGraphics display APIs, ApplicationServices (AX), Yams (already a dependency), swift-testing. No new dependencies.

---

## 1. Gap table

Line numbers are from `fix/edit-roundtrip-data-loss` at `f632b73`.

| Rules | Exists today | Missing | Must change |
| --- | --- | --- | --- |
| R1 configuration | `DisplayCatalog.current()` (`Sources/RestageKitDarwin/DisplayCatalog.swift:6-23`) returns the menu bar screen as `primary` and the rest as `externals` sorted by `minX`. `DisplayList` (`Sources/RestageKit/ScreenPlan.swift:3-29`). `DisplaySelector` builtin/external-N/any (`Sources/RestageKit/WorkspaceConfig.swift:67-88`). | Built-in detection (the "primary" is the menu bar screen, not the laptop panel). Orientation H/V (R1.3). Mirror sets counted once with the L rule (R1.2). Lid closed means no L (R1.4, R1.5). A configuration key. Lid-closed temporary version (R1.6 to R1.9). | `DisplayCatalog` builds from new display facts. `DisplaySelector` is replaced by per-version screens with a kind. |
| R2 save | Capture of all windows with Space and full screen flags (`Sources/restage/WorkspaceCapture.swift:21-66`, `Sources/RestageKitDarwin/WindowSnapshot.swift:32-92`). Slot snapping with a 0.9 overlap threshold (`Sources/RestageKit/SlotClassifier.swift:15-22`). Checkbox exclusion (`Sources/restage/DraftEditorView.swift:21-60`). Browsers whose tabs cannot be read are saved as windows (`WorkspaceCapture.swift:81-95`, R2.17 partly). Whole-file save with backup (`Sources/restage/WorkspaceFiles.swift:92-110`). Delete to Trash (`Sources/restage/WorkspacePanel.swift:413-419`). | Version per configuration (R2.1). Ratio positions and the 3% cell rule (R2.4). Thirds cell and size-free "center" (`Sources/RestageKit/Slot.swift:1-12` has no thirds; `SlotGeometry.swift:37-44` fixes center at 2/3). Auto versions (R2.5 to R2.11). Overwrite prompt only for manual versions (R2.12). App propagation and removal prompt (R2.13, R2.14). Version delete (R2.15). Chips (R2.16). Initial check state rules (R2.2). Minimized, hidden, private windows (R2.3). Display change while the list is open (R2.19). | `WorkspaceFiles.save` writes one version into the setting instead of replacing the file. `WorkspaceCapture` gains per-screen kind and ratio. |
| R3 matching | Externals matched by index after a left-to-right sort (`DisplayCatalog.swift:15-19`, `Sources/RestageKit/WorkspaceResolver.swift:56-67`). `whenMissing` fallback (`WorkspaceResolver.swift:11-19`). | L to L, per-orientation matching, screen order with 2% area groups and columns (term "screen order"), group-shape exception (R3.3). | `WorkspaceResolver` takes a version plus a screen pairing instead of selectors. `whenMissing` goes away (a version exists only for its own configuration). |
| R4 run | Preflight and run in two copies (`Sources/restage/WorkspaceLauncher.swift:19-44`, `Sources/restage/OpenCommand.swift:7-38`). Lock check at start (`Sources/RestageKitDarwin/ScreenLock.swift:7-10`, R4.13 partly). Hide others hides only (`Sources/restage/HideOthers.swift`, R4.4). Constrained outcome (`Sources/RestageKit/ItemOutcome.swift:6`, R4.9). Title hint (`Sources/RestageKit/WindowIdentity.swift`, R4.6 partly). Retry button (`Sources/restage/WorkspaceCard.swift:176-190`). | Version choice and "no version" message (R4.1, R4.2). Non-current chip opens view/edit (R4.3). 10 pt tolerance (R4.5; today 2 pt in `WindowPlacer.swift:7`, `CurrentState.swift:7`). 30 s wait (R4.8; today 15 s at `WorkspaceRunner.swift:6`). Last-placed window memory (R4.6). Per-item list with "use as is" (R4.7). Do not follow windows to other Spaces (R4.10; today the runner follows, `WorkspaceRunner.swift:204-207`). Stop and switch (R4.11; today `PanelStore.swift:107` ignores every press while running). Restart on display change (R4.12). Lock during a run (R4.13). Busy lock (R4.14). Notifications (none exist). | `WorkspaceLauncher` and `OpenCommand` share one preparation step. Runner honours task cancellation. |
| R5 tabs | Normalization for opening (`Sources/RestageKit/URLNormalizer.swift:14-28`). Missing tabs opened into one window (`Sources/RestageKitDarwin/TabController.swift:18-50`). Blank start windows reused (`BlankTabs.swift`). Firefox family refused (`BrowserDialect.swift:8-11`). | Tab identity rules (R5.1). Arrival URL memory (R5.2). Profiles (R5.3). Window pairing by overlap (R5.4). Tab moves (R5.6). Wait for 3 s stable after launch (R5.8). | `TabController` searches all windows of the profile, not one window. |
| R6 auto placement | Nothing. No display change observer, no notifications, no mouse or lock observation. | All of R6.1 to R6.16. | - |
| R7 edit | Draft editor with checkboxes, slot picker, added items (`DraftEditorView.swift:105-577`). Edit round trip through `DraftFromConfig` (`WorkspacePanel.swift:321-342`). | Drag between screens with ratio kept or snap (R7.1). "Update with current layout" on the current version only (R7.2). | Editing moves to a per-version editor. |

## 2. Data model

One YAML file per setting stays at `~/.config/restage/<name>.yaml`. The file carries `format: 2`. Only manual versions are stored. Auto versions and the lid-closed temporary version are derived on load by pure functions (R2.9 says they are rebuilt whenever their source changes, so deriving every time gives the same result with no stale cache). Each stored screen keeps its kind, area and center so that R3 can order and match screens later.

```yaml
format: 2
workspace: dev
hotkey: "ctrl+alt+cmd+1"
hideOthers: false
autoArrange: true
createdAt: 2026-12-20T09:00:00Z
versions:
  - configuration: L+H+V
    editedAt: 2026-12-20T09:00:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: cursor, cell: left-half, title: restage}
          - {type: app, app: iterm, frame: [0.5, 0.0, 0.5, 0.62], open: ~/src/restage}
      - kind: H
        area: [3008, 1692]
        center: [2260, -355]
        items:
          - type: browser
            app: Google Chrome
            profile: Default
            cell: full
            tabs:
              - https://github.com/chakki-the-potato/restage/pulls
              - https://calendar.google.com
      - kind: V
        area: [1080, 1920]
        center: [4304, -470]
        items:
          - {type: app, app: slack, cell: top-half}
          - {type: app, app: notion, cell: center, frame: [0.1, 0.55, 0.8, 0.4], fullscreen: false}
  - configuration: L
    editedAt: 2026-12-19T18:30:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: cursor, cell: full}
```

Field notes:

- `configuration` is the canonical key: kinds sorted L, H, V and joined by `+` (`L+H+V`, `H+V`, `L`). It is derivable from `screens` and is written for readability; load rejects a mismatch.
- `cell` is one of `full`, `left-half`, `right-half`, `top-half`, `bottom-half`, `q1`..`q4`, `third-1`..`third-3`, `center`. `frame` is `[x, y, width, height]` as fractions of the usable area. An item has `cell`, `frame`, or both (`center` keeps a ratio size, per the term "cell").
- `area` is the full screen size in points (term "screen area"); `center` is the screen center in global points. Both feed screen order (term) and R3.3.
- Per-item `minimized`, `hidden`, `closed` positions (R2.2) need no extra field: a stored item is restored where it is stored.
- `editedAt` is the R2.9 tie-breaker; propagation (R2.13, R2.14) does not touch it.
- `autoArrange` and `createdAt` arrive in Stage 8; earlier stages ignore them.

Runtime state that is not part of a layout lives in `~/Library/Application Support/restage/state.json`: last use per setting (R6.2), seen displays per setting (R6.9), and the saved-to-arrived URL map shared by all settings (R5.2). Undo, return positions (R6.15) and the pending "Apply?" notice are memory only, since R6.16 drops them on restart.

**Old files.** Existing files are test data. A file without `format: 2` loads as an error entry in the panel and in `restage list` with the text "Saved by an older restage. Open the apps and save again." Saving under the same name replaces it, and the old file goes to `WorkspaceBackups` as every save already does. No converter is written (the old `display: external-N` cannot say H or V, so any conversion would guess).

## 3. Module boundaries

**Monoliths in the current code (receive only call wiring, small condition changes, or local bug fixes):**

| File | Responsibilities it already mixes | Seam |
| --- | --- | --- |
| `Sources/RestageKitDarwin/WorkspaceRunner.swift` (460 lines) | App launch, window waiting, placement, Space following, full screen, tabs, focus | Version choice happens before it in `RunPreparation`. Move-only placement is a new `WindowMover`. Only cancellation checks, the timeout constant, and the follow flag change here. |
| `Sources/restage/DraftEditorView.swift` (605 lines) | Editor state class, view, file chooser, app name resolution, tab and folder editing | Frozen. The save checklist and the version editor are new files. |
| `Sources/restage/WorkspacePanel.swift` (421 lines) | Panel layout, file operations (edit, rename, delete, hotkey), update check, settings links | Version actions go to `SettingActions`; chips go into a `VersionChipRow` placed by `WorkspaceCard`. |
| `Sources/restage/NewCommand.swift` (273 lines) | CLI capture, interactive parsing, editing, save | Only the save call changes to `SettingSaver`. |
| `Sources/restage/WorkspaceCapture.swift` (119 lines) | Window snapshot, display mapping, slot classification, AppleScript tab reads | Per-window geometry moves to pure `WindowGeometry`; capture keeps calling it. |
| `Sources/restage/PanelStore.swift` (160 lines) | List loading, hotkey install, run state, login item | Run state moves to `RunCoordinator`; the store observes it. |

**New files**

| Path | Target | Responsibility |
| --- | --- | --- |
| `DisplayConfiguration.swift` | RestageKit | Display facts to kinds and the canonical key (R1.1 to R1.5) |
| `LayoutVersion.swift` | RestageKit | Decodable `LayoutVersion`, `VersionScreen`, `ScreenKind`; `WorkspaceConfig` holds `[LayoutVersion]` |
| `VersionPicker.swift` | RestageKit | Pick manual, then auto, then temporary version for a configuration (R4.1, R1.6, R1.7) |
| `VersionSaving.swift` | RestageKit | Insert or replace a version; propagation and removal (R2.1, R2.12 to R2.14) |
| `AutoVersions.swift` | RestageKit | Derive auto versions and their source (R2.5 to R2.10) |
| `LidClosedVersion.swift` | RestageKit | Build the temporary lid-closed version (R1.6) |
| `ScreenOrder.swift` | RestageKit | Term "screen order": 2% area groups, columns |
| `ScreenMatcher.swift` | RestageKit | Pair saved and current screens (R3.1 to R3.3) |
| `WindowGeometry.swift` | RestageKit | Window frame to ratio and cell with the 3% rule, and back (R2.4, term "cell") |
| `SaveChecklist.swift` | RestageKit | Initial check state of the save and update lists (R2.2) |
| `TabIdentity.swift` | RestageKit | Same-tab comparison (R5.1, R5.2 lookup) |
| `BrowserWindowPairing.swift` | RestageKit | 1:1 pairing by overlapping tabs (R5.4) |
| `DisplayStability.swift` | RestageKit | 5 s quiet timer over display change events (R6.5) |
| `AutoArrangePolicy.swift` | RestageKit | Apply, ask, or nothing (R6.1 to R6.3, R6.7 to R6.9, R6.11, R6.16) |
| `ReturnPositions.swift` | RestageKit | Positions before leaving a configuration (R6.15) |
| `RestageStateStore.swift` | RestageKit | Read and write `state.json` (last use, seen displays, arrived URLs) |
| `DisplayFacts.swift` | RestageKitDarwin | Read built-in flag, mirror sets, size, vendor, model, serial per online display |
| `DisplayChangeMonitor.swift` | RestageKitDarwin | Emit display change events (term "display change") |
| `SessionMonitor.swift` | RestageKitDarwin | Lock, screen saver, display sleep, system sleep events |
| `WindowMover.swift` | RestageKitDarwin | Move already open windows only, no launch or tabs (R6.4) |
| `RunPreparation.swift` | restage | Shared preflight, load, pick version, resolve for panel, hotkey, CLI |
| `RunCoordinator.swift` | restage | Owns the current run: ignore, cancel, restart, busy lock (R4.11, R4.12, R4.14) |
| `SettingSaver.swift` | restage | Capture to version to file, with the overwrite prompt |
| `SettingActions.swift` | restage | Delete version, delete setting, rename with their confirmations |
| `VersionChipRow.swift` | restage | Chip icons per version, current marker, click and context menu (R2.16, R4.3) |
| `SaveChecklistView.swift` | restage | Checkbox list for save and update (R2.2, R2.3, R2.19) |
| `VersionEditorView.swift`, `VersionEditorModel.swift` | restage | Drag to move or remove items per screen (R7.1) |
| `Notifier.swift` | restage | User notifications with an action button |
| `AutoArrangeController.swift` | restage | Wire monitors, policy, mover, undo, notifications |

## 4. Stages

Testing follows the repository policy (pure logic unit-tested in `Tests/RestageKitTests`, AX and AppKit checked by hand) with one addition: each stage adds round-trip tests that write a YAML file into a temporary directory, load it through `WorkspaceRegistry(directory:)` and `ConfigLoader`, and run the pure pipeline (pick, match, resolve) end to end. These count as the integration tests.

### Stage 1: A version per configuration (core)

- **Goal:** Saving stores the layout under the current configuration and keeps the other configurations' versions. Running restores the version for the current configuration, or says there is none.
- **Rules:** R1.1, R1.3, R1.4, R1.5, R2.1, R2.12 (prompt only when replacing an existing version), R4.1, R4.2 (panel message and CLI text; the hotkey path shows the card message until Stage 6 adds notifications), R8.2.
- **Files:** add `DisplayConfiguration.swift`, `LayoutVersion.swift`, `VersionPicker.swift`, `VersionSaving.swift` (insert or replace only), `DisplayFacts.swift`, `RunPreparation.swift`, `SettingSaver.swift`. Change `WorkspaceConfig.swift` (versions instead of screens), `ConfigWriter.swift` (format 2), `ConfigLoader.swift` (old format error), `WorkspaceResolver.swift` (take a version; inside one configuration L maps to L and each kind keeps today's left-to-right order), `DisplayCatalog.swift`, `WorkspaceLauncher.swift`, `OpenCommand.swift`, `WorkspaceFiles.swift`, `WorkspaceCapture.swift` (tag screens with kind), `DraftFromConfig.swift`, `WorkspaceSummary.swift` (current version), `NewWorkspaceDialog.swift`, `NewCommand.swift` (save call only), both `Localizable.strings`, README files (schema).
- **Tests:** unit `DisplayConfigurationTests` (orientation tie is H, lid closed has no L, single L differs from single H); unit `VersionSavingTests` (replace keeps others). Round trip: save for `L+H`, save for `L`, reload, pick for each, pick for `L+V` returns none. Writer/loader round trip of the full example in section 2. Old-format file loads as an error entry.
- **By hand:** at a desk with L+H save "dev"; unplug; run gives "no layout for this configuration"; save again on L alone; plug back in and run: the L+H layout returns; unplug and run: the L layout returns. `restage open dev` prints the same message when no version matches.
- **Size:** M.

### Stage 2: Ratio positions and screen matching

- **Goal:** Windows keep their size relative to the screen, and screens of the same kind pair by the rules instead of by left-to-right index.
- **Rules:** R2.4, term "cell" (thirds, size-free center), terms "screen area" and "screen order", R3.1 to R3.3, R4.5, R4.9.
- **Files:** add `WindowGeometry.swift`, `ScreenOrder.swift`, `ScreenMatcher.swift`. Change `Slot.swift` (thirds), `SlotGeometry.swift` (frame from ratio), `WindowEngine.swift` and `AXWindowEngine.swift` (place by frame), `WorkspaceResolver.swift` (use the matcher), `WorkspaceCapture.swift` (call `WindowGeometry`), `WindowPlacer.swift` and `CurrentState.swift` (10 pt), `SlotClassifier.swift` (retire once `WindowGeometry` replaces it, with its tests).
- **Tests:** unit `WindowGeometryTests` (3% snap, priority order full > halves > quarters > thirds > center, window across two screens goes by center, exact border goes left/top); unit `ScreenOrderTests` (2% groups from largest, columns by half width); unit `ScreenMatcherTests` (group shape differs falls back to columns). Round trip: a version saved on 32" H restored on a 27" H keeps ratios.
- **By hand:** save a window at about 60% width; run on a different external monitor; the window covers about 60%. Move a window by 5 pt and run: it is not touched.
- **Size:** M.

### Stage 3: Auto versions and the lid-closed version

- **Goal:** One save at the office also covers home and the laptop alone. Closing the lid works without a separate save.
- **Rules:** R2.5 to R2.10, R1.6, R1.7, R1.9, R2.16 (chip icons and markers, display only), R4.3 (non-current chip opens a read-only view; editing arrives in Stage 5).
- **Files:** add `AutoVersions.swift`, `LidClosedVersion.swift`, `VersionChipRow.swift`. Change `VersionPicker.swift`, `WorkspaceCard.swift` (place the chip row), `LayoutGlyph.swift` (screen-shape icons), strings.
- **Tests:** unit `AutoVersionsTests` (L+H+V gives L+H, L+V, L; L+V+V removes the later V by screen order; window destinations and stacking per R2.7; never overwrites a manual version; source choice by fewest screens then `editedAt`). Unit `LidClosedVersionTests` (H+V from L+H+V with L windows to the widest H; single H from L; single V gives none). Round trip: file with only `L+H+V` answers pick for every smaller configuration.
- **By hand:** save at L+H+V; unplug V and run; unplug H and run; close the lid on H only and run; chips show auto and lid-closed markers.
- **Size:** M.

### Stage 4: Save checklist

- **Goal:** The save and update lists start checked by the rules, show every kind of window, and refuse to save across a display change.
- **Rules:** R2.2, R2.3, R2.13, R2.14, R2.17 (pinned and grouped tabs saved as plain), R2.19, R7.2.
- **Files:** add `SaveChecklist.swift`, `SaveChecklistView.swift`. Change `VersionSaving.swift` (propagation and removal), `WindowSnapshot.swift` (minimized and hidden flags; drop private windows if detectable, see risks), `SettingSaver.swift`, `DisplayChangeMonitor.swift` (first use: block save while unstable), `VersionChipRow.swift` ("Update with current layout" on the current chip).
- **Tests:** unit `SaveChecklistTests` (first save all checked; re-save checks only version items; minimized and hidden checked only when in the version; closed items shown checked). Unit propagation and removal cases in `VersionSavingTests`. Round trip: add an app at L+H, the L version gains it on the widest matching screen.
- **By hand:** minimize a window, hide an app, put one window on another Space; all appear with their marks. Unplug a monitor with the list open: save is disabled, then the list closes with the notice.
- **Size:** L.

### Stage 5: Version editing and deletion

- **Goal:** Users fix a version by dragging, delete a manual version, and delete a setting with clear confirmations.
- **Rules:** R7.1, R2.11, R1.8, R4.3 (edit), R2.15, R2.18 (except the automatic placement hand-over, which lands in Stage 8).
- **Files:** add `VersionEditorView.swift`, `VersionEditorModel.swift`, `SettingActions.swift`. Change `VersionChipRow.swift`, `WorkspacePanel.swift` (call wiring for delete only), strings.
- **Tests:** unit cases for "edit of an auto version becomes manual", "lid-closed edit creates the H-only manual version and leaves the source alone", "delete text names the configurations that are rebuilt or vanish". Round trip: delete `L+H` when `L+H+V` exists; pick for `L+H` returns the auto version.
- **By hand:** drag a window to another screen in the editor and press Done; run; the window lands there. Close without changes: nothing is saved.
- **Size:** L.

### Stage 6: Run robustness

- **Goal:** Runs report each item, can be retried or accepted, survive display changes and locks, and never move windows that sit on other Spaces.
- **Rules:** R4.4 (verify), R4.6 (last-placed memory), R4.7, R4.8, R4.10, R4.11, R4.12, R4.13, R4.14, R4.2 (hotkey notification), term "run", term "display change" for runs.
- **Files:** add `RunCoordinator.swift`, `SessionMonitor.swift`, `Notifier.swift`. Change `PanelStore.swift` (observe the coordinator), `WorkspaceRunner.swift` (cancellation checks, 30 s constant, stop following other Spaces), `WorkspaceCard.swift` (item list, "use as is"), `RunPreparation.swift`, `DisplayChangeMonitor.swift`.
- **Tests:** unit tests for a pure run state reducer inside `RunCoordinator` if it is extracted as a value type (same setting ignored, other setting cancels, restart pending counts as running). Others by hand.
- **By hand:** start a run and press another setting's hotkey; unplug a monitor mid-run; lock the screen mid-run; quit an app's window wait at 30 s and press Retry.
- **Size:** L.

### Stage 7: Browser tab identity

- **Goal:** Tabs that are already open are found and never reopened, in the saved profile only.
- **Rules:** R5.1 to R5.8.
- **Files:** add `TabIdentity.swift`, `BrowserWindowPairing.swift`, `RestageStateStore.swift` (arrived URLs). Change `TabController.swift`, `BrowserDialect.swift` (profile and move scripts), `WorkspaceCapture.swift` (record profile). If this proves too large, split into 7a (R5.1, R5.2, R5.5, R5.7, R5.8) and 7b (R5.3, R5.4, R5.6).
- **Tests:** unit `TabIdentityTests` (www, ports 80/443, trailing slash, percent decoding, query subsets, tracking names, YouTube `t`, hash routes); unit `BrowserWindowPairingTests`.
- **By hand:** open a saved URL with `utm_source` added; run; no duplicate. Open a tab that redirects; run twice; no duplicate.
- **Size:** L.

### Stage 8: Automatic placement core

- **Goal:** When the configuration changes and stays still for 5 seconds, the automatic placement setting moves open windows to the new version, or asks.
- **Rules:** R6.1, R6.2, R6.3, R6.4, R6.5, R6.11, R6.13, R6.14, R6.16, R2.18 (hand-over).
- **Files:** add `DisplayStability.swift`, `AutoArrangePolicy.swift`, `WindowMover.swift`, `AutoArrangeController.swift`. Change `RestageStateStore.swift` (last use), `LayoutVersion.swift`/`WorkspaceConfig.swift` (`autoArrange`, `createdAt`), `WorkspaceCard.swift` (toggle), `SettingActions.swift`.
- **Tests:** unit `DisplayStabilityTests` (quiet 5 s, reset on change); unit `AutoArrangePolicyTests` (within 12 h applies, after asks, never used does nothing, startup 30 s baseline, lock then stability).
- **By hand:** unplug and wait 5 s: windows move, notice with Undo; Undo within 10 min restores; relaunch restage with monitors changed: nothing moves.
- **Size:** L.

### Stage 9: Automatic placement guards

- **Goal:** Automatic placement does not fight the user or macOS.
- **Rules:** R6.6, R6.7, R6.8, R6.9, R6.10, R6.12, R6.15.
- **Files:** add `ReturnPositions.swift`. Change `AutoArrangePolicy.swift`, `AutoArrangeController.swift`, `DisplayFacts.swift` (vendor, model, serial), `RestageStateStore.swift` (seen displays).
- **Tests:** unit policy cases for ping-pong within 60 s, mirroring as new baseline, unknown display asks, return within 12 h uses leave positions, interrupted placement is one placement with one undo.
- **By hand:** wiggle a cable twice in a minute; mirror and unmirror; plug in an unknown TV; hold the mouse while unplugging.
- **Size:** L.

## 5. Risks and open questions

**Confirmed from the code or `docs/findings.md`:**

- Windows cannot be moved to another Space (`docs/findings.md`, "Spaces"), and `kAXWindows` returns nothing for windows on other Spaces ("Accessibility API and Spaces"). R4.10 and R6.4 match this; R8.1 stays out of scope.
- The runner currently follows windows onto other Spaces by switching the view (`WorkspaceRunner.swift:204-207`, `CGSManagedDisplaySetCurrentSpace`). R4.10 needs that turned off for placement, a visible behaviour change.
- Browser and AX windows pair only by bounds, not titles (`docs/findings.md`, "Browsers"). R5.4 pairing must keep using bounds to map AppleScript windows to screens.
- Firefox-family browsers have no tab control (`BrowserDialect.swift:8-11`); they fall under R2.17.
- No notification code exists. `UNUserNotificationCenter` needs the app bundle; the bare CLI cannot post, so R4.2's CLI path prints text, as the rule already says.

**Unsure (needs measurement before the stage that depends on it):**

- Built-in and mirror detection: `CGDisplayIsBuiltin` and `CGDisplayMirrorsDisplay` are expected to work, but whether `NSScreen.screens` lists a mirror set once, and how a closed lid shows up (offline vs. asleep), has not been measured here. Blocks Stage 1 for R1.2 and R1.4.
- Telling minimized and hidden windows apart in `CGWindowListCopyWindowInfo(.optionAll)` has not been measured (`WindowSnapshot.swift` only marks Space and full screen). Blocks Stage 4.
- Private (incognito) windows: Chrome's AppleScript `mode` property and Safari's lack of one are not checked. Blocks R2.3 in Stage 4.
- Profiles: whether Chrome-family AppleScript exposes the profile of a window, and how to open a URL in a given profile without the command line, is unknown. Blocks R5.3 in Stage 7.
- Tab move (`move tab ... to window ...`) support per browser is unmeasured. R5.6 already allows "leave in place" when unsupported.
- Mouse button state (`NSEvent.pressedMouseButtons`) and screen saver state from a menu bar app are expected to work without extra permissions; not verified. Stage 9.

**Unclear spots from the notes, by blocking stage:**

- Stage 2: (b)1, the denominator of the 3% cell test (whole screen vs. usable area) and of "center". Default proposed: usable area for both, since ratios use it.
- Stage 2: (b)6, whether a different screen count in one orientation counts as a different group shape. Only arises when matching across configurations (R6.15); inside one configuration counts are equal. Blocks Stage 9, not Stage 2.
- Stage 3: (b)4, whether R1.6 step 2 may use an auto `L` version. Default proposed: yes, same as step 1.
- Stage 4: (b)2, "checked by the rules above" for a browser window not in the version. Default proposed: checking the window checks all its tabs.
- Stage 6: (b)3, display sleep during a run. Default proposed: treat like system sleep (stop, leave Retry).
- Stage 8: (b)5, whether the first setting, created with automatic placement on, counts as a last use. Default proposed: no; it counts from its first save, which happens at creation anyway.
- Stage 8: (b)7, locking within the 30 s startup window. Default proposed: restart the 30 s after unlock.

**Decisions taken in this plan that the owner may overturn:**

- Auto versions are derived on load, not written to the file.
- Old-format files are not converted; they show an error until saved again.
- Runtime state lives in `~/Library/Application Support/restage/state.json`, not in the YAML.
