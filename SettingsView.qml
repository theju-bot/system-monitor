import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  required property var host
  required property var strings
  required property color textColor
  required property color dimColor
  required property color cardBg
  required property color cardBorder
  required property color accentColor
  required property color cyanColor
  required property color greenColor
  required property color orangeColor
  required property color hotColor
  required property string fontFamily

  implicitWidth: parent ? parent.width : Style.space(500)
  implicitHeight: Style.space(420)

  property string testingId: ""
  property string pendingTestId: ""

  readonly property var itemMeta: ({
    "ram":          { "labelKey": "metric.ram",   "hintKey": "mon.ramHint" },
    "cpu":          { "labelKey": "metric.cpu",   "hintKey": "mon.cpuHint" },
    "gpu":          { "labelKey": "gpu.auto",     "hintKey": "gpu.autoHint" },
    "gpu_nvidia":   { "labelKey": "gpu.nvidia",   "hintKey": "gpu.nvidiaHint" },
    "gpu_amd_dgpu": { "labelKey": "gpu.amdDgpu",  "hintKey": "gpu.amdDgpuHint" },
    "gpu_amd_igpu": { "labelKey": "gpu.amdIgpu",  "hintKey": "gpu.amdIgpuHint" },
    "gpu_intel":    { "labelKey": "gpu.intel",    "hintKey": "gpu.intelHint" },
    "swap":         { "labelKey": "metric.swap",  "hintKey": "mon.swapHint" },
    "disk":         { "labelKey": "metric.disk",  "hintKey": "mon.diskHint" },
    "battery":      { "labelKey": "metric.battery", "hintKey": "mon.batteryHint" },
    "temp":         { "labelKey": "metric.temp",  "hintKey": "mon.tempHint" },
    "fan":          { "labelKey": "metric.fan",   "hintKey": "mon.fanHint" }
  })

  function metricLabel(id) {
    var m = itemMeta[id]
    return m ? strings.t(m.labelKey) : id
  }

  function metricHint(id) {
    var m = itemMeta[id]
    return m ? strings.t(m.hintKey) : ""
  }

  function itemSvg(id) {
    if (id === "ram") return "M 3.5 7 A 1.2 1.2 0 0 1 4.7 5.8 H 19.3 A 1.2 1.2 0 0 1 20.5 7 V 13.5 A 1.2 1.2 0 0 1 19.3 14.7 H 4.7 A 1.2 1.2 0 0 1 3.5 13.5 Z M 7.5 14.7 V 18.5 M 12 14.7 V 18.5 M 16.5 14.7 V 18.5"
    if (id === "gpu" || id.indexOf("gpu_") === 0) return "M 2 6 H 4.2 V 18.5 M 4.2 7 H 19.3 A 1.2 1.2 0 0 1 20.5 8.2 V 15.3 A 1.2 1.2 0 0 1 19.3 16.5 H 4.2 M 12.2 9 A 2.75 2.75 0 1 1 12.19 9 Z"
    if (id === "swap") return "M 5 8.5 H 19 M 15.5 5 L 19 8.5 L 15.5 12 M 19 15.5 H 5 M 8.5 12 L 5 15.5 L 8.5 19"
    if (id === "disk") return "M 4 5.5 A 1.2 1.2 0 0 1 5.2 4.3 H 18.8 A 1.2 1.2 0 0 1 20 5.5 V 18.5 A 1.2 1.2 0 0 1 18.8 19.7 H 5.2 A 1.2 1.2 0 0 1 4 18.5 Z M 4 14.5 H 20 M 16 17.1 H 17.2"
    if (id === "battery") return "M 3.5 7.5 A 1.2 1.2 0 0 1 4.7 6.3 H 17.8 A 1.2 1.2 0 0 1 19 7.5 V 16.5 A 1.2 1.2 0 0 1 17.8 17.7 H 4.7 A 1.2 1.2 0 0 1 3.5 16.5 Z M 20.8 10 V 14 M 7.5 12 H 15"
    if (id === "temp") return "M 10 4.5 A 2 2 0 0 1 14 4.5 V 13.3 A 3.6 3.6 0 1 1 10 13.3 Z M 12 9.5 V 15.5"
    if (id === "fan") return "M 12 10.5 A 1.5 1.5 0 1 1 11.99 10.5 Z M 12 10.5 C 12 6.2 15.5 4.2 16.8 6.5 C 17.8 8.2 15 10.5 13.5 11 M 13.3 12.8 C 17 15 17 19 14.4 19 C 12.5 19 12 15.5 12 13.5 M 10.7 12.8 C 7 15 5 11.5 7 9.5 C 8.4 8.2 10.6 10.5 10.7 11.2"
    return "M 5.8 5.8 H 18.2 V 18.2 H 5.8 Z M 10.8 10.8 H 13.2 V 13.2 H 10.8 Z M 9 3 V 5.8 M 15 3 V 5.8 M 9 18.2 V 21 M 15 18.2 V 21 M 3 9 H 5.8 M 3 15 H 5.8 M 18.2 9 H 21 M 18.2 15 H 21"
  }

  function capabilityStatusFor(id) {
    if (!root.host || !root.host.capabilityStatus) return ""
    var v = root.host.capabilityStatus[id]
    return v !== undefined ? String(v) : ""
  }

  function badgeLabel(st) {
    if (st === "ok") return strings.t("cap.ok")
    if (st === "suspended") return strings.t("cap.suspended")
    if (st === "missing_dep") return strings.t("cap.missingDep")
    if (st === "disabled") return strings.t("cap.disabled")
    if (st === "unavailable" || st === "unsupported" || st === "error") return strings.t("cap.unavailable")
    return ""
  }

  function badgeColor(st) {
    if (st === "ok") return root.greenColor
    if (st === "suspended" || st === "missing_dep" || st === "disabled") return root.orangeColor
    return root.hotColor
  }

  function runTest(id) {
    if (!root.host || root.testingId !== "") return
    root.pendingTestId = id
    root.testingId = id
    testProc.running = false
    Qt.callLater(function() {
      testProc.command = ["python3", "-u", root.host.pluginDir + "/bin/sysmon.py", "--test", root.pendingTestId]
      testProc.running = true
    })
  }

  Process {
    id: testProc
    running: false
    stdout: SplitParser {
      onRead: function(line) {
        var trimmed = String(line || "").trim()
        if (!trimmed) return
        try {
          var parsed = JSON.parse(trimmed)
          if (root.host) root.host.recordTestResult(parsed)
          root.testingId = ""
        } catch (e) {}
      }
    }
    onRunningChanged: {
      if (!running) root.testingId = ""
    }
  }

  BorderSurface {
    anchors.fill: parent
    color: root.cardBg
    radius: Style.cornerRadius
    borderSpec: Border.flat(root.cardBorder, Math.max(1, Style.space(1)))

    Column {
      anchors.fill: parent
      anchors.margins: Style.space(10)
      spacing: Style.space(8)

      // ---------- Settings Toolbar ----------
      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        Column {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.space(1)

          Text {
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: strings.t("settings.monitorsTitle")
            color: root.textColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            font.bold: true
          }

          Text {
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: strings.t("settings.monitorsHint")
            color: root.dimColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        BorderSurface {
          implicitWidth: probeLabel.implicitWidth + Style.space(14)
          implicitHeight: Style.space(24)
          radius: Style.cornerRadius
          color: probeMouse.containsMouse ? Util.alpha(root.textColor, 0.10) : root.cardBg
          borderSpec: Border.flat(root.cardBorder, Math.max(1, Style.space(1)))

          Text {
            id: probeLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: (root.host && root.host.probeRunning) ? strings.t("settings.probing") : strings.t("settings.reprobe")
            color: root.cyanColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.weight: Font.Medium
          }

          MouseArea {
            id: probeMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !(root.host && root.host.probeRunning)
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (root.host) root.host.probeCapabilities()
          }
        }

        BorderSurface {
          implicitWidth: resetLabel.implicitWidth + Style.space(14)
          implicitHeight: Style.space(24)
          radius: Style.cornerRadius
          color: resetMouse.containsMouse ? Util.alpha(root.textColor, 0.10) : root.cardBg
          borderSpec: Border.flat(root.cardBorder, Math.max(1, Style.space(1)))

          Text {
            id: resetLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("settings.reset")
            color: root.dimColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.weight: Font.Medium
          }

          MouseArea {
            id: resetMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (root.host) root.host.resetSettings()
          }
        }
      }

      // ---------- Scrollable Unified Monitors List ----------
      Flickable {
        id: flick
        width: parent.width
        height: parent.height - Style.space(42)
        clip: true
        contentWidth: width
        contentHeight: innerCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: innerCol
          width: flick.width
          spacing: Style.space(6)

          Repeater {
            model: root.host ? root.host.barItemsConfig.length : 0

            BorderSurface {
              id: monRow
              required property int index
              readonly property var itemObj: (root.host && root.host.barItemsConfig[index]) ? root.host.barItemsConfig[index] : ({ "id": "ram", "showInBar": false, "showInTabs": false })
              readonly property string itemId: String(itemObj.id || "ram")
              readonly property bool inBar: Boolean(itemObj.showInBar)
              readonly property bool inTabs: Boolean(itemObj.showInTabs)
              readonly property string capSt: root.capabilityStatusFor(itemId)
              readonly property var tRes: (root.host && root.host.testResults) ? (root.host.testResults[itemId] || null) : null
              readonly property bool isTesting: root.testingId === itemId
              readonly property bool isFirst: index === 0
              readonly property bool isLast: root.host ? index >= (root.host.barItemsConfig.length - 1) : true
              readonly property bool anyEnabled: inBar || inTabs

              width: innerCol.width
              implicitHeight: rowCol.implicitHeight + Style.space(12)
              radius: Style.cornerRadius
              color: anyEnabled ? Util.alpha(root.accentColor, 0.07) : Util.alpha(root.textColor, 0.02)
              borderSpec: Border.flat(anyEnabled ? Util.alpha(root.accentColor, 0.28) : Util.alpha(root.textColor, 0.08), Math.max(1, Style.space(1)))

              Column {
                id: rowCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(8)
                spacing: Style.space(5)

                RowLayout {
                  width: parent.width
                  spacing: Style.space(6)

                  // Icon
                  Item {
                    width: Style.space(14)
                    height: Style.space(14)

                    Shape {
                      width: 24
                      height: 24
                      preferredRendererType: Shape.CurveRenderer
                      transform: Scale {
                        xScale: Style.space(14) / 24
                        yScale: Style.space(14) / 24
                      }

                      ShapePath {
                        fillColor: "transparent"
                        strokeColor: monRow.anyEnabled ? root.cyanColor : root.dimColor
                        strokeWidth: 2.0
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin

                        PathSvg { path: root.itemSvg(monRow.itemId) }
                      }
                    }
                  }

                  // Name + status + hint
                  Column {
                    Layout.fillWidth: true
                    spacing: Style.space(1)

                    RowLayout {
                      spacing: Style.space(5)

                      Text {
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: root.metricLabel(monRow.itemId)
                        color: monRow.anyEnabled ? root.textColor : root.dimColor
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.bodySmall
                        font.weight: monRow.anyEnabled ? Font.Bold : Font.Medium
                      }

                      BorderSurface {
                        visible: monRow.capSt !== ""
                        implicitWidth: capLabel.implicitWidth + Style.space(8)
                        implicitHeight: Style.space(16)
                        radius: Style.space(8)
                        color: Util.alpha(root.badgeColor(monRow.capSt), 0.14)
                        borderSpec: Border.flat(Util.alpha(root.badgeColor(monRow.capSt), 0.30), 1)

                        Text {
                          id: capLabel
                          anchors.centerIn: parent
                          textFormat: Text.PlainText
                          text: root.badgeLabel(monRow.capSt)
                          color: root.badgeColor(monRow.capSt)
                          font.family: root.fontFamily
                          font.pixelSize: Math.max(9, Style.font.caption - 1)
                          font.weight: Font.Medium
                        }
                      }
                    }

                    Text {
                      width: parent.width
                      elide: Text.ElideRight
                      textFormat: Text.PlainText
                      text: root.metricHint(monRow.itemId)
                      color: root.dimColor
                      font.family: root.fontFamily
                      font.pixelSize: Math.max(9, Style.font.caption - 1)
                    }
                  }

                  // Reorder arrows
                  BorderSurface {
                    implicitWidth: Style.space(22)
                    implicitHeight: Style.space(22)
                    radius: Style.cornerRadius
                    opacity: monRow.isFirst ? 0.28 : 1.0
                    color: upMouse.containsMouse && !monRow.isFirst ? Util.alpha(root.textColor, 0.12) : "transparent"
                    borderSpec: Border.flat(Util.alpha(root.textColor, 0.10), 1)

                    Text {
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: "↑"
                      color: root.textColor
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }

                    MouseArea {
                      id: upMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      enabled: !monRow.isFirst
                      cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                      onClicked: if (root.host) root.host.moveItem(monRow.itemId, -1)
                    }
                  }

                  BorderSurface {
                    implicitWidth: Style.space(22)
                    implicitHeight: Style.space(22)
                    radius: Style.cornerRadius
                    opacity: monRow.isLast ? 0.28 : 1.0
                    color: downMouse.containsMouse && !monRow.isLast ? Util.alpha(root.textColor, 0.12) : "transparent"
                    borderSpec: Border.flat(Util.alpha(root.textColor, 0.10), 1)

                    Text {
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: "↓"
                      color: root.textColor
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }

                    MouseArea {
                      id: downMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      enabled: !monRow.isLast
                      cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                      onClicked: if (root.host) root.host.moveItem(monRow.itemId, 1)
                    }
                  }

                  // Independent switch: Show in Bar
                  Column {
                    spacing: Style.space(1)
                    Layout.alignment: Qt.AlignVCenter

                    Text {
                      anchors.horizontalCenter: parent.horizontalCenter
                      textFormat: Text.PlainText
                      text: strings.t("settings.barShort")
                      color: monRow.inBar ? root.cyanColor : root.dimColor
                      font.family: root.fontFamily
                      font.pixelSize: Math.max(8, Style.font.caption - 2)
                      font.weight: Font.Medium
                    }

                    Item {
                      width: Style.space(30)
                      height: Style.space(20)

                      Rectangle {
                        anchors.centerIn: parent
                        width: Style.space(28)
                        height: Style.space(15)
                        radius: height / 2
                        color: monRow.inBar ? root.cyanColor : Util.alpha(root.textColor, 0.16)
                        border.width: 1
                        border.color: monRow.inBar ? Util.alpha(root.cyanColor, 0.85) : Util.alpha(root.textColor, 0.22)

                        Behavior on color { ColorAnimation { duration: Style.duration(140) } }

                        Rectangle {
                          width: Style.space(10)
                          height: Style.space(10)
                          radius: width / 2
                          anchors.verticalCenter: parent.verticalCenter
                          x: monRow.inBar ? parent.width - width - Style.space(2.5) : Style.space(2.5)
                          color: monRow.inBar ? Commons.Color.background : root.textColor

                          Behavior on x { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
                        }
                      }

                      MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.host) root.host.setItemBarVisible(monRow.itemId, !monRow.inBar)
                      }
                    }
                  }

                  // Independent switch: Show in Tabs
                  Column {
                    spacing: Style.space(1)
                    Layout.alignment: Qt.AlignVCenter

                    Text {
                      anchors.horizontalCenter: parent.horizontalCenter
                      textFormat: Text.PlainText
                      text: strings.t("settings.tabsShort")
                      color: monRow.inTabs ? root.greenColor : root.dimColor
                      font.family: root.fontFamily
                      font.pixelSize: Math.max(8, Style.font.caption - 2)
                      font.weight: Font.Medium
                    }

                    Item {
                      width: Style.space(30)
                      height: Style.space(20)

                      Rectangle {
                        anchors.centerIn: parent
                        width: Style.space(28)
                        height: Style.space(15)
                        radius: height / 2
                        color: monRow.inTabs ? root.greenColor : Util.alpha(root.textColor, 0.16)
                        border.width: 1
                        border.color: monRow.inTabs ? Util.alpha(root.greenColor, 0.85) : Util.alpha(root.textColor, 0.22)

                        Behavior on color { ColorAnimation { duration: Style.duration(140) } }

                        Rectangle {
                          width: Style.space(10)
                          height: Style.space(10)
                          radius: width / 2
                          anchors.verticalCenter: parent.verticalCenter
                          x: monRow.inTabs ? parent.width - width - Style.space(2.5) : Style.space(2.5)
                          color: monRow.inTabs ? Commons.Color.background : root.textColor

                          Behavior on x { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
                        }
                      }

                      MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.host) root.host.setItemTabVisible(monRow.itemId, !monRow.inTabs)
                      }
                    }
                  }

                  // Test button (manual-only)
                  BorderSurface {
                    implicitWidth: testLabel.implicitWidth + Style.space(12)
                    implicitHeight: Style.space(24)
                    radius: Style.cornerRadius
                    color: testMouse.containsMouse ? Util.alpha(root.accentColor, 0.16) : root.cardBg
                    borderSpec: Border.flat(root.cardBorder, 1)

                    Text {
                      id: testLabel
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: monRow.isTesting ? strings.t("settings.testing") : strings.t("settings.test")
                      color: root.accentColor
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.weight: Font.Medium
                    }

                    MouseArea {
                      id: testMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      enabled: !monRow.isTesting && root.testingId === ""
                      cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                      onClicked: root.runTest(monRow.itemId)
                    }
                  }
                }

                // Persistent cached manual test output
                Text {
                  visible: monRow.tRes !== null && String(monRow.tRes.message || "") !== ""
                  width: parent.width
                  wrapMode: Text.WordWrap
                  textFormat: Text.PlainText
                  text: monRow.tRes ? ((monRow.tRes.ok ? "✓ " : "✕ ") + String(monRow.tRes.message || "")) : ""
                  color: {
                    if (!monRow.tRes) return root.dimColor
                    if (monRow.tRes.ok) return root.greenColor
                    if (monRow.tRes.status === "suspended" || monRow.tRes.status === "missing_dep" || monRow.tRes.status === "disabled") return root.orangeColor
                    return root.hotColor
                  }
                  font.family: root.fontFamily
                  font.pixelSize: Math.max(10, Style.font.caption)
                }
              }
            }
          }
        }
      }
    }
  }
}
