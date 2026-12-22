import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// geovane: live thumbnails of an app's windows, as on the Windows taskbar.
// Resting on a running app opens them, and they follow the pointer to the next
// app at once. A click on one brings its window forward; a middle click or its
// cross closes the window.
BorderSurface {
  id: root

  // The DockWindow this belongs to.
  required property var host
  // Pictures of windows that can't be captured now (WindowMemory.qml).
  required property var memory
  // The app shown, as its key in the dock, and its slot.
  property string key: ""
  property Item slot: null
  property string pendingKey: ""
  property Item pendingSlot: null
  signal dismissed()

  readonly property var item: host.dock && key !== "" ? host.dock.itemFor(key) : null
  readonly property var windows: item ? item.windows : []
  readonly property bool open: !!slot && windows.length > 0 && host.shown && !host.menuOpen && !host.dragging && !host.movingDock && !host.windowRow
  onOpenChanged: if (!open && key !== "") dismiss()

  readonly property int spacing: Style.spacing.xs
  readonly property int tilePadding: Style.spacing.sm
  readonly property int titleHeight: Math.round(Style.font.body * 1.9)
  readonly property int fullHeight: Style.space(180)
  // The depth the dock's window needs for them.
  readonly property int room: fullHeight + titleHeight + (tilePadding + padding + Style.normalBorderWidth) * 2 + host.gap * 2

  // Every thumbnail is as tall as the others and as wide as its window's shape
  // asks, all of them smaller when they would not fit along the screen.
  readonly property var shapes: windows.map(function(open) { return shapeOf(open) })
  readonly property int thumbHeight: {
    var edges = (padding + host.gap) * 2 + Style.normalBorderWidth * 2
    var each = tilePadding * 2 + spacing
    if (host.vertical) {
      var tall = (host.height - edges) / Math.max(1, windows.length) - each - titleHeight
      return Math.max(24, Math.min(fullHeight, Math.floor(tall)))
    }
    var total = shapes.reduce(function(sum, shape) { return sum + shape }, 0)
    return Math.max(24, Math.min(fullHeight, Math.floor((host.width - edges - each * windows.length) / Math.max(0.1, total))))
  }

  function shapeOf(open) {
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      if (toplevels[i].wayland !== open.toplevel) continue
      var ipc = toplevels[i].lastIpcObject
      if (ipc && ipc.size && ipc.size[0] > 0 && ipc.size[1] > 0)
        return Math.max(0.8, Math.min(1.9, ipc.size[0] / ipc.size[1]))
    }
    return 1.6
  }

  function slotHovered(target, targetKey, hovered) {
    if (!hovered) {
      if (pendingSlot === target) {
        openTimer.stop()
        pendingSlot = null
      }
      // The slot left can say so after the next one was entered, whose
      // previews are then the ones showing.
      if (key !== "" && slot === target) closeTimer.restart()
      return
    }
    var app = host.dock ? host.dock.itemFor(targetKey) : null
    if (!app || app.windows.length === 0 || host.menuOpen || host.dragging) return
    closeTimer.stop()
    pendingKey = targetKey
    pendingSlot = target
    if (key !== "") show()
    else openTimer.restart()
  }

  function show() {
    if (!pendingSlot) return
    Hyprland.refreshToplevels()
    slot = pendingSlot
    key = pendingKey
    pendingSlot = null
  }

  // Here rather than in the thumbnail, which goes as the previews close.
  function pick(open) {
    if (open && host.dock) host.dock.bringForward(open)
    dismiss()
  }

  function dismiss() {
    openTimer.stop()
    closeTimer.stop()
    pendingSlot = null
    if (key === "") return
    key = ""
    slot = null
    dismissed()
  }

  Timer { id: openTimer; interval: 400; onTriggered: root.show() }
  // Long enough to cross from the icon to the thumbnails.
  Timer { id: closeTimer; interval: 250; onTriggered: if (!cardHover.hovered && !(root.slot && root.slot.hovered)) root.dismiss() }

  HoverHandler {
    id: cardHover
    onHoveredChanged: {
      if (hovered) closeTimer.stop()
      else if (root.key !== "") closeTimer.restart()
    }
  }

  visible: open
  x: host.popupX(slot, root)
  y: host.popupY(slot, root)
  width: tiles.implicitWidth + contentLeftInset + contentRightInset
  height: tiles.implicitHeight + contentTopInset + contentBottomInset
  radius: Style.cornerRadius
  color: Commons.Color.popups.background
  borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
  padding: Style.spacing.sm

  Grid {
    id: tiles
    x: root.contentLeftInset
    y: root.contentTopInset
    columns: root.host.vertical ? 1 : Math.max(1, root.windows.length)
    spacing: root.spacing

    Repeater {
      // By window, so a thumbnail stays as the dock's list is rebuilt.
      model: ScriptModel { values: root.windows.map(function(open) { return open.toplevel }) }

      delegate: Rectangle {
        id: tile

        required property var modelData
        required property int index
        // Read through a property of its own, which outlives the panel's id as
        // a closed window's thumbnail goes.
        readonly property var panel: root
        readonly property var entry: {
          var list = panel ? panel.windows : []
          for (var i = 0; i < list.length; i++) if (list[i].toplevel === modelData) return list[i]
          return null
        }
        readonly property bool active: !!modelData && modelData.activated
        readonly property real shape: entry && panel ? panel.shapeOf(entry) : 1.6

        width: Math.round(root.thumbHeight * shape) + root.tilePadding * 2
        height: root.thumbHeight + root.titleHeight + root.tilePadding * 2
        radius: Math.max(2, Style.cornerRadius - root.padding)
        color: Util.alpha(Commons.Color.popups.text, tileMouse.containsMouse || closeMouse.containsMouse ? 0.16 : active ? 0.08 : 0)

        Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

        MouseArea {
          id: tileMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.MiddleButton
          onClicked: function(event) {
            if (event.button === Qt.MiddleButton) {
              tile.modelData.close()
              return
            }
            root.pick(tile.entry)
          }
        }

        Text {
          x: root.tilePadding
          y: root.tilePadding
          width: parent.width - root.tilePadding * 2 - closeButton.width
          height: root.titleHeight
          verticalAlignment: Text.AlignVCenter
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: tile.modelData ? tile.modelData.title || tile.modelData.appId : ""
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Rectangle {
          id: closeButton
          width: root.titleHeight
          height: root.titleHeight
          x: parent.width - width - root.tilePadding / 2
          y: root.tilePadding / 2
          radius: tile.radius
          color: closeMouse.containsMouse ? Commons.Color.urgent : "transparent"
          opacity: tileMouse.containsMouse || closeMouse.containsMouse ? 1 : 0

          Text {
            anchors.centerIn: parent
            text: "\u{f0156}"
            color: closeMouse.containsMouse ? Commons.Color.background : Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          MouseArea {
            id: closeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.modelData.close()
          }
        }

        Item {
          x: root.tilePadding
          y: root.tilePadding + root.titleHeight
          width: parent.width - root.tilePadding * 2
          height: root.thumbHeight

          // The window as last seen, until it is captured live, which it can't
          // be while it is off the screen.
          ShaderEffect {
            readonly property var picture: {
              var revision = root.memory.revision
              return root.memory.find(tile.modelData)
            }
            readonly property real ratio: picture ? picture.ratio : 1
            property var source: picture ? picture.source : null

            id: remembered
            anchors.centerIn: parent
            visible: !capture.hasContent && !!picture && picture.ready
            width: Math.min(parent.width, parent.height * ratio)
            height: width / ratio
          }

          // Stands in for a window not seen yet.
          Image {
            anchors.centerIn: parent
            visible: !capture.hasContent && !remembered.visible
            width: root.host.iconSize
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: root.item && root.host.dock ? root.host.dock.iconFor(root.item) : ""
          }

          ScreencopyView {
            id: capture
            anchors.centerIn: parent
            property bool paused: false
            property int retries: 0
            captureSource: root.open && !paused ? tile.modelData : null
            onHasContentChanged: if (hasContent) retries = 0
            live: true
            paintCursor: false
            // Drawn larger and shrunk with mipmaps, or fine text turns to noise.
            constraintSize: Qt.size(parent.width * 4, parent.height * 4)
            scale: 0.25
            layer.enabled: true
            layer.smooth: true
            layer.mipmap: true
            visible: hasContent
          }

          // Hyprland ends a capture as its window moves or resizes, and it
          // doesn't start again by itself. Waits longer after each try.
          Timer {
            interval: capture.paused ? 50 : 400 * Math.pow(2, capture.retries)
            repeat: true
            running: root.open && (capture.paused || (!capture.hasContent && capture.retries < 5))
            onTriggered: {
              if (!capture.paused) capture.retries++
              capture.paused = !capture.paused
            }
          }
        }
      }
    }
  }
}
