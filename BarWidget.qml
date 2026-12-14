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
  property string gpuBackendUsed: "none"
  property string gpuName: ""
  property var gpuTempC: null
  property var gpuVramUsedMiB: null
  property var gpuVramTotalMiB: null
  property var gpusData: ({})

  property int swapPct: 0
  property real swapUsedBytes: 0
  property real swapTotalBytes: 0

  property int diskPct: 0
  property bool diskPresent: false
  property real diskUsedBytes: 0
  property real diskTotalBytes: 0

  property int batteryPct: 0
  property bool batteryPresent: false
  property string batteryStatus: ""
  property var batteryPowerW: null
  property string batteryName: ""

  property int tempPct: 0
  property bool tempPresent: false
  property var tempC: null
  property var tempSensors: []

  property int fanPct: 0
  property bool fanPresent: false
  property int fanRpm: 0
  property int fanCount: 0
  property var fanList: []

  readonly property var allItemIds: [
    "ram", "cpu", "gpu", "swap", "disk",
    "gpu_nvidia", "gpu_amd_dgpu", "gpu_amd_igpu", "gpu_intel",
    "battery", "temp", "fan"
  ]
  readonly property var gpuItemIds: ["gpu", "gpu_nvidia", "gpu_amd_dgpu", "gpu_amd_igpu", "gpu_intel"]
  readonly property var extraItemIds: ["disk", "battery", "temp", "fan"]

  property var barItemsConfig: defaultBarItems()
  property var capabilityStatus: ({})
  property var testResults: ({})
  property bool probeRunning: false
  property bool _statsRestartPending: false
  property bool _procsRestartPending: false

  readonly property var enabledBarIds: {
    var out = []
    var items = root.barItemsConfig || []
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i].showInBar) out.push(items[i].id)
    }
    return out
  }

  readonly property var enabledTabIds: {
    var out = []
    var items = root.barItemsConfig || []
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i].showInTabs) out.push(items[i].id)
    }
    return out
  }

  readonly property string activeGpuCsv: {
    var seen = ({})
    var out = []
    for (var i = 0; i < root.enabledBarIds.length; i++) {
      var bId = root.enabledBarIds[i]
      if (root.gpuItemIds.indexOf(bId) !== -1 && !seen[bId]) {
        seen[bId] = true
        out.push(bId)
      }
    }
    if (root.popupOpen) {
      for (var j = 0; j < root.enabledTabIds.length; j++) {
        var tId = root.enabledTabIds[j]
        if (root.gpuItemIds.indexOf(tId) !== -1 && !seen[tId]) {
          seen[tId] = true
          out.push(tId)
        }
      }
    }
    return out.length > 0 ? out.join(",") : "none"
  }

  readonly property string activeExtrasCsv: {
    var seen = ({})
    var out = []
    for (var i = 0; i < root.enabledBarIds.length; i++) {
      var bId = root.enabledBarIds[i]
      if (root.extraItemIds.indexOf(bId) !== -1 && !seen[bId]) {
        seen[bId] = true
        out.push(bId)
      }
    }
    if (root.popupOpen) {
      for (var j = 0; j < root.enabledTabIds.length; j++) {
        var tId = root.enabledTabIds[j]
        if (root.extraItemIds.indexOf(tId) !== -1 && !seen[tId]) {
          seen[tId] = true
          out.push(tId)
        }
      }
    }
    return out.join(",")
  }

  readonly property string settingsDirPath: {
    var stateHome = Quickshell.env("XDG_STATE_HOME")
    if (!stateHome) stateHome = Quickshell.env("HOME") + "/.local/state"
    return stateHome + "/omarchy"
  }

  readonly property string settingsFilePath: settingsDirPath + "/theju-bot.sysmon-settings.json"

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
  property var gpuProcById: ({})
  property var memProcs: []
  property var swapProcs: []
  property var diskProcs: []
  property bool diskLimited: false

  onPopupOpenChanged: {
    if (popupOpen) {
      Quickshell.execDetached(["mkdir", "-p", root.settingsDirPath])
      syncWorkerArgs()
    } else {
      hasProcData = false
      popupContent.settingsOpen = false
      syncWorkerArgs()
    }
  }

  function defaultBarItems() {
    return [
      { "id": "ram", "showInBar": true, "showInTabs": true },
      { "id": "cpu", "showInBar": true, "showInTabs": true },
      { "id": "gpu", "showInBar": true, "showInTabs": true },
      { "id": "swap", "showInBar": true, "showInTabs": true },
      { "id": "disk", "showInBar": false, "showInTabs": true },
      { "id": "gpu_nvidia", "showInBar": false, "showInTabs": false },
      { "id": "gpu_amd_dgpu", "showInBar": false, "showInTabs": false },
      { "id": "gpu_amd_igpu", "showInBar": false, "showInTabs": false },
      { "id": "gpu_intel", "showInBar": false, "showInTabs": false },
      { "id": "battery", "showInBar": false, "showInTabs": false },
      { "id": "temp", "showInBar": false, "showInTabs": false },
      { "id": "fan", "showInBar": false, "showInTabs": false }
    ]
  }

  function _cleanPlainMap(obj) {
    var out = ({})
    if (!obj || typeof obj !== "object") return out
    for (var k in obj) {
      var key = String(k)
      var v = obj[k]
      if (v && typeof v === "object" && !Array.isArray(v)) {
        out[key] = {
          "id": String(v.id || key),
          "ok": Boolean(v.ok),
          "status": String(v.status || ""),
          "message": root.sanitizePlain(v.message)
        }
      } else if (typeof v === "string") {
        out[key] = v
      }
    }
    return out
  }

  function normalizeSettings(rawObj) {
    var defaults = defaultBarItems()
    var defBar = ({})
    var defTab = ({})
    for (var d = 0; d < defaults.length; d++) {
      defBar[defaults[d].id] = defaults[d].showInBar
      defTab[defaults[d].id] = defaults[d].showInTabs
    }

    var seen = ({})
    var items = []
    var rawItems = rawObj && Array.isArray(rawObj.items) ? rawObj.items : []
    for (var i = 0; i < rawItems.length; i++) {
      var entry = rawItems[i]
      var id = entry && typeof entry === "object" ? String(entry.id || "") : ""
      if (root.allItemIds.indexOf(id) === -1 || seen[id]) continue
      seen[id] = true
      var barVal = entry.showInBar !== undefined
        ? Boolean(entry.showInBar)
        : (entry.enabled !== undefined ? Boolean(entry.enabled) : Boolean(defBar[id]))
      var tabVal = entry.showInTabs !== undefined
        ? Boolean(entry.showInTabs)
        : Boolean(defTab[id])
      items.push({ "id": id, "showInBar": barVal, "showInTabs": tabVal })
    }
    for (var j = 0; j < root.allItemIds.length; j++) {
      var missingId = root.allItemIds[j]
      if (!seen[missingId]) {
        items.push({ "id": missingId, "showInBar": Boolean(defBar[missingId]), "showInTabs": Boolean(defTab[missingId]) })
      }
    }

    // Migrate legacy v1 gpuBackend preference cleanly once when showInTabs wasn't stored
    if (rawObj && rawObj.version === 1 && typeof rawObj.gpuBackend === "string" && rawObj.gpuBackend !== "auto") {
      var migId = "gpu_" + rawObj.gpuBackend
      for (var m = 0; m < items.length; m++) {
        if (items[m].id === migId) {
          items[m].showInBar = true
          items[m].showInTabs = true
        }
      }
    }

    return {
      "version": 2,
      "items": items,
      "capabilityStatus": _cleanPlainMap(rawObj ? rawObj.capabilityStatus : null)
    }
  }

  function applySettingsObject(rawObj) {
    var norm = normalizeSettings(rawObj)
    var prevGpuCsv = root.activeGpuCsv
    var prevExtras = root.activeExtrasCsv
    root.barItemsConfig = norm.items
    root.capabilityStatus = norm.capabilityStatus
    if (prevGpuCsv !== root.activeGpuCsv || prevExtras !== root.activeExtrasCsv) {
      syncWorkerArgs()
    }
  }

  function loadSettingsText(rawText) {
    var txt = String(rawText || "").trim()
    if (!txt) return
    try {
      applySettingsObject(JSON.parse(txt))
    } catch (e) {}
  }

  function broadcastSettings(payload) {
    var items = root.bar && typeof root.bar.moduleWidgets === "function"
      ? root.bar.moduleWidgets(root.moduleName) : [root]
    if (!items || items.length === 0) items = [root]
    for (var i = 0; i < items.length; i++) {
      if (items[i] && typeof items[i].applySettingsObject === "function") {
        items[i].applySettingsObject(payload)
      }
    }
  }

  function persistSettings(nextObj) {
    var norm = normalizeSettings({
      "version": 2,
      "items": nextObj && nextObj.items !== undefined ? nextObj.items : root.barItemsConfig,
      "capabilityStatus": nextObj && nextObj.capabilityStatus !== undefined ? nextObj.capabilityStatus : root.capabilityStatus
    })
    broadcastSettings(norm)
    Quickshell.execDetached(["mkdir", "-p", root.settingsDirPath])
    settingsFile.setText(JSON.stringify(norm, null, 2) + "\n")
  }

  function setItemBarVisible(id, visible) {
    var list = []
    for (var i = 0; i < root.barItemsConfig.length; i++) {
      var cur = root.barItemsConfig[i]
      list.push({
        "id": cur.id,
        "showInBar": cur.id === id ? Boolean(visible) : Boolean(cur.showInBar),
        "showInTabs": Boolean(cur.showInTabs)
      })
    }
    persistSettings({ "items": list })
  }

  function setItemTabVisible(id, visible) {
    var list = []
    for (var i = 0; i < root.barItemsConfig.length; i++) {
      var cur = root.barItemsConfig[i]
      list.push({
        "id": cur.id,
        "showInBar": Boolean(cur.showInBar),
        "showInTabs": cur.id === id ? Boolean(visible) : Boolean(cur.showInTabs)
      })
    }
    persistSettings({ "items": list })
  }

  function moveItem(id, delta) {
    var list = []
    var idx = -1
    for (var i = 0; i < root.barItemsConfig.length; i++) {
      var cur = root.barItemsConfig[i]
      if (cur.id === id) idx = i
      list.push({
        "id": cur.id,
        "showInBar": Boolean(cur.showInBar),
        "showInTabs": Boolean(cur.showInTabs)
      })
    }
    var target = idx + delta
    if (idx < 0 || target < 0 || target >= list.length) return
    var tmp = list[idx]
    list[idx] = list[target]
    list[target] = tmp
    persistSettings({ "items": list })
  }

  function resetSettings() {
    persistSettings({ "items": defaultBarItems() })
  }

  function broadcastTestResults(map) {
    var items = root.bar && typeof root.bar.moduleWidgets === "function"
      ? root.bar.moduleWidgets(root.moduleName) : [root]
    if (!items || items.length === 0) items = [root]
    for (var i = 0; i < items.length; i++) {
      if (items[i] && "testResults" in items[i]) {
        items[i].testResults = map
      }
    }
  }

  function pruneExpiredTests() {
    var now = Date.now()
    var next = ({})
    var changed = false
    for (var k in root.testResults) {
      var entry = root.testResults[k]
      if (entry && Number(entry.expiresAt) > now) {
        next[k] = entry
      } else {
        changed = true
      }
    }
    if (changed) broadcastTestResults(next)
  }

  function recordTestResult(parsed) {
    if (!parsed || !parsed.id) return
    var tid = String(parsed.id)
    var now = Date.now()
    var nextRes = ({})
    for (var k in root.testResults) {
      if (root.testResults[k] && Number(root.testResults[k].expiresAt) > now) {
        nextRes[k] = root.testResults[k]
      }
    }
    nextRes[tid] = {
      "id": tid,
      "ok": Boolean(parsed.ok),
      "status": String(parsed.status || ""),
      "message": root.sanitizePlain(parsed.message),
      "expiresAt": now + 8000
    }
    broadcastTestResults(nextRes)
    var nextCap = ({})
    for (var ck in root.capabilityStatus) nextCap[ck] = root.capabilityStatus[ck]
    if (parsed.status) nextCap[tid] = String(parsed.status)
    persistSettings({ "capabilityStatus": nextCap })
  }

  function syncWorkerArgs() {
    if (root.isPrimary) {
      if (statsProc.running) {
        root._statsRestartPending = true
        statsProc.running = false
      } else {
        statsProc.running = true
      }
    }
    if (root.popupOpen) {
      if (procListProc.running) {
        root._procsRestartPending = true
        procListProc.running = false
      } else {
        procListProc.running = true
      }
    } else if (procListProc.running) {
      root._procsRestartPending = false
      procListProc.running = false
    }
  }

  function probeCapabilities() {
    if (root.probeRunning) return
    root.probeRunning = true
    probeProc.running = false
    Qt.callLater(function() { probeProc.running = true })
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
    if (d.gpuBackendUsed !== undefined) root.gpuBackendUsed = String(d.gpuBackendUsed || "none")
    if (d.gpuName !== undefined) root.gpuName = root.sanitizePlain(d.gpuName)
    root.gpuTempC = d.gpuTempC !== undefined ? d.gpuTempC : null
    root.gpuVramUsedMiB = d.gpuVramUsedMiB !== undefined ? d.gpuVramUsedMiB : null
    root.gpuVramTotalMiB = d.gpuVramTotalMiB !== undefined ? d.gpuVramTotalMiB : null
    if (d.gpus !== undefined && typeof d.gpus === "object") root.gpusData = d.gpus
    if (d.swapPct !== undefined) root.swapPct = Math.max(0, Math.min(100, Number(d.swapPct) || 0))
    if (d.swapUsedBytes !== undefined) root.swapUsedBytes = Number(d.swapUsedBytes) || 0
    if (d.swapTotalBytes !== undefined) root.swapTotalBytes = Number(d.swapTotalBytes) || 0
    if (d.diskPresent !== undefined) root.diskPresent = Boolean(d.diskPresent)
    if (d.diskPct !== undefined) root.diskPct = Math.max(0, Math.min(100, Number(d.diskPct) || 0))
    if (d.diskUsedBytes !== undefined) root.diskUsedBytes = Number(d.diskUsedBytes) || 0
    if (d.diskTotalBytes !== undefined) root.diskTotalBytes = Number(d.diskTotalBytes) || 0
    if (d.batteryPresent !== undefined) root.batteryPresent = Boolean(d.batteryPresent)
    if (d.batteryPct !== undefined) root.batteryPct = Math.max(0, Math.min(100, Number(d.batteryPct) || 0))
    if (d.batteryStatus !== undefined) root.batteryStatus = root.sanitizePlain(d.batteryStatus)
    if (d.batteryName !== undefined) root.batteryName = root.sanitizePlain(d.batteryName)
    root.batteryPowerW = d.batteryPowerW !== undefined ? d.batteryPowerW : null
    if (d.tempPresent !== undefined) root.tempPresent = Boolean(d.tempPresent)
    if (d.tempPct !== undefined) root.tempPct = Math.max(0, Math.min(100, Number(d.tempPct) || 0))
    root.tempC = d.tempC !== undefined ? d.tempC : null
    if (d.tempSensors !== undefined) root.tempSensors = d.tempSensors || []
    if (d.fanPresent !== undefined) root.fanPresent = Boolean(d.fanPresent)
    if (d.fanPct !== undefined) root.fanPct = Math.max(0, Math.min(100, Number(d.fanPct) || 0))
    if (d.fanRpm !== undefined) root.fanRpm = Number(d.fanRpm) || 0
    if (d.fanCount !== undefined) root.fanCount = Number(d.fanCount) || 0
    if (d.fanList !== undefined) root.fanList = d.fanList || []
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
    if (items && items.length > 0 && items[0] && items[0] !== root) {
      if (items[0].lastSnapshot) root.applySnapshot(items[0].lastSnapshot)
      root.applySettingsObject({
        "version": 2,
        "items": items[0].barItemsConfig,
        "capabilityStatus": items[0].capabilityStatus
      })
      root.testResults = items[0].testResults || ({})
    }
  }

  function gpuEntryFor(id) {
    var map = root.gpusData || ({})
    if (map[id]) return map[id]
    if (id === "gpu") {
      return {
        "gpuPct": root.gpuPct,
        "gpuPresent": root.gpuPresent,
        "gpuState": root.gpuState,
        "gpuBackendUsed": root.gpuBackendUsed,
        "gpuName": root.gpuName,
        "gpuTempC": root.gpuTempC,
        "gpuVramUsedMiB": root.gpuVramUsedMiB,
        "gpuVramTotalMiB": root.gpuVramTotalMiB
      }
    }
    return null
  }

  function gpuLabelFor(id) {
    if (id === "gpu_nvidia") return strings.t("gpu.nvidia")
    if (id === "gpu_amd_dgpu") return strings.t("gpu.amdDgpu")
    if (id === "gpu_amd_igpu") return strings.t("gpu.amdIgpu")
    if (id === "gpu_intel") return strings.t("gpu.intel")
    return strings.t("metric.gpu")
  }

  function buildGpuMetric(id) {
    var g = gpuEntryFor(id)
    if (!g) {
      return { "pct": 0, "unavailable": true, "dimmed": true }
    }
    var unavail = String(g.gpuState || "unavailable") !== "ok"
    return {
      "pct": unavail ? 0 : Math.max(0, Math.min(100, Number(g.gpuPct) || 0)),
      "unavailable": unavail,
      "dimmed": unavail
    }
  }

  readonly property var metricsById: ({
    "ram": { "pct": root.ramPct, "unavailable": false, "dimmed": false },
    "cpu": { "pct": root.cpuPct, "unavailable": false, "dimmed": false },
    "gpu": buildGpuMetric("gpu"),
    "gpu_nvidia": buildGpuMetric("gpu_nvidia"),
    "gpu_amd_dgpu": buildGpuMetric("gpu_amd_dgpu"),
    "gpu_amd_igpu": buildGpuMetric("gpu_amd_igpu"),
    "gpu_intel": buildGpuMetric("gpu_intel"),
    "swap": {
      "pct": root.swapTotalBytes > 0 ? root.swapPct : 0,
      "unavailable": root.swapTotalBytes <= 0,
      "dimmed": root.swapTotalBytes <= 0
    },
    "disk": {
      "pct": root.diskPresent ? root.diskPct : 0,
      "unavailable": !root.diskPresent,
      "dimmed": !root.diskPresent
    },
    "battery": {
      "pct": root.batteryPresent ? root.batteryPct : 0,
      "unavailable": !root.batteryPresent,
      "dimmed": !root.batteryPresent
    },
    "temp": {
      "pct": root.tempPresent ? root.tempPct : 0,
      "unavailable": !root.tempPresent,
      "dimmed": !root.tempPresent
    },
    "fan": {
      "pct": root.fanPresent ? root.fanPct : 0,
      "unavailable": !root.fanPresent,
      "dimmed": !root.fanPresent
    }
  })

  function gpuDetailLine(id) {
    var lbl = gpuLabelFor(id)
    var g = gpuEntryFor(id)
    if (!g) return lbl + ": " + strings.t("state.unavailable")
    if (g.gpuState === "suspended") return lbl + ": " + strings.t("state.suspended")
    if (!g.gpuPresent || g.gpuState === "unavailable") return lbl + ": " + strings.t("state.unavailable")
    var parts = [lbl + ": " + (Number(g.gpuPct) || 0) + "%"]
    if (g.gpuVramUsedMiB !== null && g.gpuVramTotalMiB !== null) {
      parts.push(Math.round(Number(g.gpuVramUsedMiB)) + " / " + Math.round(Number(g.gpuVramTotalMiB)) + " MiB")
    }
    if (g.gpuTempC !== null) parts.push(Math.round(Number(g.gpuTempC)) + "°C")
    return parts.join(" · ")
  }

  function detailLineById(id) {
    if (id === "ram") {
      return strings.t("metric.ram") + ": "
        + (root.ramTotalBytes > 0 ? root.formatGiB(root.ramUsedBytes) + " / " + root.formatGiB(root.ramTotalBytes) + " (" + root.ramPct + "%)" : root.ramPct + "%")
    }
    if (id === "cpu") {
      var parts = [strings.t("metric.cpu") + ": " + root.cpuPct + "%"]
      if (root.cpuFreqMhz !== null) parts.push(Commons.I18n.formatNumber(Number(root.cpuFreqMhz) / 1000, 2) + " GHz")
      if (root.cpuTempC !== null) parts.push(Math.round(Number(root.cpuTempC)) + "°C")
      return parts.join(" · ")
    }
    if (root.gpuItemIds.indexOf(id) !== -1) return gpuDetailLine(id)
    if (id === "swap") {
      return strings.t("metric.swap") + ": "
        + (root.swapTotalBytes > 0 ? root.formatGiB(root.swapUsedBytes) + " / " + root.formatGiB(root.swapTotalBytes) + " (" + root.swapPct + "%)" : strings.t("state.disabled"))
    }
    if (id === "disk") {
      return strings.t("metric.disk") + ": "
        + (root.diskPresent && root.diskTotalBytes > 0 ? root.formatGiB(root.diskUsedBytes) + " / " + root.formatGiB(root.diskTotalBytes) + " (" + root.diskPct + "%)" : strings.t("state.unavailable"))
    }
    if (id === "battery") {
      if (!root.batteryPresent) return strings.t("metric.battery") + ": " + strings.t("state.unavailable")
      var bparts = [strings.t("metric.battery") + ": " + root.batteryPct + "%"]
      if (root.batteryStatus) bparts.push(root.batteryStatus)
      if (root.batteryPowerW !== null) bparts.push(Commons.I18n.formatNumber(Number(root.batteryPowerW), 1) + " W")
      return bparts.join(" · ")
    }
    if (id === "temp") {
      if (!root.tempPresent || root.tempC === null) return strings.t("metric.temp") + ": " + strings.t("state.unavailable")
      return strings.t("metric.temp") + ": " + Math.round(Number(root.tempC)) + "°C"
    }
    if (id === "fan") {
      if (!root.fanPresent) return strings.t("metric.fan") + ": " + strings.t("state.unavailable")
      return strings.t("metric.fan") + ": " + root.fanRpm + " RPM (" + root.fanCount + ")"
    }
    return ""
  }

  readonly property string activeTooltipText: {
    var ids = root.enabledBarIds
    if (!ids || ids.length === 0) return strings.t("popup.title") + "\n" + strings.t("tooltip.hint")
    var body = ""
    if (hoveredIndex >= 0 && hoveredIndex < ids.length) {
      body = detailLineById(ids[hoveredIndex])
    } else {
      var lines = []
      for (var i = 0; i < ids.length; i++) lines.push(detailLineById(ids[i]))
      body = lines.join("\n")
    }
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
  readonly property color warnRingColor: Util.mix(Commons.Color.warning, fg, 0.18)
  readonly property color critRingColor: Util.mix(Commons.Color.urgent, fg, 0.14)
  readonly property real ringSize: Style.bar.iconCanvas

  function ringColorFor(pct, unavailable) {
    if (unavailable) return root.fg
    var v = Number(pct) || 0
    if (v > 89) return root.critRingColor
    if (v > 75) return root.warnRingColor
    return root.fg
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Component.onCompleted: Qt.callLater(root.syncFromPrimary)
  onBarChanged: Qt.callLater(root.syncFromPrimary)

  FileView {
    id: settingsFile
    path: root.settingsFilePath
    atomicWrites: true
    watchChanges: true
    printErrors: false
    onLoaded: root.loadSettingsText(text())
    onFileChanged: reload()
  }

  Process {
    id: statsProc
    running: root.isPrimary
    command: ["python3", "-u", root.pluginDir + "/bin/sysmon.py", "--watch", "2", "--gpu", root.activeGpuCsv, "--extras", root.activeExtrasCsv]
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
    onRunningChanged: {
      if (!running && root._statsRestartPending) {
        root._statsRestartPending = false
        Qt.callLater(function() { if (root.isPrimary) statsProc.running = true })
      }
    }
  }

  Process {
    id: procListProc
    running: root.popupOpen
    command: ["python3", "-u", root.pluginDir + "/bin/proclist.py", "--watch", "1.5", "--gpu", root.activeGpuCsv]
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
          if (p.gpuById !== undefined && typeof p.gpuById === "object") root.gpuProcById = p.gpuById
          if (p.memory !== undefined) root.memProcs = p.memory || []
          if (p.swap !== undefined) root.swapProcs = p.swap || []
          if (p.disk !== undefined) root.diskProcs = p.disk || []
          if (p.diskLimited !== undefined) root.diskLimited = Boolean(p.diskLimited)
          root.hasProcData = true
        } catch (e) {}
      }
    }
    onRunningChanged: {
      if (!running && root._procsRestartPending) {
        root._procsRestartPending = false
        Qt.callLater(function() { if (root.popupOpen) procListProc.running = true })
      }
    }
  }

  Process {
    id: probeProc
    running: false
    command: ["python3", "-u", root.pluginDir + "/bin/sysmon.py", "--probe"]
    stdout: SplitParser {
      onRead: function(line) {
        var trimmed = String(line || "").trim()
        if (!trimmed) return
        try {
          var caps = JSON.parse(trimmed)
          root.persistSettings({ "capabilityStatus": caps })
          root.probeRunning = false
        } catch (e) {}
      }
    }
    onRunningChanged: {
      if (!running) root.probeRunning = false
    }
  }

  Timer {
    id: testExpireTimer
    interval: 1000
    repeat: true
    running: root.isPrimary && Object.keys(root.testResults || ({})).length > 0
    onTriggered: root.pruneExpiredTests()
  }

  IpcHandler {
    target: "theju-bot.sysmon"
    function open() { root.open() }
    function close() { root.close() }
    function toggle() { root.togglePanel() }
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
      columns: root.vertical ? 1 : Math.max(1, root.enabledBarIds.length)
      rowSpacing: Style.space(6)
      columnSpacing: Style.space(8)

      RingGauge {
        visible: root.enabledBarIds.length === 0
        pct: 100
        iconKind: "monitor"
        fontFamily: root.fontFamily
        activeColor: root.fg
        trackColor: root.activeTrack
        textColor: root.fg
        ringSize: root.ringSize
        fontSize: Style.font.body
        vertical: root.vertical
        hideLabel: true
        Layout.alignment: Qt.AlignCenter
      }

      Repeater {
        model: root.enabledBarIds.length

        Item {
          required property int index
          readonly property string itemId: root.enabledBarIds[index] || "ram"
          readonly property var metricEntry: root.metricsById[itemId] || ({ "pct": 0, "unavailable": true, "dimmed": true })
          implicitWidth: gauge.implicitWidth
          implicitHeight: gauge.implicitHeight
          Layout.alignment: Qt.AlignCenter

          RingGauge {
            id: gauge
            pct: metricEntry.pct
            iconKind: itemId
            fontFamily: root.fontFamily
            activeColor: root.ringColorFor(metricEntry.pct, metricEntry.unavailable)
            trackColor: root.activeTrack
            textColor: root.fg
            ringSize: root.ringSize
            fontSize: Style.font.body
            vertical: root.vertical
            dimmed: Boolean(metricEntry.dimmed)
            unavailable: Boolean(metricEntry.unavailable)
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
