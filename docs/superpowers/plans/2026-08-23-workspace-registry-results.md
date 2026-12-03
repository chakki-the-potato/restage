# Step 5 verification results — workspace registry and CLI

Measured: 2026-08-23
Config directory: `~/.config/restage/`

## Results

### `restage list`

I ran it with `dev.yaml`, `research.yaml`, and a deliberately broken `broken.yaml`.

```
NAME             SCREENS  ITEMS  STATUS
broken                 -      -  Invalid config format. DecodingError.dataCorrupted:
                                 Data was corrupted. Path: screens[0].items[0].slot.
                                 Debug description: Cannot initialize Slot from invalid String value nonsense
dev                    1      2  ok
research               1      1  ok
exit code 1
```

The broken config does not vanish from the list. It appears with the exact reason. If there is any error, the exit code is 1.

### Opening by name

```
restage open dev
main  safari  placed            0,33 864x1027    0,33 864x1027
main  notion  alreadySatisfied  864,33 864x1027  -                already at target
exit code 0
```

### Existing path form still works

```
restage open examples/dev.yaml
alreadySatisfied 2  2 total — done
exit code 0
```

The config has the same content, so the second run is all `alreadySatisfied`. The idempotency built in steps 3 and 4 holds regardless of how the path is resolved.

### When not found

```
restage open devv
Workspace 'devv' not found: ~/.config/restage/devv.yaml
Registered workspaces: broken, dev, research
exit code 2
```

When the name is wrong, it shows the candidates. The user does not have to run `list` again.

### When the directory is missing

I checked this right after implementation, with `~/.config/restage` absent.

```
restage list
Workspace directory not found: ~/.config/restage
Create it with mkdir -p ~/.config/restage and put <name>.yaml files in it
exit code 2
```

It does not create the directory automatically. I judged that guidance is better than creating a directory in a place the user did not intend.

## Why nothing needed fixing this step

Unlike steps 3 and 4, nothing was found and fixed during verification. This step touches no real app, AX, AppleScript, or Space. It handles only the file system and strings.

Every problem in the earlier steps came from the OS behaving differently from the docs or from intuition. `NSScreen.visibleFrame` gave different values depending on process initialization state, `tab` inside a `tell` block referred to something else, and AX enumerated only windows on the current Space. Without such a surface, things go as planned.

## Known limits

- The directory path cannot be changed with an environment variable. `WorkspaceRegistry` accepts injection, but the CLI does not expose it. With two config paths, "where is my config?" would no longer be obvious at a glance.
- `restage list` fully parses every config. It could get slow with hundreds of workspaces, but that use is not assumed.
