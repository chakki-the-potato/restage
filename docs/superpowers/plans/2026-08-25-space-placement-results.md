# Placing windows on another Space — verification results

Measured: 2026-08-25

Conclusion first: **it does not work with public or private APIs.** Without partially disabling SIP, another app's windows cannot be moved to another Space.

## What was measured

macOS gives no public API for handling Spaces. There are private functions in the window server (SkyLight, formerly CoreGraphics), and tools like yabai use them. There are no headers, so I declared them directly with `@_silgen_name` and called them.

### Reading works

```
CGSMainConnectionID()          -> 1238811
CGSCopyManagedDisplaySpaces()  -> list of Spaces per display
CGSCopySpacesForWindows()      -> which Space a window is on
```

These are the results on this computer.

```
Display 37D8832A...: 3 Spaces, current=1849
   id=1     Desktop
   id=1849  Full screen
   id=1960  Full screen
Display 914EBD59...: 2 Spaces, current=2415
   id=2364  Desktop
   id=2415  Full screen
```

### Moving does not work

I tried `CGSMoveWindowsToManagedSpace` on a Safari window in two ways.

| Attempt | Result |
|---|---|
| Desktop on another display (1 -> 2364) | Failed. Space stays [1] |
| Another Space on the same display (1 -> 1849) | Failed. Space stays [1] |

It does not throw an error. It silently does nothing. The window server ignores the request unless the window belongs to the calling app. That is why yabai requires partially disabling SIP to use this feature.

## What we do instead

We work around it with a Mission Control setting.

> System Settings > Desktop & Dock >
> "When switching to an application, switch to a Space with open windows for the application"

With this on, activating an app through `AXFrontmost` makes macOS switch to that app's Space. After the switch, AX can see the windows, so they can be placed. This is measured.

```
AX windows before activation: 0  ->  set AXFrontmost  ->  after activation: 2
```

I confirmed that `restage open` places a Safari that was on another Space in full screen, reporting `placed`.

The difference is as follows.

| | Moves the window | Switches to that Space |
|---|---|---|
| Needs | Partial SIP disable | One setting |
| Screen | Unchanged | The desktop switches |
| Risk | Private API, may break on every OS update | None |

## What we decided not to do

We do not use private APIs, for three reasons.

- **It does not work.** As measured above, it is ignored without disabling SIP
- Partially disabling SIP is the user's security decision, not something a tool should demand
- Private functions without headers can break on every OS update, and when they break they fail silently

The read-only function (`CGSCopySpacesForWindows`) is useful because it tells exactly which Space a window is on. But we already make the same decision from whether `CGWindowList` shows the window on screen, so there is no reason to bring in a private API.
