# Step 6 verification results — menu bar UI

Measured: 2026-08-23

## Verified automatically

This covers what can be checked inside the process.

```
1s: button=true visible=true
2s: button=true visible=true
3s: button=true visible=true
6 menu items:
  'broken' enabled=false tooltip=Invalid config format. Path: screens[0].items[0].slot ...
  'dev' enabled=true
  'research' enabled=true
  ---
  'Open config folder' enabled=true
  'Quit' enabled=true
```

Six unit tests on `MenuContent` cover the menu composition logic. They cover the list, disabling a broken config, the empty directory message, registry errors, and building the failure summary.

## Verified by a human

The menu appeared correctly and `dev` and `research` actually ran. The two workspaces share the same right half, so the one run later ends up in front.

## The menu bar icon that did not show

This took the longest, and the conclusion is that **it was not a code problem.**

The symptom was that no icon appeared in the menu bar. Querying through AX showed the item existed.

```
restage item: position=(-3666, -1467) size=40x24
```

Checked against the display bounds, it is off screen.

```
built-in menu bar:  x 0..1728,    y 0..33
external menu bar:  x -419..2141, y -1440..-1407
restage item:       x -3666,      y -1467        <- outside both screens
```

To rule out our own code, I made a separate status bar item with minimal code and measured its coordinates. It was also placed in the same region, at `x = -3705`. Any newly created item goes there.

I quit `Hidden Bar` briefly and measured again.

```
Before quitting Hidden Bar:  x = -3666   (off screen)
After quitting Hidden Bar:   x = 1382    (on screen)
```

Tools like Hidden Bar hide items by inserting a wide separator that pushes them off screen. A new item attaches to the left of the existing ones, which is the hidden area.

### What distribution must reflect

This environment is not unusual. A notched MacBook with a menu bar manager is a common setup. The first-run guide needs the following.

- If the icon is not visible in the menu bar, check the hidden area of a tool like Hidden Bar
- You can move it by holding `cmd` and dragging

Once the step 7 hotkeys are in, this problem weighs less. A workspace can be run without finding the icon.

## Limit exposed by real use

`safari: left-half` in `dev` moved Safari's **start page window**. At that moment Safari had two windows (the start page and the research-only one).

The rule set in step 1, "if there are several windows, place the most recently active one", worked as written. Real use showed, though, that **it is hard to predict which window will move**. This is especially true for apps like browsers that use many windows.

I am not changing it in the current scope. The alternatives (window title matching, a syntax to specify a window) change the schema, so they need a separate decision.

## Limit of automatic verification

Through step 5, verification was automatic, but that approach does not work for a GUI.

The menu item composition can be checked by building an `NSMenu` and inspecting it, but whether a click really places windows needs a human to look. This limit is stated in the spec and in this document, not hidden.

## Remaining items

- Edit screen. App picker, slot selection, drag reordering. Excluded from this cycle.
- Launch at login. Needs an app bundle.
- A way to specify which window to move for apps with several windows.
