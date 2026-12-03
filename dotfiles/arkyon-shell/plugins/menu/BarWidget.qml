import QtQuick
import qs.Ui

BarWidget {
  id: root
  moduleName: "arkyon.menu"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰣇"
    onPressed: function(button) {
      if (!root.bar) return
      if (button === Qt.RightButton) root.bar.run("xdg-terminal-exec")
      else root.bar.run("arkyon-shell shell toggle arkyon.menu '{\"menu\":\"root\"}'")
    }
  }
}
