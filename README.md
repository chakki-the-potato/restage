<div align="center">

<img src="docs/images/app-icon.png" width="96" alt="restage app icon">

# restage

**Restore a declared layout of apps and windows on macOS — in one step.**

[![ci](https://github.com/chakki-the-potato/restage/actions/workflows/ci.yml/badge.svg)](https://github.com/chakki-the-potato/restage/actions/workflows/ci.yml)
[![release](https://img.shields.io/github/v/release/chakki-the-potato/restage?color=2F81F7)](https://github.com/chakki-the-potato/restage/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-6E7681)](https://www.apple.com/macos/)
[![license](https://img.shields.io/badge/license-MIT-6E7681)](LICENSE)

<br>

<a href="https://github.com/chakki-the-potato/restage/releases/latest/download/restage.dmg">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/download-en-dark.png">
    <img src="docs/images/download-en-light.png" height="48" alt="Download for macOS (restage.dmg)">
  </picture>
</a>

<sub>macOS 13+ · Signed & Notarized by Apple · Open Source</sub>

<br>

**English** · [한국어](README.ko.md)

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/demo-dark.webp">
  <img src="docs/images/demo-light.webp" width="760" alt="restage demo: launches apps and browser tabs from an empty desktop, then re-aligns scattered windows in one shortcut">
</picture>

</div>

---

Every time you sit down to work you open the same apps and drag the same windows
into the same corners. Save it once instead.

1. **Arrange** your windows the way you like.
2. **Save** them with **New from Current Layout** in the menu bar.
3. **Restore** them any time with a click on the card, a global shortcut, or
   `restage open dev` in the terminal.

Apps launch, windows land where you saved them, and browser tabs open.

Save once with your monitors and laptop screen all on, and a layout is ready for
whichever screens remain when you unplug one. Free and open source.

Prefer a file? Every layout is plain YAML you can edit by hand. See
[Reference](#reference).

---

## Three promises

- **No window positions in pixels.** A window is saved as a named slot like
  `left-half` or as a share of the screen, then resolved against whatever display
  you have connected at run time. Swap monitors and the file still holds.
- **Idempotent by default.** Run a workspace twice and nothing moves the second
  time.
- **Hands off everything else.** Apps not listed in your file are never hidden or
  quit; open browser tabs stay open and only missing ones are added. The only
  exception is `hideOthers`, which you opt into yourself.

---

## Install

### Option 1 — Direct Download (Recommended)

<a href="https://github.com/chakki-the-potato/restage/releases/latest/download/restage.dmg">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/download-en-dark.png">
    <img src="docs/images/download-en-light.png" height="42" alt="Download for macOS (restage.dmg)">
  </picture>
</a>

Open `restage.dmg` and drag **restage** into **Applications**. The app is signed
and notarized by Apple, so it launches without a Gatekeeper warning. Requires
macOS 13 or later.

### Option 2 — Homebrew

```bash
brew install chakki-the-potato/tap/restage
open $(brew --prefix restage)/restage.app
```

<details>
<summary>Install from source without Homebrew</summary>

```bash
curl -fsSL https://raw.githubusercontent.com/chakki-the-potato/restage/main/install.sh | bash
```

Both Homebrew and `install.sh` build from source on your Mac and require Xcode
Command Line Tools (the installer guides you if needed).

</details>

> [!IMPORTANT]
> **Accessibility permission is required** to move and resize windows.
> - **App**: restage prompts you on first launch, or enable **restage** in
>   *System Settings → Privacy & Security → Accessibility*.
> - **Terminal**: approve the terminal app running the command (e.g. iTerm or
>   Terminal), then quit and reopen it.

---

## How it works

### 1. Capture your current layout

Arrange your windows the way you like, then click **New from Current Layout** in
the menu bar — or run from the terminal:

```console
$ restage new dev
```

```
Read the current window layout.

  Built-in display
    1. Safari · Docs        Left half    2 tabs
    2. Safari · Mail        Right half
  Landscape monitor
    3. iTerm                Bottom left? [another desktop]

  ? means the position is ambiguous. Press its number to choose one yourself.
[Enter] save   [number] change position   [-number] remove   [+] add an app   [w] add a browser   [q] cancel
```

Press Enter to save `~/.config/restage/dev.yaml`. From then on, `restage open dev`
(or clicking the card) restores it.

- **Checklist saving**: the menu bar lists open windows and individual browser
  tabs as checkboxes. Minimized, hidden, and currently closed items keep their
  saved slots when left checked.
- **Quick updates**: right-click the active setup's chip and choose **Update with
  current layout** to refresh it.

<details>
<summary>Saving rules &amp; edge cases</summary>

- On a display setup with no saved layout yet, every window starts checked;
  re-saving starts with only what that layout already holds.
- Windows on another desktop and full screen windows carry a badge.
- Chrome-family private windows are excluded; Safari private windows cannot be
  distinguished by macOS.
- Adding an app on re-save propagates it to your other saved layouts on the same
  kind of screen; removing an app affects only the current layout unless you
  choose to remove it everywhere.
- If displays change while the checklist is open, **Save** waits until displays
  settle for 5 seconds; if the setup changed, the list closes without saving.
- `restage new` in the CLI starts from the same checked state.

</details>

### 2. Multi-monitor setups (automatic)

A workspace stores one layout per display setup using three screen kinds:

| Symbol | Screen kind |
|:---:|---|
| `L` | Built-in laptop display |
| `H` | External landscape monitor |
| `V` | External portrait monitor |

- **One workspace, many setups**: saving stores the layout for your current setup
  without touching layouts saved for other setups.
- **Auto-derived smaller setups**: saving a setup that includes `L` (for example
  `L+H+V`) automatically covers every smaller subset (`L+H`, `L+V`, `L`) when
  monitors are unplugged. Auto layouts are computed on the fly and your own saved
  layouts always win.
- **Clamshell (lid closed)**: if you close the lid without a dedicated layout,
  restage reuses the open-lid layout and moves built-in display windows to the
  widest landscape monitor (or uses `L` if only one landscape monitor is attached).
- **Layout chips**: each card shows a chip per setup. Click the current setup's
  chip to run it, or click any other chip to inspect it. `restage list` marks
  auto-derived setups too.

<details>
<summary>How unplugged-monitor windows are reassigned</summary>

Windows from an unplugged monitor move to the widest remaining screen of the same
kind first, then the widest remaining external monitor, and finally the built-in
display — keeping their relative position on screen. When no layout exists for
the current setup, restage tells you and offers to save it. Saving asks before
overwriting only when the current setup already has a saved layout.

</details>

### 3. Edit visually

Right-click any layout chip and choose **Edit** to fine-tune positions by hand:

- **Drag & move** any window within or across screens while keeping its relative
  size.
- Turn on **Snap to cells** to snap into halves or quarters; right-click a window
  to remove it.
- Editing an auto or lid-closed layout saves it as your own custom layout without
  altering the original. **Delete Layout…** removes saved layouts (with a preview
  of what replaces it).

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/editor-dark.png">
  <img src="docs/images/editor-light.png" width="480" alt="The restage layout editor listing windows and slots">
</picture>

</div>

---

## The menu bar

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/panel-dark.png">
  <img src="docs/images/panel-light.png" width="340" alt="The restage panel listing three workspaces">
</picture>

</div>

### Workspace cards
Click any card to run it. Each card shows up to three real app icons (`+N` for
more) and a miniature glyph of the layout shape. Hover a card for **Edit** and
**More**, or bind a global keyboard shortcut.

### Auto-arrange when screens change
Toggle **Arrange when screens change** on one card to keep windows tidy as you
dock and undock:

- **Waits 5 seconds** after plugging/unplugging a monitor or opening/closing the
  lid, then moves already-open windows into place.
- **Never disruptive**: never launches apps, never opens tabs, and leaves
  minimized, hidden, and full screen windows alone.
- **10-minute Undo**: every automatic move leaves an **Undo** action on both the
  notification and the card.

<details>
<summary>Smart safety rules for auto-arrange</summary>

- If you used the setting in the last 12 hours it arranges immediately; otherwise
  a notification asks **"Apply the layout?"** first. An unused setting does
  nothing.
- Going back to the previous display setup within 1 minute, or connecting a
  display the setting has never seen before, asks instead of moving.
- Returning within 12 hours to a setup you left restores windows to where they were
  when you left.
- Never moves while the screen is locked or asleep, during the first 30 seconds
  after restage starts, while mirroring is toggled, or while a mouse button is
  held (waits 1 second after release).
- If macOS piles windows onto one screen without the display setup changing,
  restage returns them quietly without adding a new Undo.
- The first workspace you create starts with auto-arrange turned on.

</details>

### Close Open Windows
Click **Close Open Windows** at the bottom left of the panel to see every open
window grouped by app. Uncheck what you want to keep and click **Close** — apps
with all windows checked quit cleanly, otherwise only checked windows close.
Unsaved work always prompts, and nothing is ever force quit.

### Settings (gear menu)
**Open at Login** · **Appearance** (System / Light / Dark) · **Cycle Shortcut** ·
**Check for Updates** · **Open Config Folder** · **Quit**

---

## Reference

<details>
<summary><b>The config format</b></summary>

Configs live in `~/.config/restage/<name>.yaml`. `examples/` has a single
screen, browser tabs, and a dual monitor setup.

```yaml
format: 2                 # required. files without it are from an older restage
workspace: dev            # required. the workspace name
hideOthers: false         # optional. hide apps not listed here when this runs
autoArrange: false        # optional. move open windows when the screens change
createdAt: 2026-12-20T09:00:00Z  # written when the setting is created
hotkey: "ctrl+alt+cmd+1"  # optional. only works while the menu bar app runs

versions:
  - configuration: L+H    # required. one layout per display setup
    editedAt: 2026-12-20T09:00:00Z
    uncheckedApps: [slack] # written on save. apps left unchecked, never added here from other versions
    screens:
      - kind: L           # L | H | V
        area: [1512, 982] # the screen size in points
        center: [756, 491]
        mode: desktop     # desktop | fullscreen. defaults to desktop
        anchor: cursor    # optional. the app to focus after this screen
        items:
          - {type: app, app: cursor, cell: left-half}
          - {type: app, app: iterm,  cell: right-half}
          - {type: app, app: notes,  frame: [0.1, 0.2, 0.6, 0.5]}

      - kind: H
        area: [2560, 1440]
        center: [2792, -229]
        items:
          - type: browser
            app: safari
            window: existing  # existing | separate | shared. defaults to existing
            cell: full        # optional. without cell or frame the window size is left alone
            tabs:
              - https://example.com
              - https://example.org

  - configuration: L
    editedAt: 2026-12-19T18:30:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: cursor, cell: full}
```

**configuration** — the display setup a layout belongs to: the kinds of the
screens that are on, sorted `L`, `H`, `V` and joined by `+`, such as `L+H+V`,
`H+V` or `L`. `L` is the built-in display; with the lid closed there is no `L`.
An external screen is `H` when it is at least as wide as it is tall and `V`
otherwise. Mirrored screens count as one. Each configuration appears once, and
its `screens` must have exactly those kinds. Size in inches doesn't matter.
The laptop screen pairs with the laptop screen, and external screens pair
within each orientation: largest first (screens within 2% of each other count
as the same size), then left to right and top to bottom. If the same-size
groups differ between the saved and the current screens, that orientation pairs
left to right and top to bottom only.

**area** and **center** — the screen size in points and its center in global
points, recorded when the layout is saved.

**cell** — `full`, `left-half`, `right-half`, `top-half`, `bottom-half`,
`q1`–`q4`, `third-1`–`third-3`, `center`. The quadrants follow reading order:
`q1` top left, `q2` top right, `q3` bottom left, `q4` bottom right. The thirds
are columns from left to right. `center` keeps the size given by `frame`.
Without `cell` and `frame`, `type: app` means `full` and `type: browser` leaves
the window size alone.

**frame** — `[x, y, width, height]` as fractions of the screen's usable area
(without the menu bar and the Dock), measured from its top left corner. A window
is saved with a `frame` when it is not within 3% of a cell, so it keeps its share
of the screen on a screen of another size.

A file saved by an older restage, without `format: 2`, shows as an error until
you open the apps and save again under the same name. The old file goes to the
backups.

**hideOthers** — off unless you say otherwise. On, every visible app that the
file does not list is hidden once the workspace has run, so what is left on
screen is what you declared. Nothing is quit and nothing is closed; the Finder
and background agents are left alone, and a hidden app comes back the moment you
click it. The report says how many were hidden and which.

**autoArrange** — `true` on at most one setting: the one that rearranges open
windows when the screens change (see The menu bar). Turning it on for one
setting turns it off for the others. Deleting that setting hands it to the
remaining setting with the earliest `createdAt`.

**createdAt** — when the setting was first saved. It only decides which setting
takes over `autoArrange`; settings without it come last.

**Full screen** — choosing it sends that app to its own desktop, the same as
"Enter Full Screen" in the window menu.

```yaml
- {type: app, app: Cursor, cell: full, fullscreen: true}
```

Full screen items are opened one at a time, in the order they are listed, so
new Spaces line up in Mission Control in that order after the ones that
already exist. After each one restage goes back to the desktop the run started
on, where the next window is; a run started while looking at a full screen
window uses the first desktop of that display instead. A window that sits on
another desktop, and that its title or tabs identify, is made full screen from
that desktop. A window of the layout that is already full screen
but out of order is taken out of full screen and added again, so it lands in its
place; full screen windows that are not in the layout are left alone, and each
display keeps its own order. A browser window is recognized by its tabs and the
title it shows, which needs Screen Recording permission; when two windows show
the same title they can't be told apart and keep the order they have. Saving a
workspace records full screen windows in their Mission Control order. macOS reshuffles
Spaces by use when "Automatically rearrange Spaces based on most recent use"
is on; turn it off to keep the order.

Split View — two apps sharing one full screen Space — is saved as two full screen
items, because the config has no way to say "these two share a Space". Opening
the workspace puts each of them in a full screen of its own. A Split View that
is already in its place is left as it is; when the order has to change, both
windows leave it and each gets its own full screen. Saving tells you when it
happens.

**Several windows of one app** — `title` says which one to move. Part of the
title is enough. Without it, the most recently active window that no other item
has taken yet is used, so listing the same app twice places two different
windows.

```yaml
items:
  - {type: app, app: safari, cell: left-half,  title: Start Page}
  - {type: app, app: safari, cell: right-half, title: Work}
```

**A project per window** — `open` names a folder for the app to open, and the
folder's name doubles as the title to look for. If a window with that name
already exists on any desktop, full screen or not, it is used as it is; if not,
the folder is opened and the new window placed. Running the workspace twice
never opens a second copy. Editors like Cursor open a new window straight into
full screen when the last one was full screen; that is detected and counts as
done. Reading window titles across desktops needs Screen Recording permission
for restage; without it the folder is still opened, but an existing window on
another desktop is not recognised.

```yaml
items:
  - {type: app, app: Cursor, open: ~/code/api,  fullscreen: true}
  - {type: app, app: Cursor, open: ~/code/web,  fullscreen: true}
```

**Browser windows** — with `window: existing`, the default, or `separate`,
every saved window of a browser is paired one to one with an open window of
that browser, the pair sharing the most tabs first. Only the missing tabs are
opened in the paired window, and a saved window that shares no tab gets a new
window, unless all its tabs are already open elsewhere, in which case the row
says so. Tabs that sit in another window stay where they are, because no
supported browser can move a tab without losing its page. No tab is ever closed. `shared` uses the front window when the
saved window has no pair. A saved `profile` keeps all of this inside that
Chromium profile, and the row fails if the profile is gone.
A window whose tabs are all empty — the start page a browser opens on launch —
is reused rather than left behind, so launching a browser doesn't leave a stray
blank window.

A tab counts as already open when its address matches the saved one, ignoring
`www.`, `http` versus `https`, a trailing `/`, the order of `?` parameters, extra
parameters on the open tab, tracking parameters such as `utm_*`, `fbclid` and
YouTube's `t`, and anything after `#` unless it is a route like `#/inbox`. When
restage opens a tab that lands on another address, it remembers where it landed
in `~/Library/Application Support/restage/state.json`, so the next run does not
open it again. When restage launches the browser itself, it waits until the
browser's windows and tabs stop changing for 3 seconds (30 seconds at most)
before deciding which tabs are missing.

**Backups** — before a workspace file is overwritten, given a new hotkey, or
deleted, the previous version is copied to `~/.config/restage/.backups/`, and
the newest ten copies per workspace are kept. If the copy can't be made, the
file is left as it was and the panel says why. Deleting from the panel also
moves the file to the Trash as before.

**App names** — any installed app, written as Finder shows it. Case doesn't
matter and short names are understood: `chrome` means Google Chrome, `edge`
means Microsoft Edge. An exact match always wins. Ambiguous names stop with the
candidates listed; unknown ones suggest something close.

</details>

<details>
<summary><b>Saving: what gets picked up</b></summary>

- Browsers are saved **with the tabs they have open** — start pages and new tabs
  are skipped
- An ambiguous position gets a `?`. It **doesn't guess quietly**
- Several windows of one app are all saved. Those with a distinct title are
  matched by title; the rest take their positions in order and show as
  `Cursor 1`, `Cursor 2`
- A browser sitting on its start page is saved with no addresses. Click the
  address count in the editor to add some
- Add an app that isn't running with `+`, a URL that isn't open with `w`

In the menu bar editor, clicking a window's name brings it to the front so you
can tell which is which, and **Web** adds a browser with the addresses you paste.

</details>

<details>
<summary><b>The menu bar in detail</b></summary>

| | |
|---|---|
| **Hover** | the shortcut chip gives way to Edit and More |
| **Shortcut** | press the combination you want; only the `hotkey` line changes |
| **While running** | the card says which app it's opening and checks off each item |
| **When done** | a clean run says so and the list goes away |
| **On failure** | the list stays with each item's result, Retry and Use as is |
| **Another setting** | pressing it mid-run stops the current run and starts that one |
| **Screens change** | the run stops and starts over once the screens settle for 5 seconds |
| **Lock or sleep** | the run stops and leaves Retry |
| **Missing app** | drawn as a dashed placeholder with the reason underneath |

**Cycle Shortcut** moves to the next workspace on one key, in the order the list
shows. Which one you opened last is remembered by the app, not written to any
config file, and the card you are on carries a dot.

**Language and appearance** follow the system by default. **한국어 · English**
sits under the list; **Appearance** offers Match System · Light · Dark under the
gear. Either change lands immediately — no restart, even with the panel open.

**Updates** are checked only when you press **Check for Updates**. Never on a
schedule — using this tool shouldn't need a network. When there's a newer
version it tells you how to get it, the Homebrew command or the release page
depending on how you installed it.

</details>

<details>
<summary><b>Commands and results</b></summary>

```bash
restage new dev               # create one from the current layout
restage open dev              # by name
restage open ./my.yaml        # by path
restage list                  # saved workspaces
restage menubar               # run in the menu bar
restage --version             # the version
restage --help                # this list
```

`restage open` prints a table of what happened.

```
SCREEN   APP      RESULT            EXPECTED         ACTUAL           NOTE
L        safari   placed            0,33 864x1027    0,33 864x1027
L        notion   alreadySatisfied  864,33 864x1027  -                Already where it should be
```

| Result | Meaning |
|---|---|
| `placed` | It was placed |
| `alreadySatisfied` | Already where it should be, so nothing was touched |
| `constrained` | The app refused. Minimum size, fixed size, no full screen support |
| `unreachable` | The window is on another Space and can't be reached |
| `failed` | Anything else |
| `skipped` | A skipped screen or an unsupported feature |

One failed item doesn't stop the rest; the failures are listed with their
reasons at the end.

</details>

<details>
<summary><b>Known limits</b></summary>

Most of these are things macOS doesn't allow.

**Windows can't be placed on a specific desktop (Space).** There's no public
API. `mode: fullscreen` is the way around it — macOS makes a dedicated Space for
you.

**Leaving full screen only works while the window is reachable.** Accessibility
can clear the full screen attribute, and restage does that before placing. But a
full screen app's window sits on its own Space, and from anywhere else
accessibility cannot see it at all — so there is nothing to clear. restage
follows the window to its Space first, and when that fails the window has to be
brought out by hand with `ctrl+cmd+F`.

**Some windows can't go full screen at all.** TextEdit's document window is one:
accessibility reports the attribute as unsettable, exposes no window buttons, and
leaves its own View > Enter Full Screen menu item disabled. `fullscreen: true` on
such a window is reported as `constrained` and the window is left as it is.

**Windows on another desktop or in full screen are left where they are.** Moving
a window to another desktop works through neither the public nor the private API —
the window server's private functions were called directly to check, and they're
silently ignored for other apps' windows. That's why tools like yabai ask you to
partially disable SIP. A run doesn't switch your view to chase them either: such
an item is marked "Other desktop" or "Full screen" and doesn't count as a failure.
The measurements are in [findings](docs/findings.md#spaces).

**Some apps enforce a minimum size.** Xcode won't go under 940 wide, KakaoTalk
under 640 tall. Those are reported as `constrained`.

**Browser tab order is only exact on the first run.** Tabs added later go to the
end of the window. Guaranteeing the order would mean closing tabs you already
have, which throws away your work.

**Firefox and its relatives can't be driven.** They don't expose a tab control
vocabulary. Window placement works; `tabs` is reported as a failure. Safari and
the Chromium family (Chrome, Edge, Brave, Arc, Whale, Vivaldi) take the same
path — **Safari, Chrome, and Brave were verified**; the rest run the same code
but weren't checked. Tab control needs Apple Events permission once per target
app.

**It doesn't work while the screen is locked.** The accessibility API can't list
windows then. restage detects this, says so, and stops.

</details>

<details>
<summary><b>Development</b></summary>

```bash
swift build
swift test        # 294 tests
```

Measure placement against the apps you have running:

```bash
restage probe --slot left-half
```

By default it quits nothing. Add `--cold` to include a cold start — that **force
quits** the target app, so `--app` must name exactly one, and it asks first.

Render the panel to a PNG without a screen or any recording permission:

```bash
RESTAGE_SNAPSHOT_DIR=/tmp/shots swift test --filter renderPanel
```

```
Sources/RestageKit/         OS-independent schema, validation, geometry, translations
Sources/RestageKitDarwin/   AX, AppKit, and AppleScript implementations
Sources/restage/            the CLI and the menu bar
Sources/RestageBrand/       the shapes behind the app, menu bar, and panel icons
Sources/restage-icon/       a build tool that bakes the .iconset
docs/superpowers/           design specs and measurements
```

`docs/` records why things are built the way they are and how macOS actually
behaves. It isn't a manual — it may help someone hitting the same walls.
[findings.md](docs/findings.md) is the short version: everything measured on real
machines that cannot be recovered by reading the code.

</details>

## License

MIT. See [LICENSE](LICENSE).
