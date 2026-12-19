import QtQuick
import Quickshell
import qs.Ui

// geovane: keeps the dock's place in a bar on the same edge. It draws nothing:
// it is as wide as the dock, so the bar lays its widgets out beside the dock
// rather than under it, and the dock follows it wherever the bar puts it.
BarWidget {
  id: root

  readonly property var dockService: bar && bar.shell ? bar.shell.serviceFor("geovane.dock") : null
  readonly property string screenName: {
    var window = root.QsWindow.window
    return window && window.screen ? window.screen.name : ""
  }
  // The dock's width, set by the dock on this screen.
  property real reserved: 0
  // Its middle along the bar's window. Adding up the positions, unlike
  // mapToItem, follows every item above it as it moves.
  readonly property real center: {
    var at = width / 2
    for (var item = root; item; item = item.parent) at += item.x
    return at
  }

  implicitWidth: vertical ? barSize : Math.max(1, reserved)
  implicitHeight: vertical ? 1 : barSize

  property var registeredWith: null
  function register() {
    if (registeredWith === dockService) return
    if (registeredWith) registeredWith.removeSpace(root)
    registeredWith = dockService
    if (registeredWith) registeredWith.addSpace(root)
  }
  onDockServiceChanged: register()
  Component.onCompleted: register()
  Component.onDestruction: if (registeredWith) registeredWith.removeSpace(root)

  // The service may load after the bar does.
  Timer {
    interval: 250
    repeat: true
    running: !root.registeredWith
    onTriggered: {
      var service = root.bar && root.bar.shell ? root.bar.shell.serviceFor("geovane.dock") : null
      if (!service) return
      root.registeredWith = service
      service.addSpace(root)
    }
  }
}
