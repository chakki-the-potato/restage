# Dynamic installed-app lookup and restage new — verification results

Measured: 2026-08-24

The `AppRegistry` set in the step 1 design is removed and replaced by `InstalledApps`. Read that document together with this one.

## Why the fixed list was dropped

Step 1 kept 10 logical names mapped in `AppRegistry`. That was the right choice then, because the verification sample had to be fixed.

Publishing as open source broke the premise. Those 10 are the app list of the computer that built this repository. The recipient's computer has other apps, and using an app not on the list meant editing the source and rebuilding.

`probeSample` and `protected` had the same problem. Baking `cursor` and `chrome` into `protected` was meant to protect the development session and the browser on this computer, and means nothing on anyone else's.

The rule "bundle IDs exist in one file only" still holds. That file just moved from `AppRegistry.swift` to `InstalledApps.swift`.

## Measurements

### 109 in standard locations, 388 in all of Spotlight

Scanning `/Applications`, `/System/Applications`, `~/Applications` and their Utilities, and `/System/Library/CoreServices` gives 109. Searching Spotlight for every `com.apple.application-bundle` gives 388.

The 279 difference is helper apps inside other apps, internal apps bundled in developer tools, and leftovers in the Downloads folder. They are not things a user calls by name, so only the standard locations are used.

No two apps had the same display name. The file name and display name do differ in some cases. The display name of `FindMy.app` is `Find My`. So both can be used to look it up.

### Name matching must be done in stages

One rule is not enough.

| Input | Expected | Problem with plain substring match |
|---|---|---|
| `chrome` | Google Chrome | No exact match, so substring matching is needed |
| `Claude` | Claude | Leaks into `Claude Code Notifier` |
| `microsoft` | failure | Matches both Edge and Word |

So it narrows in the order exact match → normalized (alphanumeric only) match → word match, and if several match, it lists the candidates and stops. This decision is a pure function that does not touch the file system, so it is verified against a fixed list. Verification results must not depend on the verifier's computer.

### There is no reliable signal for detecting browsers

I measured two things.

| App | Registered to open https | Registered as html viewer | Actually a browser |
|---|---|---|---|
| Google Chrome | yes | yes | yes |
| Safari | yes | **no** | yes |
| Chromium | yes | no | yes |
| iTerm | **yes** | **yes** | no |
| ChatGPT | **yes** | no | no |
| Notion | no | no | no |

Whether `CFBundleDocumentTypes` lists an html viewer was worse, since Safari drops out and iTerm gets in.

Https registration is used only as a loose necessary condition. Clearly non-browser apps like Notion or KakaoTalk are filtered out. iTerm and ChatGPT pass but fail in the actual tab query. The final decision is left to the result of the attempt.

## Browsers as two branches, not a list

Only Safari uses its own vocabulary, and the rest share Chromium syntax. So browsers are not registered one by one. Only Safari is an exception. Edge, Brave, Arc, Whale, and Vivaldi take the same path with no code changes.

**Only Safari and Chrome were actually verified.** The others are not installed on this computer, so they could not be checked. By design they take the same path, but that is not verification.

Firefox-family browsers do not expose a tab-control vocabulary externally. We do not pretend it works, and report a clear failure.

## restage new

### The decision to add capture

The full spec said "no capture feature, the user declares everything". This cycle reversed that.

I take the purpose of the principle to be not storing coordinates. Capture classifies windows into slots instead of storing coordinates, so the purpose is kept. `SlotClassifier` picks the closest slot by the intersection of the window and each slot region divided by their union.

The intersection ratio alone is not enough. A window filling the screen gets a perfect score on every slot. Dividing by the union penalizes both undersized and oversized windows.

Below 0.9, it adds a question mark and asks again. Silently saving a guessed value would produce a config the user did not intend.

### Pairing windows cannot use titles

The window AX sees must be matched to the window the browser knows, and there is no shared id. At first I tried matching by title and it failed. I measured the cause.

```
AppleScript(name of w):  (15) Some Video Title - YouTube 🔊
AX(AXTitle):             (15) Some Video Title - YouTube - Chrome
```

Chrome adds a speaker symbol when sound plays, and the AX title appends the app name. Neither is a prefix of the other, so prefix matching fails too.

In Safari, all three window titles collided as `Example Domain`.

The enumeration order differs as well.

```
AppleScript:  시작 페이지, Example Domain, Example Domain
AX:           Example Domain, Example Domain, 시작 페이지
```

AX is in most-recently-active order and AppleScript is not. Order does not work either.

`bounds`, on the other hand, gives exactly the same values as AX position and size.

```
AppleScript bounds:  0,33,864,1059
AX position/size:    0,33  864x1026
```

`bounds` is left, top, right, bottom, so converting to width and height matches exactly. So windows are matched by coordinates. If windows overlap completely, several match, but then any choice gives the same result.

### Browser-internal pages are not captured

The Safari start page appears as `favorites://` and a Chrome new tab as `chrome://newtab/`. Writing them to the config as is would make `restage open` later try to open addresses it cannot open. Only http and https are captured.

If there is no scheme, it is captured. This is so the path where the user writes `example.com` is not blocked.

### Terminal instead of GUI

There was also a proposal to show a form window from the menu bar. I chose the terminal because a GUI cannot be verified automatically. I ran into this with the step 6 menu bar. Only when input can be piped in and the result file inspected is there a basis to say "it works".

This flow is just a few lines to read and Enter anyway, so a GUI adds little. If it becomes necessary, the generation logic can be reused as is.

## Making probe's forced quit opt-in

Before, a cold start was the default and a `protected` list guarded two apps. Now it quits only when `--cold` is given, only one app can be given with `--app`, and it asks for confirmation before running.

Instead of keeping a protection list in code, the destructive action itself was removed from the default.

## Verification

125 unit tests pass, with no build warnings.

Pure logic was verified with fixed inputs. This covers slot classification, YAML round trip, name matching, window coordinate matching, AppleScript output parsing, and filtering which addresses to capture.

The end-to-end path was run directly.

1. Capture a real window layout and generate a config
2. Confirm reproduction with `restage open`
3. Run once more, and all three items are `alreadySatisfied` — nothing moves

## Remaining

- Verification of Chromium browsers other than Chrome. None is installed, so it was not done
- The app name column width in the doc tables was fitted to the content. The names are no longer a fixed list, so long names like `Google Chrome` broke the table
