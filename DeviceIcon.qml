import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// Panel art for the paired device: white line art tinted to the theme, with
// the device's red parts overlaid untinted. Too fine for the bar, which draws
// the matching "device-" glyph in PhosphorIcon.qml. icons/src/ has the sources.
Item {
  id: root

  property real iconSize: Style.font.icon
  property color color: Commons.Color.foreground

  // Key into Model.DEVICE_ART.
  property string kind: "ear"

  width: iconSize
  height: iconSize
  implicitWidth: iconSize
  implicitHeight: iconSize

  Image {
    anchors.fill: parent
    fillMode: Image.PreserveAspectFit
    mipmap: true
    source: Qt.resolvedUrl("icons/" + root.kind + "-mask.png")

    layer.enabled: true
    layer.effect: MultiEffect {
      colorization: 1.0
      colorizationColor: root.color
    }
  }

  Image {
    anchors.fill: parent
    fillMode: Image.PreserveAspectFit
    mipmap: true
    visible: Model.deviceArt(root.kind).accent
    source: visible ? Qt.resolvedUrl("icons/" + root.kind + "-accent.png") : ""
  }
}
