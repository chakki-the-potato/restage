# App bundle and launch at login — verification results

Measured: 2026-08-23

## What was built

`scripts/make-app.sh` builds the release binary and assembles the `build/restage.app` bundle. SwiftPM cannot produce an app bundle, so the structure is built by hand.

The bundle is needed for two reasons.

- Launch at login (`SMAppService`) requires an app bundle.
- Double-clicking from Finder requires a bundle.

`LSUIElement` is on, so the app shows only in the menu bar, with no Dock icon.

### Launched from the bundle, it opens the menu bar with no arguments

`LaunchContext.isInsideAppBundle` decides this. A Finder double-click or a login item passes no arguments. A terminal run is outside the bundle, so it prints usage as before.

```
open build/restage.app        → menu bar
.build/debug/restage          → usage
```

### Added to the menu

- **Allow accessibility permission** — shown at the top only until approved. Clicking it opens System Settings.
- **Launch at login** — shown only when running from the bundle. The check mark shows whether the app is currently registered.

## Verification

The menu contents were read directly through AX. Step 6 needed a human to look, but this time a way turned up: send `AXPress` to the status bar item and enumerate the menu items.

```
Allow accessibility permission | enabled=true
broken                         | enabled=false
dev   ⌃⌥⌘1                     | enabled=true
research   ⌃⌥⌘2                | enabled=true
Launch at login                | enabled=true
Open config folder             | enabled=true
Quit                           | enabled=true
```

The hotkey display, the disabled broken config, and the login item are all confirmed.

## Decisive constraint: ad hoc signing loses approval on every update

### 1. The bundle is a separate TCC principal

"Allow accessibility permission" appeared at the top of the menu. The CLI run from a terminal inherited the terminal app's approval, but the bundle app must be approved under its own name.

Step 1 chose a single Swift binary on the grounds that one binary means one approval. The bundle changes that premise. The CLI and the bundle use the same binary, so the user still approves only one thing in practice.

### 2. Every rebuild invalidates the approval

With `codesign --sign -` (ad hoc), the designated requirement is tied to the code hash.

I first recorded that the hash changes only when the code changes. **That was wrong.** Once compilation happens, the hash changes even if the source is identical.

```
first build            a6ce3f61
one string changed     cd537b06
after reverting source 926e74c5   <- same source as the first build, different hash
```

The first measurement showed "rebuild without changes → identical" only because SwiftPM used its cache and did not actually compile. The binary was unchanged, so the hash was unchanged.

Pinning the identifier to `com.chakki.restage` does not help. So **the user must re-enable accessibility permission after every rebuild.**

I hit this constraint during verification. After reverting an experimental build, I requested approval without rebuilding, and the approved identity no longer matched the running app. I had to clear the record with `tccutil reset Accessibility com.chakki.restage` and approve again.

During development, use the CLI instead of the bundle. Run from a terminal, it inherits the terminal app's approval, which survives rebuilds.

Real distribution needs a Developer ID certificate. Signing with it makes the designated requirement team-identifier based, so approval survives updates.

That requires a paid Apple Developer account, so this repository cannot solve it.

## What was not done, and why

### Notarization and Homebrew cask

These need a Developer ID certificate and a public release. They are not possible for the reason above.

### Optional yabai integration

It can be built, but **it cannot be verified at all.** yabai is not installed, and it needs SIP to be partially disabled, which is the user's decision.

The step 1 spec deferred multi-display support on the grounds that "a path that cannot be verified is not implemented". Step 3 added it once an external monitor made verification possible. Adding yabai integration now would be the first code to break that principle.

The order is: decide on disabling SIP → install yabai → integrate. The first two must come first.

### Edit screen

This is a schema CRUD form with an app picker, slot selection, and drag reordering. It is about as much work as a whole step, and as step 6 showed, a GUI cannot be verified automatically.

What it buys is a replacement for editing a few lines of YAML. `restage list` points at the exact error location and the menu can open the config folder, so users are not blocked today. I judged the value low for the cost.

## Usage

```
./scripts/make-app.sh          create build/restage.app
open build/restage.app         launch the menu bar app
```

`build/` is added to `.gitignore`.
