import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons

Item {
  id: root

  property real pct: 0
  property string iconKind: "cpu"
  property string fontFamily: Style.font.family
  property color activeColor: Commons.Color.foreground
  property color trackColor: Qt.rgba(activeColor.r, activeColor.g, activeColor.b, 0.22)
  property color textColor: activeColor
  property real ringSize: Style.bar.iconCanvas
  property real fontSize: Style.font.body
  property bool vertical: false
  property bool dimmed: false
  property bool unavailable: false
  property bool hideLabel: false

  readonly property real clampedPct: unavailable ? 0 : Math.max(0, Math.min(100, isNaN(pct) ? 0 : pct))
  property real shownValue: clampedPct / 100
  Behavior on shownValue {
    NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic }
  }
  property color shownActiveColor: root.activeColor
  Behavior on shownActiveColor {
    ColorAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic }
  }

  readonly property real strokeWidth: Math.max(1.5, Math.min(2.0, ringSize * 0.11))
  readonly property real arcRadius: Math.max(2, (ringSize - strokeWidth) / 2)
  readonly property real gapDeg: ((1.2 + strokeWidth) / Math.max(1, arcRadius)) * (180 / Math.PI)
  readonly property real iconSize: Math.max(8, Math.round(ringSize * 0.6))
  readonly property real iconGap: hideLabel ? 0 : Style.space(4)
  readonly property real reservedLabelWidth: hideLabel ? 0 : Math.ceil(twoDigitMetrics.advanceWidth)
  readonly property real labelSlotWidth: hideLabel ? 0 : Math.max(reservedLabelWidth, Math.ceil(pctLabel.implicitWidth))
  readonly property bool hasFill: !unavailable && shownValue > 0.005
  readonly property bool isFull: !unavailable && shownValue >= 0.995
  readonly property real activeSweep: !hasFill ? 0 : (isFull ? 360 : Math.max(2, shownValue * 360))
  readonly property real remainingSweep: !hasFill ? 360 : (isFull ? 0 : Math.max(0, 360 - activeSweep - gapDeg * 2))

  // Uniform 24x24 outline icons with open geometry so strokes stay crisp at 9-10px.
  readonly property string iconSvgPath: {
    if (iconKind === "monitor") {
      return "M 3 12 H 7 L 10 5 L 14 19 L 17 12 H 21"
    }
    if (iconKind === "ram") {
      return "M 3.5 7 A 1.2 1.2 0 0 1 4.7 5.8 H 19.3 A 1.2 1.2 0 0 1 20.5 7 V 13.5 A 1.2 1.2 0 0 1 19.3 14.7 H 4.7 A 1.2 1.2 0 0 1 3.5 13.5 Z M 7.5 14.7 V 18.5 M 12 14.7 V 18.5 M 16.5 14.7 V 18.5"
    }
    if (iconKind === "gpu" || iconKind.indexOf("gpu_") === 0) {
      return "M 2 6 H 4.2 V 18.5 M 4.2 7 H 19.3 A 1.2 1.2 0 0 1 20.5 8.2 V 15.3 A 1.2 1.2 0 0 1 19.3 16.5 H 4.2 M 12.2 9 A 2.75 2.75 0 1 1 12.19 9 Z"
    }
    if (iconKind === "swap") {
      return "M 5 8.5 H 19 M 15.5 5 L 19 8.5 L 15.5 12 M 19 15.5 H 5 M 8.5 12 L 5 15.5 L 8.5 19"
    }
    if (iconKind === "disk") {
      return "M 4 5.5 A 1.2 1.2 0 0 1 5.2 4.3 H 18.8 A 1.2 1.2 0 0 1 20 5.5 V 18.5 A 1.2 1.2 0 0 1 18.8 19.7 H 5.2 A 1.2 1.2 0 0 1 4 18.5 Z M 4 14.5 H 20 M 16 17.1 H 17.2"
    }
    if (iconKind === "battery") {
      return "M 3.5 7.5 A 1.2 1.2 0 0 1 4.7 6.3 H 17.8 A 1.2 1.2 0 0 1 19 7.5 V 16.5 A 1.2 1.2 0 0 1 17.8 17.7 H 4.7 A 1.2 1.2 0 0 1 3.5 16.5 Z M 20.8 10 V 14 M 7.5 12 H 15"
    }
    if (iconKind === "temp") {
      return "M 10 4.5 A 2 2 0 0 1 14 4.5 V 13.3 A 3.6 3.6 0 1 1 10 13.3 Z M 12 9.5 V 15.5"
    }
    if (iconKind === "fan") {
      return "M 12 10.5 A 1.5 1.5 0 1 1 11.99 10.5 Z M 12 10.5 C 12 6.2 15.5 4.2 16.8 6.5 C 17.8 8.2 15 10.5 13.5 11 M 13.3 12.8 C 17 15 17 19 14.4 19 C 12.5 19 12 15.5 12 13.5 M 10.7 12.8 C 7 15 5 11.5 7 9.5 C 8.4 8.2 10.6 10.5 10.7 11.2"
    }
    // cpu
    return "M 5.8 5.8 H 18.2 V 18.2 H 5.8 Z M 10.8 10.8 H 13.2 V 13.2 H 10.8 Z M 9 3 V 5.8 M 15 3 V 5.8 M 9 18.2 V 21 M 15 18.2 V 21 M 3 9 H 5.8 M 3 15 H 5.8 M 18.2 9 H 21 M 18.2 15 H 21"
  }

  implicitWidth: vertical ? Math.max(ringSize, labelSlotWidth) : ringSize + iconGap + labelSlotWidth
  implicitHeight: vertical ? ringSize + Style.space(2) + pctLabel.implicitHeight : Math.max(ringSize, pctLabel.implicitHeight)
  opacity: dimmed ? 0.55 : 1.0

  Behavior on opacity {
    NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
  }

  Item {
    id: ringBox
    width: root.ringSize
    height: root.ringSize
    x: root.vertical ? (root.width - width) / 2 : 0
    y: root.vertical ? 0 : (root.height - height) / 2

    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer

      ShapePath {
        fillColor: "transparent"
        strokeColor: root.remainingSweep > 1 ? root.trackColor : "transparent"
        strokeWidth: root.remainingSweep > 1 ? root.strokeWidth : 0
        capStyle: ShapePath.RoundCap

        PathAngleArc {
          centerX: root.ringSize / 2
          centerY: root.ringSize / 2
          radiusX: root.arcRadius
          radiusY: root.arcRadius
          startAngle: root.hasFill ? (-90 + root.activeSweep + root.gapDeg) : -90
          sweepAngle: root.remainingSweep
        }
      }

      ShapePath {
        fillColor: "transparent"
        strokeColor: root.hasFill ? root.shownActiveColor : "transparent"
        strokeWidth: root.hasFill ? root.strokeWidth : 0
        capStyle: ShapePath.RoundCap

        PathAngleArc {
          centerX: root.ringSize / 2
          centerY: root.ringSize / 2
          radiusX: root.arcRadius
          radiusY: root.arcRadius
          startAngle: -90
          sweepAngle: root.activeSweep
        }
      }
    }

    Item {
      width: root.iconSize
      height: root.iconSize
      anchors.centerIn: parent

      Shape {
        width: 24
        height: 24
        preferredRendererType: Shape.CurveRenderer
        transform: Scale {
          xScale: root.iconSize / 24
          yScale: root.iconSize / 24
        }

        ShapePath {
          fillColor: "transparent"
          strokeColor: root.textColor
          strokeWidth: 2.1
          capStyle: ShapePath.RoundCap
          joinStyle: ShapePath.RoundJoin

          PathSvg {
            path: root.iconSvgPath
          }
        }
      }
    }
  }

  TextMetrics {
    id: figureMetrics
    font.family: pctLabel.font.family
    font.pixelSize: pctLabel.font.pixelSize * 100
    font.weight: pctLabel.font.weight
    text: "0"
  }

  TextMetrics {
    id: twoDigitMetrics
    font.family: pctLabel.font.family
    font.pixelSize: pctLabel.font.pixelSize
    font.weight: pctLabel.font.weight
    font.features: pctLabel.font.features
    text: "00"
  }

  Text {
    id: pctLabel
    visible: !root.hideLabel
    width: root.labelSlotWidth
    textFormat: Text.PlainText
    text: root.unavailable ? "--" : String(Math.round(root.clampedPct))
    color: root.textColor
    font.family: root.fontFamily
    font.pixelSize: root.fontSize
    font.weight: Font.Medium
    font.features: ({ "tnum": 1 })
    horizontalAlignment: Text.AlignHCenter
    renderType: Text.NativeRendering
    x: root.vertical ? (root.width - width) / 2 : ringBox.width + root.iconGap
    // Align the digit ink midpoint to the ring's geometric vertical center.
    y: root.vertical
      ? ringBox.height + Style.space(2)
      : root.height / 2 - (baselineOffset + (figureMetrics.tightBoundingRect.y + figureMetrics.tightBoundingRect.height / 2) / 100)
  }
}
