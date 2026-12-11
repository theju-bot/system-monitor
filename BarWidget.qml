import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "theju-bot.sysmon"

  readonly property string pluginDir: {
    var s = String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "").replace(/\/$/, "")
    try { return decodeURIComponent(s) } catch (e) { return s }
  }

  readonly property bool isPrimary: root.bar && typeof root.bar.moduleWidgets === "function"
    ? ((root.bar.moduleWidgets(root.moduleName)[0] || root) === root)
    : true

  property int ramPct: 0
  property real ramUsedBytes: 0
  property real ramTotalBytes: 0

  property int cpuPct: 0
  property var cpuTempC: null
  property var cpuFreqMhz: null

  property int gpuPct: 0
  property bool gpuPresent: true
  property string gpuState: "ok"
  property string gpuName: ""
  property var gpuTempC: null
  property var gpuVramUsedMiB: null
  property var gpuVramTotalMiB: null

  property int swapPct: 0
  property real swapUsedBytes: 0
  property real swapTotalBytes: 0

  property bool hasData: false
  property var lastSnapshot: null
  property int hoveredIndex: -1
  property bool popupOpen: false
  readonly property bool opened: popupOpen

  property bool hasProcData: false
  property int totalProcs: 0
  property var cpuProcs: []
  property var gpuProcs: []
  property string gpuProcState: "ok"
  property var memProcs: []
  property var swapProcs: []
  property var diskProcs: []
  property bool diskLimited: false

  onPopupOpenChanged: {
    if (!popupOpen) {
      hasProcData = false
    }
  }

  function open() { popupOpen = true }
  function close() { popupOpen = false }
  function closeForPopoutSwitch() { popupOpen = false }
  function togglePanel() { popupOpen = !popupOpen }

  function launchBtop() {
    if (root.bar && typeof root.bar.run === "function") {
      root.bar.run("omarchy-launch-or-focus-tui btop")
    }
  }

  function formatGiB(bytes) {
    var gib = Number(bytes) / (1024 * 1024 * 1024)
    if (!isFinite(gib) || gib < 0) gib = 0
    return Commons.I18n.formatNumber(gib, 1) + " GiB"
  }

  function sanitizePlain(text) {
    return String(text || "").replace(/[<>&]/g, "")
  }

  function applySnapshot(d) {
    if (!d) return
    root.lastSnapshot = d
    if (d.ramPct !== undefined) root.ramPct = Math.max(0, Math.min(100, Number(d.ramPct) || 0))
    if (d.ramUsedBytes !== undefined) root.ramUsedBytes = Number(d.ramUsedBytes) || 0
    if (d.ramTotalBytes !== undefined) root.ramTotalBytes = Number(d.ramTotalBytes) || 0
    if (d.cpuPct !== undefined) root.cpuPct = Math.max(0, Math.min(100, Number(d.cpuPct) || 0))
    root.cpuTempC = d.cpuTempC !== undefined ? d.cpuTempC : null
    root.cpuFreqMhz = d.cpuFreqMhz !== undefined ? d.cpuFreqMhz : null
    if (d.gpuPct !== undefined) root.gpuPct = Math.max(0, Math.min(100, Number(d.gpuPct) || 0))
    if (d.gpuPresent !== undefined) root.gpuPresent = Boolean(d.gpuPresent)
    if (d.gpuState !== undefined) root.gpuState = String(d.gpuState || "ok")
    if (d.gpuName !== undefined) root.gpuName = root.sanitizePlain(d.gpuName)
    root.gpuTempC = d.gpuTempC !== undefined ? d.gpuTempC : null
    root.gpuVramUsedMiB = d.gpuVramUsedMiB !== undefined ? d.gpuVramUsedMiB : null
    root.gpuVramTotalMiB = d.gpuVramTotalMiB !== undefined ? d.gpuVramTotalMiB : null
    if (d.swapPct !== undefined) root.swapPct = Math.max(0, Math.min(100, Number(d.swapPct) || 0))
    if (d.swapUsedBytes !== undefined) root.swapUsedBytes = Number(d.swapUsedBytes) || 0
    if (d.swapTotalBytes !== undefined) root.swapTotalBytes = Number(d.swapTotalBytes) || 0
    root.hasData = true
  }

  function broadcastSnapshot(d) {
    var items = root.bar && typeof root.bar.moduleWidgets === "function"
      ? root.bar.moduleWidgets(root.moduleName) : [root]
    if (!items || items.length === 0) items = [root]
    for (var i = 0; i < items.length; i++) {
      if (items[i] && typeof items[i].applySnapshot === "function") {
        items[i].applySnapshot(d)
      }
    }
  }

  function syncFromPrimary() {
    if (root.isPrimary || !root.bar || typeof root.bar.moduleWidgets !== "function") return
    var items = root.bar.moduleWidgets(root.moduleName)
    if (items && items.length > 0 && items[0] && items[0] !== root && items[0].lastSnapshot) {
      root.applySnapshot(items[0].lastSnapshot)
    }
  }

  function detailLine(index) {
    if (index === 0) {
      return strings.t("metric.ram") + ": "
        + (root.ramTotalBytes > 0 ? root.formatGiB(root.ramUsedBytes) + " / " + root.formatGiB(root.ramTotalBytes) + " (" + root.ramPct + "%)" : root.ramPct + "%")
    }
    if (index === 1) {
      var parts = [strings.t("metric.cpu") + ": " + root.cpuPct + "%"]
      if (root.cpuFreqMhz !== null) parts.push(Commons.I18n.formatNumber(Number(root.cpuFreqMhz) / 1000, 2) + " GHz")
      if (root.cpuTempC !== null) parts.push(Math.round(Number(root.cpuTempC)) + "°C")
      return parts.join(" · ")
    }
    if (index === 2) {
      if (root.gpuState === "suspended") return strings.t("metric.gpu") + ": " + strings.t("state.suspended")
      if (!root.gpuPresent || root.gpuState === "unavailable") return strings.t("metric.gpu") + ": " + strings.t("state.unavailable")
      var gparts = [strings.t("metric.gpu") + ": " + root.gpuPct + "%"]
      if (root.gpuVramUsedMiB !== null && root.gpuVramTotalMiB !== null) {
        gparts.push(Math.round(Number(root.gpuVramUsedMiB)) + " / " + Math.round(Number(root.gpuVramTotalMiB)) + " MiB")
      }
      if (root.gpuTempC !== null) gparts.push(Math.round(Number(root.gpuTempC)) + "°C")
      return gparts.join(" · ")
    }
    return strings.t("metric.swap") + ": "
      + (root.swapTotalBytes > 0 ? root.formatGiB(root.swapUsedBytes) + " / " + root.formatGiB(root.swapTotalBytes) + " (" + root.swapPct + "%)" : strings.t("state.unavailable"))
  }

  readonly property string activeTooltipText: {
    var body = hoveredIndex >= 0
      ? detailLine(hoveredIndex)
      : [detailLine(0), detailLine(1), detailLine(2), detailLine(3)].join("\n")
    return body + "\n" + strings.t("tooltip.hint")
  }

  function updateTooltip() {
    if (!root.bar) return
    if (button.tooltipHovered) {
      root.bar.showTooltip(button, root.activeTooltipText)
    }
  }

  onHoveredIndexChanged: updateTooltip()
  onActiveTooltipTextChanged: updateTooltip()

  readonly property string fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
  readonly property color fg: root.bar ? root.bar.barForeground : Commons.Color.foreground
  readonly property color activeTrack: Qt.rgba(fg.r, fg.g, fg.b, 0.22)
  readonly property real ringSize: Style.bar.iconCanvas

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Component.onCompleted: Qt.callLater(root.syncFromPrimary)
  onBarChanged: Qt.callLater(root.syncFromPrimary)

  Process {
    id: statsProc
    running: root.isPrimary
    command: ["python3", "-u", root.pluginDir + "/bin/sysmon.py", "--watch", "2"]
    stdout: SplitParser {
      onRead: function(line) {
        var trimmed = String(line || "").trim()
        if (!trimmed) return
        try {
          var parsed = JSON.parse(trimmed)
          root.broadcastSnapshot(parsed)
        } catch (e) {}
      }
    }
  }

  Process {
    id: procListProc
    running: root.popupOpen
    command: ["python3", "-u", root.pluginDir + "/bin/proclist.py", "--watch", "1.5"]
    stdout: SplitParser {
      onRead: function(line) {
        var trimmed = String(line || "").trim()
        if (!trimmed) return
        try {
          var p = JSON.parse(trimmed)
          if (p.totalProcs !== undefined) root.totalProcs = Number(p.totalProcs) || 0
          if (p.cpu !== undefined) root.cpuProcs = p.cpu || []
          if (p.gpu !== undefined) root.gpuProcs = p.gpu || []
          if (p.gpuState !== undefined) root.gpuProcState = String(p.gpuState || "ok")
          if (p.memory !== undefined) root.memProcs = p.memory || []
          if (p.swap !== undefined) root.swapProcs = p.swap || []
          if (p.disk !== undefined) root.diskProcs = p.disk || []
          if (p.diskLimited !== undefined) root.diskLimited = Boolean(p.diskLimited)
          root.hasProcData = true
        } catch (e) {}
      }
    }
  }

  IpcHandler {
    target: "theju-bot.sysmon"
    function open() { root.open() }
    function close() { root.close() }
    function toggle() { root.togglePanel() }
  }

  function metricKind(index) {
    if (index === 0) return "ram"
    if (index === 1) return "cpu"
    if (index === 2) return "gpu"
    return "swap"
  }

  function metricPct(index) {
    if (index === 0) return root.ramPct
    if (index === 1) return root.cpuPct
    if (index === 2) return root.gpuPct
    return root.swapPct
  }

  function metricDimmed(index) {
    if (index === 2) return root.gpuState !== "ok"
    if (index === 3) return root.swapTotalBytes <= 0
    return false
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    fixedWidth: root.vertical ? root.barSize : rowLayout.implicitWidth + Style.space(12)
    fixedHeight: root.vertical ? rowLayout.implicitHeight + Style.space(12) : root.barSize
    tooltipText: root.activeTooltipText
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.MiddleButton) {
        root.launchBtop()
      } else if (mouseButton === Qt.LeftButton) {
        root.togglePanel()
      }
    }

    GridLayout {
      id: rowLayout
      anchors.centerIn: parent
      scale: button.pressScale
      columns: root.vertical ? 1 : 4
      rowSpacing: Style.space(6)
      columnSpacing: Style.space(8)

      Repeater {
        model: 4

        Item {
          required property int index
          implicitWidth: gauge.implicitWidth
          implicitHeight: gauge.implicitHeight
          Layout.alignment: Qt.AlignCenter

          RingGauge {
            id: gauge
            pct: root.metricPct(index)
            iconKind: root.metricKind(index)
            fontFamily: root.fontFamily
            activeColor: root.fg
            trackColor: root.activeTrack
            textColor: root.fg
            ringSize: root.ringSize
            fontSize: Style.font.body
            vertical: root.vertical
            dimmed: root.metricDimmed(index)
          }

          HoverHandler {
            onHoveredChanged: {
              if (hovered) root.hoveredIndex = index
              else if (root.hoveredIndex === index) root.hoveredIndex = -1
            }
          }
        }
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(520))
    contentHeight: popup.fittedContentHeight(popupContent.implicitHeight)

    ResourcePopupContent {
      id: popupContent
      host: root
      strings: strings
    }
  }
}
