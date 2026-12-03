# restage Stage 5 Design — Workspace Registry and CLI

Date: 2026-08-23
Scope: Stage 5 of the work order in section 8 of the full spec
Prerequisite: `2026-08-23-browser-tabs-design.md` (Stage 4)
Status: Approved

## 1. Goal

Open a workspace by name instead of by file path.

```
restage open dev
restage list
```

Completion criteria:

- If `~/.config/restage/dev.yaml` exists, `restage open dev` opens it.
- `restage list` shows the registered workspaces in a table.
- A broken config is not hidden from the list. It is shown with its error.
- The existing `restage open <path>` usage keeps working.

## 2. Command name

The full spec writes `ws open <name>` and `ws list`, but we keep the binary name `restage`.

`ws` is too short and risks colliding with other tools, it does not match the repository and product name, and it splits the name in Homebrew cask distribution. Users who want a short name can make a shell alias.

## 3. Config location

```
~/.config/restage/<name>.yaml
```

This machine already has `~/.config`, used by gh, git, fish, and others. It follows the XDG convention, is easy to open and edit by hand, and is easy to put in a dotfiles repository.

We did not use `~/Library/Application Support/` because the path is long, which makes hand editing tedious, and hard to manage as dotfiles. The follow-up cycle's menu bar app can read the same directory, so that is not a problem.

We did not adopt overriding it with an environment variable. With two config paths, "where is my config" is no longer visible at a glance. However, `WorkspaceRegistry` takes the directory by injection so tests can use a temporary directory.

## 4. Telling names from paths

The argument to `restage open` can be a name or a path. The following rule separates them.

**Treat as a path** — if any of the following applies.

- It contains `/` (`./dev.yaml`, `~/x/dev.yaml`, `/tmp/a.yaml`)
- It ends with `.yaml` or `.yml`

**Otherwise, treat it as a name.** Look for `~/.config/restage/<name>.yaml`.

We chose this rule to add the new usage without breaking the existing one. The `restage open examples/dev.yaml` used in Stages 3 and 4 keeps working.

A leading `~` in a path expands to the home directory.

## 5. `restage list`

List the `*.yaml` and `*.yml` files in `~/.config/restage/` sorted by name.

```
NAME       SCREENS  ITEMS  STATUS
dev              1      2  ok
split            2      3  ok
broken           -      -  The config format is invalid. Path: screens[0].items[0].slot ...
```

`SCREENS` is the number of screens, and `ITEMS` is the total number of items across all screens. App items and browser items are counted together.

**A config that fails to parse is not removed from the list.** If it is missing from the list, the user assumes the file does not exist and looks in the wrong place. It has to be shown with its error to be fixed.

This extends the principle we confirmed repeatedly in Stages 1 to 4. Hiding the reason when the screen was locked and every item failed, and reporting a window on another Space as "no window", were the same failure mode.

## 6. When nothing is found

**When the directory does not exist**

```
Workspace directory does not exist: /Users/x/.config/restage
Create it with mkdir -p ~/.config/restage and put a <name>.yaml file in it
```

**When the name is not found**

```
Workspace 'devv' not found: /Users/x/.config/restage/devv.yaml
Registered workspaces: dev, split, research
```

If we only said "not found" on a mistyped name, the user would have to run `list` again. We show the candidates together.

## 7. Module boundaries

```
Sources/
  RestageKit/
    WorkspaceRegistry.swift   Directory enumeration and name resolution

  restage/
    ListCommand.swift         restage list
    OpenCommand.swift         (modified) add name resolution
    main.swift                (modified) add the list subcommand
```

`WorkspaceRegistry` takes the directory path by injection. The default is `~/.config/restage`. We make it injectable so unit tests can use a temporary directory, which keeps tests from touching the user's home directory.

`ConfigLoader` is not modified. The registry only decides the path, and the responsibility for reading and validating the file stays with `ConfigLoader`.

## 8. Interface

```swift
public struct WorkspaceRegistry {
    public static let defaultDirectory: String   // ~/.config/restage

    public init(directory: String = WorkspaceRegistry.defaultDirectory)

    /// Resolves the argument as a name or a path and returns the actual file path.
    public func resolve(_ argument: String) throws -> String

    /// The list of workspaces in the directory. Includes parse failures.
    public func list() throws -> [WorkspaceEntry]
}

public struct WorkspaceEntry: Sendable {
    public let name: String
    public let path: String
    public let screenCount: Int?   // nil on parse failure
    public let itemCount: Int?
    public let error: String?
}
```

The errors `resolve` throws use two cases added to `ConfigError`.

- `directoryNotFound(path:)`
- `workspaceNotFound(name:path:available:[String])`

## 9. Tests

### 9.1 Unit tests

Test `WorkspaceRegistry` with a temporary directory. It touches neither real apps nor the home directory.

Telling names from paths

- `dev` → `<dir>/dev.yaml`
- `dev.yaml` → treated as a path
- `./dev.yaml`, `/tmp/dev.yaml`, `~/x/dev.yaml` → treated as paths
- `~` expands to the home directory

Listing

- Several valid configs are listed sorted by name
- Screen and item counts are correct
- A config that failed to parse stays in the list and its error text is filled in
- Both `.yaml` and `.yml` are recognized
- Files that are not yaml are ignored
- An empty list for an empty directory

Errors

- `directoryNotFound` when the directory does not exist
- `workspaceNotFound` when the name is not found, with the actual list in `available`

### 9.2 Integration verification

Place one file in `~/.config/restage/` and check.

- `restage list` shows it
- `restage open <name>` works
- The existing `restage open <path>` still works
- The candidate list appears when a nonexistent name is given

The parts that move real apps were already verified in Stages 3 and 4, so here we check only up to path resolution and reuse an existing config for the placement result.

## 10. Left for follow-up cycles

- Menu bar UI (Stage 6). Reads the same `~/.config/restage/`.
- Hotkey binding (Stage 7). Uses the config's `hotkey` field then.
- Space assignment. Optional yabai dependency.
