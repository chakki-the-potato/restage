<div align="center">

<img src="docs/images/app-icon.png" width="96" alt="restage app icon">

# restage

**Restore a declared layout of apps and windows on macOS — in one step.**

[![ci](https://github.com/chakki-the-potato/restage/actions/workflows/ci.yml/badge.svg)](https://github.com/chakki-the-potato/restage/actions/workflows/ci.yml)
[![release](https://img.shields.io/github/v/release/chakki-the-potato/restage?color=141417)](https://github.com/chakki-the-potato/restage/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-555555)](https://www.apple.com/macos/)
[![license](https://img.shields.io/badge/license-MIT-555555)](LICENSE)

[![Download for macOS](https://img.shields.io/badge/Download_for_macOS-restage.dmg-141417?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/chakki-the-potato/restage/releases/latest/download/restage.dmg)

English · [한국어](README.ko.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/panel-dark.png">
  <img src="docs/images/panel-light.png" width="360" alt="The restage panel listing three workspaces">
</picture>

</div>

---

Every time you sit down to work you open the same apps and drag the same windows
into the same corners. Write it down once instead.

```yaml
format: 2
workspace: dev
hotkey: "ctrl+alt+cmd+1"
versions:
  - configuration: L
    editedAt: 2026-12-20T09:00:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: cursor, cell: left-half}
          - {type: app, app: iterm,  cell: right-half}
```

```console
$ restage open dev
```

Apps launch, windows land where you said, browser tabs open. Or press the
shortcut. Or click it in the menu bar.

## Three promises

**It doesn't store coordinates.** Positions are names like `left-half`, resolved
against whatever screen you have at the time. Change monitors and the file still
holds.

**It leaves things alone when they're already right.** Run it twice and nothing
moves the second time.

**It doesn't touch what you didn't declare.** Apps the file doesn't list are
neither hidden nor quit; tabs you already have open stay open and only missing
ones are added. The one exception is `hideOthers`, which you turn on yourself.

## Install

Download **[restage.dmg](https://github.com/chakki-the-potato/restage/releases/latest/download/restage.dmg)**,
open it, and drag restage into Applications. The app is signed and notarized by
Apple, so it opens without a Gatekeeper warning. macOS 13 or later.

Or install from the terminal:

```bash
brew install chakki-the-potato/tap/restage
open $(brew --prefix restage)/restage.app
```

<details>
<summary>Without Homebrew</summary>

```bash
curl -fsSL https://raw.githubusercontent.com/chakki-the-potato/restage/main/install.sh | bash
```

</details>

These two fetch the source and build it on your machine, so they also need the
Xcode command line tools; the installer walks you through that. Gatekeeper
doesn't get in the way of an app you built yourself either.

> [!IMPORTANT]
> Moving windows needs **Accessibility** permission. The app asks the first time
> you open it — or turn **restage** on yourself in System Settings → Privacy &
> Security → Accessibility.
>
> From the terminal, the thing you approve is *the terminal app that ran the
> command*. Approve iTerm if you run it from iTerm, then quit and reopen it.

## Your first workspace

Arrange your windows the way you like them, then:

```console
$ restage new dev
```

It reads what you have open and shows it back to you:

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

Press Enter and `~/.config/restage/dev.yaml` is written. From then on `restage
open dev` brings it back.

A workspace keeps one layout per display setup: how many screens are on and
what kind each is (the built-in display `L`, a landscape monitor `H`, a portrait
monitor `V`). Saving stores the layout under the setup you have now and keeps
the layouts saved for other setups. A save on a setup that includes the
built-in display also covers every smaller setup you get by unplugging
monitors: save at `L+H+V` and `L+H`, `L+V` and `L` work too. These auto
layouts are worked out when the file is read and are never written to it, and
a layout you saved yourself always wins over them. Windows from an unplugged
monitor go to the widest remaining screen of the same kind, then the widest
monitor, then the built-in display, and keep their position on the screen.
With the lid closed and no layout saved for that setup, restage uses the open
lid layout with the built-in display's windows moved to the widest landscape
monitor (or, with a single landscape monitor and nothing else, the `L` layout).
Running picks the layout for the current setup. When there is none, restage
says so and asks you to save the current screens. Each card shows a chip per
layout; the chip for the current setup runs it, and any other chip shows what
it holds. `restage list` lists the setups each workspace covers and marks the
auto ones. You are asked
before a save replaces a layout only when this setup already has one.

The menu bar's **New from Current Layout** shows the windows as a checklist, with
a checkbox per browser tab. On a setup with no layout of its own yet everything
starts checked; saving again starts with only what that layout holds checked.
Minimized windows and windows of hidden apps are listed too, checked only when
the layout already holds them, and they keep their saved place. Windows on
another desktop and full screen windows carry a mark. Items of the layout that
are closed now show as Closed, checked, and keep their place if you leave them
checked. Private windows of Chrome-family browsers are left out; Safari's are
not told apart. Right-click the current setup's chip and choose **Update with
current layout** to get the same list for that layout. An app added on a re-save
is added to the other layouts you saved yourself, on the same kind of screen;
an app removed is removed from this layout only unless you choose to remove it
everywhere. If the screens change while the list is open, Save waits until they
settle for 5 seconds; if the setup is different by then, the list closes without
saving. `restage new` starts from the same checked items.

Right-click any chip and choose **Edit** to fix that layout by hand. Drag a
window to another place or another screen and it keeps its size relative to the
screen, or check **Snap to cells** to drop it into a half or a quarter.
Right-click a window to remove it. New apps and windows come in only by saving
or updating. Only **Done** with a change counts: editing an auto layout or the
lid-closed layout saves it as your own layout for that setup, and the layout it
came from stays as it was. **Delete Layout…** removes a layout you saved
yourself; auto and lid-closed layouts can't be deleted. The confirmation says
what takes its place and which other layouts are made again or go away.
Deleting a workspace removes all its layouts and its shortcut and leaves open
windows alone. Neither delete works while that workspace is running.

<img src="docs/images/editor-light.png" width="460" alt="The editor listing windows, with duplicates numbered and a browser without addresses">

## The menu bar

Click a card to run it. A card shows what's inside: up to three real app icons,
counted as `+2` beyond that, and the shape of the arrangement drawn under the
name. Hover a card for Edit and More, or press a key combination to give it a
shortcut.

**Close Open Windows**, at the bottom left of the panel, lists every open
window grouped by app, all checked. Uncheck the ones you want to keep and press
Close. An app whose windows are all checked quits; otherwise only the checked
windows close. Apps with unsaved work still ask before closing, and nothing is
force quit.

**Arrange when screens change** is a switch on each card, and only one card has
it on. When you plug in or unplug a screen, open or close the lid, and the
screens stay put for 5 seconds, that setting moves the windows that are already
open to its layout for the new screens. It launches nothing, opens no tabs and
leaves minimized, hidden and full screen windows alone. If you used the setting
in the last 12 hours it moves them right away; otherwise a notification asks
"Apply the layout?" first, and a setting you never used does nothing. After a
move, Undo stays on the notification and the card for 10 minutes, until the
screens change again, or until any setting runs or saves. Nothing moves while
the screen is locked or asleep, or in the first 30 seconds after restage starts.
The first setting you create starts with the switch on.

Automatic arrangement stays out of your way. Going back to the previous screens
within a minute of a move, or plugging in a screen the setting has never seen
(it learns screens when it runs, saves or applies), asks instead of moving.
Turning mirroring on or off moves nothing. While a mouse button is held it
waits until a second after you let go. Coming back within 12 hours to screens you
left puts windows where they were when you left. If macOS piles windows onto one
screen while the screens stay the same, they go back to their places without a
new Undo.

The gear holds Open at Login, Appearance, Cycle Shortcut, Check for Updates,
Open Config Folder, and Quit.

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
the newest ten copies per workspace are kept. Deleting from the panel also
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
