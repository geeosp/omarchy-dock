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
- **Window previews:** resting on a running app shows live thumbnails of its
  windows, minimized ones included. A click brings a window forward; its cross
  or a middle click closes it (`WindowPreviews.qml`).
  Hyprland can't capture a window wholly off the screen, as in the scrolling
  layout, so those show a small picture of the window as it was last seen. It is
  taken as the window gets or loses the focus or changes its title, never in the
  background (`WindowMemory.qml`). With the `offscreen-capture` Hyprland plugin
  ([geeosp/hyprland-plugins](https://github.com/geeosp/hyprland-plugins)) loaded,
  they are live too.
- **Wheel switches windows:** scrolling over the dock moves the focus to the
  window on the right (down) or left (up), like Super + wheel in our setup: one
  window per wheel event, with no pause between them (`wheelPause` in
  `DockWindow.qml` sets one).
- **Window row:** while the wheel switches windows, a card above the dock
  (below a top dock) shows one icon per window on the workspace, in the order
  the windows stand in (left to right, floating ones last); each icon rises
  from its app to its window's place, and the dock itself stays as it is. A
  click on one brings that window forward. It goes 1 s after the last wheel
  event, or when the pointer leaves the dock and the card. The dock menu's
  **Window row** (`windowRow` in shell.json's dock section) chooses **Above the
  dock**, the default, **In the dock**, where the row takes the dock's place and
  the apps with nothing open fade, or **Off**. A side dock uses the dock's place. Super + wheel in our setup sends the custom Hyprland event
  `geovane.dock:window-row` to show it too (`DockWindow.qml`).
- **Same click for every app:** clicking a running app brings its windows
  forward in turn, the terminal included, which in Omarchy's dock opens a new
  window each time (`X-Omarchy-Dock-Click=new`). Middle click, or the app's
  menu, opens a new window (`Dock.qml`).
- **Joined to the bar:** with Omarchy's bar along the bottom too, the two make
  one bar: the dock sits on it, always out, without its own shelf, and its menu
  keeps only Layout and Style. The plugin's bar widget (`DockSpace.qml`) is an
  invisible place as wide as the dock, so widgets land beside the dock and never
  under it. To set it up, put `{"id": "geovane.dock"}` in `bar.layout.center`
  of `shell.json`, run `omarchy bar position bottom` and
  `omarchy dock position bottom`, and make the bar as tall as the dock with
  `size-horizontal = 51` under `[bar]` in `~/.config/omarchy/shell.toml`.
- **Apps button can open the menu:** set `"appsButton": "menu"` in
  `shell.json`'s dock section to have the first button toggle the shell's menu
  (Omarchy's, or a plugin that replaces it, such as Keystroke) instead of the
  app grid (`Dock.qml`).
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
