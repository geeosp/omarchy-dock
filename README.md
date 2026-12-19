# geovane.dock

A fork of Omarchy's built-in dock (`omarchy.dock`, from
[omacom/omarchy](https://github.com/omacom/omarchy) `shell/plugins/dock`),
made with `omarchy plugin clone omarchy.dock` and kept as a git repository.

## Changes from Omarchy's dock

- **Full-edge reveal:** with the dock auto-hidden, it comes out wherever the
  pointer reaches the screen edge, not only where the dock sits, and stays out
  while the pointer is in that band (`DockWindow.qml`).
- **Own app library:** a cloned plugin isn't given the shell's app library, so
  the dock keeps its own for Omarchy's icon index and app launching
  (`Dock.qml`).
- **Settings from `shell.json`:** a cloned plugin isn't given the shell config,
  so the dock reads its section of `~/.config/omarchy/shell.json` (pins,
  position, visibility, background) and follows changes to it (`Dock.qml`).

- **Flat on the edge:** the shelf (the background behind the icons) sits
  flat against the screen edge the dock is on, on any edge (`DockWindow.qml`).
- **Size:** the dock menu has **Size → Compact | Full width** (Full height on
  a side). Full runs the shelf along the whole edge, like a taskbar. Saved as
  `"size": "compact" | "full"` in `shell.json`'s dock section.
- **Style:** the dock menu has **Style → Original | Windows 7 | Windows 11**.
  Original is Omarchy's bare icons with a dot for each window, up to three, the
  focused one in the theme's accent. Windows 7
  puts running apps on glass buttons, stacked when an app has several windows.
  Windows 11 marks them with a pill for each window, up to three, long and in
  the theme's accent for the focused window, with a soft tile behind
  open apps, stronger for the hovered or focused one. Saved as
  `"style": "original" | "win7" | "win11"` in `shell.json`'s dock section; `win7` is the
  default.
- **Same click for every app:** clicking a running app brings its windows
  forward in turn, the terminal included, which in Omarchy's dock opens a new
  window each time (`X-Omarchy-Dock-Click=new`). Middle click, or the app's
  menu, opens a new window (`Dock.qml`).
- **Always means always:** with visibility set to Always, the dock also stays
  out beside a maximized window. Only a fullscreen window covers it
  (`DockWindow.qml`).

Each change is marked with a `geovane:` comment.

## Branches

- `upstream`: Omarchy's dock exactly as packaged, one commit per Omarchy version.
- `main`: `upstream` plus our changes. This is what the shell runs.

## After an Omarchy update

```bash
./update-upstream.sh
omarchy restart shell
```

It copies the packaged dock onto `upstream` and merges it into `main`. If
Omarchy changed the same lines we did, git stops with a conflict: fix the
files, `git add` them, `git commit`, then restart the shell.

Changes to the dock's code only take effect after `omarchy restart shell`.

## Going back to Omarchy's dock

Disable `geovane.dock` and enable `omarchy.dock` again (in `shell.json`,
`disabledPlugins` and `plugins`), then `omarchy restart shell`.
