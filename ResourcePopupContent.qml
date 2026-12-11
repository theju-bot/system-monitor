import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Column {
  id: root

  required property var host
  required property var strings

  // Matches bar order: 0: RAM, 1: CPU, 2: GPU, 3: Swap, 4: Disk
  property int activeTab: 0
  property var themePalette: ({})

  FileView {
    id: themeColorsFile
    path: Commons.Color.currentThemePath + "/colors.toml"
    watchChanges: true
    printErrors: false
    onLoaded: root.parseThemeColors(text())
    onLoadFailed: root.themePalette = ({})
    onFileChanged: reload()
  }

  Connections {
    target: Commons.Color
    function onAccentChanged() { themeColorsFile.reload() }
    function onShellValuesChanged() { themeColorsFile.reload() }
  }

  function parseThemeColors(raw) {
    var lines = String(raw || "").split("\n")
    var pal = {}
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].match(/^\s*([A-Za-z0-9_-]+)\s*=\s*["']?(#[0-9A-Fa-f]{6})/)
      if (m) pal[m[1]] = m[2]
    }
    root.themePalette = pal
  }

  function pickThemeColor(candidates, fallback) {
    var p = root.themePalette || ({})
    var fgHex = String(root.textColor).toLowerCase()
    for (var i = 0; i < candidates.length; i++) {
      var hex = p[candidates[i]]
      if (hex && String(hex).toLowerCase() !== fgHex) return Qt.color(hex)
    }
    return fallback
  }

  readonly property string fontFamily: Style.font.family
  readonly property color textColor: Commons.Color.popups.text
  readonly property color dimColor: Util.alpha(textColor, 0.60)
  readonly property color cardBg: Util.alpha(textColor, 0.035)
  readonly property color cardBorder: Util.alpha(Commons.Color.popups.border || Commons.Color.accent, 0.16)
  readonly property color accentColor: Commons.Color.accent

  readonly property color cyanColor: pickThemeColor(["cyan", "bright_cyan", "blue"], accentColor)
  readonly property color blueColor: pickThemeColor(["blue", "bright_blue", "accent"], accentColor)
  readonly property color greenColor: pickThemeColor(["green", "bright_green", "cyan"], accentColor)
  readonly property color orangeColor: pickThemeColor(["orange", "yellow", "bright_yellow"], Commons.Color.warning || accentColor)
  readonly property color yellowColor: pickThemeColor(["yellow", "bright_yellow", "orange"], Commons.Color.warning || accentColor)
  readonly property color magentaColor: pickThemeColor(["magenta", "bright_magenta", "purple"], accentColor)
  readonly property color hotColor: pickThemeColor(["red", "bright_red"], Commons.Color.urgent || accentColor)

  readonly property color primaryColColor: {
    if (activeTab === 0) return cyanColor
    if (activeTab === 1) return blueColor
    if (activeTab === 2) return greenColor
    if (activeTab === 3) return orangeColor
    return cyanColor
  }

  readonly property color secondaryColColor: {
    if (activeTab === 0) return greenColor
    if (activeTab === 1) return magentaColor
    if (activeTab === 2) return orangeColor
    if (activeTab === 3) return yellowColor
    return orangeColor
  }

  function processColor(name) {
    var s = String(name || "").toLowerCase()
    if (!s) return accentColor
    if (s.indexOf("quickshell") !== -1 || s.indexOf("zsh") !== -1 || s.indexOf("bash") !== -1 || s.indexOf("fish") !== -1 || s.indexOf("kitty") !== -1 || s.indexOf("alacritty") !== -1 || s.indexOf("ghostty") !== -1) return greenColor
    if (s.indexOf("antigravity") !== -1 || s.indexOf("code") !== -1 || s.indexOf("nvim") !== -1 || s.indexOf("vim") !== -1) return magentaColor
    if (s.indexOf("hypr") !== -1 || s.indexOf("xwayland") !== -1 || s.indexOf("waybar") !== -1) return blueColor
    if (s.indexOf("zen") !== -1 || s.indexOf("firefox") !== -1 || s.indexOf("chrom") !== -1 || s.indexOf("web") !== -1) return cyanColor
    if (s.indexOf("python") !== -1 || s === "uv" || s.indexOf("node") !== -1 || s.indexOf("electron") !== -1 || s.indexOf("bun") !== -1) return yellowColor
    if (s.indexOf("mpv") !== -1 || s.indexOf("vlc") !== -1 || s.indexOf("spotify") !== -1) return orangeColor
    return accentColor
  }

  readonly property real pidWidth: Style.space(52)
  readonly property real valWidth: Style.space(62)
  readonly property real barWidth: Style.space(86)
  readonly property real rightColWidth: Style.space(68)

  function tabLabel(idx) {
    if (idx === 0) return strings.t("tab.ram")
    if (idx === 1) return strings.t("tab.cpu")
    if (idx === 2) return strings.t("tab.gpu")
    if (idx === 3) return strings.t("tab.swap")
    return strings.t("tab.disk")
  }

  function tabSvg(idx) {
    if (idx === 0) {
      return "M 3.5 7 A 1.2 1.2 0 0 1 4.7 5.8 H 19.3 A 1.2 1.2 0 0 1 20.5 7 V 13.5 A 1.2 1.2 0 0 1 19.3 14.7 H 4.7 A 1.2 1.2 0 0 1 3.5 13.5 Z M 7.5 14.7 V 18.5 M 12 14.7 V 18.5 M 16.5 14.7 V 18.5"
    }
    if (idx === 1) {
      return "M 5.8 5.8 H 18.2 V 18.2 H 5.8 Z M 10.8 10.8 H 13.2 V 13.2 H 10.8 Z M 9 3 V 5.8 M 15 3 V 5.8 M 9 18.2 V 21 M 15 18.2 V 21 M 3 9 H 5.8 M 3 15 H 5.8 M 18.2 9 H 21 M 18.2 15 H 21"
    }
    if (idx === 2) {
      return "M 2 6 H 4.2 V 18.5 M 4.2 7 H 19.3 A 1.2 1.2 0 0 1 20.5 8.2 V 15.3 A 1.2 1.2 0 0 1 19.3 16.5 H 4.2 M 12.2 9 A 2.75 2.75 0 1 1 12.19 9 Z"
    }
    if (idx === 3) {
      return "M 5 8.5 H 19 M 15.5 5 L 19 8.5 L 15.5 12 M 19 15.5 H 5 M 8.5 12 L 5 15.5 L 8.5 19"
    }
    return "M 4.5 6.5 A 1.5 1.5 0 0 1 6 5 H 18 A 1.5 1.5 0 0 1 19.5 6.5 V 17.5 A 1.5 1.5 0 0 1 18 19 H 6 A 1.5 1.5 0 0 1 4.5 17.5 Z M 4.5 14.5 H 19.5 M 8 16.8 H 8.5 M 11.5 16.8 H 16"
  }

  function processGlyph(name) {
    var s = String(name || "").toLowerCase()
    if (!s) return "󰆧"
    if (s.indexOf("quickshell") !== -1 || s.indexOf("zsh") !== -1 || s.indexOf("bash") !== -1 || s.indexOf("fish") !== -1 || s.indexOf("kitty") !== -1 || s.indexOf("alacritty") !== -1 || s.indexOf("ghostty") !== -1) return ""
    if (s.indexOf("antigravity") !== -1) return "󰝨"
    if (s.indexOf("code") !== -1 || s.indexOf("nvim") !== -1 || s.indexOf("vim") !== -1) return "󰨞"
    if (s.indexOf("hypr") !== -1 || s.indexOf("xwayland") !== -1 || s.indexOf("waybar") !== -1) return "󰍹"
    if (s.indexOf("zen") !== -1 || s.indexOf("firefox") !== -1 || s.indexOf("chrom") !== -1 || s.indexOf("web") !== -1) return "󰖟"
    if (s.indexOf("python") !== -1 || s === "uv") return "󰌠"
    if (s.indexOf("node") !== -1 || s.indexOf("electron") !== -1 || s.indexOf("bun") !== -1) return "󰎙"
    if (s.indexOf("mpv") !== -1 || s.indexOf("vlc") !== -1 || s.indexOf("spotify") !== -1) return "󰎁"
    if (s.indexOf("systemd") !== -1 || s.indexOf("kworker") !== -1 || s.indexOf("kcompact") !== -1 || s.indexOf("nvidia") !== -1 || s.indexOf("dbus") !== -1) return "󰒓"
    if (s.indexOf("docker") !== -1 || s.indexOf("podman") !== -1) return "󰡨"
    return "󰆧"
  }

  function formatBytes(bytes) {
    var v = Number(bytes)
    if (!isFinite(v) || v < 0) v = 0
    if (v >= 1024 * 1024 * 1024) return Commons.I18n.formatNumber(v / (1024 * 1024 * 1024), 1) + " GiB"
    if (v >= 1024 * 1024) return Commons.I18n.formatNumber(v / (1024 * 1024), 0) + " MiB"
    return Commons.I18n.formatNumber(v / 1024, 0) + " KiB"
  }

  function formatRate(bps) {
    var v = Number(bps)
    if (!isFinite(v) || v <= 0) return "0 B/s"
    if (v >= 1024 * 1024) return Commons.I18n.formatNumber(v / (1024 * 1024), 1) + " MB/s"
    if (v >= 1024) return Commons.I18n.formatNumber(v / 1024, v >= 100 * 1024 ? 0 : 1) + " KB/s"
    return Math.round(v) + " B/s"
  }

  readonly property string summaryText: {
    if (!host) return strings.t("popup.subtitle")
    if (activeTab === 0) {
      var mp = [strings.t("metric.ram") + " " + host.ramPct + "%"]
      if (host.ramTotalBytes > 0) mp.push(host.formatGiB(host.ramUsedBytes) + " / " + host.formatGiB(host.ramTotalBytes))
      return mp.join(" · ")
    }
    if (activeTab === 1) {
      var parts = [strings.t("metric.cpu") + " " + host.cpuPct + "%"]
      if (host.cpuFreqMhz !== null) parts.push(Commons.I18n.formatNumber(Number(host.cpuFreqMhz) / 1000, 2) + " GHz")
      if (host.cpuTempC !== null) parts.push(Math.round(Number(host.cpuTempC)) + "°C")
      return parts.join(" · ")
    }
    if (activeTab === 2) {
      if (host.gpuState === "suspended") return strings.t("metric.gpu") + " · " + strings.t("state.suspended")
      if (!host.gpuPresent || host.gpuState === "unavailable") return strings.t("metric.gpu") + " · " + strings.t("state.unavailable")
      var gp = [strings.t("metric.gpu") + " " + host.gpuPct + "%"]
      if (host.gpuVramUsedMiB !== null && host.gpuVramTotalMiB !== null) {
        gp.push(Math.round(Number(host.gpuVramUsedMiB)) + " / " + Math.round(Number(host.gpuVramTotalMiB)) + " MiB")
      }
      if (host.gpuTempC !== null) gp.push(Math.round(Number(host.gpuTempC)) + "°C")
      return gp.join(" · ")
    }
    if (activeTab === 3) {
      if (host.swapTotalBytes <= 0) return strings.t("metric.swap") + " · " + strings.t("state.disabled")
      return strings.t("metric.swap") + " " + host.swapPct + "% · " + host.formatGiB(host.swapUsedBytes) + " / " + host.formatGiB(host.swapTotalBytes)
    }
    return host.diskLimited ? strings.t("note.diskUserOnly") : strings.t("popup.subtitle")
  }

  readonly property var activeRows: {
    if (!host) return []
    if (activeTab === 0) return host.memProcs || []
    if (activeTab === 1) return host.cpuProcs || []
    if (activeTab === 2) return host.gpuProcs || []
    if (activeTab === 3) return host.swapProcs || []
    return host.diskProcs || []
  }

  readonly property bool gpuUsesUtilScale: {
    if (activeTab !== 2) return false
    var rows = activeRows || []
    for (var i = 0; i < rows.length; i++) {
      var gp = rows[i] ? rows[i].gpuPct : null
      if (gp !== null && gp !== undefined && isFinite(Number(gp)) && Number(gp) > 0) return true
    }
    return false
  }

  readonly property real topMagnitude: {
    var rows = activeRows
    if (!rows || rows.length === 0) return 0
    var maxVal = 0
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (!r) continue
      var v = 0
      if (activeTab === 0) v = Number(r.memBytes) || 0
      else if (activeTab === 1) v = Number(r.cpuPct) || 0
      else if (activeTab === 2) v = gpuUsesUtilScale ? (Number(r.gpuPct) || 0) : (Number(r.gpuMemMiB) || 0)
      else if (activeTab === 3) v = Number(r.swapBytes) || 0
      else v = (Number(r.readBps) || 0) + (Number(r.writeBps) || 0)
      if (v > maxVal) maxVal = v
    }
    return Math.max(1, maxVal)
  }

  function rowRatio(row) {
    if (!row || topMagnitude <= 0) return 0
    if (activeTab === 0) return Math.max(0.04, Math.min(1, (Number(row.memBytes) || 0) / topMagnitude))
    if (activeTab === 1) return Math.max(0.04, Math.min(1, (Number(row.cpuPct) || 0) / topMagnitude))
    if (activeTab === 2) {
      var v = gpuUsesUtilScale ? (Number(row.gpuPct) || 0) : (Number(row.gpuMemMiB) || 0)
      return Math.max(0.04, Math.min(1, v / topMagnitude))
    }
    if (activeTab === 3) return Math.max(0.04, Math.min(1, (Number(row.swapBytes) || 0) / topMagnitude))
    return Math.max(0.04, Math.min(1, ((Number(row.readBps) || 0) + (Number(row.writeBps) || 0)) / topMagnitude))
  }

  function rowAbsPct(row) {
    if (!row) return 0
    if (activeTab === 0) return Number(row.memPct) || 0
    if (activeTab === 1) return Number(row.cpuPct) || 0
    if (activeTab === 2) return Number(row.gpuPct) || 0
    if (activeTab === 3) return Number(row.swapPct) || 0
    return 0
  }

  onActiveRowsChanged: syncRowsModel(false)
  onActiveTabChanged: syncRowsModel(true)
  Component.onCompleted: {
    if (themeColorsFile.text()) root.parseThemeColors(themeColorsFile.text())
    syncRowsModel(true)
  }

  function formatRowPrimary(d) {
    if (!d) return "—"
    if (activeTab === 0) return Commons.I18n.formatNumber(Number(d.memPct) || 0, 1) + "%"
    if (activeTab === 1) return Commons.I18n.formatNumber(Number(d.cpuPct) || 0, 1) + "%"
    if (activeTab === 2) {
      return (d.gpuPct !== null && d.gpuPct !== undefined) ? (Math.round(Number(d.gpuPct)) + "%") : "—"
    }
    if (activeTab === 3) {
      return root.host && root.host.swapTotalBytes > 0
        ? Commons.I18n.formatNumber(Number(d.swapPct) || 0, 1) + "%"
        : "—"
    }
    return root.formatRate(d.readBps)
  }

  function formatRowSecondary(d) {
    if (!d) return "—"
    if (activeTab === 0) return root.formatBytes(d.memBytes)
    if (activeTab === 1) return String(d.threads || 1)
    if (activeTab === 2) {
      return (d.gpuMemMiB !== null && d.gpuMemMiB !== undefined) ? (Math.round(Number(d.gpuMemMiB)) + " MiB") : "—"
    }
    if (activeTab === 3) return root.formatBytes(d.swapBytes)
    return root.formatRate(d.writeBps)
  }

  property real preservedContentY: 0
  property bool syncingModel: false
  property int scrollSyncGen: 0

  function syncRowsModel(resetScroll) {
    var rows = activeRows || []
    if (resetScroll) root.preservedContentY = 0
    root.syncingModel = true
    var gen = ++root.scrollSyncGen

    if (resetScroll) rowsModel.clear()
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i] || ({})
      var item = {
        pid: Number(r.pid) || 0,
        name: String(r.name || ""),
        primaryText: formatRowPrimary(r),
        secondaryText: formatRowSecondary(r),
        ratio: rowRatio(r),
        absPct: rowAbsPct(r)
      }
      if (i < rowsModel.count) rowsModel.set(i, item)
      else rowsModel.append(item)
    }
    if (rowsModel.count > rows.length) {
      rowsModel.remove(rows.length, rowsModel.count - rows.length)
    }

    var rowH = Style.space(34)
    var gap = procList.spacing
    var count = rowsModel.count
    var expectedHeight = count > 0 ? count * rowH + (count - 1) * gap : 0
    var maxY = Math.max(0, expectedHeight - procList.height)
    var targetY = resetScroll ? 0 : Math.max(0, Math.min(root.preservedContentY, maxY))
    procList.contentY = targetY

    Qt.callLater(function() {
      if (root.scrollSyncGen !== gen) return
      procList.contentY = targetY
      root.syncingModel = false
    })
  }

  ListModel {
    id: rowsModel
  }

  readonly property string emptyMessage: {
    if (!host) return ""
    if (!host.hasProcData) return strings.t("empty.collecting")
    if (activeTab === 0) return strings.t("empty.memory")
    if (activeTab === 1) return strings.t("empty.cpu")
    if (activeTab === 2) {
      if (host.gpuProcState === "suspended") return strings.t("empty.gpuSuspended")
      if (host.gpuProcState === "unavailable") return strings.t("empty.gpuUnavailable")
      return strings.t("empty.gpu")
    }
    if (activeTab === 3) {
      return host.swapTotalBytes <= 0 ? strings.t("empty.swapDisabled") : strings.t("empty.swap")
    }
    return strings.t("empty.disk")
  }

  width: parent.width
  spacing: Style.space(10)

  // ---------- Header ----------
  RowLayout {
    width: parent.width
    spacing: Style.space(10)

    BorderSurface {
      width: Style.space(36)
      height: Style.space(36)
      radius: height / 2
      color: Util.alpha(root.accentColor, 0.16)
      borderSpec: Border.flat(Util.alpha(root.accentColor, 0.35), Math.max(1, Style.space(1)))

      Shape {
        width: 24
        height: 24
        anchors.centerIn: parent
        preferredRendererType: Shape.CurveRenderer
        transform: Scale {
          origin.x: 12
          origin.y: 12
          xScale: Style.space(18) / 24
          yScale: Style.space(18) / 24
        }

        ShapePath {
          fillColor: "transparent"
          strokeColor: root.accentColor
          strokeWidth: 2.2
          capStyle: ShapePath.RoundCap
          joinStyle: ShapePath.RoundJoin

          PathSvg {
            path: "M 3 12 H 7 L 10 5 L 14 19 L 17 12 H 21"
          }
        }
      }
    }

    Column {
      Layout.fillWidth: true
      spacing: Style.space(2)

      Text {
        textFormat: Text.PlainText
        text: strings.t("popup.title")
        color: root.textColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.heading
        font.bold: true
      }

      Text {
        textFormat: Text.PlainText
        text: strings.t("popup.subtitle")
        color: root.dimColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }

    BorderSurface {
      implicitWidth: btopLabel.implicitWidth + Style.space(16)
      implicitHeight: Style.space(26)
      radius: Style.cornerRadius
      color: btopMouse.containsMouse ? Util.alpha(root.textColor, 0.10) : root.cardBg
      borderSpec: Border.flat(root.cardBorder, Math.max(1, Style.space(1)))

      Text {
        id: btopLabel
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: strings.t("popup.openBtop")
        color: root.textColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.weight: Font.Medium
      }

      MouseArea {
        id: btopMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          if (root.host) {
            root.host.close()
            root.host.launchBtop()
          }
        }
      }
    }
  }

  // ---------- Segmented Tab Strip ----------
  BorderSurface {
    width: parent.width
    implicitHeight: Style.space(36)
    color: root.cardBg
    radius: Style.cornerRadius
    borderSpec: Border.flat(root.cardBorder, Math.max(1, Style.space(1)))

    RowLayout {
      anchors.fill: parent
      anchors.margins: Style.space(3)
      spacing: Style.space(3)

      Repeater {
        model: 5

        BorderSurface {
          id: tabDelegate
          required property int index
          readonly property bool isActive: root.activeTab === index

          Layout.fillWidth: true
          Layout.fillHeight: true
          radius: Math.max(0, Style.cornerRadius - Style.space(2))
          clip: true
          color: isActive
            ? Util.alpha(root.accentColor, 0.22)
            : (tabMouse.containsMouse ? Util.alpha(root.textColor, 0.05) : "transparent")
          borderSpec: isActive
            ? Border.flat(Util.alpha(root.accentColor, 0.58), Math.max(1, Style.space(1)))
            : Border.none()

          Behavior on color {
            ColorAnimation { duration: Style.duration(120) }
          }

          Rectangle {
            visible: tabDelegate.isActive
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(parent.width * 0.56)
            height: Math.max(2, Style.space(2))
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0.0; color: "transparent" }
              GradientStop { position: 0.5; color: root.accentColor }
              GradientStop { position: 1.0; color: "transparent" }
            }
          }

          Row {
            anchors.centerIn: parent
            spacing: Style.space(5)

            Item {
              width: Style.space(13)
              height: Style.space(13)
              anchors.verticalCenter: parent.verticalCenter

              Shape {
                width: 24
                height: 24
                preferredRendererType: Shape.CurveRenderer
                transform: Scale {
                  xScale: Style.space(13) / 24
                  yScale: Style.space(13) / 24
                }

                ShapePath {
                  fillColor: "transparent"
                  strokeColor: tabDelegate.isActive ? root.textColor : (tabMouse.containsMouse ? root.textColor : root.dimColor)
                  strokeWidth: 2.0
                  capStyle: ShapePath.RoundCap
                  joinStyle: ShapePath.RoundJoin

                  PathSvg {
                    path: root.tabSvg(tabDelegate.index)
                  }
                }
              }
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.tabLabel(tabDelegate.index)
              color: tabDelegate.isActive ? root.textColor : (tabMouse.containsMouse ? root.textColor : root.dimColor)
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: tabDelegate.isActive
            }
          }

          MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.activeTab = tabDelegate.index
          }
        }
      }
    }
  }

  // ---------- Processes Container ----------
  BorderSurface {
    width: parent.width
    implicitHeight: tableBox.implicitHeight + Style.space(18)
    color: root.cardBg
    radius: Style.cornerRadius
    borderSpec: Border.flat(root.cardBorder, Math.max(1, Style.space(1)))

    Column {
      id: tableBox
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(10)
      spacing: Style.space(8)

      // Processes (N) + live metric summary
      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          text: strings.t("popup.processes")
          color: root.textColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        Text {
          textFormat: Text.PlainText
          text: root.host && root.host.totalProcs > 0 ? "(" + root.host.totalProcs + ")" : ""
          color: root.dimColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.subtitle
          font.features: ({ "tnum": 1 })
        }

        Text {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText
          text: root.summaryText
          color: root.primaryColColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.weight: Font.Medium
          font.features: ({ "tnum": 1 })
          elide: Text.ElideRight
        }
      }

      // Column headers
      RowLayout {
        width: parent.width
        spacing: Style.space(8)

        Text {
          Layout.fillWidth: true
          Layout.leftMargin: Style.space(8)
          textFormat: Text.PlainText
          text: strings.t("col.process")
          color: root.dimColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Text {
          Layout.preferredWidth: root.pidWidth
          Layout.rightMargin: Style.space(6)
          horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText
          text: strings.t("col.pid")
          color: root.dimColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Text {
          Layout.preferredWidth: root.valWidth + root.barWidth + Style.space(8)
          horizontalAlignment: Text.AlignLeft
          textFormat: Text.PlainText
          text: (root.activeTab === 0 ? strings.t("col.ram")
            : (root.activeTab === 1 ? strings.t("col.cpu")
            : (root.activeTab === 2 ? strings.t("col.gpu")
            : (root.activeTab === 3 ? strings.t("col.swap") : strings.t("col.read"))))) + " ▼"
          color: root.primaryColColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Text {
          Layout.preferredWidth: root.rightColWidth
          Layout.rightMargin: Style.space(8)
          horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText
          text: root.activeTab === 0 ? strings.t("col.size")
            : (root.activeTab === 2 ? strings.t("col.vram")
            : (root.activeTab === 3 ? strings.t("col.size")
            : (root.activeTab === 4 ? strings.t("col.write") : strings.t("col.threads"))))
          color: root.secondaryColColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      Rectangle {
        width: parent.width
        height: 1
        color: Util.alpha(root.textColor, 0.08)
      }

      // Process rows
      Item {
        width: parent.width
        height: Style.space(276)

        ListView {
          id: procList
          anchors.fill: parent
          clip: true
          spacing: Style.space(5)
          boundsBehavior: Flickable.StopAtBounds
          model: rowsModel

          onContentYChanged: {
            if (!root.syncingModel) root.preservedContentY = contentY
          }

          ScrollBar.vertical: ScrollBar {
            policy: procList.contentHeight > procList.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
          }

          delegate: BorderSurface {
            id: rowItem
            required property int pid
            required property string name
            required property string primaryText
            required property string secondaryText
            required property real ratio
            required property real absPct

            readonly property color badgeColor: root.processColor(name)
            readonly property color metricColor: absPct >= 80 ? root.hotColor : (absPct >= 50 ? root.orangeColor : root.primaryColColor)

            width: procList.width
            height: Style.space(34)
            radius: Math.max(0, Style.cornerRadius - Style.space(2))
            color: Util.alpha(root.textColor, 0.025)
            borderSpec: Border.flat(Util.alpha(root.textColor, 0.06), Math.max(1, Style.space(1)))

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: Style.space(8)
              anchors.rightMargin: Style.space(8)
              spacing: Style.space(8)

              // App icon badge + Process name
              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(8)

                BorderSurface {
                  Layout.preferredWidth: Style.space(22)
                  Layout.preferredHeight: Style.space(22)
                  radius: Math.min(Style.cornerRadius, Style.space(5))
                  color: Util.alpha(rowItem.badgeColor, 0.12)
                  borderSpec: Border.flat(Util.alpha(rowItem.badgeColor, 0.28), Math.max(1, Style.space(1)))

                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: root.processGlyph(rowItem.name)
                    color: rowItem.badgeColor
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                  }
                }

                Text {
                  Layout.fillWidth: true
                  textFormat: Text.PlainText
                  text: rowItem.name
                  color: root.textColor
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.weight: Font.Normal
                  elide: Text.ElideRight
                }
              }

              // PID
              Text {
                Layout.preferredWidth: root.pidWidth
                Layout.rightMargin: Style.space(6)
                horizontalAlignment: Text.AlignRight
                textFormat: Text.PlainText
                text: rowItem.pid > 0 ? String(rowItem.pid) : "—"
                color: root.dimColor
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.features: ({ "tnum": 1 })
              }

              // Primary value + inline rounded progress bar
              RowLayout {
                Layout.preferredWidth: root.valWidth + root.barWidth + Style.space(8)
                spacing: Style.space(8)

                Text {
                  Layout.preferredWidth: root.valWidth
                  horizontalAlignment: Text.AlignLeft
                  textFormat: Text.PlainText
                  text: rowItem.primaryText
                  color: rowItem.metricColor
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  font.features: ({ "tnum": 1 })
                }

                Rectangle {
                  Layout.preferredWidth: root.barWidth
                  Layout.preferredHeight: Style.space(6)
                  radius: height / 2
                  color: Util.alpha(root.textColor, 0.11)

                  Rectangle {
                    width: Math.max(height, parent.width * rowItem.ratio)
                    height: parent.height
                    radius: height / 2
                    color: rowItem.metricColor

                    Behavior on width {
                      NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic }
                    }
                  }
                }
              }

              // Right column (SIZE / THREADS / VRAM / SIZE / WRITE)
              Text {
                Layout.preferredWidth: root.rightColWidth
                horizontalAlignment: Text.AlignRight
                textFormat: Text.PlainText
                text: rowItem.secondaryText
                color: root.secondaryColColor
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.features: ({ "tnum": 1 })
              }
            }
          }
        }

        Text {
          anchors.centerIn: parent
          visible: !root.activeRows || root.activeRows.length === 0
          textFormat: Text.PlainText
          text: root.emptyMessage
          color: root.dimColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }
      }
    }
  }
}
