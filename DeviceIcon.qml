import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Adaptive Nothing device icon driven by cropped alpha-mask + red-accent PNGs.
// The mask layer is pure white RGB with luminance encoded in alpha, tinted live
// to `root.color` via QtQuick.Effects MultiEffect so it adapts cleanly to dark,
// light, and colored Omarchy themes. Optical bar assets reinforce main strokes
// at small bar sizes (< 24px) while hero assets keep full fine linework.
Item {
  id: root

  property real iconSize: Style.font.icon
  property color color: Commons.Color.foreground
  // "ear" | "headphone"
  property string deviceType: "ear"
  property bool showAccent: true
  property real accentOpacity: 1.0

  readonly property bool isHeadphone: deviceType === "headphone"
  readonly property bool useBarAsset: iconSize < 24
  readonly property string assetPrefix: (isHeadphone ? "icons/headphone" : "icons/ear")
    + (useBarAsset ? "-bar" : "")

  width: iconSize
  height: iconSize
  implicitWidth: iconSize
  implicitHeight: iconSize

  Image {
    id: maskImg
    anchors.fill: parent
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
    asynchronous: false
    source: Qt.resolvedUrl(root.assetPrefix + "-mask.png")

    layer.enabled: true
    layer.smooth: true
    layer.mipmap: true
    layer.effect: MultiEffect {
      colorization: 1.0
      colorizationColor: root.color
    }
  }

  Image {
    id: accentImg
    anchors.fill: parent
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
    asynchronous: false
    visible: root.showAccent
    opacity: root.accentOpacity
    source: Qt.resolvedUrl(root.assetPrefix + "-accent.png")
  }
}
