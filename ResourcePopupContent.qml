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

  readonly property var tabIds: root.host ? (root.host.enabledTabIds || []) : ["ram", "cpu", "gpu", "swap", "disk"]
  property string activeTabId: tabIds.length > 0 ? tabIds[0] : ""
  property bool settingsOpen: false
  property var themePalette: ({})

  onTabIdsChanged: {
    if (tabIds.length === 0) {
      activeTabId = ""
    } else if (tabIds.indexOf(activeTabId) === -1) {
      activeTabId = tabIds[0]
    }
  }

  readonly property bool isGpuTab: activeTabId === "gpu" || activeTabId.indexOf("gpu_") === 0
  readonly property bool isSensorTab: activeTabId === "battery" || activeTabId === "temp" || activeTabId === "fan"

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
    if (activeTabId === "ram") return cyanColor
    if (activeTabId === "cpu") return blueColor
    if (isGpuTab) return greenColor
    if (activeTabId === "swap") return orangeColor
    if (activeTabId === "battery") return greenColor
    if (activeTabId === "temp") return orangeColor
    if (activeTabId === "fan") return blueColor
    return cyanColor
  }

  readonly property color secondaryColColor: {
    if (activeTabId === "ram") return greenColor
    if (activeTabId === "cpu") return magentaColor
    if (isGpuTab) return orangeColor
    if (activeTabId === "swap") return yellowColor
    if (activeTabId === "battery") return cyanColor
    if (activeTabId === "temp") return hotColor
    if (activeTabId === "fan") return cyanColor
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

  function tabLabel(id) {
    if (id === "ram") return strings.t("tab.ram")
    if (id === "cpu") return strings.t("tab.cpu")
    if (id === "gpu") return strings.t("tab.gpu")
    if (id === "gpu_nvidia") return strings.t("tab.gpuNvidia")
    if (id === "gpu_amd_dgpu") return strings.t("tab.gpuAmdDgpu")
    if (id === "gpu_amd_igpu") return strings.t("tab.gpuAmdIgpu")
    if (id === "gpu_intel") return strings.t("tab.gpuIntel")
    if (id === "swap") return strings.t("tab.swap")
    if (id === "disk") return strings.t("tab.disk")
    if (id === "battery") return strings.t("tab.battery")
    if (id === "temp") return strings.t("tab.temp")
    if (id === "fan") return strings.t("tab.fan")
    return id
  }

  function tabSvg(id) {
    if (id === "ram") {
      return "M 3.5 7 A 1.2 1.2 0 0 1 4.7 5.8 H 19.3 A 1.2 1.2 0 0 1 20.5 7 V 13.5 A 1.2 1.2 0 0 1 19.3 14.7 H 4.7 A 1.2 1.2 0 0 1 3.5 13.5 Z M 7.5 14.7 V 18.5 M 12 14.7 V 18.5 M 16.5 14.7 V 18.5"
    }
    if (id === "cpu") {
      return "M 5.8 5.8 H 18.2 V 18.2 H 5.8 Z M 10.8 10.8 H 13.2 V 13.2 H 10.8 Z M 9 3 V 5.8 M 15 3 V 5.8 M 9 18.2 V 21 M 15 18.2 V 21 M 3 9 H 5.8 M 3 15 H 5.8 M 18.2 9 H 21 M 18.2 15 H 21"
    }
    if (id === "gpu" || id.indexOf("gpu_") === 0) {
      return "M 2 6 H 4.2 V 18.5 M 4.2 7 H 19.3 A 1.2 1.2 0 0 1 20.5 8.2 V 15.3 A 1.2 1.2 0 0 1 19.3 16.5 H 4.2 M 12.2 9 A 2.75 2.75 0 1 1 12.19 9 Z"
    }
    if (id === "swap") {
      return "M 5 8.5 H 19 M 15.5 5 L 19 8.5 L 15.5 12 M 19 15.5 H 5 M 8.5 12 L 5 15.5 L 8.5 19"
    }
    if (id === "battery") {
      return "M 3.5 7.5 A 1.2 1.2 0 0 1 4.7 6.3 H 17.8 A 1.2 1.2 0 0 1 19 7.5 V 16.5 A 1.2 1.2 0 0 1 17.8 17.7 H 4.7 A 1.2 1.2 0 0 1 3.5 16.5 Z M 20.8 10 V 14 M 7.5 12 H 15"
    }
    if (id === "temp") {
      return "M 10 4.5 A 2 2 0 0 1 14 4.5 V 13.3 A 3.6 3.6 0 1 1 10 13.3 Z M 12 9.5 V 15.5"
    }
    if (id === "fan") {
      return "M 12 10.5 A 1.5 1.5 0 1 1 11.99 10.5 Z M 12 10.5 C 12 6.2 15.5 4.2 16.8 6.5 C 17.8 8.2 15 10.5 13.5 11 M 13.3 12.8 C 17 15 17 19 14.4 19 C 12.5 19 12 15.5 12 13.5 M 10.7 12.8 C 7 15 5 11.5 7 9.5 C 8.4 8.2 10.6 10.5 10.7 11.2"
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
    if (!host || !activeTabId) return strings.t("popup.subtitle")
    if (activeTabId === "ram") {
      var mp = [strings.t("metric.ram") + " " + host.ramPct + "%"]
      if (host.ramTotalBytes > 0) mp.push(host.formatGiB(host.ramUsedBytes) + " / " + host.formatGiB(host.ramTotalBytes))
      return mp.join(" · ")
    }
    if (activeTabId === "cpu") {
      var parts = [strings.t("metric.cpu") + " " + host.cpuPct + "%"]
      if (host.cpuFreqMhz !== null) parts.push(Commons.I18n.formatNumber(Number(host.cpuFreqMhz) / 1000, 2) + " GHz")
      if (host.cpuTempC !== null) parts.push(Math.round(Number(host.cpuTempC)) + "°C")
      return parts.join(" · ")
    }
    if (isGpuTab) {
      var g = host.gpuEntryFor(activeTabId)
      var lbl = tabLabel(activeTabId)
      if (!g || g.gpuState === "unavailable" || !g.gpuPresent) return lbl + " · " + strings.t("state.unavailable")
      if (g.gpuState === "suspended") return lbl + " · " + strings.t("state.suspended")
      var gp = [lbl + " " + (Number(g.gpuPct) || 0) + "%"]
      if (g.gpuVramUsedMiB !== null && g.gpuVramTotalMiB !== null) {
        gp.push(Math.round(Number(g.gpuVramUsedMiB)) + " / " + Math.round(Number(g.gpuVramTotalMiB)) + " MiB")
      }
      if (g.gpuTempC !== null) gp.push(Math.round(Number(g.gpuTempC)) + "°C")
      return gp.join(" · ")
    }
    if (activeTabId === "swap") {
      if (host.swapTotalBytes <= 0) return strings.t("metric.swap") + " · " + strings.t("state.disabled")
      return strings.t("metric.swap") + " " + host.swapPct + "% · " + host.formatGiB(host.swapUsedBytes) + " / " + host.formatGiB(host.swapTotalBytes)
    }
    if (activeTabId === "disk") {
      if (host.diskPresent && host.diskTotalBytes > 0) {
        var dp = strings.t("metric.disk") + " " + host.diskPct + "% · " + host.formatGiB(host.diskUsedBytes) + " / " + host.formatGiB(host.diskTotalBytes)
        return host.diskLimited ? dp + " · " + strings.t("note.diskUserOnly") : dp
      }
      return host.diskLimited ? strings.t("note.diskUserOnly") : strings.t("popup.subtitle")
    }
    if (activeTabId === "battery") {
      if (!host.batteryPresent) return strings.t("metric.battery") + " · " + strings.t("state.unavailable")
      var bp = [strings.t("metric.battery") + " " + host.batteryPct + "%"]
      if (host.batteryStatus) bp.push(host.batteryStatus)
      if (host.batteryPowerW !== null) bp.push(Commons.I18n.formatNumber(Number(host.batteryPowerW), 1) + " W")
      return bp.join(" · ")
    }
    if (activeTabId === "temp") {
      if (!host.tempPresent || host.tempC === null) return strings.t("metric.temp") + " · " + strings.t("state.unavailable")
      return strings.t("metric.temp") + " " + Math.round(Number(host.tempC)) + "°C"
    }
    if (activeTabId === "fan") {
      if (!host.fanPresent) return strings.t("metric.fan") + " · " + strings.t("state.unavailable")
      return strings.t("metric.fan") + " " + host.fanRpm + " RPM · " + host.fanCount + " fan(s)"
    }
    return strings.t("popup.subtitle")
  }

  readonly property var activeGpuProcInfo: {
    if (!host || !isGpuTab) return null
    var map = host.gpuProcById || ({})
    if (map[activeTabId]) return map[activeTabId]
    if (activeTabId === "gpu") return { "state": host.gpuProcState, "rows": host.gpuProcs || [] }
    return null
  }

  readonly property var activeRows: {
    if (!host || !activeTabId) return []
    if (activeTabId === "ram") return host.memProcs || []
    if (activeTabId === "cpu") return host.cpuProcs || []
    if (isGpuTab) return (activeGpuProcInfo && activeGpuProcInfo.rows) ? activeGpuProcInfo.rows : []
    if (activeTabId === "swap") return host.swapProcs || []
    if (activeTabId === "disk") return host.diskProcs || []
    if (activeTabId === "battery") {
      if (!host.batteryPresent) return []
      return [{ "pid": 0, "name": host.batteryName || "BAT", "pct": host.batteryPct, "status": host.batteryStatus || "", "powerW": host.batteryPowerW }]
    }
    if (activeTabId === "temp") return host.tempSensors || []
    if (activeTabId === "fan") return host.fanList || []
    return []
  }

  readonly property bool gpuUsesUtilScale: {
    if (!isGpuTab) return false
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
    if (activeTabId === "battery" || activeTabId === "temp" || activeTabId === "fan") return 100
    var maxVal = 0
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (!r) continue
      var v = 0
      if (activeTabId === "ram") v = Number(r.memBytes) || 0
      else if (activeTabId === "cpu") v = Number(r.cpuPct) || 0
      else if (isGpuTab) v = gpuUsesUtilScale ? (Number(r.gpuPct) || 0) : (Number(r.gpuMemMiB) || 0)
      else if (activeTabId === "swap") v = Number(r.swapBytes) || 0
      else v = (Number(r.readBps) || 0) + (Number(r.writeBps) || 0)
      if (v > maxVal) maxVal = v
    }
    return Math.max(1, maxVal)
  }

  function rowRatio(row) {
    if (!row || topMagnitude <= 0) return 0
    if (activeTabId === "ram") return Math.max(0.04, Math.min(1, (Number(row.memBytes) || 0) / topMagnitude))
    if (activeTabId === "cpu") return Math.max(0.04, Math.min(1, (Number(row.cpuPct) || 0) / topMagnitude))
    if (isGpuTab) {
      var v = gpuUsesUtilScale ? (Number(row.gpuPct) || 0) : (Number(row.gpuMemMiB) || 0)
      return Math.max(0.04, Math.min(1, v / topMagnitude))
    }
    if (activeTabId === "swap") return Math.max(0.04, Math.min(1, (Number(row.swapBytes) || 0) / topMagnitude))
    if (activeTabId === "battery") return Math.max(0.04, Math.min(1, (Number(row.pct) || 0) / 100.0))
    if (activeTabId === "temp") return Math.max(0.04, Math.min(1, (Number(row.tempC) || 0) / 100.0))
    if (activeTabId === "fan") return Math.max(0.04, Math.min(1, (Number(row.pct) || 0) / 100.0))
    return Math.max(0.04, Math.min(1, ((Number(row.readBps) || 0) + (Number(row.writeBps) || 0)) / topMagnitude))
  }

  function rowAbsPct(row) {
    if (!row) return 0
    if (activeTabId === "ram") return Number(row.memPct) || 0
    if (activeTabId === "cpu") return Number(row.cpuPct) || 0
    if (isGpuTab) return Number(row.gpuPct) || 0
    if (activeTabId === "swap") return Number(row.swapPct) || 0
    if (activeTabId === "temp") return Number(row.tempC) || 0
    if (activeTabId === "fan") return Number(row.pct) || 0
    return 0
  }

  onActiveRowsChanged: syncRowsModel(false)
  onActiveTabIdChanged: syncRowsModel(true)
  Component.onCompleted: {
    if (themeColorsFile.text()) root.parseThemeColors(themeColorsFile.text())
    syncRowsModel(true)
  }

  function formatRowPrimary(d) {
    if (!d) return "—"
    if (activeTabId === "ram") return Commons.I18n.formatNumber(Number(d.memPct) || 0, 1) + "%"
    if (activeTabId === "cpu") return Commons.I18n.formatNumber(Number(d.cpuPct) || 0, 1) + "%"
    if (isGpuTab) {
      return (d.gpuPct !== null && d.gpuPct !== undefined) ? (Commons.I18n.formatNumber(Number(d.gpuPct), 1) + "%") : "—"
    }
    if (activeTabId === "swap") {
      return root.host && root.host.swapTotalBytes > 0
        ? Commons.I18n.formatNumber(Number(d.swapPct) || 0, 1) + "%"
        : "—"
    }
    if (activeTabId === "battery") return (Number(d.pct) || 0) + "%"
    if (activeTabId === "temp") return Commons.I18n.formatNumber(Number(d.tempC) || 0, 1) + "°C"
    if (activeTabId === "fan") return (Number(d.rpm) || 0) + " RPM"
    return root.formatRate(d.readBps)
  }

  function formatRowSecondary(d) {
    if (!d) return "—"
    if (activeTabId === "ram") return root.formatBytes(d.memBytes)
    if (activeTabId === "cpu") return String(d.threads || 1)
    if (isGpuTab) {
      return (d.gpuMemMiB !== null && d.gpuMemMiB !== undefined) ? (Math.round(Number(d.gpuMemMiB)) + " MiB") : "—"
    }
    if (activeTabId === "swap") return root.formatBytes(d.swapBytes)
    if (activeTabId === "battery") {
      if (d.powerW !== null && d.powerW !== undefined) return Commons.I18n.formatNumber(Number(d.powerW), 1) + " W"
      return String(d.status || "—")
    }
    if (activeTabId === "temp") {
      var c = Number(d.tempC) || 0
      return c >= 80 ? strings.t("state.hot") : (c >= 65 ? strings.t("state.warm") : strings.t("state.normal"))
    }
    if (activeTabId === "fan") return (Number(d.pct) || 0) + "%"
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
      var itemName = activeTabId === "fan"
        ? (String(r.name || "") + (r.label ? (" · " + String(r.label)) : ""))
        : String(r.name || "")
      var item = {
        pid: Number(r.pid) || 0,
        name: itemName,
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
    if (!activeTabId) return strings.t("empty.noTabs")
    if (activeTabId === "battery") return strings.t("empty.battery")
    if (activeTabId === "temp") return strings.t("empty.temp")
    if (activeTabId === "fan") return strings.t("empty.fan")
    if (!host.hasProcData) return strings.t("empty.collecting")
    if (activeTabId === "ram") return strings.t("empty.memory")
    if (activeTabId === "cpu") return strings.t("empty.cpu")
    if (isGpuTab) {
      var pst = activeGpuProcInfo ? String(activeGpuProcInfo.state || "") : host.gpuProcState
      if (pst === "suspended") return strings.t("empty.gpuSuspended")
      if (pst === "unavailable") return strings.t("empty.gpuUnavailable")
      return strings.t("empty.gpu")
    }
    if (activeTabId === "swap") {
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
        text: root.settingsOpen ? strings.t("settings.subtitle") : strings.t("popup.subtitle")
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

    BorderSurface {
      implicitWidth: Style.space(26)
      implicitHeight: Style.space(26)
      radius: Style.cornerRadius
      color: root.settingsOpen
        ? Util.alpha(root.accentColor, 0.22)
        : (settingsMouse.containsMouse ? Util.alpha(root.textColor, 0.10) : root.cardBg)
      borderSpec: Border.flat(
        root.settingsOpen ? Util.alpha(root.accentColor, 0.48) : root.cardBorder,
        Math.max(1, Style.space(1))
      )

      Shape {
        width: 24
        height: 24
        anchors.centerIn: parent
        preferredRendererType: Shape.CurveRenderer
        transform: Scale {
          origin.x: 12
          origin.y: 12
          xScale: Style.space(14) / 24
          yScale: Style.space(14) / 24
        }

        ShapePath {
          fillColor: "transparent"
          strokeColor: root.settingsOpen ? root.accentColor : root.textColor
          strokeWidth: 1.9
          capStyle: ShapePath.RoundCap
          joinStyle: ShapePath.RoundJoin

          PathSvg {
            path: "M 12 9 A 3 3 0 1 1 11.99 9 Z M 19.4 15 A 1.65 1.65 0 0 0 19.73 16.82 L 19.79 16.88 A 2 2 0 1 1 16.96 19.71 L 16.9 19.65 A 1.65 1.65 0 0 0 15.08 19.32 A 1.65 1.65 0 0 0 14.08 20.83 V 21 A 2 2 0 1 1 10.08 21 V 20.91 A 1.65 1.65 0 0 0 9 19.4 A 1.65 1.65 0 0 0 7.18 19.73 L 7.12 19.79 A 2 2 0 1 1 4.29 16.96 L 4.35 16.9 A 1.65 1.65 0 0 0 4.68 15.08 A 1.65 1.65 0 0 0 3.17 14.08 H 3 A 2 2 0 1 1 3 10.08 H 3.09 A 1.65 1.65 0 0 0 4.6 9 A 1.65 1.65 0 0 0 4.27 7.18 L 4.21 7.12 A 2 2 0 1 1 7.04 4.29 L 7.1 4.35 A 1.65 1.65 0 0 0 8.92 4.68 H 9 A 1.65 1.65 0 0 0 10 3.17 V 3 A 2 2 0 1 1 14 3 V 3.09 A 1.65 1.65 0 0 0 15 4.6 A 1.65 1.65 0 0 0 16.82 4.27 L 16.88 4.21 A 2 2 0 1 1 19.71 7.04 L 19.65 7.1 A 1.65 1.65 0 0 0 19.32 8.92 V 9 A 1.65 1.65 0 0 0 20.83 10 H 21 A 2 2 0 1 1 21 14 H 20.91 A 1.65 1.65 0 0 0 19.4 15 Z"
          }
        }
      }

      MouseArea {
        id: settingsMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.settingsOpen = !root.settingsOpen
      }
    }
  }

  // ---------- Segmented Tab Strip ----------
  BorderSurface {
    visible: !root.settingsOpen && root.tabIds.length > 0
    width: parent.width
    implicitHeight: Style.space(36)
    color: root.cardBg
    radius: Style.cornerRadius
    borderSpec: Border.flat(root.cardBorder, Math.max(1, Style.space(1)))

    Flickable {
      id: tabStripFlick
      anchors.fill: parent
      anchors.margins: Style.space(3)
      clip: true
      contentWidth: Math.max(width, tabRow.implicitWidth)
      contentHeight: height
      flickableDirection: Flickable.HorizontalFlick
      boundsBehavior: Flickable.StopAtBounds

      RowLayout {
        id: tabRow
        width: Math.max(tabStripFlick.width, implicitWidth)
        height: tabStripFlick.height
        spacing: Style.space(3)

        Repeater {
          model: root.tabIds.length

          BorderSurface {
            id: tabDelegate
            required property int index
            readonly property string tabId: root.tabIds[index] || "ram"
            readonly property bool isActive: root.activeTabId === tabId

            Layout.fillWidth: root.tabIds.length <= 6
            Layout.minimumWidth: tabInnerRow.implicitWidth + Style.space(16)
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
              id: tabInnerRow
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
                      path: root.tabSvg(tabDelegate.tabId)
                    }
                  }
                }
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.tabLabel(tabDelegate.tabId)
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
              onClicked: root.activeTabId = tabDelegate.tabId
            }
          }
        }
      }
    }
  }

  // ---------- Processes Container ----------
  BorderSurface {
    visible: !root.settingsOpen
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
          text: root.isSensorTab ? strings.t("popup.sensors") : strings.t("popup.processes")
          color: root.textColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        Text {
          textFormat: Text.PlainText
          text: root.isSensorTab
            ? (root.activeRows.length > 0 ? "(" + root.activeRows.length + ")" : "")
            : (root.host && root.host.totalProcs > 0 ? "(" + root.host.totalProcs + ")" : "")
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
        visible: root.tabIds.length > 0
        width: parent.width
        spacing: Style.space(8)

        Text {
          Layout.fillWidth: true
          Layout.leftMargin: Style.space(8)
          textFormat: Text.PlainText
          text: root.isSensorTab ? strings.t("col.sensor") : strings.t("col.process")
          color: root.dimColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Text {
          visible: !root.isSensorTab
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
          text: {
            if (root.activeTabId === "ram") return strings.t("col.ram") + " ▼"
            if (root.activeTabId === "cpu") return strings.t("col.cpu") + " ▼"
            if (root.isGpuTab) return strings.t("col.gpu") + " ▼"
            if (root.activeTabId === "swap") return strings.t("col.swap") + " ▼"
            if (root.activeTabId === "battery") return strings.t("col.level")
            if (root.activeTabId === "temp") return strings.t("col.temp")
            if (root.activeTabId === "fan") return strings.t("col.speed")
            return strings.t("col.read") + " ▼"
          }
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
          text: {
            if (root.activeTabId === "ram" || root.activeTabId === "swap") return strings.t("col.size")
            if (root.isGpuTab) return strings.t("col.vram")
            if (root.activeTabId === "disk") return strings.t("col.write")
            if (root.activeTabId === "battery") return strings.t("col.power")
            if (root.activeTabId === "temp") return strings.t("col.state")
            if (root.activeTabId === "fan") return strings.t("col.scale")
            return strings.t("col.threads")
          }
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

              // PID (hidden on sensor tabs)
              Text {
                visible: !root.isSensorTab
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

  // ---------- Settings View ----------
  SettingsView {
    visible: root.settingsOpen
    width: parent.width
    host: root.host
    strings: root.strings
    textColor: root.textColor
    dimColor: root.dimColor
    cardBg: root.cardBg
    cardBorder: root.cardBorder
    accentColor: root.accentColor
    cyanColor: root.cyanColor
    greenColor: root.greenColor
    orangeColor: root.orangeColor
    hotColor: root.hotColor
    fontFamily: root.fontFamily
  }
}
