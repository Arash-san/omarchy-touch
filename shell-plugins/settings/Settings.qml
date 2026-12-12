import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Crypto.js" as Crypto

// Native Omarchy 4.6 Settings Plugin (arash.settings)
// Clean, minimal, touch-first Settings UI for everything a user cares about in Omarchy:
//   - Lock & Security: Fingerprints (iOS/Android-style animated scanner + custom names),
//                      9-Dot Android Pattern, Touch PIN, Password mode
//   - Display & Theme: Brightness, synced Night Light, Omarchy Themes, Wallpaper
//   - Touch & Layout:  Workspace layout, Touch Keyboard, Do Not Disturb
//   - Network & System: Wi-Fi, Bluetooth, Audio, Battery, Power
Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool open: false
  property string activeTab: "lock"   // lock | display | touch | system

  readonly property bool sessionLocked: !!(shell && shell.sessionLocked)
  readonly property color fg: Commons.Color.popups.text
  readonly property color bg: Commons.Color.popups.background
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: Commons.Color.urgent
  readonly property color muted: Util.alpha(fg, 0.56)
  readonly property color subtle: Util.alpha(fg, 0.08)
  readonly property color hairline: Util.alpha(fg, 0.16)
  readonly property color popupBorder: Commons.Color.popups.border
  readonly property int bw: Math.max(1, Style.normalBorderWidth)
  readonly property int cr: Style.cornerRadius
  readonly property int itemCr: Math.max(0, Math.min(Style.cornerRadius, 6))
  readonly property string mono: Style.font.family
  readonly property string home: Quickshell.env("HOME")
  readonly property string lockConfigPath: home + "/.config/omarchy-touch/lock.json"
  readonly property string fpLabelsPath: home + "/.config/omarchy-touch/fingerprints.json"

  // Live first-party service bindings (zero drift with top bar & control center!)
  readonly property var nightlightService: shell ? shell.firstPartyServiceFor("omarchy.nightlight") : null
  readonly property bool nightOn: nightlightService ? nightlightService.enabled : false

  // Live Networking / Bluetooth / Audio / Battery
  readonly property bool wifiOn: Networking.wifiEnabled
  readonly property var netDevices: Networking.devices ? Networking.devices.values : []
  readonly property string wifiSsid: {
    for (var i = 0; i < netDevices.length; i++) {
      var d = netDevices[i]
      if (!d || d.type !== DeviceType.Wifi || !d.connected) continue
      var nets = d.networks ? d.networks.values : []
      for (var j = 0; j < nets.length; j++) if (nets[j] && nets[j].connected) return String(nets[j].name || "")
    }
    return ""
  }
  readonly property var btAdapter: Bluetooth.defaultAdapter
  readonly property bool btOn: btAdapter ? btAdapter.enabled : false
  readonly property var sink: Pipewire.defaultAudioSink
  PwObjectTracker { objects: root.sink ? [root.sink] : [] }
  readonly property bool soundMuted: sink && sink.audio ? sink.audio.muted : false
  readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
  readonly property var battery: UPower.displayDevice
  readonly property int batteryPct: {
    if (!battery || !battery.isPresent) return -1
    var p = Number(battery.percentage)
    return Math.round(p <= 1 ? p * 100 : p)
  }
  readonly property bool charging: !!(battery && battery.isPresent && !UPower.onBattery)

  // Monochrome Nerd Font glyphs
  readonly property string icSettings:    String.fromCodePoint(0xf0493)
  readonly property string icLock:        String.fromCodePoint(0xf033e)
  readonly property string icFinger:      String.fromCodePoint(0xf0237)
  readonly property string icDisplay:     String.fromCodePoint(0xf0379)
  readonly property string icTouch:       String.fromCodePoint(0xf030c)
  readonly property string icSystem:      String.fromCodePoint(0xf0425)
  readonly property string icClose:       String.fromCodePoint(0xf0156)
  readonly property string icNight:       String.fromCodePoint(0xf186)
  readonly property string icBright:      String.fromCodePoint(0xf185)
  readonly property string icWifi:        String.fromCodePoint(0xf05a9)
  readonly property string icBt:          String.fromCodePoint(0xf00af)
  readonly property string icAudio:       String.fromCodePoint(0xf057e)
  readonly property string icMute:        String.fromCodePoint(0xf0581)
  readonly property string icDelete:      String.fromCodePoint(0xf01b4)
  readonly property string icEdit:        String.fromCodePoint(0xf03eb)
  readonly property string icPlus:        String.fromCodePoint(0xf0415)
  readonly property string icRefresh:     String.fromCodePoint(0xf0450)
  readonly property string icPattern:     String.fromCodePoint(0xf0e50)

  // ---- Lock Config State (~/.config/omarchy-touch/lock.json) ----
  property string lockDefaultMode: "password"
  property string patternSalt: ""
  property string patternHash: ""
  property string pinSalt: ""
  property string pinHash: ""
  property int    pinLength: 4
  readonly property bool hasPattern: patternHash.length > 0
  readonly property bool hasPin: pinHash.length > 0

  // Pattern setup state
  property string patternStage: "idle"   // idle | draw | confirm
  property string patternFirst: ""
  property string patternFeedback: ""
  property bool   patternError: false

  // PIN setup state
  property string pinStage: "idle"       // idle | enter | confirm
  property string pinBuffer: ""
  property string pinFirst: ""
  property string pinFeedback: ""
  property bool   pinError: false

  // ---- User-Friendly Fingerprint State (auto-slotted + custom names!) ----
  readonly property var fpSlotPool: [
    "right-index-finger", "right-thumb", "left-index-finger", "left-thumb",
    "right-middle-finger", "left-middle-finger", "right-ring-finger",
    "left-ring-finger", "right-little-finger", "left-little-finger"
  ]
  property string fpDeviceName: ""
  property var    fpEnrolledSlots: []
  property var    fpLabels: ({})          // { "right-index-finger": "Fingerprint 1", ... }
  property string fpRenamingSlot: ""
  property string fpRenameDraft: ""
  property string fpWizardStage: "idle"   // idle | scanning | done | verify
  property string fpActiveSlot: ""
  property int    fpProgress: 0
  property int    fpTotalStages: 40
  property bool   fpErrorFlash: false
  property string fpHeadline: ""
  property string fpHint: ""

  // ---- Display / Themes / System State ----
  property int    brightness: 60
  property string monitorName: ""
  property var    themesList: []
  property string currentTheme: ""
  property string sysInfo: ""
  property bool   dnd: false

  onSessionLockedChanged: if (sessionLocked) open = false
  onOpenChanged: {
    if (open) refreshAll()
    else {
      stopFpProcesses()
      fpWizardStage = "idle"
      fpRenamingSlot = ""
      patternStage = "idle"
      pinStage = "idle"
    }
  }

  function refreshAll() {
    lockConfigView.reload()
    tabletConfView.reload()
    shellConfView.reload()
    fpLabelsView.reload()
    if (!monitorProc.running) monitorProc.running = true
    if (!themesProc.running) themesProc.running = true
    if (!sysInfoProc.running) sysInfoProc.running = true
    refreshFingerprint()
  }

  function saveLockConfig() {
    var payload = JSON.stringify({
      defaultMode: root.lockDefaultMode,
      patternSalt: root.patternSalt,
      patternHash: root.patternHash,
      pinSalt: root.pinSalt,
      pinHash: root.pinHash,
      pinLength: root.pinLength
    }, null, 2)
    saveLockProc.exec([
      "bash", "-c",
      "mkdir -p \"$1\" && umask 077 && printf '%s\\n' \"$2\" > \"$1/lock.json\"",
      "_", root.home + "/.config/omarchy-touch", payload
    ])
  }

  function saveFpLabels() {
    var payload = JSON.stringify(root.fpLabels || {}, null, 2)
    saveFpLabelsProc.exec([
      "bash", "-c",
      "mkdir -p \"$1\" && printf '%s\\n' \"$2\" > \"$1/fingerprints.json\"",
      "_", root.home + "/.config/omarchy-touch", payload
    ])
  }

  function fpDisplayName(slot, index) {
    if (root.fpLabels && root.fpLabels[slot] && String(root.fpLabels[slot]).trim().length > 0) {
      return String(root.fpLabels[slot]).trim()
    }
    return "Fingerprint " + (index + 1)
  }

  function nextFreeFpSlot() {
    for (var i = 0; i < fpSlotPool.length; i++) {
      if (fpEnrolledSlots.indexOf(fpSlotPool[i]) < 0) return fpSlotPool[i]
    }
    return ""
  }

  function refreshFingerprint() {
    if (!fpListProc.running) fpListProc.running = true
  }

  function stopFpProcesses() {
    if (fpEnrollProc.running) fpEnrollProc.running = false
    if (fpVerifyProc.running) fpVerifyProc.running = false
  }

  function startAddFingerprint() {
    var slot = nextFreeFpSlot()
    if (!slot) {
      fpHeadline = "Maximum fingerprints reached"
      fpHint = "Delete an existing fingerprint before adding another."
      return
    }
    stopFpProcesses()
    fpRenamingSlot = ""
    fpActiveSlot = slot
    fpProgress = 0
    fpErrorFlash = false
    fpWizardStage = "scanning"
    fpHeadline = "Scan your finger"
    fpHint = "Rest and lift your finger on the power-button sensor repeatedly."
    fpEnrollProc.command = ["stdbuf", "-oL", "fprintd-enroll", "-f", slot]
    fpEnrollProc.running = true
  }

  function startTestFingerprint() {
    stopFpProcesses()
    fpRenamingSlot = ""
    fpErrorFlash = false
    fpWizardStage = "verify"
    fpHeadline = "Test fingerprint"
    fpHint = "Touch the power-button sensor to verify a match."
    fpVerifyProc.command = ["stdbuf", "-oL", "fprintd-verify"]
    fpVerifyProc.running = true
  }

  function deleteFingerprintSlot(slot) {
    stopFpProcesses()
    var nextLabels = Object.assign({}, root.fpLabels)
    delete nextLabels[slot]
    root.fpLabels = nextLabels
    saveFpLabels()
    if (fpEnrolledSlots.length <= 1) {
      fpDeleteProc.command = ["bash", "-c", "fprintd-delete \"$USER\" 2>&1 || true"]
    } else {
      fpDeleteProc.command = ["bash", "-c", "fprintd-delete \"$USER\" -f \"$1\" 2>&1 || fprintd-delete \"$USER\" 2>&1 || true", "_", slot]
    }
    fpDeleteProc.running = true
  }

  function commitRename(slot, newName) {
    var trimmed = String(newName || "").trim()
    if (trimmed.length > 0) {
      var nextLabels = Object.assign({}, root.fpLabels)
      nextLabels[slot] = trimmed
      root.fpLabels = nextLabels
      saveFpLabels()
    }
    fpRenamingSlot = ""
    fpRenameDraft = ""
  }

  // SETTINGS_MORE
  // ---- Tablet settings (read by arash.tablet and by the lock screen) ----
  property string kbdAvoid: "move"     // move | room
  property string kbdSize: "small"     // small | medium | large
  property bool   kbdAuto: true
  property bool   kbdDevRow: true
  property int    dozeAfter: 60        // seconds of dark lock screen before deep sleep; 0 = never
  property int    idleLock: 0          // seconds without input before it locks; 0 = never
  property int    blankMs: 300000      // how long the lock screen stays lit
  property bool   penHoldClick: false  // pen: press and hold = right click (holds the tip back); off = instant ink

  function setTablet(key, value) {
    root[key] = value
    var payload = JSON.stringify({
      kbdAvoid: root.kbdAvoid,
      kbdSize: root.kbdSize,
      kbdAuto: root.kbdAuto,
      kbdDevRow: root.kbdDevRow,
      dozeAfter: root.dozeAfter,
      penHoldClick: root.penHoldClick
    }, null, 2)
    saveTabletProc.exec([
      "bash", "-c",
      "mkdir -p \"$1\" && printf '%s\\n' \"$2\" > \"$1/tablet.json.new\" && mv \"$1/tablet.json.new\" \"$1/tablet.json\"",
      "_", root.home + "/.config/omarchy-touch", payload
    ])
    // the pen plugin takes it at once; hyprland.lua reads tablet.json at the next start
    if (key === "penHoldClick")
      penProc.exec(["hyprctl", "eval", "hl.config({ plugin = { stylus = { hold_click = " + (value ? "true" : "false") + " } } })"])
  }

  function setIdleLock(seconds) {
    root.idleLock = seconds
    shellConfProc.exec(["/usr/local/bin/omarchy-tablet-set", "idle-lock", String(seconds)])
  }

  function setBlankMs(ms) {
    root.blankMs = ms
    blankProc.exec(["omarchy-shell", "lock", "setBlankDelay", String(ms)])
  }

  Process { id: saveTabletProc }
  Process { id: penProc }
  Process { id: shellConfProc }
  Process { id: blankProc }

  FileView {
    id: tabletConfView
    path: root.home + "/.config/omarchy-touch/tablet.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var c = JSON.parse(text())
        if (c.kbdAvoid === "move" || c.kbdAvoid === "room") root.kbdAvoid = c.kbdAvoid
        if (c.kbdSize === "small" || c.kbdSize === "medium" || c.kbdSize === "large") root.kbdSize = c.kbdSize
        if (typeof c.kbdAuto === "boolean") root.kbdAuto = c.kbdAuto
        if (typeof c.kbdDevRow === "boolean") root.kbdDevRow = c.kbdDevRow
        if (typeof c.dozeAfter === "number") root.dozeAfter = c.dozeAfter
        if (typeof c.penHoldClick === "boolean") root.penHoldClick = c.penHoldClick
      } catch (e) {}
    }
  }

  FileView {
    id: shellConfView
    path: root.home + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var obj = JSON.parse(text())
        root.idleLock = (obj.idle && obj.idle.lock !== undefined) ? (Number(obj.idle.lock) || 0) : 300
        var list = obj.plugins || []
        for (var i = 0; i < list.length; i++) {
          if (list[i] && list[i].id === "io.github.sirjul1337.lock-explorer" && list[i].blankMs !== undefined)
            root.blankMs = Number(list[i].blankMs) || root.blankMs
        }
      } catch (e) {}
    }
  }

  // ---- FileViews & Processes ----
  FileView {
    id: lockConfigView
    path: root.lockConfigPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var obj = JSON.parse(text())
        root.lockDefaultMode = obj.defaultMode || "password"
        root.patternSalt = obj.patternSalt || ""
        root.patternHash = obj.patternHash || ""
        root.pinSalt = obj.pinSalt || ""
        root.pinHash = obj.pinHash || ""
        root.pinLength = obj.pinLength || 4
      } catch (e) {}
    }
  }

  FileView {
    id: fpLabelsView
    path: root.fpLabelsPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { root.fpLabels = JSON.parse(text()) || {} } catch (e) { root.fpLabels = {} }
    }
  }

  FileView {
    id: dndView
    path: (Quickshell.env("XDG_STATE_HOME") || (root.home + "/.local/state")) + "/omarchy/notifications/quiet.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { try { root.dnd = JSON.parse(text()).dnd === true } catch (e) { root.dnd = false } }
  }

  Process { id: saveLockProc }
  Process { id: saveFpLabelsProc }

  Process {
    id: monitorProc
    command: ["omarchy-monitor-state"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var lines = String(text || "").split("\n")
        var b = parseInt(String(lines[0] || "").trim(), 10)
        if (!isNaN(b)) root.brightness = Math.max(5, Math.min(100, b))
        root.monitorName = String(lines[5] || "").trim()
      }
    }
  }

  Process { id: brightnessProc }
  Timer {
    id: brightnessDebounce
    interval: 90
    onTriggered: {
      var cmd = ["omarchy-brightness-display", "--no-osd"]
      if (root.monitorName !== "") cmd = cmd.concat(["--monitor", root.monitorName])
      brightnessProc.command = cmd.concat([root.brightness + "%"])
      brightnessProc.running = true
    }
  }

  Process {
    id: themesProc
    command: ["bash", "-c", "cur=$(cat \"$HOME/.config/omarchy/current/theme.name\" 2>/dev/null || basename \"$(readlink -f \"$HOME/.config/omarchy/current/theme\" 2>/dev/null)\" 2>/dev/null); echo \"CUR:$cur\"; ls -1 /usr/share/omarchy/themes 2>/dev/null | sort"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var lines = String(text || "").split("\n")
        var arr = []
        for (var i = 0; i < lines.length; i++) {
          var l = lines[i].trim()
          if (!l) continue
          if (l.startsWith("CUR:")) root.currentTheme = l.slice(4).trim()
          else arr.push(l)
        }
        root.themesList = arr
      }
    }
  }

  Process {
    id: sysInfoProc
    command: ["bash", "-c", "printf '%s\\n%s\\n%s\\n' \"$(uname -r)\" \"$(uptime -p 2>/dev/null || echo up)\" \"$(free -h | awk '/Mem:/ {print $3 \" / \" $2}')\""]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var lines = String(text || "").trim().split("\n")
        root.sysInfo = "Kernel " + (lines[0] || "") + "  ·  RAM " + (lines[2] || "") + "  ·  " + (lines[1] || "")
      }
    }
  }

  Process {
    id: fpListProc
    command: ["bash", "-c", "fprintd-list \"$USER\" 2>&1 || true"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var out = String(text || "")
        var devMatch = out.match(/Fingerprints for user .* on ([^:\n]+):/i) || out.match(/found\s+\d+\s+devices[\s\S]*?-\s+([^\n]+)/i)
        if (devMatch) {
          root.fpDeviceName = devMatch[1].trim()
        } else if (out.indexOf("No devices available") >= 0 || out.indexOf("not found") >= 0) {
          root.fpDeviceName = ""
        }
        var slots = []
        var lines = out.split("\n")
        for (var i = 0; i < lines.length; i++) {
          var m = lines[i].match(/^\s*-\s+(?:#\d+:\s*)?((?:left|right)-[a-z-]+)\s*$/)  // fprintd prints " - #0: right-index-finger"
          if (m) slots.push(m[1])
        }
        root.fpEnrolledSlots = slots
      }
    }
  }

  Timer {
    id: fpErrorClearTimer
    interval: 450
    onTriggered: root.fpErrorFlash = false
  }

  Process {
    id: fpEnrollProc
    stdout: SplitParser {
      onRead: data => {
        var l = String(data || "").trim()
        if (!l) return
        if (l.indexOf("enroll-stage-passed") >= 0) {
          root.fpErrorFlash = false
          root.fpProgress = Math.min(root.fpTotalStages, root.fpProgress + 1)
          fpScanner.triggerPulse()
          var pct = Math.round((root.fpProgress / Math.max(1, root.fpTotalStages)) * 100)
          if (pct < 55) {
            root.fpHeadline = "Keep going  ·  " + pct + "%"
            root.fpHint = "Lift and rest your finger flat on the power-button sensor."
          } else {
            root.fpHeadline = "Adjust your grip  ·  " + pct + "%"
            root.fpHint = "Slightly shift your finger to capture the edges."
          }
        } else if (l.indexOf("enroll-completed") >= 0) {
          root.fpErrorFlash = false
          root.fpProgress = root.fpTotalStages
          fpScanner.triggerPulse()
          root.fpWizardStage = "done"
          var nextIdx = root.fpEnrolledSlots.length + 1
          var defaultName = "Fingerprint " + nextIdx
          var nextLabels = Object.assign({}, root.fpLabels)
          if (!nextLabels[root.fpActiveSlot]) nextLabels[root.fpActiveSlot] = defaultName
          root.fpLabels = nextLabels
          root.saveFpLabels()
          root.fpRenameDraft = nextLabels[root.fpActiveSlot]
          root.fpHeadline = "Fingerprint added"
          root.fpHint = "You can rename this fingerprint below or tap Done."
          root.refreshFingerprint()
        } else if (l.indexOf("enroll-retry") >= 0) {
          root.fpErrorFlash = true
          fpErrorClearTimer.restart()
          root.fpHeadline = "Move slightly & try again"
          root.fpHint = "Cover the whole power-button sensor cleanly, then lift."
        } else if (l.indexOf("enroll-failed") >= 0 || l.indexOf("Enroll failed") >= 0 || l.indexOf("Impossible") >= 0) {
          root.fpErrorFlash = true
          root.fpHeadline = "Scan stopped"
          root.fpHint = l
        }
      }
    }
    stderr: SplitParser {
      onRead: data => {
        var l = String(data || "").trim()
        if (l) {
          root.fpErrorFlash = true
          root.fpHint = l
        }
      }
    }
    onExited: root.refreshFingerprint()
  }

  Process {
    id: fpVerifyProc
    stdout: SplitParser {
      onRead: data => {
        var l = String(data || "").trim()
        if (!l) return
        if (l.indexOf("verify-match") >= 0) {
          root.fpErrorFlash = false
          root.fpProgress = root.fpTotalStages
          fpScanner.triggerPulse()
          root.fpHeadline = "Matched!"
          root.fpHint = "Your fingerprint unlocked smoothly."
        } else if (l.indexOf("verify-no-match") >= 0) {
          root.fpErrorFlash = true
          fpErrorClearTimer.restart()
          root.fpHeadline = "Not recognized"
          root.fpHint = "Try resting your finger flat on the power-button sensor."
        } else if (l.indexOf("verify-retry") >= 0) {
          root.fpErrorFlash = true
          fpErrorClearTimer.restart()
          root.fpHeadline = "Try again"
          root.fpHint = "Lift and press your finger firmly."
        }
      }
    }
  }

  Process {
    id: fpDeleteProc
    onExited: root.refreshFingerprint()
  }

  // ---- Shell IPC (omarchy-shell arash.settings toggle / open / close) ----
  ShellIpc {
    target: "arash.settings"
    function toggle(): string {
      root.open = !root.open
      return root.open ? "open" : "closed"
    }
    function open(tab: string): string {
      if (tab && tab.length > 0) root.activeTab = (tab === "fingerprint" ? "lock" : tab)
      root.open = true
      return "open"
    }
    function close(): string {
      root.open = false
      return "closed"
    }
  }

  // ==========================================================================
  // FULL-SCREEN CENTERED OMARCHY SETTINGS WINDOW
  // ==========================================================================
  PanelWindow {
    id: settingsWindow
    visible: root.open && !root.sessionLocked
    WlrLayershell.namespace: "omarchy-settings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors { top: true; bottom: true; left: true; right: true }

    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0, 0, 0, 0.48)
      MouseArea { anchors.fill: parent; onClicked: root.open = false }
    }

    BorderSurface {
      id: card
      anchors.centerIn: parent
      width: Math.min(parent.width - 48, 890)
      height: Math.min(parent.height - 84, 636)
      radius: root.cr
      color: root.bg
      borderSpec: Border.flat(root.popupBorder, root.bw)

      MouseArea { anchors.fill: parent }

      ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- Header Bar ----
        Item {
          Layout.fillWidth: true
          Layout.preferredHeight: 52

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 12
            spacing: 10

            Text { text: root.icSettings; color: root.accent; font.family: root.mono; font.pixelSize: 18 }
            Text { text: "OMARCHY SETTINGS"; color: root.fg; font.family: root.mono; font.pixelSize: 13; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
            Item { Layout.fillWidth: true }
            PillBtn { label: root.icClose; btnW: 36; btnH: 34; onTapped: root.open = false }
          }

          Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: root.hairline }
        }

        // ---- Body: Left Category Rail + Right Scrollable Pane ----
        RowLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          spacing: 0

          Item {
            Layout.preferredWidth: 214
            Layout.fillHeight: true

            ColumnLayout {
              anchors.fill: parent
              anchors.margins: 10
              spacing: 4

              NavTab { icon: root.icLock;    label: "Lock & Security";   tabId: "lock" }
              NavTab { icon: root.icDisplay; label: "Display & Theme";   tabId: "display" }
              NavTab { icon: root.icTouch;   label: "Touch & Layout";    tabId: "touch" }
              NavTab { icon: root.icSystem;  label: "Network & System";  tabId: "system" }

              Item { Layout.fillHeight: true }

              Text {
                Layout.fillWidth: true
                Layout.margins: 6
                text: root.batteryPct >= 0 ? ("BAT " + root.batteryPct + "%" + (root.charging ? " · CHG" : "")) : "OMARCHY"
                color: root.muted
                font.family: root.mono
                font.pixelSize: 11
              }
            }

            Rectangle { anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right; width: 1; color: root.hairline }
          }

          Flickable {
            id: contentFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: contentCol.implicitHeight + 36
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
              id: contentCol
              x: 20; y: 18
              width: contentFlick.width - 40
              spacing: 16

              // ============================================================
              // TAB 1: LOCK & SECURITY (Fingerprint + Pattern + PIN + Password)
              // ============================================================
              ColumnLayout {
                visible: root.activeTab === "lock"
                Layout.fillWidth: true
                spacing: 14

                // ---- 1. FINGERPRINTS (First & Primary!) ----
                SectionTitle { title: "FINGERPRINTS" }

                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    // Top Sensor Status Row
                    RowLayout {
                      Layout.fillWidth: true
                      spacing: 10
                      Text {
                        text: root.icFinger
                        color: root.fpDeviceName !== "" ? root.accent : root.muted
                        font.family: root.mono
                        font.pixelSize: 22
                      }
                      ColumnLayout {
                        spacing: 2
                        Text {
                          text: "Fingerprint Unlock"
                          color: root.fg; font.family: root.mono; font.pixelSize: 13; font.weight: Font.DemiBold
                        }
                        Text {
                          text: root.fpDeviceName !== ""
                            ? (root.fpDeviceName + " · " + root.fpEnrolledSlots.length + " saved")
                            : "Sensor waiting for driver/reboot"
                          color: root.muted; font.family: root.mono; font.pixelSize: 11
                        }
                      }
                      Item { Layout.fillWidth: true }
                      PillBtn {
                        visible: root.fpWizardStage === "idle" && root.fpEnrolledSlots.length > 0
                        label: "Test"
                        onTapped: root.startTestFingerprint()
                      }
                      PillBtn {
                        visible: root.fpWizardStage === "idle"
                        label: root.icPlus + " Add Fingerprint"
                        selected: root.fpDeviceName !== ""
                        onTapped: root.startAddFingerprint()
                      }
                      PillBtn {
                        visible: root.fpWizardStage === "idle"
                        label: root.icRefresh
                        btnW: 36
                        onTapped: root.refreshFingerprint()
                      }
                    }

                    // ---- Animated iOS/Android-Style Scanning Wizard ----
                    BorderSurface {
                      visible: root.fpWizardStage !== "idle"
                      Layout.fillWidth: true
                      implicitHeight: wizardCol.implicitHeight + 28
                      radius: root.itemCr
                      color: Util.alpha(root.bg, 0.72)
                      borderSpec: Border.flat(root.fpErrorFlash ? root.urgent : Util.alpha(root.accent, 0.45), 1)

                      ColumnLayout {
                        id: wizardCol
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        FingerprintScanner {
                          id: fpScanner
                          Layout.alignment: Qt.AlignHCenter
                          progress: root.fpWizardStage === "done" ? 1.0 : (root.fpProgress / Math.max(1, root.fpTotalStages))
                          scanning: root.fpWizardStage === "scanning" || root.fpWizardStage === "verify"
                          completed: root.fpWizardStage === "done"
                          errorFlash: root.fpErrorFlash
                          fg: root.fg
                          accent: root.accent
                          errorColor: root.urgent
                        }

                        Text {
                          Layout.alignment: Qt.AlignHCenter
                          text: root.fpHeadline
                          color: root.fpErrorFlash ? root.urgent : root.fg
                          font.family: root.mono
                          font.pixelSize: 14
                          font.weight: Font.DemiBold
                        }

                        Text {
                          Layout.alignment: Qt.AlignHCenter
                          Layout.maximumWidth: 460
                          horizontalAlignment: Text.AlignHCenter
                          wrapMode: Text.WordWrap
                          text: root.fpHint
                          color: root.muted
                          font.family: root.mono
                          font.pixelSize: 11
                        }

                        // Inline rename right after enrollment finishes!
                        RowLayout {
                          visible: root.fpWizardStage === "done"
                          Layout.alignment: Qt.AlignHCenter
                          spacing: 8

                          BorderSurface {
                            Layout.preferredWidth: 220
                            Layout.preferredHeight: 38
                            radius: root.itemCr
                            color: Util.alpha(root.fg, 0.06)
                            borderSpec: Border.flat(root.accent, 1)

                            TextInput {
                              id: doneNameInput
                              anchors.fill: parent
                              anchors.leftMargin: 10; anchors.rightMargin: 10
                              verticalAlignment: Text.AlignVCenter
                              text: root.fpRenameDraft
                              color: root.fg
                              font.family: root.mono
                              font.pixelSize: 12
                              onTextEdited: root.fpRenameDraft = text
                              onAccepted: {
                                root.commitRename(root.fpActiveSlot, root.fpRenameDraft)
                                root.fpWizardStage = "idle"
                              }
                            }
                          }

                          PillBtn {
                            label: "Done"
                            selected: true
                            onTapped: {
                              root.commitRename(root.fpActiveSlot, root.fpRenameDraft)
                              root.fpWizardStage = "idle"
                            }
                          }
                        }

                        RowLayout {
                          visible: root.fpWizardStage !== "done"
                          Layout.alignment: Qt.AlignHCenter
                          spacing: 8
                          PillBtn {
                            label: root.fpWizardStage === "verify" ? "Close" : "Cancel"
                            onTapped: {
                              root.stopFpProcesses()
                              root.fpWizardStage = "idle"
                            }
                          }
                        }
                      }
                    }

                    // ---- Enrolled Fingerprints List (Fingerprint 1, Fingerprint 2, Renameable!) ----
                    ColumnLayout {
                      visible: root.fpEnrolledSlots.length > 0 && root.fpWizardStage === "idle"
                      Layout.fillWidth: true
                      spacing: 6

                      Rectangle { Layout.fillWidth: true; height: 1; color: root.hairline }

                      Repeater {
                        model: root.fpEnrolledSlots
                        delegate: BorderSurface {
                          id: fpRow
                          required property string modelData
                          required property int index
                          readonly property bool editing: root.fpRenamingSlot === modelData

                          Layout.fillWidth: true
                          implicitHeight: 46
                          radius: root.itemCr
                          color: Util.alpha(root.fg, 0.04)
                          borderSpec: Border.flat(editing ? root.accent : root.hairline, 1)

                          RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12; anchors.rightMargin: 8
                            spacing: 10

                            Text { text: root.icFinger; color: root.accent; font.family: root.mono; font.pixelSize: 16 }

                            Text {
                              visible: !fpRow.editing
                              text: root.fpDisplayName(fpRow.modelData, fpRow.index)
                              color: root.fg
                              font.family: root.mono
                              font.pixelSize: 13
                              Layout.fillWidth: true
                            }

                            TextInput {
                              id: rowRenameInput
                              visible: fpRow.editing
                              Layout.fillWidth: true
                              text: root.fpRenameDraft
                              color: root.fg
                              font.family: root.mono
                              font.pixelSize: 13
                              onTextEdited: root.fpRenameDraft = text
                              onAccepted: root.commitRename(fpRow.modelData, root.fpRenameDraft)
                            }

                            PillBtn {
                              visible: !fpRow.editing
                              label: root.icEdit + " Rename"
                              btnH: 32
                              onTapped: {
                                root.fpRenamingSlot = fpRow.modelData
                                root.fpRenameDraft = root.fpDisplayName(fpRow.modelData, fpRow.index)
                                rowRenameInput.forceActiveFocus()
                              }
                            }
                            PillBtn {
                              visible: fpRow.editing
                              label: "Save"
                              selected: true
                              btnH: 32
                              onTapped: root.commitRename(fpRow.modelData, root.fpRenameDraft)
                            }
                            PillBtn {
                              label: root.icDelete
                              danger: true
                              btnW: 34; btnH: 32
                              onTapped: root.deleteFingerprintSlot(fpRow.modelData)
                            }
                          }
                        }
                      }
                    }
                  }
                }

                // ---- 2. LOCK SCREEN UNLOCK MODE ----
                SectionTitle { title: "DEFAULT UNLOCK METHOD" }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: 8

                  PillBtn {
                    Layout.fillWidth: true
                    label: root.icPattern + "  9-Dot Pattern" + (root.hasPattern ? "" : " (unset)")
                    selected: root.lockDefaultMode === "pattern"
                    onTapped: {
                      if (!root.hasPattern) {
                        root.patternStage = "draw"
                        root.patternFeedback = "Draw a pattern (at least 4 dots)"
                        root.patternError = false
                      } else {
                        root.lockDefaultMode = "pattern"
                        root.saveLockConfig()
                      }
                    }
                  }
                  PillBtn {
                    Layout.fillWidth: true
                    label: "PIN" + (root.hasPin ? "" : " (unset)")
                    selected: root.lockDefaultMode === "pin"
                    onTapped: {
                      if (!root.hasPin) {
                        root.pinStage = "enter"
                        root.pinBuffer = ""
                        root.pinFeedback = "Enter a 4–8 digit PIN"
                        root.pinError = false
                      } else {
                        root.lockDefaultMode = "pin"
                        root.saveLockConfig()
                      }
                    }
                  }
                  PillBtn {
                    Layout.fillWidth: true
                    label: "Password"
                    selected: root.lockDefaultMode === "password"
                    onTapped: {
                      root.lockDefaultMode = "password"
                      root.saveLockConfig()
                    }
                  }
                }

                // ---- 3. 9-Dot Pattern Card ----
                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                      Layout.fillWidth: true
                      ColumnLayout {
                        spacing: 2
                        Text { text: "9-Dot Android Pattern"; color: root.fg; font.family: root.mono; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Text { text: root.hasPattern ? "Configured (salted SHA-256 hash)" : "Not set yet"; color: root.muted; font.family: root.mono; font.pixelSize: 11 }
                      }
                      Item { Layout.fillWidth: true }
                      PillBtn {
                        label: root.patternStage === "idle" ? (root.hasPattern ? "Change" : "Set Pattern") : "Cancel"
                        selected: root.patternStage !== "idle"
                        onTapped: {
                          if (root.patternStage === "idle") {
                            root.patternStage = "draw"
                            root.patternFirst = ""
                            root.patternFeedback = "Draw a new pattern (at least 4 dots)"
                            root.patternError = false
                            setupPatternPad.clear()
                          } else {
                            root.patternStage = "idle"
                            setupPatternPad.clear()
                          }
                        }
                      }
                      PillBtn {
                        visible: root.hasPattern && root.patternStage === "idle"
                        label: root.icDelete
                        danger: true
                        btnW: 40
                        onTapped: {
                          root.patternSalt = ""
                          root.patternHash = ""
                          if (root.lockDefaultMode === "pattern") root.lockDefaultMode = root.hasPin ? "pin" : "password"
                          root.saveLockConfig()
                        }
                      }
                    }

                    ColumnLayout {
                      visible: root.patternStage !== "idle"
                      Layout.alignment: Qt.AlignHCenter
                      spacing: 8

                      Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.patternFeedback
                        color: root.patternError ? root.urgent : root.accent
                        font.family: root.mono
                        font.pixelSize: 12
                      }

                      PatternPad {
                        id: setupPatternPad
                        Layout.alignment: Qt.AlignHCenter
                        width: 234; height: 234
                        fg: root.fg
                        accent: root.accent
                        errorColor: root.urgent
                        errorState: root.patternError
                        onDrawingStarted: root.patternError = false
                        onPatternCompleted: function(seq) {
                          var count = seq.split("-").length
                          if (count < 4) {
                            root.patternError = true
                            root.patternFeedback = "Connect at least 4 dots — try again"
                            patResetTimer.restart()
                            return
                          }
                          if (root.patternStage === "draw") {
                            root.patternFirst = seq
                            root.patternStage = "confirm"
                            root.patternFeedback = "Draw the same pattern again to confirm"
                            patResetTimer.restart()
                          } else if (root.patternStage === "confirm") {
                            if (seq === root.patternFirst) {
                              var salt = Crypto.makeSalt()
                              root.patternSalt = salt
                              root.patternHash = Crypto.hashSecret(salt, seq)
                              root.lockDefaultMode = "pattern"
                              root.saveLockConfig()
                              root.patternStage = "idle"
                              root.patternFeedback = "Pattern saved!"
                              setupPatternPad.clear()
                            } else {
                              root.patternError = true
                              root.patternFeedback = "Patterns did not match — draw again"
                              root.patternStage = "draw"
                              root.patternFirst = ""
                              patResetTimer.restart()
                            }
                          }
                        }
                      }

                      Timer {
                        id: patResetTimer
                        interval: 420
                        onTriggered: {
                          root.patternError = false
                          setupPatternPad.clear()
                        }
                      }
                    }
                  }
                }

                // ---- 4. Touch PIN Card ----
                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                      Layout.fillWidth: true
                      ColumnLayout {
                        spacing: 2
                        Text { text: "Touch PIN"; color: root.fg; font.family: root.mono; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Text { text: root.hasPin ? (root.pinLength + "-digit PIN configured") : "Not set yet"; color: root.muted; font.family: root.mono; font.pixelSize: 11 }
                      }
                      Item { Layout.fillWidth: true }
                      PillBtn {
                        label: root.pinStage === "idle" ? (root.hasPin ? "Change" : "Set PIN") : "Cancel"
                        selected: root.pinStage !== "idle"
                        onTapped: {
                          if (root.pinStage === "idle") {
                            root.pinStage = "enter"
                            root.pinBuffer = ""
                            root.pinFirst = ""
                            root.pinFeedback = "Enter a 4–8 digit PIN, then tap ✓"
                            root.pinError = false
                          } else {
                            root.pinStage = "idle"
                            root.pinBuffer = ""
                          }
                        }
                      }
                      PillBtn {
                        visible: root.hasPin && root.pinStage === "idle"
                        label: root.icDelete
                        danger: true
                        btnW: 40
                        onTapped: {
                          root.pinSalt = ""
                          root.pinHash = ""
                          if (root.lockDefaultMode === "pin") root.lockDefaultMode = root.hasPattern ? "pattern" : "password"
                          root.saveLockConfig()
                        }
                      }
                    }

                    ColumnLayout {
                      visible: root.pinStage !== "idle"
                      Layout.alignment: Qt.AlignHCenter
                      spacing: 8

                      Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.pinFeedback
                        color: root.pinError ? root.urgent : root.accent
                        font.family: root.mono
                        font.pixelSize: 12
                      }
                      Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.pinBuffer.length > 0 ? "•".repeat(root.pinBuffer.length) : "····"
                        color: root.pinBuffer.length > 0 ? root.fg : root.muted
                        font.family: root.mono
                        font.pixelSize: 22
                        font.letterSpacing: 6
                      }

                      GridLayout {
                        Layout.alignment: Qt.AlignHCenter
                        columns: 3
                        rowSpacing: 6
                        columnSpacing: 6

                        Repeater {
                          model: ["1","2","3","4","5","6","7","8","9","⌫","0","✓"]
                          delegate: PillBtn {
                            required property string modelData
                            label: modelData
                            btnW: 64; btnH: 46
                            selected: modelData === "✓" && root.pinBuffer.length >= 4
                            onTapped: {
                              root.pinError = false
                              if (modelData === "⌫") {
                                root.pinBuffer = root.pinBuffer.slice(0, -1)
                              } else if (modelData === "✓") {
                                if (root.pinBuffer.length < 4) {
                                  root.pinError = true
                                  root.pinFeedback = "PIN must be at least 4 digits"
                                  return
                                }
                                if (root.pinStage === "enter") {
                                  root.pinFirst = root.pinBuffer
                                  root.pinBuffer = ""
                                  root.pinStage = "confirm"
                                  root.pinFeedback = "Enter the same PIN again to confirm"
                                } else if (root.pinStage === "confirm") {
                                  if (root.pinBuffer === root.pinFirst) {
                                    var salt = Crypto.makeSalt()
                                    root.pinSalt = salt
                                    root.pinHash = Crypto.hashSecret(salt, root.pinBuffer)
                                    root.pinLength = root.pinBuffer.length
                                    root.lockDefaultMode = "pin"
                                    root.saveLockConfig()
                                    root.pinStage = "idle"
                                    root.pinBuffer = ""
                                    root.pinFeedback = "PIN saved!"
                                  } else {
                                    root.pinError = true
                                    root.pinFeedback = "PINs did not match — start over"
                                    root.pinStage = "enter"
                                    root.pinFirst = ""
                                    root.pinBuffer = ""
                                  }
                                }
                              } else if (root.pinBuffer.length < 8) {
                                root.pinBuffer += modelData
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: 8
                  PillBtn {
                    label: root.icLock + "  Lock Screen Now"
                    onTapped: {
                      root.open = false
                      Util.execDetached("omarchy-system-lock")
                    }
                  }
                  Item { Layout.fillWidth: true }
                }
              }

              // ============================================================
              // TAB 2: DISPLAY & THEME
              // ============================================================
              ColumnLayout {
                visible: root.activeTab === "display"
                Layout.fillWidth: true
                spacing: 14

                SectionTitle { title: "DISPLAY & NIGHT LIGHT" }

                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    RowLayout {
                      Layout.fillWidth: true
                      spacing: 10
                      Text { text: root.icBright; color: root.fg; font.family: root.mono; font.pixelSize: 16 }
                      Text { text: "Brightness"; color: root.fg; font.family: root.mono; font.pixelSize: 12; Layout.preferredWidth: 92 }
                      TouchSlider {
                        Layout.fillWidth: true
                        value: root.brightness / 100.0
                        onMoved: function(v) {
                          root.brightness = Math.max(5, Math.min(100, Math.round(v * 100)))
                          brightnessDebounce.restart()
                        }
                      }
                      Text { text: root.brightness + "%"; color: root.muted; font.family: root.mono; font.pixelSize: 12; Layout.preferredWidth: 40; horizontalAlignment: Text.AlignRight }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: root.hairline }

                    RowLayout {
                      Layout.fillWidth: true
                      Text { text: root.icNight; color: root.nightOn ? root.accent : root.fg; font.family: root.mono; font.pixelSize: 16 }
                      ColumnLayout {
                        spacing: 2
                        Text { text: "Night Light"; color: root.fg; font.family: root.mono; font.pixelSize: 13 }
                        Text { text: "Warm 4000K shader · synced with top bar & saved across boots"; color: root.muted; font.family: root.mono; font.pixelSize: 11 }
                      }
                      Item { Layout.fillWidth: true }
                      PillBtn {
                        label: root.nightOn ? "ON" : "OFF"
                        selected: root.nightOn
                        btnW: 72
                        onTapped: {
                          if (root.nightlightService) root.nightlightService.setNightlight(!root.nightOn)
                          else Util.execDetached("omarchy-toggle-nightlight")
                        }
                      }
                    }
                  }
                }

                SectionTitle { title: "OMARCHY THEMES & WALLPAPER" }

                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                      Layout.fillWidth: true
                      Text { text: "Current: " + (root.currentTheme || "default"); color: root.muted; font.family: root.mono; font.pixelSize: 12 }
                      Item { Layout.fillWidth: true }
                      PillBtn { label: "Next Wallpaper"; onTapped: Util.execDetached("omarchy-theme-bg-next") }
                    }

                    Flow {
                      Layout.fillWidth: true
                      spacing: 6
                      Repeater {
                        model: root.themesList
                        delegate: PillBtn {
                          required property string modelData
                          label: modelData
                          selected: root.currentTheme === modelData
                          onTapped: {
                            root.currentTheme = modelData
                            Util.execDetached("omarchy-theme-set " + modelData)
                          }
                        }
                      }
                    }
                  }
                }
              }

              // ============================================================
              // TAB 3: TOUCH & WORKSPACE
              // ============================================================
              ColumnLayout {
                visible: root.activeTab === "touch"
                Layout.fillWidth: true
                spacing: 14

                SectionTitle { title: "WORKSPACE LAYOUT" }

                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                      text: "Switch current workspace between tiling, horizontal scrolling, or free floating windows (with 1-finger titlebar drag handle)."
                      color: root.muted; font.family: root.mono; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                    RowLayout {
                      Layout.fillWidth: true
                      spacing: 8
                      PillBtn { Layout.fillWidth: true; label: "Dwindle";   onTapped: Util.execDetached("omarchy-hyprland-workspace-layout-toggle dwindle") }
                      PillBtn { Layout.fillWidth: true; label: "Scrolling"; onTapped: Util.execDetached("omarchy-hyprland-workspace-layout-toggle scrolling") }
                      PillBtn { Layout.fillWidth: true; label: "Floating";  onTapped: Util.execDetached("omarchy-hyprland-workspace-layout-toggle floating") }
                    }
                  }
                }

                SectionTitle { title: "TOUCH KEYBOARD" }

                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    OptionRow {
                      title: "When the keyboard would cover the text box"
                      note: "Move: the keyboard goes beside the window, or to the top of the screen. Shrink: the windows end above the keyboard, as on a phone."
                      options: [{ label: "Move the keyboard", value: "move" }, { label: "Shrink the windows", value: "room" }]
                      current: root.kbdAvoid
                      onPicked: value => root.setTablet("kbdAvoid", value)
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: root.hairline }
                    OptionRow {
                      title: "Keyboard size"
                      note: "The grip in the keyboard's corner still resizes it freely."
                      options: [{ label: "Small", value: "small" }, { label: "Medium", value: "medium" }, { label: "Large", value: "large" }]
                      current: root.kbdSize
                      onPicked: value => root.setTablet("kbdSize", value)
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: root.hairline }
                    OptionRow {
                      title: "Open when a text box is tapped"
                      options: [{ label: "On", value: true }, { label: "Off", value: false }]
                      current: root.kbdAuto
                      onPicked: value => root.setTablet("kbdAuto", value)
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: root.hairline }
                    OptionRow {
                      title: "Extra row with Esc, Tab, Ctrl and arrows"
                      options: [{ label: "On", value: true }, { label: "Off", value: false }]
                      current: root.kbdDevRow
                      onPicked: value => root.setTablet("kbdDevRow", value)
                    }
                  }
                }

                SectionTitle { title: "PEN" }

                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    OptionRow {
                      title: "Press and hold the pen for a right click"
                      note: "Off: ink appears the moment the pen touches, like on Android, and dots are exact. On: each touch waits a moment to tell a tap from a hold. The lower pen button right-clicks either way."
                      options: [{ label: "Off", value: false }, { label: "On", value: true }]
                      current: root.penHoldClick
                      onPicked: value => root.setTablet("penHoldClick", value)
                    }
                  }
                }

                SectionTitle { title: "TOUCH KEYBOARD & NOTIFICATIONS" }

                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    RowLayout {
                      Layout.fillWidth: true
                      Text { text: "Do Not Disturb"; color: root.fg; font.family: root.mono; font.pixelSize: 13 }
                      Item { Layout.fillWidth: true }
                      PillBtn {
                        label: root.dnd ? "ON" : "OFF"
                        selected: root.dnd
                        btnW: 72
                        onTapped: Util.execDetached("omarchy-shell -q notifications toggleDnd")
                      }
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: root.hairline }
                    RowLayout {
                      Layout.fillWidth: true
                      spacing: 8
                      PillBtn { Layout.fillWidth: true; label: "Switch Keyboard EN / فا"; onTapped: Util.execDetached("omarchy-shell arash.tablet toggleLang") }
                      PillBtn { Layout.fillWidth: true; label: "Toggle Keyboard"; onTapped: { root.open = false; Util.execDetached("omarchy-shell arash.tablet toggleKbd") } }
                    }
                  }
                }
              }

              // ============================================================
              // TAB 4: NETWORK & SYSTEM
              // ============================================================
              ColumnLayout {
                visible: root.activeTab === "system"
                Layout.fillWidth: true
                spacing: 14

                SectionTitle { title: "CONNECTIVITY & AUDIO" }

                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    RowLayout {
                      Layout.fillWidth: true
                      Text { text: root.icWifi; color: root.wifiOn ? root.accent : root.muted; font.family: root.mono; font.pixelSize: 16 }
                      ColumnLayout {
                        spacing: 2
                        Text { text: "Wi-Fi"; color: root.fg; font.family: root.mono; font.pixelSize: 13 }
                        Text { text: root.wifiOn ? (root.wifiSsid || "Enabled (not connected)") : "Off"; color: root.muted; font.family: root.mono; font.pixelSize: 11 }
                      }
                      Item { Layout.fillWidth: true }
                      PillBtn { label: "Networks"; onTapped: { root.open = false; Util.execDetached("omarchy-shell omarchy.wifi toggle") } }
                      PillBtn { label: root.wifiOn ? "ON" : "OFF"; selected: root.wifiOn; btnW: 64; onTapped: Networking.wifiEnabled = !root.wifiOn }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: root.hairline }

                    RowLayout {
                      Layout.fillWidth: true
                      Text { text: root.icBt; color: root.btOn ? root.accent : root.muted; font.family: root.mono; font.pixelSize: 16 }
                      ColumnLayout {
                        spacing: 2
                        Text { text: "Bluetooth"; color: root.fg; font.family: root.mono; font.pixelSize: 13 }
                        Text { text: root.btOn ? "On" : "Off"; color: root.muted; font.family: root.mono; font.pixelSize: 11 }
                      }
                      Item { Layout.fillWidth: true }
                      PillBtn { label: "Devices"; onTapped: { root.open = false; Util.execDetached("omarchy-shell omarchy.bluetooth toggle") } }
                      PillBtn { label: root.btOn ? "ON" : "OFF"; selected: root.btOn; btnW: 64; onTapped: if (root.btAdapter) root.btAdapter.enabled = !root.btOn }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: root.hairline }

                    RowLayout {
                      Layout.fillWidth: true
                      spacing: 10
                      PillBtn {
                        label: root.soundMuted ? root.icMute : root.icAudio
                        btnW: 40; btnH: 36
                        onTapped: if (root.sink && root.sink.audio) root.sink.audio.muted = !root.sink.audio.muted
                      }
                      TouchSlider {
                        Layout.fillWidth: true
                        value: root.volume
                        onMoved: function(v) {
                          if (root.sink && root.sink.audio) {
                            root.sink.audio.muted = false
                            root.sink.audio.volume = v
                          }
                        }
                      }
                      Text { text: Math.round(root.volume * 100) + "%"; color: root.muted; font.family: root.mono; font.pixelSize: 12; Layout.preferredWidth: 42; horizontalAlignment: Text.AlignRight }
                    }
                  }
                }

                SectionTitle { title: "SLEEP & BATTERY" }

                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    OptionRow {
                      title: "Lock by itself when not used"
                      options: [{ label: "Never", value: 0 }, { label: "2 min", value: 120 }, { label: "5 min", value: 300 }, { label: "10 min", value: 600 }]
                      current: root.idleLock
                      onPicked: value => root.setIdleLock(value)
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: root.hairline }
                    OptionRow {
                      title: "Lock screen stays lit for"
                      options: [{ label: "30 s", value: 30000 }, { label: "1 min", value: 60000 }, { label: "5 min", value: 300000 }]
                      current: root.blankMs
                      onPicked: value => root.setBlankMs(value)
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: root.hairline }
                    OptionRow {
                      title: "Deep sleep once the lock screen is dark"
                      note: "Deep sleep uses the least battery. The fingerprint reader cannot wake the tablet from it: press the power button or open the cover first."
                      options: [{ label: "After 1 min", value: 60 }, { label: "After 5 min", value: 300 }, { label: "Never", value: 0 }]
                      current: root.dozeAfter
                      onPicked: value => root.setTablet("dozeAfter", value)
                    }
                  }
                }

                SectionTitle { title: "SYSTEM & POWER" }

                SectionCard {
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text { text: root.sysInfo; color: root.muted; font.family: root.mono; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    RowLayout {
                      Layout.fillWidth: true
                      spacing: 8
                      PillBtn { Layout.fillWidth: true; label: "Update"; onTapped: { root.open = false; Util.execDetached("omarchy-launch-floating-terminal-with-presentation omarchy-update") } }
                      PillBtn { Layout.fillWidth: true; label: "Restart Shell"; onTapped: { root.open = false; Util.execDetached("omarchy-restart-shell") } }
                      PillBtn { Layout.fillWidth: true; label: "Reboot";        onTapped: Util.execDetached("systemctl reboot") }
                      PillBtn { Layout.fillWidth: true; label: "Power Off";     danger: true; onTapped: Util.execDetached("systemctl poweroff") }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  // ---- Reusable Omarchy Kit Components ----
  component SectionTitle: Text {
    property string title: ""
    text: title
    color: root.muted
    font.family: root.mono
    font.pixelSize: 11
    font.weight: Font.DemiBold
    font.letterSpacing: 1.2
  }

  component SectionCard: BorderSurface {
    default property alias inner: cardContent.data
    Layout.fillWidth: true
    implicitHeight: cardContent.implicitHeight + 28
    radius: root.itemCr
    color: Util.alpha(root.fg, 0.03)
    borderSpec: Border.flat(root.hairline, 1)

    ColumnLayout {
      id: cardContent
      anchors.fill: parent
      anchors.margins: 14
      spacing: 8
    }
  }

  component NavTab: BorderSurface {
    id: ntab
    property string icon: ""
    property string label: ""
    property string tabId: ""
    readonly property bool isSelected: root.activeTab === tabId

    Layout.fillWidth: true
    Layout.preferredHeight: 44
    radius: root.itemCr
    color: isSelected
      ? Style.selectedFillFor(root.fg, root.accent, root.urgent)
      : (tma.pressed ? Style.pressedFillFor(root.fg, root.accent, root.urgent) : "transparent")
    borderSpec: Border.flat(isSelected ? Util.alpha(root.accent, 0.55) : "transparent", 1)

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 12; anchors.rightMargin: 12
      spacing: 10
      Text { text: ntab.icon; color: ntab.isSelected ? root.accent : root.muted; font.family: root.mono; font.pixelSize: 16 }
      Text { text: ntab.label; color: ntab.isSelected ? root.fg : root.muted; font.family: root.mono; font.pixelSize: 12; font.weight: ntab.isSelected ? Font.DemiBold : Font.Normal; Layout.fillWidth: true }
    }
    MouseArea {
      id: tma
      anchors.fill: parent
      onClicked: root.activeTab = ntab.tabId
    }
  }

  // A setting with a few choices: its name, an optional line of explanation,
  // and one button per choice with the current one marked.
  component OptionRow: ColumnLayout {
    id: orow
    property string title: ""
    property string note: ""
    property var options: []
    property var current
    signal picked(var value)

    Layout.fillWidth: true
    spacing: 6

    Text { text: orow.title; color: root.fg; font.family: root.mono; font.pixelSize: 13 }
    Text {
      visible: orow.note.length > 0
      text: orow.note
      color: root.muted
      font.family: root.mono
      font.pixelSize: 11
      wrapMode: Text.WordWrap
      Layout.fillWidth: true
    }
    RowLayout {
      Layout.fillWidth: true
      spacing: 8
      Repeater {
        model: orow.options
        PillBtn {
          required property var modelData
          Layout.fillWidth: true
          label: modelData.label
          selected: orow.current === modelData.value
          onTapped: orow.picked(modelData.value)
        }
      }
    }
  }

  component PillBtn: BorderSurface {
    id: pbtn
    property string label: ""
    property bool selected: false
    property bool danger: false
    property int btnW: 0
    property int btnH: 40
    signal tapped()

    implicitWidth: btnW > 0 ? btnW : (ptxt.implicitWidth + 24)
    implicitHeight: btnH
    Layout.preferredHeight: btnH
    Layout.preferredWidth: btnW > 0 ? btnW : -1
    radius: root.itemCr
    color: {
      if (pma.pressed) return danger ? Util.alpha(root.urgent, 0.25) : Style.pressedFillFor(root.fg, root.accent, root.urgent)
      if (selected)    return Style.selectedFillFor(root.fg, root.accent, root.urgent)
      return Style.normalFillFor(root.fg, root.accent, root.urgent)
    }
    borderSpec: Border.flat(danger && pma.pressed ? root.urgent : (selected ? Util.alpha(root.accent, 0.75) : root.hairline), 1)

    Text {
      id: ptxt
      anchors.centerIn: parent
      text: pbtn.label
      color: pbtn.danger ? root.urgent : (pbtn.selected ? root.accent : root.fg)
      font.family: root.mono
      font.pixelSize: 12
      font.weight: pbtn.selected ? Font.DemiBold : Font.Normal
    }
    MouseArea {
      id: pma
      anchors.fill: parent
      onClicked: pbtn.tapped()
    }
  }

  component TouchSlider: Item {
    id: tsl
    property real value: 0.5
    signal moved(real v)
    implicitHeight: 36

    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width; height: 6; radius: 3
      color: root.subtle
      Rectangle {
        width: Math.max(6, parent.width * Math.max(0, Math.min(1, tsl.value)))
        height: parent.height; radius: 3
        color: root.accent
      }
    }
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      x: Math.max(0, Math.min(parent.width - width, parent.width * Math.max(0, Math.min(1, tsl.value)) - width / 2))
      width: 18; height: 18; radius: 9
      color: root.fg
      border.width: 2; border.color: root.accent
    }
    MouseArea {
      anchors.fill: parent
      preventStealing: true
      function apply(mx) { tsl.moved(Math.max(0, Math.min(1, mx / Math.max(1, width)))) }
      onPressed: function(m) { apply(m.x) }
      onPositionChanged: function(m) { if (pressed) apply(m.x) }
    }
  }
}
