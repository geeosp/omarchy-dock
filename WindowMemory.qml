import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// geovane: a small picture of every window as it was last seen. Hyprland only
// captures a window that touches its screen, so one scrolled off it has no live
// preview, and the previews show this instead.
//
// A picture is taken once a window has had the focus for a moment, when its
// title changes while it has it, and as it loses it, while it is still sliding
// away. The first is asked for at once, and Hyprland answers when the window
// comes on screen. The full-size capture is let go as soon as it is shrunk.
Item {
  id: root

  required property var host
  // Moves on as pictures come and go, for bindings that look one up.
  property int revision: 0

  function find(toplevel) {
    for (var i = 0; i < pictures.count; i++) {
      var picture = pictures.itemAt(i)
      if (picture && picture.modelData === toplevel) return picture
    }
    return null
  }

  // Off the surface rather than hidden: what is hidden isn't drawn, and what
  // isn't drawn can't be kept.
  x: -20000
  width: 1
  height: 1

  Repeater {
    id: pictures
    model: ScriptModel {
      values: Hyprland.toplevels.values.map(function(open) { return open.wayland }).filter(function(open) { return !!open })
    }
    onItemAdded: root.revision++
    onItemRemoved: root.revision++

    delegate: Item {
      id: picture

      required property var modelData
      readonly property alias source: kept
      property bool ready: false
      property real ratio: 1.6
      property bool taking: true
      property bool restarting: false

      readonly property bool activated: !!modelData && modelData.activated
      readonly property string title: modelData ? modelData.title : ""

      function take() {
        settle.stop()
        giveUp.stop()
        taking = true
        if (ready) giveUp.restart()
      }

      onActivatedChanged: {
        if (activated) settle.restart()
        else take()
      }
      onTitleChanged: if (activated) settle.restart()

      // Long enough for a window to finish sliding in and drawing.
      Timer { id: settle; interval: 900; onTriggered: picture.take() }
      // Already off the screen: the picture there is stays.
      Timer { id: giveUp; interval: 1500; onTriggered: picture.taking = false }
      // A capture Hyprland ended before the first picture is asked for again.
      Timer {
        interval: picture.restarting ? 100 : 20000
        repeat: true
        running: picture.taking && !picture.ready && !capture.hasContent
        onTriggered: picture.restarting = !picture.restarting
      }
      // Lets the new frame be drawn before it is kept.
      Timer { id: keep; interval: 60; onTriggered: kept.scheduleUpdate() }

      ScreencopyView {
        id: capture
        height: 420
        width: Math.round(height * picture.ratio)
        captureSource: picture.taking && !picture.restarting ? picture.modelData : null
        live: false
        paintCursor: false
        onHasContentChanged: {
          if (!hasContent || !picture.taking) return
          if (sourceSize.width > 0 && sourceSize.height > 0) picture.ratio = sourceSize.width / sourceSize.height
          keep.restart()
        }
      }

      ShaderEffectSource {
        id: kept
        width: capture.width
        height: capture.height
        sourceItem: capture
        hideSource: true
        live: false
        mipmap: true
        smooth: true
        textureSize: Qt.size(capture.width * 2, capture.height * 2)
        onScheduledUpdateCompleted: {
          if (!capture.hasContent) return
          giveUp.stop()
          picture.ready = true
          picture.taking = false
        }
      }

      // Unmapping the dock lets go of everything drawn.
      Connections {
        target: root.host
        function onVisibleChanged() {
          if (root.host.visible) return
          picture.ready = false
          picture.taking = true
        }
      }
    }
  }
}
