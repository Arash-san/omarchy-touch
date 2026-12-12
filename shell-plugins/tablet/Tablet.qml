import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "SwipeDict.js" as SwipeDict

// Native Omarchy 4.6 tablet service plugin (arash.tablet):
//   1. Bottom-left collapsible Omarchy touch navigation bar (48px targets)
//      + Layout cycle (Dwindle / Floating / Scrolling)
//      + Smooth fade-in/out Window & Omarchy Shortcuts drawer (with Scrolling colresize!)
//   2. Floating / dockable / resizable / pinnable Omarchy touch keyboard:
//      - Auto-show/hide via Wayland zwp_input_method_v2 + /dev/uinput key injection
//      - Smooth Style.easeOut fade-in & fade-out (matching Omarchy PopupCard / UnlockFade)
//      - English (US) + Persian (ISIRI 9147 فارسی) layout switching
//      - Gboard-style swipe-to-type (with accent trail & candidate chips),
//        spacebar cursor scrub, and backspace swipe word-delete
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property bool sessionLocked: !!(shell && shell.sessionLocked)
  readonly property color fg: Commons.Color.popups.text
  readonly property color bg: Commons.Color.popups.background
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: Commons.Color.urgent
  readonly property color muted: Util.alpha(fg, 0.52)
  readonly property color hairline: Util.alpha(fg, 0.16)
  readonly property color popupBorder: Commons.Color.popups.border
  readonly property int bw: Math.max(1, Style.normalBorderWidth)
  readonly property int cr: Style.cornerRadius
  readonly property int keyCr: Math.max(0, Math.min(Style.cornerRadius, 4))
  readonly property string mono: Style.font.family

  // Pure monochrome Nerd Font glyphs (zero emoji)
  readonly property string icChevronLeft:  String.fromCodePoint(0xf0141) // 󰅁
  readonly property string icChevronRight: String.fromCodePoint(0xf0142) // 󰅂
  readonly property string icChevronDown:  String.fromCodePoint(0xf0140) // 󰅀
  readonly property string icApps:         String.fromCodePoint(0xf003b) // 󰀻
  readonly property string icMenu:         String.fromCodePoint(0xf035c) // 󰍜
  readonly property string icTerm:         String.fromCodePoint(0xea85)  // 
  readonly property string icLayout:       String.fromCodePoint(0xf10ac) // 󱂬
  readonly property string icWindow:       String.fromCodePoint(0xf056e) // 󰕮
  readonly property string icBack:         String.fromCodePoint(0xf004d) // 󰁍
  readonly property string icMinimize:     String.fromCodePoint(0xf0374) // 󰍴
  readonly property string icMaximize:     String.fromCodePoint(0xf0293) // 󰊓
  readonly property string icClose:        String.fromCodePoint(0xf0156) // 󰅖
  readonly property string icLock:         String.fromCodePoint(0xf033e) // 󰌾
  readonly property string icKeyboard:     String.fromCodePoint(0xf030c) // 󰌌
  readonly property string icPin:          String.fromCodePoint(0xf0403) // 󰐃
  readonly property string icPinOff:       String.fromCodePoint(0xf0404) // 󰐄
  readonly property string icFloat:        String.fromCodePoint(0xf05af) // 󰖯
  readonly property string icDock:         String.fromCodePoint(0xf05b0) // 󰖰
  readonly property string icDrag:         String.fromCodePoint(0xf01dd) // 󰇝
  readonly property string icResize:       String.fromCodePoint(0xf0e51) // 󰹑
  readonly property string icLang:         String.fromCodePoint(0xf05ca) // 󰗊
  readonly property string icBackspace:    String.fromCodePoint(0xf006e) // 󰁮
  readonly property string icShift:        String.fromCodePoint(0xf0636) // 󰘶
  readonly property string icCaps:         String.fromCodePoint(0xf0632) // 󰘲
  readonly property string icReturn:       String.fromCodePoint(0xf0311) // 󰌑
  readonly property string icLeft:         String.fromCodePoint(0xf004d) // 󰁍
  readonly property string icRight:        String.fromCodePoint(0xf0054) // 󰁔
  readonly property string icUp:           String.fromCodePoint(0xf005d) // 󰁝
  readonly property string icDown:         String.fromCodePoint(0xf0045) // 󰁅
  readonly property string icFull:         String.fromCodePoint(0xf0293) // 󰊓
  readonly property string icCapture:      String.fromCodePoint(0xf0100) // 󰄀
  readonly property string icTheme:        String.fromCodePoint(0xf03d8) // 󰏘
  readonly property string icWall:         String.fromCodePoint(0xf0e09) // 󰸉
  readonly property string icClip:         String.fromCodePoint(0xf014c) // 󰅌
  readonly property string icPower:        String.fromCodePoint(0xf0425) // 󰐥
  readonly property string icSettings:     String.fromCodePoint(0xf0493) // 󰒓

  // ---- Keyboard, Language & Dock State ----
  property bool kbdVisible: false
  property bool kbdOnLock: false        // opened from the lock screen (lock-explorer calls showKbdLock)
  readonly property bool kbdLockMode: kbdOnLock || sessionLocked
  property bool kbdPinned: false
  property bool kbdFloating: true
  property bool kbdDevRow: true
  property bool kbdSymbols: false
  property bool kbdPersian: false       // false = US English (layout 0), true = Persian ISIRI 9147 (layout 1)
  property bool kbdDragging: false
  property bool kbdResizing: false
  property int  shiftState: 0           // 0=off, 1=one-shot, 2=caps
  property bool ctrlActive: false
  property bool altActive: false
  property bool superActive: false
  property bool imActive: false
  property bool dockExpanded: true
  property bool drawerOpen: false

  // Resizable floating dimensions (persisted for session)
  property int floatW: 660
  property int floatH: 302
  property int dockW: 1160
  property int dockH: 368
  property int floatX: 316
  property int floatY: 486

  // KBD_SMART
  // ---- Settings (Omarchy Settings writes ~/.config/omarchy-touch/tablet.json) ----
  // kbdAvoid "move": the keyboard steps away from the box being typed in.
  // kbdAvoid "room": windows end above the keyboard, as on a phone.
  property string kbdAvoid: "move"
  property string kbdSize: "small"
  property bool kbdAuto: true

  // A physical keyboard is connected (omarchy-bt-hid writes this): the touch
  // keyboard no longer opens by itself, and closes when one connects.
  property bool physKbd: false
  FileView {
    id: physKbdFile
    path: "/run/omarchy-pen/keyboards.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { root.physKbd = JSON.parse(text()).connected === true } catch (e) { root.physKbd = false }
    }
    onLoadFailed: root.physKbd = false
  }
  onPhysKbdChanged: if (physKbd && !kbdPinned) kbdVisible = false
  // The keyboard sits centred along the bottom until it is dragged somewhere.
  property bool kbdHomed: true
  // Where it has stepped to, away from the text box; -1 = it has not.
  property int dodgeX: -1
  property int dodgeY: -1
  readonly property var kbdSizes: ({ small: [660, 302], medium: [760, 332], large: [860, 362] })

  function applyKbdSize() {
    var s = kbdSizes[kbdSize] || kbdSizes.small
    floatW = s[0]
    floatH = s[1]
    kbdFrame.syncPosition()
  }
  onKbdSizeChanged: applyKbdSize()
  onKbdAvoidChanged: { dodgeX = -1; dodgeY = -1; kbdFrame.syncPosition() }
  onKbdVisibleChanged: if (!kbdVisible) { dodgeX = -1; dodgeY = -1 }

  FileView {
    id: tabletConf
    path: Quickshell.env("HOME") + "/.config/omarchy-touch/tablet.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var c = JSON.parse(text())
        if (c.kbdAvoid === "move" || c.kbdAvoid === "room") root.kbdAvoid = c.kbdAvoid
        if (root.kbdSizes[c.kbdSize]) root.kbdSize = c.kbdSize
        if (typeof c.kbdAuto === "boolean") root.kbdAuto = c.kbdAuto
        if (typeof c.kbdDevRow === "boolean") root.kbdDevRow = c.kbdDevRow
      } catch (e) {}
    }
  }

  // A text box asked for the keyboard: find where the touch was, then show it.
  function askPlace() {
    if (root.kbdLockMode || root.kbdAvoid !== "move" || !root.kbdFloating) {
      root.dodgeX = -1
      root.dodgeY = -1
      root.kbdVisible = true
      kbdFrame.syncPosition()
      return
    }
    if (!placeProc.running) placeProc.running = true
  }

  function placeKbd(text) {
    var nx = -1
    var ny = -1
    try {
      var p = JSON.parse(String(text || "{}"))
      var W = kbdWindow.width
      var H = kbdWindow.height
      var w = kbdFrame.width
      var h = kbdFrame.height
      var hx = kbdFrame.homeX()
      var hy = kbdFrame.homeY()
      // Only a touch inside the active window says where its text box is; a
      // window brought forward from the taskbar leaves the pointer down there.
      var inWin = p.ww > 0 && p.x >= p.wx && p.x <= p.wx + p.ww && p.y >= p.wy && p.y <= p.wy + p.wh
      // The box is taken to be a line through the touch, as wide as its window.
      var covered = inWin && p.y + 44 > hy && p.y - 44 < hy + h && p.wx < hx + w && p.wx + p.ww > hx
      if (covered) {
        var roomRight = W - (p.wx + p.ww)
        var roomLeft = p.wx
        if (roomRight >= w + 16 && roomRight >= roomLeft) { nx = W - w - 8; ny = hy }
        else if (roomLeft >= w + 16) { nx = 8; ny = hy }
        else if (roomRight >= w + 16) { nx = W - w - 8; ny = hy }
        else { nx = hx; ny = (hy + h / 2 > H / 2) ? 44 : H - h - 78 }
      }
    } catch (e) {}
    root.dodgeX = nx
    root.dodgeY = ny
    kbdFrame.syncPosition()
    if (root.imActive && !Commons.TabletBus.holdAutoShow && !root.physKbd) root.kbdVisible = true
  }

  Process {
    id: placeProc
    command: ["bash", "-c", "jq -c -n --argjson c \"$(hyprctl cursorpos -j)\" --argjson w \"$(hyprctl activewindow -j)\" '{x:$c.x, y:$c.y, wx:($w.at[0] // -1), wy:($w.at[1] // -1), ww:($w.size[0] // 0), wh:($w.size[1] // 0)}'"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.placeKbd(text)
    }
  }

  // Moves the border between two tiled windows. The window is named, so the
  // focus stays where it is. The tiling layout shares the space of one screen,
  // so its neighbour gives or takes the same amount by itself. The scrolling
  // layout has no such limit: one window changes its width, as with Super +
  // plus and minus, and the others keep theirs and slide along. That window
  // is the focused one when it touches the grip (spec.flip: it lies right of
  // the grip, so dragging left makes it wider), otherwise the one on the left.
  function tileResize(spec, dx, dy) {
    var x = spec.flip ? -dx : dx
    luaProc.write(spec.address + " " + Math.round(x) + " " + Math.round(dy) + "\n")
  }

  Process {
    id: luaProc
    // One resize per line would trail the finger (each takes a process
    // start), so lines that arrived meanwhile are added up first.
    command: ["bash", "-c", "r() { [ -e /tmp/tilegrip.debug ] && echo \"$(date +%s.%N) $1 $2 $3\" >> /tmp/tilegrip.log; hyprctl eval \"hl.dispatch(hl.dsp.window.resize({ x = $2, y = $3, relative = true, window = 'address:$1' }))\" >/dev/null 2>&1; }; while read -r a x y; do while read -r -t 0.003 b u v; do if [ \"$b\" = \"$a\" ]; then x=$((x+u)); y=$((y+v)); else r \"$a\" \"$x\" \"$y\"; a=$b; x=$u; y=$v; fi; done; r \"$a\" \"$x\" \"$y\"; done"]
    running: true
    stdinEnabled: true
  }

  // Swipe-to-type state (English + Persian glide typing)
  property var  swipeCandidates: []
  property int  lastSwipedLen: 0

  // Tactile key-press visual feedback (active key highlight + floating keycap preview popup)
  property string activeKeyId: ""
  property bool   previewVisible: false
  property string previewText: ""
  property real   previewCenterX: 0
  property real   previewTopY: 0
  property real   previewKeyW: 54
  property real   previewKeyH: 48

  Timer {
    id: previewLingerTimer
    interval: 95
    repeat: false
    onTriggered: {
      root.previewVisible = false
      root.activeKeyId = ""
    }
  }

  function showKeyPreview(text, cx, topY, kw, kh, kid) {
    previewLingerTimer.stop()
    activeKeyId = kid
    if (text && text.length > 0) {
      previewText = text
      previewCenterX = cx
      previewTopY = topY
      previewKeyW = kw
      previewKeyH = kh
      previewVisible = true
    } else {
      previewVisible = false
    }
  }

  function hideKeyPreview(immediate) {
    if (immediate) {
      previewLingerTimer.stop()
      previewVisible = false
      activeKeyId = ""
    } else {
      previewLingerTimer.restart()
    }
  }

  readonly property int pad: 8
  readonly property int gap: 5
  readonly property int headerH: 34
  readonly property int devRowH: 36

  property int activeWsId: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1

  // Map ASCII letter -> Linux evdev keycode
  readonly property var charCodes: ({
    a:30, b:48, c:46, d:32, e:18, f:33, g:34, h:35, i:23, j:36, k:37, l:38, m:50,
    n:49, o:24, p:25, q:16, r:19, s:31, t:20, u:22, v:47, w:17, x:45, y:21, z:44
  })

  Timer {
    id: hideDelay
    interval: 260
    repeat: false
    onTriggered: {
      if (!root.imActive && !root.kbdPinned) root.kbdVisible = false
    }
  }

  // ---- Wayland input-method-v2 + /dev/uinput Daemon ----
  Process {
    id: imdProc
    command: ["/usr/local/bin/omarchy-tablet-imd"]
    running: true
    stdinEnabled: true
    stdout: SplitParser {
      onRead: data => {
        var line = data.trim()
        if (line.startsWith("IM_ACTIVE ")) {
          var active = (line.split(" ")[1] === "1")
          root.imActive = active
          if (active) {
            hideDelay.stop()
            if (!Commons.TabletBus.holdAutoShow && !root.physKbd && (root.kbdAuto || root.kbdVisible || root.kbdLockMode)) root.askPlace()
          } else if (!root.kbdPinned) {
            hideDelay.restart()
          }
        }
      }
    }
    onExited: imdRestart.start()
  }

  Timer {
    id: imdRestart
    interval: 1500
    repeat: false
    onTriggered: imdProc.running = true
  }

  function setLanguage(persian) {
    kbdPersian = persian
    kbdSymbols = false
    shiftState = 0
    swipeCandidates = []
    lastSwipedLen = 0
    Util.execDetached("hyprctl switchxkblayout all " + (persian ? "1" : "0"))
  }

  function sendKey(code, forceShift) {
    swipeCandidates = []
    lastSwipedLen = 0
    var mask = 0
    if (forceShift || shiftState > 0) mask |= 1
    if (ctrlActive) mask |= 2
    if (altActive) mask |= 4
    if (superActive) mask |= 8

    if (mask === 0) imdProc.write("TAP " + code + "\n")
    else imdProc.write("COMBO " + mask + " " + code + "\n")

    if (shiftState === 1) shiftState = 0
    if (ctrlActive) ctrlActive = false
    if (altActive) altActive = false
    if (superActive) superActive = false
  }

  function sendCombo(mask, code) {
    imdProc.write("COMBO " + mask + " " + code + "\n")
  }

  function typeWord(word, addSpace) {
    if (!word) return
    if (kbdPersian) {
      for (var p = 0; p < word.length; p++) {
        var pch = word.charAt(p)
        var fc = SwipeDict.FA_CHAR_CODES[pch]
        if (!fc) continue
        if (fc[1]) imdProc.write("SHIFT " + fc[0] + "\n")
        else imdProc.write("TAP " + fc[0] + "\n")
      }
      if (addSpace) imdProc.write("TAP 57\n")
      if (shiftState === 1) shiftState = 0
      lastSwipedLen = word.length + (addSpace ? 1 : 0)
      return
    }
    var upperFirst = (shiftState === 1)
    var allCaps = (shiftState === 2)
    for (var i = 0; i < word.length; i++) {
      var ch = word.charAt(i).toLowerCase()
      var c = charCodes[ch]
      if (!c) continue
      if (allCaps || (upperFirst && i === 0)) imdProc.write("SHIFT " + c + "\n")
      else imdProc.write("TAP " + c + "\n")
    }
    if (addSpace) imdProc.write("TAP 57\n")
    if (shiftState === 1) shiftState = 0
    lastSwipedLen = word.length + (addSpace ? 1 : 0)
  }

  function replaceSwipedWord(newWord) {
    for (var i = 0; i < lastSwipedLen; i++) imdProc.write("TAP 14\n")
    typeWord(newWord, true)
  }

  // Smart window width resize: uses colresize in Scrolling layout, normal resize in Dwindle/Floating!
  function smartResizeWidth(deltaPx) {
    // One dispatcher for every layout: the scrolling layout resizes its column
    // from this too. (A dispatch takes a single dispatcher, not a Lua chunk,
    // so the earlier if/else here never ran.)
    Hyprland.dispatch('hl.dsp.window.resize({ x = ' + Math.round(deltaPx) + ', y = 0, relative = true })')
  }

  function smartResizeHeight(deltaPx) {
    Hyprland.dispatch('hl.dsp.window.resize({ x = 0, y = ' + deltaPx + ', relative = true })')
  }

  // The unified taskbar (Omarchy dock) reaches the keyboard and drawer through here.
  Component.onCompleted: Commons.TabletBus.tablet = root
  Component.onDestruction: if (Commons.TabletBus.tablet === root) Commons.TabletBus.tablet = null

  // ---- Shell IPC so Omarchy Settings can control touch keyboard ----
  ShellIpc {
    target: "arash.tablet"
    function toggleKbd(): string {
      if (root.kbdVisible) { root.kbdVisible = false; root.kbdPinned = false }
      else root.kbdVisible = true
      return root.kbdVisible ? "visible" : "hidden"
    }
    function showKbd(): string {
      root.kbdVisible = true
      kbdFrame.syncPosition()
      return "visible"
    }
    function showKbdLock(): string {
      root.kbdOnLock = true
      root.kbdVisible = true
      Qt.callLater(kbdFrame.syncPosition)
      return "visible"
    }
    function hideKbd(): string {
      root.kbdOnLock = false
      root.kbdVisible = false
      root.kbdPinned = false
      return "hidden"
    }
    // ANR_PANEL: tools/hyprland-dialog asks here when an app stops answering.
    function anrOpen(id: string, app: string, cls: string): string {
      root.anrOpen(id, app, cls)
      return "shown"
    }
    function anrClose(id: string): string {
      root.anrDrop(id)
      return "closed"
    }
    function toggleLang(): string {
      root.setLanguage(!root.kbdPersian)
      return root.kbdPersian ? "fa" : "en"
    }
  }

  // ---- Active Floating Window 1-Finger Drag Handle State ----
  property bool   winFloating: false
  property bool   winFullscreen: false
  property bool   winDragging: false
  property string winAddr: ""
  property int    winX: 0
  property int    winY: 0
  property int    winW: 0
  property int    winH: 0
  property double lastWinMoveMs: 0

  Process {
    id: activeWinProc
    command: ["hyprctl", "activewindow", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (root.winDragging) return
        try {
          var obj = JSON.parse(String(text || "{}"))
          if (obj && obj.address && obj.floating === true && !obj.fullscreen && obj.size && obj.at && obj.size[0] >= 180) {
            root.winAddr = String(obj.address)
            root.winFloating = true
            root.winFullscreen = !!obj.fullscreen
            root.winX = Math.round(obj.at[0])
            root.winY = Math.round(obj.at[1])
            root.winW = Math.round(obj.size[0])
            root.winH = Math.round(obj.size[1])
          } else {
            root.winFloating = false
            root.winAddr = ""
          }
        } catch (e) {
          root.winFloating = false
        }
      }
    }
  }

  Timer {
    id: winSyncDebounce
    interval: 45
    repeat: false
    onTriggered: {}
  }

  Timer {
    id: winSyncHeartbeat
    interval: 650
    repeat: true
    running: false // disabled: removed floating window drag pill
    onTriggered: if (!activeWinProc.running) activeWinProc.running = true
  }

  Connections {
    target: Hyprland
    function onRawEvent(ev) {
      var n = ev ? String(ev.name || "") : ""
      if (n === "activewindow" || n === "activewindowv2" || n === "changefloatingmode" ||
          n === "openwindow" || n === "closewindow" || n === "workspace" || n === "workspacev2" ||
          n === "movewindow" || n === "movewindowv2" || n === "fullscreen") {
        winSyncDebounce.restart()
      }
    }
  }

  // ---- Resize grips between tiled windows (finger or pen) ----
  // The gap between two tiled windows is a few pixels, too thin for a finger,
  // and touch never reaches Hyprland's resize-on-border. Every border shared by
  // two tiled windows on the workspace in view gets a grip: a strip wide enough
  // to hold, and dragging it resizes the pair. It works in the tiling and the
  // scrolling layout, and only the grips take input.
  property var tileHandles: []
  property bool tileDragging: false
  readonly property int tileGrip: 30

  function tileRefresh() {
    if (!tileProc.running && !root.tileDragging) tileProc.running = true
  }

  function tileCompute(text) {
    var out = []
    try {
      var data = JSON.parse(String(text || "{}"))
      var mon = data.mon
      var wins = data.wins || []
      var top = mon.res[1]
      var bottom = mon.h / mon.s - mon.res[3]
      var right = mon.w / mon.s
      var scrolling = data.layout === "scrolling"
      for (var i = 0; i < wins.length; i++) {
        for (var j = 0; j < wins.length; j++) {
          if (i === j) continue
          var a = wins[i]
          var b = wins[j]
          // b to the right of a: a grip on the border between them
          var gapX = b.x - (a.x + a.w)
          if (gapX >= 0 && gapX <= 40) {
            var y0 = Math.max(a.y, b.y, top)
            var y1 = Math.min(a.y + a.h, b.y + b.h, bottom)
            var cx = a.x + a.w + gapX / 2
            if (y1 - y0 > 80 && cx > 20 && cx < right - 20) {
              var own = scrolling && b.address === data.focus
              out.push({ vertical: true, x: cx, y: y0, len: y1 - y0, address: own ? b.address : a.address, flip: own })
            }
          }
          // b under a
          var gapY = b.y - (a.y + a.h)
          if (gapY >= 0 && gapY <= 40) {
            var x0 = Math.max(a.x, b.x, 0)
            var x1 = Math.min(a.x + a.w, b.x + b.w, right)
            var cy = a.y + a.h + gapY / 2
            if (x1 - x0 > 80 && cy > top + 20 && cy < bottom - 20)
              out.push({ vertical: false, x: x0, y: cy, len: x1 - x0, address: a.address })
          }
        }
      }
    } catch (e) {}
    root.tileHandles = out.slice(0, 6)
  }

  Process {
    id: tileProc
    command: ["bash", "-c", "m=$(hyprctl monitors -j | jq -c '.[] | select(.focused) | {w:.width,h:.height,s:.scale,res:.reserved,ws:.activeWorkspace.id}'); l=$(hyprctl activeworkspace -j | jq -r .tiledLayout); f=$(hyprctl activewindow -j | jq -r .address); hyprctl clients -j | jq -c --argjson m \"$m\" --arg l \"$l\" --arg f \"$f\" '{mon:$m, layout:$l, focus:$f, wins:[.[] | select(.workspace.id==$m.ws and .floating==false and .fullscreen==0 and .mapped==true and .hidden==false) | {address, x:.at[0], y:.at[1], w:.size[0], h:.size[1]}]}'"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.tileCompute(text)
    }
  }

  // After the layout's own animation has settled.
  Timer { id: tileSync; interval: 380; running: true; onTriggered: root.tileRefresh() }

  // ---- Room for the keyboard ----
  // As on a phone: while the keyboard is up along the bottom of the screen,
  // tiled and maximized windows end above it, so the box being typed into is
  // never under the keys. A keyboard dragged further up floats over the
  // windows as before, and so does the one on the lock screen.
  PanelWindow {
    id: kbdRoom

    // What the taskbar already keeps free along the bottom.
    readonly property int taskbarRoom: 75
    readonly property bool low: kbdFrame.y + kbdFrame.height > kbdWindow.height - 150
    readonly property int need: Math.max(0, Math.round(kbdWindow.height - kbdFrame.y + 6 - taskbarRoom))

    visible: root.kbdAvoid === "room" && root.kbdVisible && !root.kbdLockMode && !root.kbdDragging && !root.kbdResizing && low && need > 0
    WlrLayershell.namespace: "omarchy-tablet-kbd-room"
    // Hyprland lays layers out from the background up, and each exclusive
    // zone is taken from what is left: on the overlay layer this comes after
    // the taskbar, which then stays at the screen edge.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: need
    color: "transparent"
    implicitHeight: 1

    anchors { bottom: true; left: true; right: true }

    mask: Region {}
  }

  Connections {
    target: Hyprland
    function onRawEvent(ev) {
      var n = ev ? String(ev.name || "") : ""
      if (n === "activewindowv2" || n === "changefloatingmode" || n === "openwindow" || n === "closewindow" ||
          n === "workspacev2" || n === "movewindowv2" || n === "fullscreen" || n === "focusedmonv2")
        tileSync.restart()
    }
  }

  PanelWindow {
    id: tileWindow
    visible: root.tileHandles.length > 0 && !root.sessionLocked
    WlrLayershell.namespace: "omarchy-tablet-tilegrips"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors { top: true; bottom: true; left: true; right: true }

    mask: Region {
      Region { item: grip0 }
      Region { item: grip1 }
      Region { item: grip2 }
      Region { item: grip3 }
      Region { item: grip4 }
      Region { item: grip5 }
    }

    component TileGrip: Item {
      id: grip

      property int slot: 0
      readonly property var spec: slot < root.tileHandles.length ? root.tileHandles[slot] : null
      readonly property bool vertical: !!spec && spec.vertical
      // How far the border has moved in this drag; the bar follows it.
      property real shift: 0

      visible: !!spec
      x: spec ? Math.round(vertical ? spec.x - root.tileGrip / 2 : spec.x) : 0
      y: spec ? Math.round(vertical ? spec.y : spec.y - root.tileGrip / 2) : 0
      width: spec ? (vertical ? root.tileGrip : spec.len) : 0
      height: spec ? (vertical ? spec.len : root.tileGrip) : 0

      Rectangle {
        x: Math.round((parent.width - width) / 2 + (grip.vertical ? grip.shift : 0))
        y: Math.round((parent.height - height) / 2 + (grip.vertical ? 0 : grip.shift))
        width: grip.vertical ? (gripMouse.pressed ? 6 : 4) : 48
        height: grip.vertical ? 48 : (gripMouse.pressed ? 6 : 4)
        radius: root.keyCr
        color: gripMouse.pressed ? root.accent : Util.alpha(root.fg, 0.6)
      }

      MouseArea {
        id: gripMouse

        property real last: 0
        property real pending: 0
        property var held: null

        function along(mouse) { return grip.vertical ? mouse.x : mouse.y }

        function flush() {
          var step = Math.round(pending)
          if (step === 0) return
          pending -= step
          grip.shift += step
          if (!held) return
          if (grip.vertical) root.tileResize(held, step, 0)
          else root.tileResize(held, 0, step)
        }

        anchors.fill: parent
        preventStealing: true
        onPressed: function(mouse) {
          root.tileDragging = true
          held = grip.spec
          last = along(mouse)
          pending = 0
          grip.shift = 0
        }
        onPositionChanged: function(mouse) {
          if (!pressed) return
          pending += along(mouse) - last
          last = along(mouse)
          if (!gripStep.running) gripStep.start()
        }
        onReleased: {
          flush()
          grip.shift = 0
          root.tileDragging = false
          tileSync.restart()
        }
        onCanceled: {
          grip.shift = 0
          root.tileDragging = false
          tileSync.restart()
        }

        Timer { id: gripStep; interval: 33; onTriggered: gripMouse.flush() }
      }
    }

    TileGrip { id: grip0; slot: 0 }
    TileGrip { id: grip1; slot: 1 }
    TileGrip { id: grip2; slot: 2 }
    TileGrip { id: grip3; slot: 3 }
    TileGrip { id: grip4; slot: 4 }
    TileGrip { id: grip5; slot: 5 }
  }

  // Click-through-everywhere-else overlay with a centered 1-finger drag pill
  // sitting over the active floating window's titlebar. Never covers left tabs
  // or right window buttons; smoothly drags 1:1 without tiling or layout switch!
  PanelWindow {
    id: winDragWindow
    visible: false // disabled: user requested removing floating window black rectangle
    WlrLayershell.namespace: "omarchy-tablet-windrag"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors { top: true; bottom: true; left: true; right: true }

    mask: Region {
      item: root.winDragging ? winDragFull : winDragPill
    }

    Item {
      id: winDragFull
      anchors.fill: parent
    }

    BorderSurface {
      id: winDragPill
      readonly property int pillW: Math.min(200, Math.max(110, Math.round(root.winW * 0.34)))
      readonly property int pillH: 30
      width: pillW
      height: pillH
      x: Math.max(8, Math.min(winDragWindow.width - pillW - 8, root.winX + Math.round((root.winW - pillW) / 2)))
      y: Math.max(44, Math.min(winDragWindow.height - 60, root.winY - 36))
      radius: Math.max(6, root.keyCr)
      color: root.winDragging
        ? Util.alpha(root.accent, 0.28)
        : Util.alpha(root.bg, 0.72)
      borderSpec: Border.flat(root.winDragging ? root.accent : Util.alpha(root.fg, 0.22), 1)

      Row {
        anchors.centerIn: parent
        spacing: 6
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: 46; height: 4; radius: 2
          color: root.winDragging ? root.accent : Util.alpha(root.fg, 0.65)
        }
      }

      MouseArea {
        anchors.fill: parent
        preventStealing: true
        property real startGlobalX: 0
        property real startGlobalY: 0
        property int  origWinX: 0
        property int  origWinY: 0

        onPressed: function(mouse) {
          var gp = winDragPill.mapToItem(winDragFull, mouse.x, mouse.y)
          startGlobalX = gp.x
          startGlobalY = gp.y
          origWinX = root.winX
          origWinY = root.winY
          root.winDragging = true
        }
        onPositionChanged: function(mouse) {
          if (!root.winDragging) return
          var gp = winDragPill.mapToItem(winDragFull, mouse.x, mouse.y)
          var nx = Math.round(origWinX + (gp.x - startGlobalX))
          var ny = Math.round(origWinY + (gp.y - startGlobalY))
          // Clamp so window stays accessible and never slips under the top bar
          nx = Math.max(-root.winW + 140, Math.min(winDragWindow.width - 140, nx))
          ny = Math.max(84, Math.min(winDragWindow.height - 64, ny))
          root.winX = nx
          root.winY = ny
          var now = Date.now()
          if ((now - root.lastWinMoveMs) >= 8) {
            root.lastWinMoveMs = now
            Hyprland.dispatch('hl.dsp.window.move({ x = ' + nx + ', y = ' + ny + ', exact = true })')
          }
        }
        onReleased: {
          if (!root.winDragging) return
          Hyprland.dispatch('hl.dsp.window.move({ x = ' + root.winX + ', y = ' + root.winY + ', exact = true })')
          root.winDragging = false
          winSyncDebounce.restart()
        }
        onCanceled: {
          root.winDragging = false
          winSyncDebounce.restart()
        }
      }
    }
  }

  property double lastShiftMs: 0
  function toggleShift() {
    var now = Date.now()
    if (shiftState === 1 && (now - lastShiftMs) < 380) shiftState = 2
    else if (shiftState > 0) shiftState = 0
    else shiftState = 1
    lastShiftMs = now
  }

  // ==========================================================================
  // 1. UNIFIED BOTTOM DOCK PILLS (FLANKING THE ALWAYS-VISIBLE OMARCHY DOCK)
  //    Left pill:  Workspaces + Layout + Window/Shortcuts Drawer (~215px)
  //    Center:     Omarchy App Dock (always visible, reserved 60px bottom strip)
  //    Right pill: Back + Minimize + Maximize + Close | Touch Keyboard (~230px)
  // ==========================================================================
  PanelWindow {
    id: dockWindow
    // Retired: these buttons now live on the unified taskbar (Omarchy dock).
    visible: false
    WlrLayershell.namespace: "omarchy-tablet-dock-left"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors {
      bottom: true
      left: true
    }
    margins {
      bottom: 6
      left: 12
    }

    implicitWidth: dockFrame.implicitWidth
    implicitHeight: 48

    BorderSurface {
      id: dockFrame
      height: 48
      implicitWidth: dockRow.implicitWidth + 14
      radius: root.cr
      color: Util.alpha(root.bg, 0.88)
      borderSpec: Border.flat(root.popupBorder, root.bw)

      RowLayout {
        id: dockRow
        anchors.centerIn: parent
        spacing: 2

        // Workspaces
        NavBtn {
          glyph: root.icChevronLeft
          btnW: 34
          onTapped: Hyprland.dispatch('hl.dsp.focus({ workspace = "r-1" })')
        }
        NavBtn {
          glyph: String(root.activeWsId)
          btnW: 36
          selected: true
          monoText: true
          onTapped: Hyprland.dispatch('hl.dsp.focus({ workspace = "1" })')
          onLongPressed: Util.execDetached("omarchy-menu toggle system")
        }
        NavBtn {
          glyph: root.icChevronRight
          btnW: 34
          onTapped: Hyprland.dispatch('hl.dsp.focus({ workspace = "r+1" })')
        }

        Rectangle { width: 1; height: 22; color: root.hairline; Layout.leftMargin: 3; Layout.rightMargin: 3 }

        // Layout cycle (Dwindle / Scrolling / Floating)
        NavBtn {
          glyph: root.icLayout
          btnW: 38
          onTapped: Util.execDetached("omarchy-hyprland-workspace-layout-toggle")
          onLongPressed: Util.execDetached("omarchy-hyprland-workspace-layout-toggle scrolling")
        }
        // Window Resize & Shortcuts Drawer
        NavBtn {
          glyph: root.icWindow
          btnW: 38
          selected: root.drawerOpen
          onTapped: root.drawerOpen = !root.drawerOpen
        }
      }
    }
  }

  PanelWindow {
    id: rightDockWindow
    // Retired: these buttons now live on the unified taskbar (Omarchy dock).
    visible: false
    WlrLayershell.namespace: "omarchy-tablet-dock-right"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors {
      bottom: true
      right: true
    }
    margins {
      bottom: 6
      right: 12
    }

    implicitWidth: rightDockFrame.implicitWidth
    implicitHeight: 48

    BorderSurface {
      id: rightDockFrame
      height: 48
      implicitWidth: rightDockRow.implicitWidth + 14
      radius: root.cr
      color: Util.alpha(root.bg, 0.88)
      borderSpec: Border.flat(root.popupBorder, root.bw)

      RowLayout {
        id: rightDockRow
        anchors.centerIn: parent
        spacing: 2

        // Back (tap=Esc, hold=Alt+Left)
        NavBtn {
          glyph: root.icBack
          btnW: 38
          onTapped: root.sendKey(1, false)
          onLongPressed: root.sendCombo(4, 105)
        }
        // Minimize active window to Omarchy Dock
        NavBtn {
          glyph: root.icMinimize
          btnW: 38
          onTapped: Util.execDetached("omarchy-hyprland-window-minimize")
        }
        // Maximize / restore active window (hold = true fullscreen)
        NavBtn {
          glyph: root.icMaximize
          btnW: 38
          onTapped: Hyprland.dispatch('hl.dsp.window.fullscreen({ mode = "maximized" })')
          onLongPressed: Hyprland.dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })')
        }
        // Close active window
        NavBtn {
          glyph: root.icClose
          btnW: 38
          danger: true
          onTapped: Hyprland.dispatch("hl.dsp.window.close()")
        }

        Rectangle { width: 1; height: 22; color: root.hairline; Layout.leftMargin: 3; Layout.rightMargin: 3 }

        // Touch Keyboard (tap=toggle, hold=pin)
        NavBtn {
          glyph: root.kbdPinned ? root.icPin : root.icKeyboard
          btnW: 42
          selected: root.kbdVisible || root.kbdPinned
          onTapped: {
            if (root.kbdVisible) {
              root.kbdVisible = false
              root.kbdPinned = false
            } else {
              root.kbdVisible = true
            }
          }
          onLongPressed: {
            root.kbdVisible = true
            root.kbdPinned = !root.kbdPinned
          }
        }
      }
    }
  }

  // ==========================================================================
  // 2. FADE-IN / FADE-OUT WINDOW RESIZE & OMARCHY SHORTCUTS DRAWER
  // ==========================================================================
  PanelWindow {
    id: drawerWindow
    readonly property bool open: root.drawerOpen && root.dockExpanded && !root.sessionLocked
    visible: open || drawerFrame.shown > 0
    WlrLayershell.namespace: "omarchy-tablet-drawer"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors {
      bottom: true
      right: true
    }
    margins {
      bottom: 66
      right: 12
    }

    implicitWidth: drawerFrame.implicitWidth
    implicitHeight: drawerFrame.implicitHeight

    Region { id: drawerEmpty }
    Region { id: drawerHit; item: drawerFrame }
    mask: drawerWindow.open ? drawerHit : drawerEmpty

    BorderSurface {
      id: drawerFrame
      property real shown: drawerWindow.open ? 1 : 0
      Behavior on shown {
        NumberAnimation {
          duration: Style.duration(drawerWindow.open ? 200 : 140)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
      opacity: shown
      transform: Translate { y: Math.round((1 - drawerFrame.shown) * 6) }

      implicitWidth: drawerCol.implicitWidth + 16
      implicitHeight: drawerCol.implicitHeight + 16
      radius: root.cr
      color: root.bg
      borderSpec: Border.flat(root.popupBorder, root.bw)

      Column {
        id: drawerCol
        anchors.centerIn: parent
        spacing: 6

        // Row 1: Scrolling & Tiling Window Resize + Arrangement
        Row {
          spacing: 4
          ActionChip { label: "W−"; onTapped: root.smartResizeWidth(-140) }
          ActionChip { label: "W+"; onTapped: root.smartResizeWidth(140) }
          ActionChip { label: "H−"; onTapped: root.smartResizeHeight(-100) }
          ActionChip { label: "H+"; onTapped: root.smartResizeHeight(100) }
          Rectangle { width: 1; height: 24; anchors.verticalCenter: parent.verticalCenter; color: root.hairline }
          ActionChip { label: "FLOAT"; onTapped: Hyprland.dispatch('hl.dsp.window.float({ action = "toggle" })') }
          ActionChip { label: "MIN";   onTapped: Util.execDetached("omarchy-hyprland-window-minimize") }
          ActionChip { label: "MAX";   onTapped: Hyprland.dispatch('hl.dsp.window.fullscreen({ mode = "maximized" })') }
          ActionChip { label: "FULL";  onTapped: Hyprland.dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })') }
          ActionChip { label: root.icLeft + " SWAP"; onTapped: Hyprland.dispatch('hl.dsp.window.swap({ direction = "l" })') }
          ActionChip { label: "SWAP " + root.icRight; onTapped: Hyprland.dispatch('hl.dsp.window.swap({ direction = "r" })') }
        }

        Rectangle { width: parent.width; height: 1; color: root.hairline }

        // Row 2: Common Omarchy Shortcuts
        Row {
          spacing: 4
          ActionChip { label: "DWINDLE"; onTapped: { Util.execDetached("omarchy-hyprland-workspace-layout-toggle dwindle"); root.drawerOpen = false } }
          ActionChip { label: "SCROLL";  onTapped: { Util.execDetached("omarchy-hyprland-workspace-layout-toggle scrolling"); root.drawerOpen = false } }
          ActionChip { label: "FREE";    onTapped: { Util.execDetached("omarchy-hyprland-workspace-layout-toggle floating"); root.drawerOpen = false } }
          Rectangle { width: 1; height: 24; anchors.verticalCenter: parent.verticalCenter; color: root.hairline }
          ActionChip { label: root.icCapture + " CAP";  onTapped: { root.drawerOpen = false; Util.execDetached("omarchy-menu toggle capture") } }
          ActionChip { label: root.icTheme + " THEME";  onTapped: { root.drawerOpen = false; Util.execDetached("omarchy-menu toggle theme") } }
          ActionChip { label: root.icWall + " BG";      onTapped: { root.drawerOpen = false; Util.execDetached("omarchy-menu toggle background") } }
          ActionChip { label: root.icClip + " CLIP";    onTapped: { root.drawerOpen = false; Util.execDetached('omarchy-shell shell toggle omarchy.clipboard "{}"') } }
          ActionChip { label: root.icSettings + " SET"; onTapped: { root.drawerOpen = false; Util.execDetached("omarchy-shell arash.settings toggle") } }
          ActionChip { label: root.icLock + " LOCK"; onTapped: { root.drawerOpen = false; Util.execDetached("omarchy-system-lock") } }
          ActionChip { label: root.icPower + " SYS";    onTapped: { root.drawerOpen = false; Util.execDetached("omarchy-menu toggle system") } }
        }
      }
    }
  }

  // ==========================================================================
  // "NOT RESPONDING" PANEL
  // ==========================================================================
  // One entry per hung app: { id, app, cls, since }. The first is on screen.
  property var anrList: []
  property double anrNow: 0

  function anrOpen(id, app, cls) {
    var list = root.anrList.filter(function(e) { return e.id !== id && e.cls !== cls })
    list.push({ id: String(id), app: String(app || cls || "An app"), cls: String(cls || ""), since: Date.now() })
    root.anrNow = Date.now()
    root.anrList = list
  }

  function anrDrop(id) {
    root.anrList = root.anrList.filter(function(e) { return e.id !== id })
  }

  // The wrapper that Hyprland started reads the answer from this file.
  function anrAnswer(choice) {
    if (root.anrList.length === 0) return
    var entry = root.anrList[0]
    Quickshell.execDetached(["bash", "-c",
      "d=\"${XDG_RUNTIME_DIR:-/tmp}/omarchy-anr\"; mkdir -p \"$d\" && printf '%s\\n' \"$2\" > \"$d/$1.new\" && mv \"$d/$1.new\" \"$d/$1\"",
      "_", entry.id, choice])
    root.anrDrop(entry.id)
  }

  Timer {
    interval: 1000
    repeat: true
    running: root.anrList.length > 0
    onTriggered: root.anrNow = Date.now()
  }

  PanelWindow {
    id: anrWindow

    readonly property var entry: root.anrList.length > 0 ? root.anrList[0] : null
    readonly property int waited: entry ? Math.max(0, Math.round((root.anrNow - entry.since) / 1000)) : 0

    visible: !!entry && !root.sessionLocked
    WlrLayershell.namespace: "omarchy-tablet-anr"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: Util.alpha("#000000", 0.42)

    anchors { top: true; bottom: true; left: true; right: true }

    // Touches beside the card go nowhere: the app under it is not answering.
    MouseArea { anchors.fill: parent }

    BorderSurface {
      id: anrCard
      anchors.centerIn: parent
      width: Math.min(parent.width - 48, 560)
      height: anrCol.implicitHeight + 56
      radius: root.cr
      color: root.bg
      borderSpec: Border.flat(root.popupBorder, root.bw)

      MouseArea { anchors.fill: parent }

      Column {
        id: anrCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 28
        spacing: 14

        Row {
          spacing: 10
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            color: root.urgent
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "NOT RESPONDING" + (root.anrList.length > 1 ? "  ·  1 OF " + root.anrList.length : "")
            color: root.muted
            font.family: root.mono
            font.pixelSize: 12
            font.letterSpacing: 1.4
            font.weight: Font.DemiBold
          }
        }

        Text {
          width: parent.width
          text: anrWindow.entry ? anrWindow.entry.app : ""
          color: root.fg
          font.family: root.mono
          font.pixelSize: 26
          font.weight: Font.DemiBold
          elide: Text.ElideRight
          maximumLineCount: 2
          wrapMode: Text.WordWrap
        }

        Text {
          width: parent.width
          text: "It has not answered for " + (anrWindow.waited < 60 ? anrWindow.waited + " s" : Math.floor(anrWindow.waited / 60) + " min " + (anrWindow.waited % 60) + " s")
            + ". Wait if it is busy, close it and lose what was not saved, or have an agent find out why."
          color: root.muted
          font.family: root.mono
          font.pixelSize: 13
          lineHeight: 1.35
          wrapMode: Text.WordWrap
        }

        Rectangle { width: parent.width; height: 1; color: root.hairline }

        Row {
          id: anrButtons
          width: parent.width
          spacing: 10
          readonly property real each: (width - spacing * 2) / 3

          AnrBtn { width: anrButtons.each; label: "Wait"; onTapped: root.anrAnswer("wait") }
          AnrBtn { width: anrButtons.each; label: "Diagnose"; tone: root.accent; onTapped: root.anrAnswer("diagnose") }
          AnrBtn { width: anrButtons.each; label: "Close app"; tone: root.urgent; onTapped: root.anrAnswer("terminate") }
        }
      }
    }

    component AnrBtn: BorderSurface {
      id: abtn
      property string label: ""
      property color tone: root.fg
      signal tapped()

      height: 52
      radius: root.keyCr
      color: abtnMouse.pressed ? Style.pressedFillFor(root.fg, root.accent, root.urgent) : Style.normalFillFor(root.fg, root.accent, root.urgent)
      borderSpec: Border.flat(abtn.tone === root.fg ? root.hairline : Util.alpha(abtn.tone, 0.6), 1)

      Text {
        anchors.centerIn: parent
        text: abtn.label.toUpperCase()
        color: abtn.tone
        font.family: root.mono
        font.pixelSize: 13
        font.letterSpacing: 0.8
        font.weight: Font.DemiBold
      }
      MouseArea {
        id: abtnMouse
        anchors.fill: parent
        onClicked: abtn.tapped()
      }
    }
  }

  // ==========================================================================
  // 3. OMARCHY FLOATING / DOCKABLE / RESIZABLE / PINNABLE / SWIPE KEYBOARD
  // ==========================================================================
  PanelWindow {
    id: kbdWindow
    // Also shown above the lock screen (Hyprland layer rule above_lock = 2), where the
    // lock's Keyboard button opens it and its keys type into the password field.
    readonly property bool open: root.kbdVisible
    // Keep the overlay surface permanently mapped (empty click-through mask when closed)
    // so opening the keyboard never creates a fresh layer-shell surface or triggers
    // Hyprland's layer-open scale/popin flash on the right side of the screen.
    visible: true
    WlrLayershell.namespace: "omarchy-tablet-kbd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    onWidthChanged: kbdFrame.syncPosition()
    onHeightChanged: kbdFrame.syncPosition()

    Region { id: emptyRegion }
    Region { id: frameRegion; item: (kbdWindow.open && !root.kbdDragging && !root.kbdResizing) ? kbdFrame : null }
    Region { id: fullDragRegion; width: kbdWindow.width; height: kbdWindow.height }

    mask: !kbdWindow.open ? emptyRegion : ((root.kbdDragging || root.kbdResizing) ? fullDragRegion : frameRegion)

    BorderSurface {
      id: kbdFrame
      visible: (kbdWindow.open || shown > 0.001) && kbdWindow.width > 0 && kbdWindow.height > 0
      property real shown: kbdWindow.open ? 1 : 0
      Behavior on shown {
        NumberAnimation {
          duration: Style.duration(kbdWindow.open ? 100 : 80)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }

      opacity: shown
      transform: Translate { y: Math.round((1 - kbdFrame.shown) * 6) }

      width: (root.kbdFloating || root.kbdLockMode) ? Math.min(kbdWindow.width - 24, root.floatW) : Math.min(kbdWindow.width - 24, root.dockW)
      height: (root.kbdFloating || root.kbdLockMode) ? root.floatH : root.dockH

      function syncPosition() {
        if (kbdWindow.width <= 0 || kbdWindow.height <= 0 || root.kbdDragging) return
        if (root.kbdLockMode) {
          // Lock screen: bottom-right, clear of the password field at bottom-left.
          x = kbdWindow.width - width - 16
          y = kbdWindow.height - height - 16
        } else if (root.kbdFloating) {
          var away = root.kbdAvoid === "move"
          x = Math.max(8, Math.min(kbdWindow.width - width - 8, away && root.dodgeX >= 0 ? root.dodgeX : homeX()))
          y = Math.max(44, Math.min(kbdWindow.height - height - 8, away && root.dodgeY >= 0 ? root.dodgeY : homeY()))
        } else {
          x = Math.round((kbdWindow.width - width) / 2)
          y = kbdWindow.height - height - 68
        }
      }

      function homeX() { return root.kbdHomed ? Math.round((kbdWindow.width - width) / 2) : root.floatX }
      function homeY() { return root.kbdHomed ? kbdWindow.height - height - 78 : root.floatY }

      // It slides when it steps aside while open; it never slides in from
      // where it was last time.
      readonly property bool glide: shown > 0.99 && !root.kbdDragging && !root.kbdResizing
      Behavior on x { enabled: kbdFrame.glide; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
      Behavior on y { enabled: kbdFrame.glide; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

      Component.onCompleted: syncPosition()
      onWidthChanged: syncPosition()
      onHeightChanged: syncPosition()

      Connections {
        target: root
        function onKbdFloatingChanged() { kbdFrame.syncPosition() }
        function onKbdLockModeChanged() { kbdFrame.syncPosition() }
        function onSessionLockedChanged() {
          // Start every lock and every unlock with the keyboard closed.
          root.kbdOnLock = false
          root.kbdVisible = false
          root.kbdPinned = false
          kbdFrame.syncPosition()
        }
      }

      // Compute uniform key row height dynamically from current resizable kbdFrame.height!
      readonly property int fixedOverhead: root.pad * 2 + root.headerH + 1 + (root.kbdDevRow ? (root.devRowH + root.gap) : 0) + (6 * root.gap)
      readonly property int keyRowH: Math.max(32, Math.floor((height - fixedOverhead) / 5))

      radius: root.cr
      color: root.bg
      borderSpec: Border.flat((root.kbdPinned || root.kbdResizing) ? root.accent : root.popupBorder, root.bw)

      Column {
        id: kbdCol
        anchors.fill: parent
        anchors.margins: root.pad
        spacing: root.gap

        // ---- Header Strip (drag handle + swipe candidates + monochrome controls) ----
        RowLayout {
          width: parent.width
          height: root.headerH
          spacing: 4

          Item {
            id: dragHandle
            Layout.fillWidth: true
            Layout.fillHeight: true

            RowLayout {
              anchors.fill: parent
              spacing: 6

              Text {
                text: root.icDrag
                color: root.kbdDragging ? root.accent : root.muted
                font.family: root.mono
                font.pixelSize: 16
                leftPadding: 4
              }

              // Show swipe candidate chips when available, else minimal status label
              Row {
                visible: root.swipeCandidates.length > 0
                spacing: 4
                Repeater {
                  model: root.swipeCandidates
                  delegate: BorderSurface {
                    required property string modelData
                    required property int index
                    height: 26
                    width: candTxt.implicitWidth + 16
                    radius: root.keyCr
                    color: index === 0
                      ? Style.selectedFillFor(root.fg, root.accent, root.urgent)
                      : Style.normalFillFor(root.fg, root.accent, root.urgent)
                    borderSpec: Border.flat(index === 0 ? Util.alpha(root.accent, 0.7) : root.hairline, 1)
                    Text {
                      id: candTxt
                      anchors.centerIn: parent
                      text: modelData
                      color: index === 0 ? root.accent : root.fg
                      font.family: root.kbdPersian ? "Vazirmatn" : root.mono
                      font.pixelSize: root.kbdPersian ? 13 : 12
                    }
                    MouseArea {
                      anchors.fill: parent
                      onClicked: {
                        if (index > 0) root.replaceSwipedWord(modelData)
                        root.swipeCandidates = []
                      }
                    }
                  }
                }
              }

              Text {
                visible: root.swipeCandidates.length === 0
                text: (root.kbdPersian ? "FA · " : "EN · ") + (root.kbdPinned ? "PINNED" : (root.imActive ? "ACTIVE" : "SWIPE"))
                color: root.kbdPinned ? root.accent : root.muted
                font.family: root.mono
                font.pixelSize: Math.max(11, Style.font.caption)
                font.letterSpacing: 0.8
              }

              Item { Layout.fillWidth: true }
            }

            DragHandler {
              id: kbdDragHandler
              target: kbdFrame
              enabled: root.swipeCandidates.length === 0 && !root.kbdLockMode
              dragThreshold: 0
              xAxis.enabled: true
              xAxis.minimum: 8
              xAxis.maximum: Math.max(8, kbdWindow.width - kbdFrame.width - 8)
              yAxis.enabled: true
              yAxis.minimum: 44
              yAxis.maximum: Math.max(44, kbdWindow.height - kbdFrame.height - 8)
              onActiveChanged: {
                if (active) {
                  root.kbdDragging = true
                  if (!root.kbdFloating) {
                    root.floatX = Math.round(kbdFrame.x)
                    root.floatY = Math.round(kbdFrame.y)
                    root.kbdFloating = true
                  }
                } else {
                  root.floatX = Math.max(8, Math.min(kbdWindow.width - kbdFrame.width - 8, Math.round(kbdFrame.x)))
                  root.floatY = Math.max(44, Math.min(kbdWindow.height - kbdFrame.height - 8, Math.round(kbdFrame.y)))
                  root.kbdHomed = false
                  root.dodgeX = -1
                  root.dodgeY = -1
                  root.kbdDragging = false
                  kbdFrame.syncPosition()
                }
              }
            }
          }

          HeaderBtn {
            glyph: root.kbdPersian ? "FA" : "EN"
            monoText: true
            selected: root.kbdPersian
            onTapped: root.setLanguage(!root.kbdPersian)
          }
          HeaderBtn {
            glyph: root.icTerm
            selected: root.kbdDevRow
            onTapped: root.kbdDevRow = !root.kbdDevRow
          }
          HeaderBtn {
            glyph: root.kbdFloating ? root.icDock : root.icFloat
            selected: root.kbdFloating
            onTapped: {
              root.kbdFloating = !root.kbdFloating
              root.kbdHomed = true
              root.dodgeX = -1
              root.dodgeY = -1
              kbdFrame.syncPosition()
            }
          }
          HeaderBtn {
            glyph: root.kbdPinned ? root.icPin : root.icPinOff
            selected: root.kbdPinned
            onTapped: root.kbdPinned = !root.kbdPinned
          }
          HeaderBtn {
            glyph: root.icChevronDown
            onTapped: {
              root.kbdPinned = false
              root.kbdVisible = false
            }
          }
        }

        Rectangle { width: parent.width; height: 1; color: root.hairline }

        // ---- Power / Modifier Row ----
        RowLayout {
          visible: root.kbdDevRow
          width: parent.width
          height: root.devRowH
          spacing: 4

          KeyCap { label: "ESC";   code: 1;   mutedCap: true; showPopup: false; weight: 1.1 }
          KeyCap { label: "TAB";   code: 15;  mutedCap: true; showPopup: false; weight: 1.1 }
          KeyCap { label: "CTRL";  mutedCap: true; showPopup: false; selected: root.ctrlActive;  weight: 1.2; customAction: function() { root.ctrlActive = !root.ctrlActive } }
          KeyCap { label: "ALT";   mutedCap: true; showPopup: false; selected: root.altActive;   weight: 1.0; customAction: function() { root.altActive = !root.altActive } }
          KeyCap { label: "SUPER"; mutedCap: true; showPopup: false; selected: root.superActive; weight: 1.3; customAction: function() { root.superActive = !root.superActive } }
          KeyCap { label: "/";     code: 53;  mutedCap: true; weight: 0.85 }
          KeyCap { label: "-";     code: 12;  mutedCap: true; weight: 0.85 }
          KeyCap { label: "_";     code: 12;  forceShift: true; mutedCap: true; weight: 0.85 }
          KeyCap { label: root.icLeft;  code: 105; mutedCap: true; showPopup: false; repeatable: true; weight: 0.95 }
          KeyCap { label: root.icDown;  code: 108; mutedCap: true; showPopup: false; repeatable: true; weight: 0.95 }
          KeyCap { label: root.icUp;    code: 103; mutedCap: true; showPopup: false; repeatable: true; weight: 0.95 }
          KeyCap { label: root.icRight; code: 106; mutedCap: true; showPopup: false; repeatable: true; weight: 0.95 }
          KeyCap { label: "DEL";   code: 111; mutedCap: true; showPopup: false; repeatable: true; weight: 1.0 }
        }

        // ---- Row 1: Numbers (EN / Persian ۱-۰) or Symbols ----
        RowLayout {
          width: parent.width
          height: kbdFrame.keyRowH
          spacing: 4

          Repeater {
            model: root.kbdSymbols
              ? [
                  { l: "!", c: 2,  s: true }, { l: "@", c: 3,  s: true }, { l: "#", c: 4,  s: true },
                  { l: "$", c: 5,  s: true }, { l: "%", c: 6,  s: true }, { l: "^", c: 7,  s: true },
                  { l: "&", c: 8,  s: true }, { l: "*", c: 9,  s: true }, { l: "(", c: 10, s: true },
                  { l: ")", c: 11, s: true }
                ]
              : (root.kbdPersian
                ? [
                    { l: "۱", c: 2  }, { l: "۲", c: 3  }, { l: "۳", c: 4  }, { l: "۴", c: 5  }, { l: "۵", c: 6  },
                    { l: "۶", c: 7  }, { l: "۷", c: 8  }, { l: "۸", c: 9  }, { l: "۹", c: 10 }, { l: "۰", c: 11 }
                  ]
                : [
                    { l: "1", c: 2  }, { l: "2", c: 3  }, { l: "3", c: 4  }, { l: "4", c: 5  }, { l: "5", c: 6  },
                    { l: "6", c: 7  }, { l: "7", c: 8  }, { l: "8", c: 9  }, { l: "9", c: 10 }, { l: "0", c: 11 }
                  ])
            delegate: KeyCap {
              required property var modelData
              label: modelData.l
              code: modelData.c
              forceShift: !!modelData.s
            }
          }
        }

        // ---- Letter Block (Rows 2, 3, 4 wrapped in a swipe-enabled zone for EN glide typing!) ----
        Item {
          id: letterZone
          width: parent.width
          height: kbdFrame.keyRowH * 3 + root.gap * 2

          Column {
            anchors.fill: parent
            spacing: root.gap

            // ---- Row 2: QWERTYUIOP / Persian ض ص ث ق ف غ ع ه خ ح ج چ ----
            RowLayout {
              width: parent.width
              height: kbdFrame.keyRowH
              spacing: 4

              Repeater {
                model: root.kbdSymbols
                  ? [
                      { l: "-", c: 12, s: false }, { l: "_", c: 12, s: true  }, { l: "=", c: 13, s: false },
                      { l: "+", c: 13, s: true  }, { l: "[", c: 26, s: false }, { l: "]", c: 27, s: false },
                      { l: "{", c: 26, s: true  }, { l: "}", c: 27, s: true  }, { l: "\\", c: 43, s: false },
                      { l: "|", c: 43, s: true  }
                    ]
                  : (root.kbdPersian
                    ? [
                        { l: "ض", c: 16 }, { l: "ص", c: 17 }, { l: "ث", c: 18 }, { l: "ق", c: 19 },
                        { l: "ف", c: 20 }, { l: "غ", c: 21 }, { l: "ع", c: 22 }, { l: "ه", c: 23 },
                        { l: "خ", c: 24 }, { l: "ح", c: 25 }, { l: "ج", c: 26 }, { l: "چ", c: 27 }
                      ]
                    : [
                        { l: "q", c: 16 }, { l: "w", c: 17 }, { l: "e", c: 18 }, { l: "r", c: 19 }, { l: "t", c: 20 },
                        { l: "y", c: 21 }, { l: "u", c: 22 }, { l: "i", c: 23 }, { l: "o", c: 24 }, { l: "p", c: 25 }
                      ])
                delegate: KeyCap {
                  required property var modelData
                  label: (!root.kbdSymbols && !root.kbdPersian && root.shiftState > 0) ? modelData.l.toUpperCase() : modelData.l
                  keyId: modelData.l
                  code: modelData.c
                  forceShift: !!modelData.s
                }
              }
            }

            // ---- Row 3: ASDFGHJKL / Persian ش س ی ب ل ا ت ن م ک گ ----
            RowLayout {
              width: parent.width
              height: kbdFrame.keyRowH
              spacing: 4

              Item { visible: !root.kbdSymbols && !root.kbdPersian; Layout.preferredWidth: 18 }
              Repeater {
                model: root.kbdSymbols
                  ? [
                      { l: "`", c: 41, s: false }, { l: "~", c: 41, s: true  }, { l: ";", c: 39, s: false },
                      { l: ":", c: 39, s: true  }, { l: "'", c: 40, s: false }, { l: "\"", c: 40, s: true },
                      { l: "<", c: 51, s: true  }, { l: ">", c: 52, s: true  }, { l: "/", c: 53, s: false },
                      { l: "?", c: 53, s: true  }
                    ]
                  : (root.kbdPersian
                    ? [
                        { l: root.shiftState > 0 ? "ؤ" : "ش", c: 30 },
                        { l: root.shiftState > 0 ? "ئ" : "س", c: 31 },
                        { l: "ی", c: 32 },
                        { l: "ب", c: 33 },
                        { l: "ل", c: 34 },
                        { l: root.shiftState > 0 ? "آ" : "ا", c: 35 },
                        { l: "ت", c: 36 },
                        { l: "ن", c: 37 },
                        { l: "م", c: 38 },
                        { l: "ک", c: 39 },
                        { l: "گ", c: 40 }
                      ]
                    : [
                        { l: "a", c: 30 }, { l: "s", c: 31 }, { l: "d", c: 32 }, { l: "f", c: 33 }, { l: "g", c: 34 },
                        { l: "h", c: 35 }, { l: "j", c: 36 }, { l: "k", c: 37 }, { l: "l", c: 38 }
                      ])
                delegate: KeyCap {
                  required property var modelData
                  label: (!root.kbdSymbols && !root.kbdPersian && root.shiftState > 0) ? modelData.l.toUpperCase() : modelData.l
                  keyId: modelData.l
                  code: modelData.c
                  forceShift: !!modelData.s
                }
              }
              Item { visible: !root.kbdSymbols && !root.kbdPersian; Layout.preferredWidth: 18 }
            }

            // ---- Row 4: Shift + ZXCVBNM / Persian ظ ط ز ر ذ د پ و + Backspace (with swipe-left word delete!) ----
            RowLayout {
              width: parent.width
              height: kbdFrame.keyRowH
              spacing: 4

              KeyCap {
                label: root.shiftState === 2 ? root.icCaps : root.icShift
                keyId: "__SHIFT__"
                showPopup: false
                mutedCap: true
                selected: root.shiftState > 0
                weight: 1.4
                customAction: function() { root.toggleShift() }
              }

              Repeater {
                model: root.kbdSymbols
                  ? [
                      { l: "HOME", c: 102 }, { l: "END", c: 107 },
                      { l: "PGUP", c: 104 }, { l: "PGDN", c: 109 },
                      { l: "COPY", c: 46, ctrl: true }, { l: "PASTE", c: 47, ctrl: true },
                      { l: "UNDO", c: 44, ctrl: true }
                    ]
                  : (root.kbdPersian
                    ? [
                        { l: "ظ", c: 44 }, { l: "ط", c: 45 },
                        { l: root.shiftState > 0 ? "ژ" : "ز", c: 46 },
                        { l: "ر", c: 47 },
                        { l: root.shiftState > 0 ? "‌" : "ذ", c: 48 },
                        { l: "د", c: 49 }, { l: "پ", c: 50 }, { l: "و", c: 51 }
                      ]
                    : [
                        { l: "z", c: 44 }, { l: "x", c: 45 }, { l: "c", c: 46 }, { l: "v", c: 47 },
                        { l: "b", c: 48 }, { l: "n", c: 49 }, { l: "m", c: 50 }
                      ])
                delegate: KeyCap {
                  required property var modelData
                  label: (!root.kbdSymbols && !root.kbdPersian && root.shiftState > 0) ? modelData.l.toUpperCase() : modelData.l
                  keyId: modelData.l
                  code: modelData.c
                  forceShift: !!modelData.s
                  customAction: modelData.ctrl ? function() { root.sendCombo(2, modelData.c) } : null
                }
              }

              // Backspace with hold-to-repeat AND swipe-left word delete!
              BorderSurface {
                id: bsKey
                readonly property bool isPressedVis: bsMa.pressed || (root.activeKeyId === "__BS__")
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1.4 * 60
                radius: root.keyCr
                color: isPressedVis ? Style.pressedFillFor(root.fg, root.accent, root.urgent) : Util.alpha(root.fg, 0.03)
                borderSpec: Border.flat(isPressedVis ? root.accent : root.hairline, 1)
                Text {
                  anchors.centerIn: parent
                  text: root.icBackspace
                  color: bsKey.isPressedVis ? root.accent : Util.alpha(root.fg, 0.82)
                  font.family: root.mono
                  font.pixelSize: 16
                }
                Timer { id: bsDelay; interval: 340; repeat: false; onTriggered: bsTick.start() }
                Timer { id: bsTick;  interval: 46;  repeat: true;  onTriggered: root.sendKey(14, false) }
                MouseArea {
                  id: bsMa
                  anchors.fill: parent
                  property real px: 0
                  property bool swiped: false
                  onPressed: mouse => { px = mouse.x; swiped = false; bsDelay.start() }
                  onPositionChanged: mouse => {
                    if (!pressed || swiped) return
                    if (mouse.x - px < -38) {
                      swiped = true
                      bsDelay.stop(); bsTick.stop()
                      root.sendCombo(2, 14) // Ctrl+Backspace = delete word!
                    }
                  }
                  onReleased: {
                    bsDelay.stop(); bsTick.stop()
                    if (!swiped) root.sendKey(14, false)
                  }
                  onCanceled: { bsDelay.stop(); bsTick.stop() }
                }
              }
            }
          }

          // ---- Gboard-Style Swipe-to-Type Overlay (active on English ABC letter grid!) ----
          Canvas {
            id: swipeCanvas
            anchors.fill: parent
            z: 20
            property var trail: []
            onPaint: {
              var ctx = getContext("2d")
              ctx.clearRect(0, 0, width, height)
              if (trail.length < 2) return
              ctx.strokeStyle = root.accent
              ctx.lineCap = "round"
              ctx.lineJoin = "round"
              for (var i = 1; i < trail.length; i++) {
                var frac = i / trail.length
                ctx.lineWidth = Math.max(1.5, frac * 4.5)
                ctx.globalAlpha = 0.25 + frac * 0.70
                ctx.beginPath()
                ctx.moveTo(trail[i - 1][0], trail[i - 1][1])
                ctx.lineTo(trail[i][0], trail[i][1])
                ctx.stroke()
              }
            }
          }

          // Non-intrusive glide detector sitting over BOTH English and Persian letter grids!
          // Taps (< 22px travel) highlight + pop up key preview and fire exact key;
          // glides (>= 22px) hide key popup and SHARK2 swipe-type!
          MouseArea {
            id: swipeDetector
            anchors.fill: parent
            z: 21
            enabled: !root.kbdSymbols

            property bool isGliding: false
            property var rawPts: []
            property real startX: 0
            property real startY: 0
            property real lastRecX: 0
            property real lastRecY: 0
            property string startLetter: ""

            function keyInfoAt(x, y) {
              var rowH = kbdFrame.keyRowH + root.gap
              var r = Math.floor(y / rowH)
              if (r < 0 || r > 2) return null
              var topLocal = r * rowH
              var kh = kbdFrame.keyRowH
              var id = "", disp = "", cx = x, kw = width / 10

              if (root.kbdPersian) {
                if (r === 0) {
                  var fa0 = ["ض","ص","ث","ق","ف","غ","ع","ه","خ","ح","ج","چ"]
                  var i0 = Math.floor((x / width) * 12)
                  if (i0 < 0 || i0 >= 12) return null
                  id = fa0[i0]; disp = id; kw = width / 12; cx = (i0 + 0.5) * kw
                } else if (r === 1) {
                  var fa1 = root.shiftState > 0
                    ? ["ؤ","ئ","ی","ب","ل","آ","ت","ن","م","ک","گ"]
                    : ["ش","س","ی","ب","ل","ا","ت","ن","م","ک","گ"]
                  var i1 = Math.floor((x / width) * 11)
                  if (i1 < 0 || i1 >= 11) return null
                  id = fa1[i1]; disp = id; kw = width / 11; cx = (i1 + 0.5) * kw
                } else {
                  var uf = (x / width) * 10.8
                  if (uf < 1.4) return { id: "__SHIFT__", disp: "", cx: 0, topY: topLocal, kw: 0, kh: kh }
                  if (uf > 9.4) return { id: "__BS__", disp: "", cx: 0, topY: topLocal, kw: 0, kh: kh }
                  var fa2 = root.shiftState > 0
                    ? ["ظ","ط","ژ","ر","\u200c","د","پ","و"]
                    : ["ظ","ط","ز","ر","ذ","د","پ","و"]
                  var i2 = Math.floor(uf - 1.4)
                  if (i2 < 0 || i2 >= 8) return null
                  id = fa2[i2]; disp = (id === "\u200c" ? "نیم" : id)
                  kw = width / 10.8; cx = (1.4 + i2 + 0.5) * kw
                }
              } else {
                if (r === 0) {
                  var r0 = ["q","w","e","r","t","y","u","i","o","p"]
                  var idx0 = Math.floor((x / width) * 10)
                  if (idx0 < 0 || idx0 >= 10) return null
                  id = r0[idx0]; disp = root.shiftState > 0 ? id.toUpperCase() : id
                  kw = width / 10; cx = (idx0 + 0.5) * kw
                } else if (r === 1) {
                  var r1 = ["a","s","d","f","g","h","j","k","l"]
                  var innerW = width - 36
                  var idx1 = Math.floor(((x - 18) / innerW) * 9)
                  if (idx1 < 0 || idx1 >= 9) return null
                  id = r1[idx1]; disp = root.shiftState > 0 ? id.toUpperCase() : id
                  kw = innerW / 9; cx = 18 + (idx1 + 0.5) * kw
                } else {
                  var u = (x / width) * 9.8
                  if (u < 1.4) return { id: "__SHIFT__", disp: "", cx: 0, topY: topLocal, kw: 0, kh: kh }
                  if (u > 8.4) return { id: "__BS__", disp: "", cx: 0, topY: topLocal, kw: 0, kh: kh }
                  var r2 = ["z","x","c","v","b","n","m"]
                  var idx2 = Math.floor(u - 1.4)
                  if (idx2 < 0 || idx2 >= 7) return null
                  id = r2[idx2]; disp = root.shiftState > 0 ? id.toUpperCase() : id
                  kw = width / 9.8; cx = (1.4 + idx2 + 0.5) * kw
                }
              }
              var pt = letterZone.mapToItem(kbdWindow.contentItem, cx, topLocal)
              return { id: id, disp: disp, cx: pt.x, topY: pt.y, kw: kw, kh: kh }
            }

            Timer { id: bsHoldDelay; interval: 340; repeat: false; onTriggered: bsHoldTick.start() }
            Timer { id: bsHoldTick;  interval: 46;  repeat: true;  onTriggered: root.sendKey(14, false) }

            onPressed: mouse => {
              startX = mouse.x
              startY = mouse.y
              lastRecX = mouse.x
              lastRecY = mouse.y
              isGliding = false
              rawPts = [[mouse.x, mouse.y]]
              var info = keyInfoAt(mouse.x, mouse.y)
              startLetter = info ? info.id : ""
              if (info) {
                root.showKeyPreview(info.disp, info.cx, info.topY, info.kw, info.kh, info.id)
              }
              if (startLetter === "__BS__") bsHoldDelay.start()
            }

            onPositionChanged: mouse => {
              if (!pressed) return
              if (startLetter === "__BS__") {
                if (mouse.x - startX < -38) {
                  bsHoldDelay.stop(); bsHoldTick.stop()
                  startLetter = "__BS_DONE__"
                  root.sendCombo(2, 14)
                }
                return
              }
              if (startLetter === "__SHIFT__" || startLetter === "" || startLetter === "__BS_DONE__") return

              var dx = mouse.x - startX
              var dy = mouse.y - startY
              if (!isGliding && (dx * dx + dy * dy) > 484) {
                isGliding = true
                root.hideKeyPreview(true)
              }
              if (isGliding) {
                var rdx = mouse.x - lastRecX
                var rdy = mouse.y - lastRecY
                // Spatially decimate (>=6px) while keeping the FULL path from word start to finish!
                if (rdx * rdx + rdy * rdy >= 36) {
                  rawPts.push([mouse.x, mouse.y])
                  lastRecX = mouse.x
                  lastRecY = mouse.y
                  swipeCanvas.trail = rawPts.length > 44 ? rawPts.slice(rawPts.length - 44) : rawPts
                  swipeCanvas.requestPaint()
                }
              }
            }

            onReleased: mouse => {
              bsHoldDelay.stop(); bsHoldTick.stop()
              if (startLetter === "__BS__") {
                root.sendKey(14, false)
              } else if (startLetter === "__SHIFT__") {
                root.toggleShift()
              } else if (isGliding && rawPts.length >= 2) {
                // Always include exact release endpoint
                var lastP = rawPts[rawPts.length - 1]
                if (lastP[0] !== mouse.x || lastP[1] !== mouse.y) rawPts.push([mouse.x, mouse.y])
                var rowH = kbdFrame.keyRowH + root.gap
                var gridW = root.kbdPersian ? 12.0 : 10.0
                var norm = []
                for (var i = 0; i < rawPts.length; i++) {
                  norm.push([
                    (rawPts[i][0] / width) * gridW,
                    (rawPts[i][1] / rowH) - 0.5
                  ])
                }
                var endInfo = keyInfoAt(mouse.x, mouse.y)
                var endLetter = (endInfo && !endInfo.id.startsWith("__")) ? endInfo.id : ""
                var cands = SwipeDict.matchSwipe(norm, startLetter, endLetter, root.kbdPersian)
                if (cands.length > 0) {
                  root.swipeCandidates = cands
                  root.typeWord(cands[0], true)
                }
              } else if (startLetter.length === 1) {
                if (root.kbdPersian) {
                  var fc = SwipeDict.FA_CHAR_CODES[startLetter]
                  if (fc) root.sendKey(fc[0], fc[1])
                } else {
                  var c = root.charCodes[startLetter]
                  if (c) root.sendKey(c, false)
                }
              }
              root.hideKeyPreview(isGliding)
              isGliding = false
              rawPts = []
              swipeCanvas.trail = []
              swipeCanvas.requestPaint()
            }

            onCanceled: {
              bsHoldDelay.stop(); bsHoldTick.stop()
              root.hideKeyPreview(true)
              isGliding = false
              rawPts = []
              swipeCanvas.trail = []
              swipeCanvas.requestPaint()
            }
          }
        }

        // ---- Row 5: 123 | EN/FA | , or ZWNJ | SPACE (cursor scrub!) | . | Return ----
        RowLayout {
          width: parent.width
          height: kbdFrame.keyRowH
          spacing: 4

          KeyCap {
            label: root.kbdSymbols ? (root.kbdPersian ? "ابج" : "ABC") : "123"
            showPopup: false
            mutedCap: true
            selected: root.kbdSymbols
            weight: 1.3
            customAction: function() { root.kbdSymbols = !root.kbdSymbols }
          }
          KeyCap {
            label: root.kbdPersian ? "فا" : "EN"
            showPopup: false
            mutedCap: true
            selected: root.kbdPersian
            weight: 1.0
            customAction: function() { root.setLanguage(!root.kbdPersian) }
          }
          KeyCap {
            label: root.kbdPersian ? "‌نیم" : ","
            code: root.kbdPersian ? 48 : 51
            forceShift: root.kbdPersian
            mutedCap: true
            weight: 0.9
          }

          // Spacebar with Gboard-style horizontal cursor scrubbing!
          BorderSurface {
            id: spaceKey
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 4.5 * 60
            radius: root.keyCr
            color: spMa.pressed ? Style.pressedFillFor(root.fg, root.accent, root.urgent) : Style.normalFillFor(root.fg, root.accent, root.urgent)
            borderSpec: Border.flat((spMa.scrubbing || spMa.pressed) ? root.accent : root.hairline, 1)

            Text {
              anchors.centerIn: parent
              text: spMa.scrubbing ? (root.icLeft + "  CURSOR  " + root.icRight) : (root.kbdPersian ? "فاصله" : "SPACE")
              color: (spMa.scrubbing || spMa.pressed) ? root.accent : root.muted
              font.family: root.kbdPersian ? "Vazirmatn" : root.mono
              font.pixelSize: root.kbdPersian ? 13 : 12
            }

            MouseArea {
              id: spMa
              anchors.fill: parent
              property real lastX: 0
              property bool scrubbing: false
              onPressed: mouse => { lastX = mouse.x; scrubbing = false }
              onPositionChanged: mouse => {
                if (!pressed) return
                var dx = mouse.x - lastX
                if (Math.abs(dx) >= 24) {
                  scrubbing = true
                  root.sendKey(dx > 0 ? 106 : 105, false) // Right or Left arrow
                  lastX = mouse.x
                }
              }
              onReleased: {
                if (!scrubbing) root.sendKey(57, false)
                scrubbing = false
              }
              onCanceled: scrubbing = false
            }
          }

          KeyCap {
            label: (root.kbdPersian && root.shiftState > 0) ? "؟" : "."
            code: (root.kbdPersian && root.shiftState > 0) ? 53 : 52
            mutedCap: true
            weight: 0.9
          }
          KeyCap {
            label: root.icReturn
            showPopup: false
            code: 28
            selected: true
            weight: 1.55
          }
        }
      }

      // ---- Bottom-Right Resize Grip (only in Floating mode!) ----
      Item {
        id: resizeGrip
        visible: root.kbdFloating
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 26
        height: 26
        z: 30

        Text {
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.margins: 2
          text: root.icResize
          color: root.kbdResizing ? root.accent : root.muted
          font.family: root.mono
          font.pixelSize: 12
        }

        MouseArea {
          anchors.fill: parent
          property real startX: 0
          property real startY: 0
          property int initW: 0
          property int initH: 0
          onPressed: mouse => {
            var pt = resizeGrip.mapToItem(kbdWindow.contentItem, mouse.x, mouse.y)
            startX = pt.x
            startY = pt.y
            initW = root.floatW
            initH = root.floatH
            root.floatX = Math.round(kbdFrame.x)
            root.floatY = Math.round(kbdFrame.y)
            root.kbdHomed = false
            root.dodgeX = -1
            root.dodgeY = -1
            root.kbdResizing = true
          }
          onPositionChanged: mouse => {
            if (!pressed) return
            var pt = resizeGrip.mapToItem(kbdWindow.contentItem, mouse.x, mouse.y)
            var nw = Math.round(initW + (pt.x - startX))
            var nh = Math.round(initH + (pt.y - startY))
            root.floatW = Math.max(580, Math.min(kbdWindow.width - root.floatX - 8, Math.min(1360, nw)))
            root.floatH = Math.max(270, Math.min(kbdWindow.height - root.floatY - 8, Math.min(540, nh)))
          }
          onReleased: root.kbdResizing = false
          onCanceled: root.kbdResizing = false
        }
      }
    }

    // ---- Floating Omarchy Key-Press Preview Popup (floats cleanly above pressed key!) ----
    BorderSurface {
      id: keyPreviewPopup
      visible: root.previewVisible && kbdWindow.open && root.previewText.length > 0
      z: 120
      width: Math.max(54, Math.round(root.previewKeyW) + 12)
      height: Math.max(58, Math.round(root.previewKeyH) + 16)
      x: Math.max(4, Math.min(kbdWindow.width - width - 4, Math.round(root.previewCenterX - width / 2)))
      y: Math.max(4, Math.round(root.previewTopY - height - 8))
      radius: root.cr
      color: root.bg
      borderSpec: Border.flat(root.accent, Math.max(1, root.bw))

      Text {
        anchors.centerIn: parent
        text: root.previewText
        color: root.fg
        font.family: (root.kbdPersian && /[\u0600-\u06FF\uFB50-\uFDFF\uFE70-\uFEFF]/.test(root.previewText)) ? "Vazirmatn" : root.mono
        font.pixelSize: (root.kbdPersian && /[\u0600-\u06FF]/.test(root.previewText)) ? 26 : (root.previewText.length > 2 ? 15 : 24)
        font.weight: Font.DemiBold
      }

      Rectangle {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: 3
        width: Math.min(parent.width - 14, 24)
        height: 2
        radius: 1
        color: root.accent
      }
    }
  }

  // ---- Reusable Omarchy Components ----
  component KeyCap: BorderSurface {
    id: kcap
    property string label: ""
    property string keyId: ""
    property int code: 0
    property bool forceShift: false
    property bool mutedCap: false
    property bool selected: false
    property bool repeatable: false
    property bool showPopup: true
    property real weight: 1.0
    property var customAction: null

    readonly property bool isPressedVis: kma.pressed || (keyId !== "" && root.activeKeyId === keyId)

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.preferredWidth: weight * 60
    radius: root.keyCr

    color: {
      if (isPressedVis) return Style.pressedFillFor(root.fg, root.accent, root.urgent)
      if (selected)     return Style.selectedFillFor(root.fg, root.accent, root.urgent)
      if (mutedCap)     return Util.alpha(root.fg, 0.03)
      return Style.normalFillFor(root.fg, root.accent, root.urgent)
    }
    borderSpec: Border.flat(
      isPressedVis ? root.accent : (selected ? Util.alpha(root.accent, 0.85) : root.hairline),
      1
    )

    Text {
      anchors.centerIn: parent
      text: kcap.label
      color: (kcap.selected || kcap.isPressedVis) ? root.accent : (kcap.mutedCap ? Util.alpha(root.fg, 0.82) : root.fg)
      font.family: (root.kbdPersian && /[\u0600-\u06FF\uFB50-\uFDFF\uFE70-\uFEFF]/.test(kcap.label)) ? "Vazirmatn" : root.mono
      font.pixelSize: (root.kbdPersian && /[\u0600-\u06FF]/.test(kcap.label)) ? (kcap.label.length > 2 ? 13 : 18) : (kcap.label.length > 2 ? 12 : 16)
      font.weight: (kcap.selected || kcap.isPressedVis) ? Font.DemiBold : Font.Normal
    }

    function fire() {
      if (kcap.customAction) kcap.customAction()
      else if (kcap.code > 0) root.sendKey(kcap.code, kcap.forceShift)
    }

    Timer { id: repDelay; interval: 340; repeat: false; onTriggered: repTick.start() }
    Timer { id: repTick;  interval: 46;  repeat: true;  onTriggered: kcap.fire() }

    MouseArea {
      id: kma
      anchors.fill: parent
      onPressed: {
        if (kcap.showPopup && kcap.label.length > 0) {
          var tl = kcap.mapToItem(kbdWindow.contentItem, 0, 0)
          root.showKeyPreview(kcap.label, tl.x + kcap.width / 2, tl.y, kcap.width, kcap.height, kcap.keyId || kcap.label)
        }
        kcap.fire()
        if (kcap.repeatable) repDelay.start()
      }
      onReleased: {
        repDelay.stop(); repTick.stop()
        if (kcap.showPopup) root.hideKeyPreview(false)
      }
      onCanceled: {
        repDelay.stop(); repTick.stop()
        if (kcap.showPopup) root.hideKeyPreview(true)
      }
    }
  }

  component HeaderBtn: BorderSurface {
    id: hbtn
    property string glyph: ""
    property bool selected: false
    property bool monoText: false
    signal tapped()

    Layout.preferredWidth: monoText ? 38 : 34
    Layout.preferredHeight: 28
    radius: root.keyCr
    color: hma.pressed
      ? Style.pressedFillFor(root.fg, root.accent, root.urgent)
      : (selected ? Style.selectedFillFor(root.fg, root.accent, root.urgent) : "transparent")
    borderSpec: Border.flat(selected ? Util.alpha(root.accent, 0.65) : "transparent", 1)

    Text {
      anchors.centerIn: parent
      text: hbtn.glyph
      color: hbtn.selected ? root.accent : root.muted
      font.family: root.mono
      font.pixelSize: hbtn.monoText ? 12 : 16
      font.weight: hbtn.monoText ? Font.DemiBold : Font.Normal
    }
    MouseArea {
      id: hma
      anchors.fill: parent
      onClicked: hbtn.tapped()
    }
  }

  component ActionChip: BorderSurface {
    id: chip
    property string label: ""
    signal tapped()

    height: 34
    width: chipTxt.implicitWidth + 20
    radius: root.keyCr
    color: cma.pressed
      ? Style.pressedFillFor(root.fg, root.accent, root.urgent)
      : Style.normalFillFor(root.fg, root.accent, root.urgent)
    borderSpec: Border.flat(cma.pressed ? root.accent : root.hairline, 1)

    Text {
      id: chipTxt
      anchors.centerIn: parent
      text: chip.label
      color: cma.pressed ? root.accent : root.fg
      font.family: root.mono
      font.pixelSize: 12
    }
    MouseArea {
      id: cma
      anchors.fill: parent
      onClicked: chip.tapped()
    }
  }

  component NavBtn: BorderSurface {
    id: nbtn
    property string glyph: ""
    property int btnW: 42
    property bool selected: false
    property bool danger: false
    property bool monoText: false
    signal tapped()
    signal longPressed()

    Layout.preferredWidth: btnW
    Layout.preferredHeight: 38
    radius: root.keyCr
    color: {
      if (nma.pressed) return danger ? Util.alpha(root.urgent, 0.25) : Style.pressedFillFor(root.fg, root.accent, root.urgent)
      if (selected)    return Style.selectedFillFor(root.fg, root.accent, root.urgent)
      return "transparent"
    }
    borderSpec: Border.flat(selected ? Util.alpha(root.accent, 0.6) : "transparent", 1)

    Text {
      anchors.centerIn: parent
      text: nbtn.glyph
      color: nbtn.danger && nma.pressed ? root.urgent : (nbtn.selected ? root.accent : root.fg)
      font.family: root.mono
      font.pixelSize: nbtn.monoText ? 14 : 17
      font.weight: nbtn.monoText ? Font.DemiBold : Font.Normal
    }

    MouseArea {
      id: nma
      anchors.fill: parent
      property bool held: false
      pressAndHoldInterval: 450
      onPressed: held = false
      onPressAndHold: { held = true; nbtn.longPressed() }
      onClicked: { if (!held) nbtn.tapped() }
    }
  }
}
