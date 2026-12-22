import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel

// One screen's dock. Mapped only while this screen is on a workspace that has
// one, so a session with the tiled dock turned off holds no live layer surface
// and dmabuf swapchain on its tiled workspaces. Under a fullscreen window it
// stays mapped and as it was, since the compositor keeps it out of sight:
// mapping it again would bring the dock in several frames late on the way
// back to a workspace that shows it.
PanelWindow {
  id: window
  // geovane: joined to the bar, the dock maps once the bar has kept a place for
  // it, so it lands on top of the bar.
  visible: window.present && (!window.joined || !!window.space || window.spaceLate)
  // Right-to-left languages read this window mirrored.
  Binding { target: window.contentItem; property: "LayoutMirroring.enabled"; value: Commons.I18n.rightToLeft }
  Binding { target: window.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }


  property var dock: null

  readonly property string position: dock ? dock.position : "bottom"
  readonly property bool vertical: dock ? dock.vertical : false
  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property var workspace: monitor ? monitor.activeWorkspace : null
  readonly property int workspaceId: workspace ? workspace.id : -1
  // The most fullscreen window on the workspace, as Hyprland counts it: 1 is
  // maximized, and 2 or 3 fullscreen.
  readonly property int fullscreenMode: currentFullscreenMode()

  function currentFullscreenMode() {
    var mode = 0
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i]
      if (!toplevel.workspace || toplevel.workspace.id !== workspaceId) continue
      var ipc = toplevel.lastIpcObject
      mode = Math.max(mode, ipc && ipc.fullscreen ? ipc.fullscreen : 0)
    }
    return mode
  }

  // Whether a fullscreen window is over the dock, worked out afresh: asked in
  // the middle of a switch of workspace, the properties above may not have
  // caught up with it yet.
  function covered() {
    return currentFullscreenMode() >= 2
  }
  readonly property bool floating: !!dock && dock.isFloating(workspaceId)
  // Whether the workspace has a window on it. One minimized to the dock waits
  // on a workspace of its own, so it does not count.
  readonly property bool occupied: {
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      if (toplevels[i].workspace && toplevels[i].workspace.id === workspaceId) return true
    }
    return false
  }
  // An auto dock is glassy once its workspace has a window, and clear on
  // the wallpaper of an empty one.
  readonly property bool glassy: !!dock && (dock.background === "glassy" || (dock.background === "auto" && occupied))
  readonly property bool present: !!dock && dock.visibility !== "off" && (floating || !!workspace)
  readonly property bool shown: present && fullscreenMode < 2
  // A hidden dock waits off screen until the pointer reaches its edge, and
  // stays while the pointer, a menu, or a drag still needs it. As it comes, the
  // dock stays out on an empty workspace, where it is the way to start
  // something, and hides once the workspace has a window. It can also be set to
  // stay out always or to hide always. A maximized window hides a first-app
  // dock too, so it can still be called up.
  // geovane: a dock set to Always stays out beside a maximized window, which
  // Hyprland fits into the space the dock reserves.
  readonly property bool autohide: !joined && !!dock && (dock.visibility === "hidden" || (dock.visibility === "first-app" && (occupied || fullscreenMode === 1)))
  property bool revealed: false
  // geovane: with the bar along the bottom too, the two are one: the dock sits
  // on the bar, always out, without a shelf or a reserved edge of its own, and
  // follows the place the bar keeps for it (DockSpace.qml).
  readonly property bool joined: position === "bottom" && barEdge === "bottom"
  // Found once the bar has settled: the dock sizes the place, which lays the
  // bar out again.
  property var space: null
  readonly property var spaceNames: (dock ? dock.spaces : []).map(function(space) { return space ? space.screenName : "" })
  onSpaceNamesChanged: Qt.callLater(window.findSpace)
  function findSpace() {
    var at = window.screen ? window.spaceNames.indexOf(window.screen.name) : -1
    window.space = at >= 0 ? window.dock.spaces[at] : null
  }
  // A bar without the place for the dock gets it in the middle.
  property bool spaceLate: false
  Timer {
    interval: 3000
    running: window.joined && !window.space
    onTriggered: window.spaceLate = true
  }
  Binding {
    target: window.space
    when: !!window.space
    property: "reserved"
    value: window.joined && window.present ? body.width + Style.spacing.md * 2 : 0
  }
  readonly property bool menuOpen: menuItem !== null || settingsMenu

  // geovane: the window row shown while the wheel switches windows. It goes
  // 1 s after the last wheel event, or soon after the pointer leaves.
  property bool windowRow: false
  // Where it shows, "windowRow" in shell.json's dock section (the dock menu's
  // Window row): "above", the default, on a card above the dock (below it on
  // a top dock) with the dock left as it is; "dock", in place of the dock's
  // own icons; or "off". A dock on a side edge uses the dock's place.
  readonly property string rowMode: {
    var chosen = dock && dock.dockConfig ? dock.dockConfig.windowRow : ""
    return chosen === "dock" || chosen === "off" ? chosen : "above"
  }
  readonly property bool rowAbove: rowMode === "above" && !vertical
  onRowModeChanged: if (rowMode === "off") windowRow = false
  function showWindowRow() {
    if (window.rowMode === "off") return
    if (!window.windowRow) Hyprland.refreshToplevels()
    window.windowRow = true
    rowIdle.restart()
  }
  Timer { id: rowIdle; interval: 1000; onTriggered: window.windowRow = false }
  Timer { id: rowLeave; interval: 300; onTriggered: if (!bodyHover.hovered && !rowCardHover.hovered) window.windowRow = false }
  onMenuOpenChanged: if (menuOpen) windowRow = false
  // Super + wheel (~/.config/hypr/bindings.lua) sends this after each move,
  // so the row shows there too, on the dock of the focused monitor.
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event || event.name !== "custom" || event.data !== "geovane.dock:window-row") return
      if (Hyprland.focusedMonitor !== window.monitor || window.dragging || window.menuOpen) return
      window.showWindowRow()
      rowRefresh.restart()
    }
  }
  onDraggingChanged: if (dragging) windowRow = false

  // This workspace's windows that are not minimized, in the order they
  // stand in. Places come from Hyprland's last report of each window.
  readonly property var rowWindows: {
    if (!window.dock) return []
    var tops = Hyprland.toplevels.values
    var reports = {}
    for (var t = 0; t < tops.length; t++) reports[tops[t].address] = { toplevel: tops[t], ipc: tops[t].lastIpcObject || {} }
    var list = []
    var items = window.dock.items
    for (var i = 0; i < items.length; i++) {
      var opens = items[i].windows
      for (var j = 0; j < opens.length; j++) {
        var open = opens[j]
        var report = reports[open.address]
        if (!report || open.minimized || open.workspaceId !== window.workspaceId) continue
        var at = report.ipc.at || [0, 0]
        list.push({ toplevel: report.toplevel, open: open, item: items[i], appIndex: i,
                    x: at[0], y: at[1], floating: !!report.ipc.floating })
      }
    }
    list.sort(function(a, b) {
      if (a.floating !== b.floating) return a.floating ? 1 : -1
      return a.x !== b.x ? a.x - b.x : a.y - b.y
    })
    return list
  }
  readonly property var rowInfo: {
    var byAddress = {}
    for (var i = 0; i < rowWindows.length; i++) byAddress[rowWindows[i].toplevel.address] = rowWindows[i]
    return byAddress
  }
  readonly property bool tucked: autohide && !(revealed || menuOpen || previews.key !== "" || dragging || movingDock || holdOpen || insertIndex >= 0)
  readonly property bool contentShown: shown && !tucked

  readonly property int gap: Style.spacing.xs
  readonly property int iconSize: Math.round(36 * Style.fontScale)
  // Each slot includes the gap at the screen edge. These offsets keep the
  // icons and shelf inset when the extra space comes before them.
  readonly property int iconInset: Style.spacing.md
  readonly property int slotSize: iconSize + iconInset * 2
  readonly property int leftInset: position === "left" ? gap : 0
  readonly property int topInset: position === "top" ? gap : 0
  // geovane: how app buttons are drawn, "style" in shell.json's dock section
  // (the dock menu's Style): "win7", the default, "win11", or "original",
  // Omarchy's bare icons with a dot for each open window.
  readonly property string style: {
    var chosen = dock && dock.dockConfig ? dock.dockConfig.style : ""
    return chosen === "win11" || chosen === "original" ? chosen : "win7"
  }
  readonly property bool win11: style === "win11"

  // geovane: saves one of the dock's own settings, which omarchy-dock doesn't
  // know, in shell.json's dock section. The file is swapped in whole: the shell
  // would read a half-written one and rebuild the bar and the dock.
  function saveSetting(key, value) {
    Util.execDetached("f=$(readlink -f \"${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/shell.json\") && t=$(mktemp \"$f.XXXXXX\") && { jq --indent 2 '.dock." + key + " = \"" + value + "\" | del(.dock.fullWidth)' \"$f\" > \"$t\" && chmod --reference=\"$f\" \"$t\" && mv \"$t\" \"$f\" || rm -f \"$t\"; }")
  }

  // An app that is starting pulses down to this.
  readonly property real pulseOpacity: 0.7
  // Room inward of the dock for its menus: the tallest, the apps button's,
  // has seven rows (geovane: with Size, Style and Window row).
  // geovane: or the window previews, when those are taller.
  readonly property int popupRoom: Math.max(previews.room, Style.spacing.popupRowHeight * 7 + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap * 2)
  // A submenu opens beside the menu, which a vertical dock needs the width for.
  // It is as wide as the widest choice any of the submenus holds, so none is
  // clipped by the window, and the window does not resize as one opens.
  readonly property int submenuRoom: Math.max(Style.space(140), Math.ceil(submenu.widestOf(false))) + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap
  // Icons pop away from the screen edge.
  readonly property int popOrigin: position === "top" ? Item.Top
    : position === "left" ? Item.Left
    : position === "right" ? Item.Right
    : Item.Bottom

  // The app being dragged along the dock, how far the pointer has taken it,
  // and the slot it would land in.
  property int dragIndex: -1
  property int dropIndex: -1
  property real dragOffset: 0
  readonly property bool dragging: dragIndex >= 0
  // Off while a drop resets the slots: they snap to where the reorder puts
  // them rather than sliding back from where they stepped aside. Set before
  // the drag state changes, so the slots never see the reset animated.
  property bool animateShifts: true
  // After a drop the slots have moved under a pointer that has not, so what
  // they think is hovered is stale until it moves again.
  property bool hoverStale: false
  property point dropPoint
  // Where an app dragged in from the app grid would land, or -1.
  property int insertIndex: -1
  // The apps button dragged toward another screen edge moves the dock there,
  // to any edge but the bar's.
  property bool movingDock: false
  // A dock that has just moved stays out a moment, auto-hide or not, so it is
  // seen to have arrived rather than vanishing as it lands.
  property bool holdOpen: false

  function holdOpenBriefly() {
    window.holdOpen = true
    holdTimer.restart()
  }

  // A move asked for here: by the drag or the Position menu. The saved
  // position lands a moment later, so the dock is held open from the request
  // and again from its arrival. A position that arrives unasked, as the saved
  // one does at startup, holds nothing open.
  property bool moveRequested: false

  function moveTo(edge) {
    window.moveRequested = true
    window.holdOpenBriefly()
    Util.execDetached("omarchy-dock position " + edge)
  }

  onPositionChanged: {
    if (!window.moveRequested) return
    window.moveRequested = false
    window.holdOpenBriefly()
  }

  Timer {
    id: holdTimer
    interval: 1000
    onTriggered: {
      window.holdOpen = false
      if (window.autohide) hideTimer.restart()
    }
  }

  // The edge the pointer is nearest while the dock is dragged, shown by the
  // outline that previews the move.
  function trackMove(point) {
    if (!window.dock) return
    window.dock.moveScreen = window.screen
    window.dock.moveLength = window.vertical ? body.height : body.width
    window.dock.moveThickness = window.slotSize
    window.dock.moveEdge = DockModel.nearestEdge(point.x, point.y, window.screen.width, window.screen.height, window.barEdge)
  }

  function endMove() {
    window.movingDock = false
    if (!window.dock) return
    window.dock.moveEdge = ""
    window.dock.moveScreen = null
  }
  // The bar's edge, which the dock keeps off. A hidden bar holds none.
  readonly property string barEdge: dock && dock.shell && dock.shell.bar && !dock.shell.bar.barHidden ? String(dock.shell.bar.position || "top") : ""

  // Where this window sits on its screen, which a point from the app grid's
  // fullscreen surface is given in: against its edge, clear of the space
  // other surfaces such as the bar reserve. Hyprland lists that space as
  // left, top, right, bottom.
  function origin() {
    var reserved = monitor && monitor.lastIpcObject && monitor.lastIpcObject.reserved ? monitor.lastIpcObject.reserved : [0, 0, 0, 0]
    var left = reserved[0] || 0, top = reserved[1] || 0, right = reserved[2] || 0, bottom = window.joined ? 0 : reserved[3] || 0
    var x = window.position === "right" ? screen.width - right - window.width : left
    var y = window.position === "bottom" ? screen.height - bottom - window.height : top
    return Qt.point(x, y)
  }

  // An app from the app grid lands where the pointer is, once it is over the
  // dock or close to it on the inward side.
  function moveExternalDrag(screenX, screenY) {
    var at = window.origin()
    var point = Qt.point(screenX - at.x - body.x, screenY - at.y - body.y)
    var reach = window.slotSize
    var along = window.vertical ? point.y : point.x
    var across = window.vertical ? point.x : point.y
    var length = window.vertical ? body.height : body.width
    var depth = window.vertical ? body.width : body.height
    var near = along >= -window.slotSize && along <= length + window.slotSize && across >= -reach && across <= depth + reach
    if (window.shown && window.autohide && near) window.revealed = true
    window.insertIndex = window.shown && near ? window.slotIndexAt(point) : -1
  }

  function dropExternalDrag(screenX, screenY, key) {
    window.moveExternalDrag(screenX, screenY)
    window.settleShifts()
    if (window.insertIndex >= 0 && key && window.dock) window.dock.pinAt(key, window.insertIndex)
    window.endExternalDrag()
  }

  function endExternalDrag() {
    window.insertIndex = -1
    if (window.autohide) hideTimer.restart()
  }

  // The slot a point along the dock falls before, counting from the first app,
  // which comes after the apps button.
  function slotIndexAt(point) {
    var along = window.vertical ? point.y : point.x
    var first = window.slotSize
    var count = window.dock ? window.dock.itemModel.count : 0
    return Math.max(0, Math.min(count, Math.round((along - first) / window.slotSize)))
  }
  property var menuItem: null
  property Item menuSlot: null
  // The apps button's menu: where the dock sits, the layout, and when the dock
  // is out. Each opens its choices in a submenu beside it, on hover as a menu
  // bar's do, or on a click.
  property bool settingsMenu: false
  property string openSubmenu: ""
  // Whether the submenu opens on the near side of the menu, for the rows'
  // marks to point that way.
  readonly property bool submenuBefore: submenu.x < menu.x

  onWorkspaceIdChanged: if (dock) dock.readMode(workspaceId)
  onShownChanged: {
    if (shown) return
    closeMenu()
    endMove()
    window.revealed = false
  }
  Component.onCompleted: {
    applyZone()
    if (dock) dock.readMode(workspaceId)
  }

  function openMenu(item, slot) {
    window.settingsMenu = false
    window.menuItem = item
    window.menuSlot = slot
  }

  function openSettingsMenu(slot) {
    window.menuItem = null
    window.openSubmenu = ""
    window.settingsMenu = true
    window.menuSlot = slot
  }

  // The layout picked here goes to the workspace the dock is on and becomes
  // the default every workspace uses, as under Appearance > Workspace Layout.
  // Other workspaces with windows on them keep the layout they have. The
  // layout commands act on the focused workspace, so a choice on another
  // screen's dock focuses that screen first. The default is saved only when
  // it changes, as saving it reloads Hyprland, and not at all for a workspace
  // that cannot take a layout, such as a named one.
  function setLayout(mode) {
    var command = "omarchy-hyprland-workspace-layout-toggle " + mode
      + " && if [[ $(omarchy-hyprland-workspace-layout-default) != \"" + mode + "\" ]]; then omarchy-hyprland-workspace-layout-default " + mode + "; fi"
    if (window.monitor && !window.monitor.focused)
      command = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + window.monitor.name + "\" })") + " >/dev/null && { " + command + "; }"
    Util.execDetached(command)
  }

  function settleShifts() {
    window.animateShifts = false
    Qt.callLater(function() { window.animateShifts = true })
  }

  function endDrag() {
    window.settleShifts()
    window.hoverStale = true
    window.dragIndex = -1
    window.dropIndex = -1
    window.dragOffset = 0
  }

  function closeMenu() {
    window.menuItem = null
    window.settingsMenu = false
    window.openSubmenu = ""
    window.menuSlot = null
    if (window.autohide) hideTimer.restart()
  }

  // Places the menu inward of the dock, centered on a slot.
  function popupX(slot, popup) {
    if (!slot) return 0
    var center = slot.mapToItem(window.contentItem, slot.width / 2, 0).x
    if (window.position === "left") return body.x + body.width + window.gap
    if (window.position === "right") return body.x - window.gap - popup.width
    return Math.max(window.gap, Math.min(window.width - popup.width - window.gap, center - popup.width / 2))
  }

  // A submenu sits beside the menu, away from the dock, with its first row
  // level with the row that opened it, as far as the room inward of the dock
  // allows. It overlaps the menu by a border, as macOS's do, so the two share
  // one edge rather than standing a sliver apart.
  function submenuX(popup) {
    var after = menu.x + menu.width - Style.normalBorderWidth
    var before = menu.x - popup.width + Style.normalBorderWidth
    if (window.position === "left") return after
    if (window.position === "right") return before
    if (Commons.I18n.rightToLeft) return before >= window.gap ? before : after
    return after + popup.width <= window.width - window.gap ? after : before
  }

  function submenuY(row, popup) {
    if (!row) return 0
    var top = menu.y + menuColumn.y + row.y - popup.contentTopInset
    var low = window.position === "top" ? body.y + body.height + window.gap : window.gap
    var high = window.position === "bottom" ? body.y - window.gap - popup.height : window.height - popup.height - window.gap
    return Math.max(low, Math.min(high, top))
  }

  function popupY(slot, popup) {
    if (!slot) return 0
    var center = slot.mapToItem(window.contentItem, 0, slot.height / 2).y
    if (window.position === "top") return body.y + body.height + window.gap
    if (window.position === "bottom") return body.y - window.gap - popup.height
    return Math.max(window.gap, Math.min(window.height - popup.height - window.gap, center - popup.height / 2))
  }

  color: "transparent"
  WlrLayershell.namespace: "omarchy-dock"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  // Kept clear of the bar's reserved edge, without reserving one of its own:
  // floating windows go where they are put.
  // geovane: a dock set to Always reserves its depth along its edge, as the
  // bar does, so windows tile beside it instead of going behind it. Hidden or
  // first-app docks still reserve nothing, and a fullscreen window still
  // covers it.
  readonly property bool reserving: !!dock && dock.visibility === "always" && window.present && !window.autohide
  // Joined to the bar it ignores the bar's zone, to sit on it. Set by hand, as
  // setting a zone also sets the mode back to Normal.
  function applyZone() {
    if (window.joined) window.exclusionMode = ExclusionMode.Ignore
    else window.exclusiveZone = window.reserving ? window.slotSize + window.gap : 0
  }
  onJoinedChanged: applyZone()
  onReservingChanged: applyZone()
  onSlotSizeChanged: applyZone()

  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }

  implicitWidth: window.vertical ? window.gap + window.slotSize + window.popupRoom + window.submenuRoom : 0
  implicitHeight: window.vertical ? 0 : window.gap + window.slotSize + window.popupRoom

  mask: Region {
    item: window.contentShown ? body : null

    Region { item: window.shown && window.autohide ? edgeTrigger : null }
    Region { item: menu.visible ? menu : null }
    Region { item: submenu.visible ? submenu : null }
    Region { item: previews.visible ? previews : null }
    Region { item: window.windowRow && window.rowAbove ? rowCard : null }
  }

  onAutohideChanged: window.revealed = false

  Timer {
    id: hideTimer
    // Long enough to cross a gap between the edge and the icons, no longer.
    interval: 150
    onTriggered: {
      if (!bodyHover.hovered && !edgeHover.hovered && !window.menuOpen && previews.key === "" && !window.dragging && !window.movingDock && !window.holdOpen) window.revealed = false
    }
  }

  // The zone that brings an auto-hidden dock back and keeps it out. Tucked, it
  // is a strip along the screen edge, running past both ends of the dock so a
  // pointer aimed at the last icon still lands in it. Out, it reaches around
  // the dock by half its depth, so a pointer straying just off the icons does
  // not send the dock away.
  Item {
    id: edgeTrigger

    readonly property int margin: Math.round((window.slotSize + window.gap) / 2)
    readonly property int depth: window.tucked ? (window.gap + Style.spacing.xxs) * 2 : window.gap + window.slotSize + margin
    // geovane: the zone runs the whole screen edge, tucked and out, so the dock
    // comes out from anywhere along it and stays out while the pointer is in
    // that band, not only around the icons.
    readonly property int length: window.vertical ? window.height : window.width

    x: window.position === "left" ? 0 : window.position === "right" ? window.width - depth : 0
    y: window.position === "top" ? 0 : window.position === "bottom" ? window.height - depth : 0
    width: window.vertical ? depth : length
    height: window.vertical ? length : depth

    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) window.revealed = true
        else hideTimer.restart()
      }
    }
  }

  HyprlandFocusGrab {
    active: window.menuOpen
    windows: [window]
    onCleared: window.closeMenu()
  }

  // A glassy dock stands its icons on a see-through shelf of the theme's
  // background, which Hyprland blurs behind (the dock-glassy toggle, as for a
  // glassy bar); a clear one leaves them bare on whatever is under them. An
  // auto dock goes by its workspace having a window and not by what the
  // dock is over: any choice made by that was wrong on some window.
  //
  // The shelf belongs to the dock, and slides and dims with it. It wraps the
  // icons and not the slots the icons sit in, so it is slim and stands clear
  // of the screen edge, with more room past the ends than across: equal
  // room looks tighter at the ends, where the icons' own shapes fall away.
  // Along a side it is as wide as the slots: icons are as wide as they get
  // more often than as tall, and a slim shelf pinches them.
  Rectangle {
    readonly property int inset: window.iconInset - Style.spacing.sm
    readonly property int past: Style.spacing.xxs

    id: shelf

    // The window that makes an auto dock glassy can also send the dock
    // off, and the shelf would flash onto it as it left. A dock on its way out
    // stays as it was, and has the shelf the next time it comes. Asked once
    // everything the window changes has settled, in whichever order the
    // bindings update.
    property bool on: false
    readonly property bool leaving: window.tucked && body.tuck < body.tuckTarget

    function place() {
      if (!(window.glassy && leaving)) on = window.glassy
    }

    onLeavingChanged: place()
    Component.onCompleted: place()

    Connections {
      target: window
      function onGlassyChanged() { Qt.callLater(shelf.place) }
    }

    visible: on && !window.joined && window.present && body.tuck < window.slotSize + window.gap
    opacity: body.opacity
    color: Util.alpha(Commons.Color.background, 0.35)
    radius: Math.round(window.slotSize * 0.2)
    // geovane: the shelf sits flat on the screen edge the dock is on, its
    // corners on that side past the edge, with the icons where they were.
    // "size": "full" in shell.json's dock section (the dock menu's Size > Full
    // width, or Full height on a side) also stretches it along the whole edge,
    // its other corners past the screen too, like a taskbar. "compact", the
    // default, keeps it around the icons.
    readonly property bool fullWidth: !!window.dock && !!window.dock.dockConfig && window.dock.dockConfig.size === "full"
    // Where the shelf would sit by itself, across the edge (a, depth) and
    // along it (b, length).
    readonly property int baseX: window.vertical ? body.x + window.leftInset : body.x - past
    readonly property int baseY: window.vertical ? body.y - past : body.y + window.topInset + inset
    readonly property int baseWidth: window.vertical ? window.slotSize : body.width + past * 2
    readonly property int baseHeight: window.vertical ? body.height + past * 2 : window.slotSize - inset * 2

    x: window.position === "left" ? -radius
      : window.position === "right" ? baseX
      : fullWidth ? -radius : baseX
    y: window.position === "top" ? -radius
      : window.position === "bottom" ? baseY
      : fullWidth ? -radius : baseY
    width: window.position === "left" ? baseX + baseWidth + radius
      : window.position === "right" ? window.width - baseX + radius
      : fullWidth ? window.width + radius * 2 : baseWidth
    height: window.position === "top" ? baseY + baseHeight + radius
      : window.position === "bottom" ? window.height - baseY + radius
      : fullWidth ? window.height + radius * 2 : baseHeight
  }

  Item {
    id: body

    // Dimmed while the dock is being dragged to another edge.
    opacity: window.movingDock ? 0.45 : 1
    Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    // The strip keeps its order in every language, like the bar: drags and
    // drops reckon slots along x from the first app. Only the menu mirrors.
    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true

    width: slots.implicitWidth
    height: slots.implicitHeight
    // How far the dock is tucked past its edge. Auto-hide slides it, but only
    // on the workspace it was already out on: a dock that was not shown, or
    // one arriving with a switch of workspace, is where it belongs at once.
    // Switching happens all day, and a dock sliding off as the windows come
    // in says nothing about where either went.
    readonly property real tuckTarget: window.tucked ? window.slotSize + window.gap : 0
    property real tuck: 0
    // The workspace the dock has been placed on. It follows a switch only
    // once everything the switch changes has settled, so whatever comes of
    // the switch finds the two apart, in whichever order the bindings update.
    property int tuckWorkspace: -1

    // Under a fullscreen window the dock is out of sight and stays where it
    // was on the workspace before. The compositor brings a layer it hid back
    // as last drawn, some frames before the shell can draw it again, and the
    // workspace gone back to is most often the one just left: tucked here, the
    // wallpaper would stand without its dock for those frames.
    function placeTuck() {
      if (window.covered()) return
      tuckMotion.stop()
      if (window.present && tuckWorkspace === window.workspaceId) {
        tuckMotion.to = tuckTarget
        tuckMotion.start()
      } else {
        tuck = tuckTarget
      }
    }

    function catchUpTuck() {
      if (window.covered()) return
      tuckMotion.stop()
      tuck = tuckTarget
    }

    function settleWorkspace() {
      tuckWorkspace = window.workspaceId
    }

    onTuckTargetChanged: placeTuck()
    Component.onCompleted: {
      settleWorkspace()
      tuck = tuckTarget
    }

    Connections {
      target: window
      function onWorkspaceIdChanged() { Qt.callLater(body.settleWorkspace) }
      function onShownChanged() { body.catchUpTuck() }
    }

    // Tucking away is quicker than coming back, though not so quick that the
    // dock seems to vanish rather than slide off. A gentler curve than
    // Style.easeOut, which crosses the short slide in a frame or two.
    NumberAnimation {
      id: tuckMotion
      target: body
      property: "tuck"
      duration: Style.duration(tuckMotion.to > 0 ? 156 : 180)
      easing.type: Easing.OutCubic
    }

    x: window.position === "left" ? -tuck
      : window.position === "right" ? window.width - width + tuck
      : window.joined && window.space ? Math.round(window.space.center - width / 2)
      : Math.round((window.width - width) / 2)
    y: window.position === "top" ? -tuck
      : window.position === "bottom" ? window.height - height + tuck
      : Math.round((window.height - height) / 2)

    HoverHandler {
      id: bodyHover
      onHoveredChanged: {
        if (!hovered && window.autohide) hideTimer.restart()
        if (!hovered && window.windowRow) rowLeave.restart()
      }
      // Only a real move clears it: the release itself reports the pointer too.
      onPointChanged: {
        if (!window.hoverStale || window.dragging) return
        var at = point.position
        if (Math.hypot(at.x - window.dropPoint.x, at.y - window.dropPoint.y) > Style.space(4)) window.hoverStale = false
      }
    }

    // geovane: the wheel over the dock moves focus to the window on either side,
    // as Super + wheel does (~/.config/hypr/bindings.lua), and just as readily:
    // each wheel event is one window, down or right goes right, and events for
    // 60 ms after a move are ignored, so one spin doesn't skip past several.
    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      target: null
      onWheel: function(event) {
        var delta = event.angleDelta.y || event.angleDelta.x
        if (delta === 0 || window.dragging || window.menuOpen) return
        event.accepted = true
        if (wheelPause.interval > 0) {
          if (wheelPause.running) return
          wheelPause.restart()
        }
        previews.dismiss()
        window.showWindowRow()
        Hyprland.dispatch("hl.dsp.focus({ direction = \"" + (delta < 0 ? "r" : "l") + "\" })")
        rowRefresh.restart()
      }
    }
    // Events this long after a move are ignored; 0 lets every event move.
    Timer { id: wheelPause; interval: 0 }
    // The scrolling layout moves windows as the focus moves; their places are
    // read again once that has settled.
    Timer { id: rowRefresh; interval: 150; onTriggered: Hyprland.refreshToplevels() }

    Grid {
      id: slots
      anchors.centerIn: parent
      opacity: window.windowRow && !window.rowAbove ? 0 : 1
      Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
      columns: window.vertical ? 1 : appRepeater.count + 1

      AppsSlot {}

      Repeater {
        id: appRepeater
        model: window.dock ? window.dock.itemModel : null

        delegate: AppSlot {}
      }
    }

    // geovane: while the wheel switches windows, the dock shows one icon per
    // window on this workspace, in the order the windows stand in (left to
    // right, a column's windows top to bottom, floating ones last). Each icon
    // flies from its app's place to its window's, the apps with nothing open
    // fade, and it all goes back once the wheel rests (1 s) or the pointer leaves.
    // The row lies over the usual slots, which keep their room, so the bar
    // beside a joined dock stays put.
    Item {
      id: windowRowLayer
      anchors.fill: parent
      z: 2
      visible: window.windowRow || rowFade.running || opacity > 0
      opacity: window.windowRow ? 1 : 0
      Behavior on opacity { NumberAnimation { id: rowFade; duration: Style.duration(180); easing.type: Easing.OutCubic } }

      readonly property real along: window.vertical ? height : width
      readonly property int count: window.rowWindows.length
      // Squeezed to fit: in the dock's place, to the dock; above it, to the
      // screen.
      readonly property real room: window.rowAbove ? window.width - window.gap * 4 : along
      readonly property real step: count > 0 ? Math.min(window.slotSize, room / count) : window.slotSize
      readonly property real start: (along - step * count) / 2
      // The card above the dock: its padding, size and place, relative to
      // the dock.
      readonly property real cardPadding: Style.spacing.sm
      readonly property real cardWidth: step * count + cardPadding * 2
      readonly property real cardHeight: window.slotSize + cardPadding * 2
      readonly property real cardY: window.position === "top" ? height + window.gap : -window.gap - cardHeight
      // Where a tile's slot goes on the card; a bottom dock's slots carry
      // their gap below the icon, a top dock's above it.
      readonly property real tileY: cardY + cardPadding - (window.position === "top" ? window.gap : 0)

      BorderSurface {
        id: rowCard
        visible: window.rowAbove && windowRowLayer.count > 0
        x: (windowRowLayer.width - width) / 2
        y: windowRowLayer.cardY
        width: windowRowLayer.cardWidth
        height: windowRowLayer.cardHeight
        radius: Style.cornerRadius
        color: Commons.Color.popups.background
        borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)

        HoverHandler {
          id: rowCardHover
          onHoveredChanged: if (!hovered && window.windowRow && !bodyHover.hovered) rowLeave.restart()
        }
      }

      // Takes the pointer over the hidden slots, so they neither open
      // previews nor take clicks while the row is up. The wheel passes on.
      MouseArea {
        anchors.fill: parent
        enabled: window.windowRow && !window.rowAbove
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
      }

      Repeater {
        model: ScriptModel { values: window.rowWindows.map(function(entry) { return entry.toplevel }) }

        delegate: Item {
          id: rowTile
          required property var modelData
          required property int index
          readonly property var entry: window.rowInfo[modelData.address] || null
          // Where its app sits among the slots (after the app library), and
          // where its window stands in the row.
          readonly property real appPlace: entry ? (entry.appIndex + 1) * window.slotSize : 0
          readonly property real rowPlace: windowRowLayer.start + index * windowRowLayer.step - (window.slotSize - windowRowLayer.step) / 2
          property real place: window.windowRow ? rowPlace : appPlace
          Behavior on place { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
          // Above the dock, it also rises from its app to the card.
          property real lift: window.windowRow && window.rowAbove ? windowRowLayer.tileY : 0
          Behavior on lift { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

          x: window.vertical ? 0 : place
          y: window.vertical ? place : lift
          width: window.slotSize + (window.vertical ? window.gap : 0)
          height: window.slotSize + (window.vertical ? 0 : window.gap)
          scale: windowRowLayer.step / window.slotSize

          readonly property bool active: !!entry && entry.open.toplevel.activated

          MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (rowTile.entry && window.dock) window.dock.bringForward(rowTile.entry.open)
          }

          MarkedButton {
            hovered: tileMouse.containsMouse
            pressed: tileMouse.pressed
            windows: 1
            focusedWindow: rowTile.active ? 0 : -1
          }

          AppIcon {
            x: window.leftInset + window.iconInset
            y: window.topInset + window.iconInset
            width: window.iconSize
            height: window.iconSize
            source: window.dock && rowTile.entry ? window.dock.iconFor(rowTile.entry.item) : ""
            scale: tileMouse.pressed ? 0.88 : 1
            Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
          }
        }
      }
    }
  }

  component Slot: Item {
    id: slot

    // Only the dragged icon is lifted while a drag is on; none of the others
    // pop as it passes over them.
    property bool hovered: mouse.containsMouse && !window.hoverStale && !window.dragging
    property bool pressed: mouse.pressed
    property alias mouse: mouse

    width: window.slotSize + (window.vertical ? window.gap : 0)
    height: window.slotSize + (window.vertical ? 0 : window.gap)

    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    }
  }

  // geovane: a button as on the Windows 11 taskbar: nothing at rest, a faint
  // rounded tile behind an open app, a stronger one under the pointer or behind
  // the focused app, and on the screen edge side a pill for each open window, up
  // to three: short and gray, or long and in the theme's accent for the focused
  // window. The original style has only the marks, as round dots.
  component MarkedButton: Item {
    id: tile

    property bool hovered: false
    property bool pressed: false
    property int windows: 0
    // Which window is focused, or -1.
    property int focusedWindow: -1
    readonly property bool focused: focusedWindow >= 0
    readonly property int pills: Math.max(1, Math.min(3, windows))
    readonly property int margin: Math.max(1, Math.round(window.iconInset / 6))
    readonly property int pillDepth: Math.max(2, Math.round(window.slotSize * (window.win11 ? 0.055 : 0.08)))
    property real light: pressed ? 0.12 : focused && hovered ? 0.35 : focused ? 0.3 : hovered ? 0.21 : windows > 0 ? 0.15 : 0

    visible: window.style !== "win7"
    x: window.leftInset + margin
    y: window.topInset + margin
    width: window.slotSize - margin * 2
    height: window.slotSize - margin * 2

    Behavior on light { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    Rectangle {
      visible: window.win11
      anchors.fill: parent
      radius: Math.round(window.slotSize * 0.1)
      color: Util.alpha(Commons.Color.bar.text, tile.light)
      border.width: 1
      border.color: Util.alpha(Commons.Color.bar.text, tile.light * 0.6)
    }

    Grid {
      readonly property int inset: 1

      columns: window.vertical ? 1 : tile.pills
      spacing: tile.pillDepth
      x: window.position === "left" ? inset
        : window.position === "right" ? tile.width - width - inset
        : Math.round((tile.width - width) / 2)
      y: window.position === "top" ? inset
        : window.position === "bottom" ? tile.height - height - inset
        : Math.round((tile.height - height) / 2)
      opacity: tile.windows > 0 ? 1 : 0

      Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

      Repeater {
        model: tile.pills

        delegate: Rectangle {
          required property int index
          // A focused window past the third lights the last pill.
          readonly property bool lit: tile.focused && index === Math.min(tile.focusedWindow, tile.pills - 1)
          property real length: window.win11 ? Math.round(window.slotSize * (lit ? 0.3 : 0.11)) : tile.pillDepth

          width: window.vertical ? tile.pillDepth : length
          height: window.vertical ? length : tile.pillDepth
          radius: tile.pillDepth / 2
          color: lit ? Commons.Color.accent : Util.alpha(Commons.Color.bar.text, 0.6)

          Behavior on length { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
          Behavior on color { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
        }
      }
    }
  }

  component AppsSlot: Slot {
    id: appsSlot

    property real displayedShift: window.insertIndex >= 0 ? -window.slotSize / 2 : 0
    property point pressPoint
    property bool dragged: false

    mouse.cursorShape: window.movingDock ? Qt.ClosedHandCursor : Qt.PointingHandCursor

    // Where the pointer is on the screen, which the dock's edge is chosen by.
    function screenPoint(event) {
      var at = window.origin()
      var point = appsSlot.mapToItem(window.contentItem, event.x, event.y)
      return Qt.point(at.x + point.x, at.y + point.y)
    }

    // Only the left button drags; another pressed meanwhile is no part of it.
    // A drag dropped away from the button is followed by no click to clear
    // its mark, so any press outside a drag starts clean.
    mouse.onPressed: function(event) {
      if (!window.movingDock) appsSlot.dragged = false
      if (event.button === Qt.LeftButton) appsSlot.pressPoint = Qt.point(event.x, event.y)
    }

    // Past a short way from where it was pressed, the press is a move of the
    // whole dock rather than a click. From then on the dock dims and an
    // outline shows the edge it would land on.
    mouse.onPositionChanged: function(event) {
      // geovane: a dock joined to the bar stays with it.
      if (window.joined || !(appsSlot.mouse.pressedButtons & Qt.LeftButton)) return
      if (!window.movingDock) {
        if (Math.hypot(event.x - appsSlot.pressPoint.x, event.y - appsSlot.pressPoint.y) < Style.space(6)) return
        window.closeMenu()
        appsSlot.dragged = true
        window.movingDock = true
      }
      window.trackMove(appsSlot.screenPoint(event))
    }

    mouse.onReleased: function(event) {
      if (!window.movingDock || event.button !== Qt.LeftButton) return
      window.trackMove(appsSlot.screenPoint(event))
      var edge = window.dock ? window.dock.moveEdge : ""
      window.endMove()
      if (edge && edge !== window.position) window.moveTo(edge)
      else if (window.autohide) hideTimer.restart()
    }

    mouse.onCanceled: {
      window.endMove()
      if (window.autohide) hideTimer.restart()
    }

    Behavior on displayedShift {
      enabled: window.animateShifts
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    transform: Translate {
      x: window.vertical ? 0 : appsSlot.displayedShift
      y: window.vertical ? appsSlot.displayedShift : 0
    }

    mouse.onClicked: function(event) {
      // A drag ends in a release over the button, which is not a click on it.
      if (appsSlot.dragged) {
        appsSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openSettingsMenu(appsSlot)
        return
      }
      window.closeMenu()
      if (window.dock) window.dock.openApps()
    }

    MarkedButton {
      hovered: appsSlot.hovered
      pressed: appsSlot.pressed
    }

    // A grid of app squares reads as "all apps" in any icon theme. Drawn
    // rather than taken from a font, so its edges stay crisp on the
    // transparent dock and it fills its slot like the app icons beside it.
    Item {
      x: window.leftInset + window.iconInset
      y: window.topInset + window.iconInset
      width: window.iconSize
      height: window.iconSize
      // geovane: Windows 11 icons don't pop; they shrink a little when pressed.
      scale: window.win11 ? (appsSlot.pressed ? 0.88 : 1) : appsSlot.hovered ? 1.15 : 1
      transformOrigin: window.win11 ? Item.Center : window.popOrigin

      Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Grid {
        // Snapped to device pixels, so a scaled display can use its half steps.
        readonly property real square: Math.round(window.iconSize * 0.185 * Screen.devicePixelRatio) / Screen.devicePixelRatio
        // A theme change fades it with the bar's palette.
        property color tint: Commons.Color.bar.text

        Behavior on tint { ColorAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic } }

        anchors.centerIn: parent
        columns: 3
        spacing: Math.round(window.iconSize * 0.09)

        Repeater {
          model: 9

          delegate: Rectangle {
            width: parent.square
            height: parent.square
            radius: Math.max(1, Math.round(parent.square * 0.2))
            color: parent.tint
          }
        }
      }
    }
  }

  component AppSlot: Slot {
    id: appSlot

    required property int index
    required property string key
    readonly property var modelData: window.dock ? window.dock.itemFor(key) : null
    readonly property bool launching: !!window.dock && window.dock.isLaunching(key)
    readonly property bool lifted: window.dragIndex === index
    // geovane: whether the app has a window open, minimized ones included.
    readonly property bool running: !!modelData && modelData.windows.length > 0
    readonly property bool focused: !!modelData && modelData.windows.some(function(open) { return open.toplevel.activated })
    property point pressPoint
    property bool dragged: false
    property real pulse: 1

    // Slots between where the dragged app was and where it would land step
    // aside to make room; the dragged one follows the pointer.
    readonly property real shift: window.insertIndex >= 0 ? (index >= window.insertIndex ? 1 : -1) * window.slotSize / 2
      : !window.dragging ? 0
      : lifted ? window.dragOffset
      : (window.dragIndex < index && index <= window.dropIndex) ? -window.slotSize
      : (window.dropIndex <= index && index < window.dragIndex) ? window.slotSize
      : 0
    property real displayedShift: shift

    // Only while dragging: once the drop reorders the slots, they are already
    // where they were shown.
    Behavior on displayedShift {
      enabled: window.animateShifts && ((window.dragging && !appSlot.lifted) || window.insertIndex >= 0)
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    z: lifted ? 1 : 0

    // The slot, and the pointer handling in it, stays where it is; only the
    // icon moves. Reading the pointer through a slot that moves with it would
    // feed each move back into the next.
    function bodyPoint(event) {
      return appSlot.mapToItem(body, event.x, event.y)
    }

    // geovane: resting on a running app shows its windows; a press puts them
    // away.
    onHoveredChanged: previews.slotHovered(appSlot, key, hovered)

    mouse.onPressed: function(event) {
      previews.dismiss()
      appSlot.dragged = false
      if (event.button === Qt.LeftButton) appSlot.pressPoint = appSlot.bodyPoint(event)
    }

    mouse.onPositionChanged: function(event) {
      if (!(appSlot.mouse.pressedButtons & Qt.LeftButton)) return
      var point = appSlot.bodyPoint(event)
      var delta = window.vertical ? point.y - appSlot.pressPoint.y : point.x - appSlot.pressPoint.x
      // A press that wanders is a drag in the making, not a click.
      if (Math.hypot(point.x - appSlot.pressPoint.x, point.y - appSlot.pressPoint.y) > Style.space(4)) appSlot.dragged = true
      if (!window.dragging) {
        if (Math.abs(delta) < Style.space(6)) return
        window.closeMenu()
        // The landing slot first: with the dragged slot set and no landing
        // slot yet, every slot before it would count as in between and step
        // aside for a moment.
        window.dropIndex = appSlot.index
        window.dragIndex = appSlot.index
      }
      if (!appSlot.lifted) return
      window.dragOffset = delta
      window.dropIndex = DockModel.dropIndex(appSlot.index, delta, window.slotSize, appRepeater.count)
    }

    mouse.onReleased: function(event) {
      if (!appSlot.lifted) return
      window.dropPoint = appSlot.mapToItem(body, event.x, event.y)
      var from = window.dragIndex
      var to = window.dropIndex
      appSlot.dragged = true
      window.endDrag()
      window.dock.moveItem(from, to)
    }

    mouse.onCanceled: if (appSlot.lifted) window.endDrag()

    mouse.onClicked: function(event) {
      // A drag ends in a release over the app, which is not a click on it.
      if (appSlot.dragged) {
        appSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openMenu(appSlot.modelData, appSlot)
        return
      }
      window.closeMenu()
      if (event.button === Qt.MiddleButton) window.dock.launch(appSlot.modelData)
      else window.dock.activate(appSlot.modelData)
    }

    MarkedButton {
      hovered: appSlot.hovered || appSlot.lifted
      pressed: appSlot.pressed && !appSlot.lifted
      windows: appSlot.modelData ? appSlot.modelData.windows.length : 0
      focusedWindow: appSlot.modelData ? appSlot.modelData.windows.findIndex(function(open) { return open.toplevel.activated }) : -1
      transform: Translate {
        x: window.vertical ? 0 : appSlot.displayedShift
        y: window.vertical ? appSlot.displayedShift : 0
      }
    }

    // geovane: an app with a window open sits on a glass button, as on the
    // Windows 7 taskbar: a light rim, a gloss over its top half, brighter
    // under the pointer and brightest for the focused app. One with several
    // windows shows the edges of more buttons stacked behind it.
    Item {
      id: glass

      readonly property int margin: Math.max(1, Math.round(window.iconInset / 6))
      readonly property int corner: Math.max(2, Math.round(window.slotSize * 0.07))
      readonly property int stacked: appSlot.modelData ? Math.min(2, Math.max(0, appSlot.modelData.windows.length - 1)) : 0
      readonly property int stackStep: Math.max(2, Math.round(window.slotSize * 0.05))
      // How lit the glass is.
      property real light: appSlot.focused ? 1 : appSlot.hovered ? 0.75 : 0.45

      x: window.leftInset + margin
      y: window.topInset + margin
      width: window.slotSize - margin * 2
      height: window.slotSize - margin * 2
      opacity: appSlot.running ? 1 : 0
      visible: opacity > 0 && window.style === "win7"
      transform: Translate {
        x: window.vertical ? 0 : appSlot.displayedShift
        y: window.vertical ? appSlot.displayedShift : 0
      }

      Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
      Behavior on light { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

      // The buttons behind, of which only the right edge shows.
      Repeater {
        model: glass.stacked

        delegate: Item {
          required property int index

          x: glass.width - (glass.stacked - index) * glass.stackStep
          width: glass.stackStep
          height: glass.height
          clip: true

          Rectangle {
            x: parent.width - width
            width: glass.width
            height: parent.height
            radius: glass.corner
            color: Qt.rgba(1, 1, 1, 0.10 * glass.light)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.45 * glass.light)
          }
        }
      }

      Rectangle {
        width: glass.width - glass.stacked * glass.stackStep
        height: glass.height
        radius: glass.corner
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.65 * glass.light)
        // The gloss ends on a hard line halfway down, and the glass lights up
        // again toward the bottom.
        gradient: Gradient {
          GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.42 * glass.light) }
          GradientStop { position: 0.48; color: Qt.rgba(1, 1, 1, 0.20 * glass.light) }
          GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.08 * glass.light) }
          GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.26 * glass.light) }
        }
      }
    }

    // Apps are drawn in full, running or not, and one that is starting pulses.
    AppIcon {
      x: window.leftInset + window.iconInset
      y: window.topInset + window.iconInset
      width: window.iconSize
      height: window.iconSize
      source: window.dock && appSlot.modelData ? window.dock.iconFor(appSlot.modelData) : ""
      opacity: appSlot.launching ? appSlot.pulse : 1
      transform: Translate {
        x: window.vertical ? 0 : appSlot.displayedShift
        y: window.vertical ? appSlot.displayedShift : 0
      }
      scale: appSlot.lifted ? 1.15
        : window.win11 ? (appSlot.pressed ? 0.88 : 1)
        : appSlot.hovered ? 1.15 : 1
      transformOrigin: window.win11 ? Item.Center : window.popOrigin

      Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    }

    // With animations off it holds still rather than spinning through
    // zero-length steps.
    SequentialAnimation {
      running: appSlot.launching && !Style.reduceMotion
      loops: Animation.Infinite
      onRunningChanged: if (!running) appSlot.pulse = 1

      NumberAnimation { target: appSlot; property: "pulse"; from: 1; to: window.pulseOpacity; duration: Style.duration(500); easing.type: Easing.InOutSine }
      NumberAnimation { target: appSlot; property: "pulse"; to: 1; duration: Style.duration(500); easing.type: Easing.InOutSine }
    }
  }

  // A theme switch redraws Omarchy's app icons. The icon on screen stays until
  // its successor has loaded, rather than blanking while it loads, and the new
  // one fades in over it like the bar's palette.
  component AppIcon: Item {
    id: appIcon

    property url source

    function reveal() {
      if (current.status !== Image.Loading && previous.source.toString() !== "") fadeIn.restart()
    }

    onSourceChanged: {
      fadeIn.stop()
      // Set while the current image still holds it, so it comes from the
      // cache. One still loading leaves the icon on screen where it is.
      if (current.status === Image.Ready) previous.source = current.source
      current.opacity = previous.source.toString() !== "" ? 0 : 1
      current.source = appIcon.source
      appIcon.reveal()
    }
    Component.onCompleted: current.source = appIcon.source

    Image {
      id: previous
      anchors.fill: parent
      sourceSize: current.sourceSize
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      mipmap: true
    }

    Image {
      id: current
      anchors.fill: parent
      sourceSize: Qt.size(window.iconSize * 2, window.iconSize * 2)
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      mipmap: true
      onStatusChanged: appIcon.reveal()
    }

    NumberAnimation {
      id: fadeIn
      target: current
      property: "opacity"
      to: 1
      duration: Style.duration(250)
      easing.type: Easing.OutCubic
      onFinished: previous.source = ""
    }
  }

  WindowMemory {
    id: windowMemory
    host: window
  }

  // geovane: thumbnails of the hovered app's windows.
  WindowPreviews {
    id: previews
    host: window
    memory: windowMemory
    onDismissed: if (window.autohide) hideTimer.restart()
  }

  BorderSurface {
    id: menu

    readonly property var item: window.menuItem
    readonly property bool hasEntry: !!item && !!window.dock && !!window.dock.entryFor(item)
    readonly property bool running: !!item && item.windows.length > 0

    visible: window.contentShown && (!!item || window.settingsMenu)
    width: Math.max(Style.space(140), menuColumn.implicitWidth) + padding * 2
    height: menuColumn.implicitHeight + padding * 2
    x: window.popupX(window.menuSlot, menu)
    y: window.popupY(window.menuSlot, menu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Column {
      id: menuColumn
      x: menu.contentLeftInset
      y: menu.contentTopInset
      width: menu.width - menu.contentLeftInset - menu.contentRightInset

      PopupMenuRow {
        id: positionRow
        visible: window.settingsMenu && !window.joined
        text: Commons.I18n.t("dock.position")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "position"
        onHoveredChanged: if (hovered) window.openSubmenu = "position"
        onTriggered: window.openSubmenu = "position"
      }

      PopupMenuRow {
        id: layoutRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.layout")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "layout"
        onHoveredChanged: if (hovered) window.openSubmenu = "layout"
        onTriggered: window.openSubmenu = "layout"
      }

      PopupMenuRow {
        id: visibilityRow
        visible: window.settingsMenu && !window.joined
        text: Commons.I18n.t("dock.visibility")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "visibility"
        onHoveredChanged: if (hovered) window.openSubmenu = "visibility"
        onTriggered: window.openSubmenu = "visibility"
      }

      PopupMenuRow {
        id: backgroundRow
        visible: window.settingsMenu && !window.joined
        text: Commons.I18n.t("dock.background")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "background"
        onHoveredChanged: if (hovered) window.openSubmenu = "background"
        onTriggered: window.openSubmenu = "background"
      }

      // geovane: Size submenu, "size" in shell.json's dock section.
      PopupMenuRow {
        id: sizeRow
        visible: window.settingsMenu && !window.joined
        text: "Size"
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "size"
        onHoveredChanged: if (hovered) window.openSubmenu = "size"
        onTriggered: window.openSubmenu = "size"
      }

      // geovane: Style submenu, "style" in shell.json's dock section.
      PopupMenuRow {
        id: styleRow
        visible: window.settingsMenu
        text: "Style"
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "style"
        onHoveredChanged: if (hovered) window.openSubmenu = "style"
        onTriggered: window.openSubmenu = "style"
      }

      // geovane: Window row submenu, "windowRow" in shell.json's dock section.
      PopupMenuRow {
        id: windowRowRow
        visible: window.settingsMenu
        text: "Window row"
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "windowRow"
        onHoveredChanged: if (hovered) window.openSubmenu = "windowRow"
        onTriggered: window.openSubmenu = "windowRow"
      }

      PopupMenuRow {
        visible: menu.hasEntry && menu.running
        text: Commons.I18n.t("dock.newWindow")
        onTriggered: {
          window.dock.launch(menu.item)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.hasEntry
        text: menu.item && menu.item.pinned ? Commons.I18n.t("dock.removeFromDock") : Commons.I18n.t("dock.keepInDock")
        onTriggered: {
          window.dock.setPinned(menu.item.key, !menu.item.pinned)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.running
        text: Commons.I18n.t("dock.quit")
        onTriggered: {
          window.dock.quit(menu.item)
          window.closeMenu()
        }
      }
    }
  }

  BorderSurface {
    id: submenu

    // Wide enough for its longest choice with its tick, which a translation
    // can make longer than any in English: of the choices showing, or of every
    // submenu's.
    function widestOf(showing) {
      var width = 0
      for (var i = 0; i < submenuColumn.children.length; i++) {
        var choice = submenuColumn.children[i]
        if ((choice.visible || !showing) && choice.contentWidth > width) width = choice.contentWidth
      }
      return width
    }
    readonly property Item row: window.openSubmenu === "position" ? positionRow
      : window.openSubmenu === "layout" ? layoutRow
      : window.openSubmenu === "visibility" ? visibilityRow
      : window.openSubmenu === "background" ? backgroundRow
      : window.openSubmenu === "size" ? sizeRow
      : window.openSubmenu === "style" ? styleRow
      : window.openSubmenu === "windowRow" ? windowRowRow
      : null

    visible: menu.visible && window.settingsMenu && !!row
    width: Math.max(Style.space(140), Math.ceil(widestOf(true))) + padding * 2
    height: submenuColumn.implicitHeight + padding * 2
    x: window.submenuX(submenu)
    y: window.submenuY(row, submenu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Column {
      id: submenuColumn
      x: submenu.contentLeftInset
      y: submenu.contentTopInset
      width: submenu.width - submenu.contentLeftInset - submenu.contentRightInset

      Repeater {
        model: [["top", Commons.I18n.t("dock.positionTop")], ["bottom", Commons.I18n.t("dock.positionBottom")], ["left", Commons.I18n.t("dock.positionLeft")], ["right", Commons.I18n.t("dock.positionRight")]]

        // Each row acts, then closes the menu: the actions read its item.
        delegate: PopupMenuRow {
          required property var modelData

          // The bar's edge is no place for the dock, so it isn't offered.
          visible: window.openSubmenu === "position" && modelData[0] !== window.barEdge
          text: modelData[1]
          checked: window.position === modelData[0]
          onTriggered: {
            if (modelData[0] !== window.position) window.moveTo(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["dwindle", Commons.I18n.t("dock.layoutTiling")], ["floating", Commons.I18n.t("dock.layoutFloating")], ["scrolling", Commons.I18n.t("dock.layoutScrolling")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "layout"
          text: modelData[1]
          // The layout of the workspace being looked at, which picking one
          // switches along with the default.
          checked: !!window.dock && (window.dock.modes[window.workspaceId] || "dwindle") === modelData[0]
          onTriggered: {
            window.setLayout(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["always", Commons.I18n.t("dock.visibilityAlways")], ["first-app", Commons.I18n.t("dock.visibilityFirstApp")], ["hidden", Commons.I18n.t("dock.visibilityHidden")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "visibility"
          text: modelData[1]
          checked: !!window.dock && window.dock.visibility === modelData[0]
          onTriggered: {
            Util.execDetached("omarchy-dock visibility " + modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["auto", Commons.I18n.t("dock.backgroundAuto")], ["glassy", Commons.I18n.t("dock.backgroundGlassy")], ["none", Commons.I18n.t("dock.backgroundClear")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "background"
          text: modelData[1]
          checked: !!window.dock && window.dock.background === modelData[0]
          onTriggered: {
            Util.execDetached("omarchy-dock background " + modelData[0])
            window.closeMenu()
          }
        }
      }

      // geovane: Compact keeps the shelf around the icons; Full width (Full
      // height on a side) runs it along the whole screen edge.
      Repeater {
        model: [["compact", "Compact"], ["full", window.vertical ? "Full height" : "Full width"]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "size"
          text: modelData[1]
          checked: (shelf.fullWidth ? "full" : "compact") === modelData[0]
          onTriggered: {
            window.saveSetting("size", modelData[0])
            window.closeMenu()
          }
        }
      }

      // geovane: how the app buttons are drawn.
      Repeater {
        model: [["original", "Original"], ["win7", "Windows 7"], ["win11", "Windows 11"]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "style"
          text: modelData[1]
          checked: window.style === modelData[0]
          onTriggered: {
            window.saveSetting("style", modelData[0])
            window.closeMenu()
          }
        }
      }

      // geovane: where the window row shows while the wheel switches windows.
      Repeater {
        model: [["above", window.position === "top" ? "Below the dock" : "Above the dock"], ["dock", "In the dock"], ["off", "Off"]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "windowRow"
          text: modelData[1]
          checked: window.rowMode === modelData[0]
          onTriggered: {
            window.saveSetting("windowRow", modelData[0])
            window.closeMenu()
          }
        }
      }
    }
  }
}
