#!/usr/bin/env python3
"""One unified tablet taskbar for Omarchy on the TB373FU.

Patches local copies of the live files (fetched from the tablet):
  src/Dock.qml, src/DockWindow.qml   (/usr/share/omarchy/shell/plugins/dock)
  src/Tablet.qml                     (~/.config/omarchy/plugins/arash.tablet)
and writes the results to out/. Run: unified_taskbar.py <src-dir> <out-dir>

What changes:
  * The Omarchy dock becomes one full-width glass bar:
      left   : Omarchy menu, workspace prev / number / next, focus window left / right
      centre : apps button + pinned and running apps (running dots, active pill, minimized ring)
      right  : back, minimize, maximize, close, shortcuts drawer, touch keyboard
  * A long press (or right click) on an app opens its menu: show, minimize or restore,
    maximize, new window, keep in dock, quit.
  * A window is matched to the visible desktop entry that names its class in
    StartupWMClass, so a pinned app such as T3 Code owns its window and a tap focuses it.
  * The two separate pills of arash.tablet are retired; its drawer moves to the right.
"""
import pathlib
import sys

src = pathlib.Path(sys.argv[1])
out = pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)


def patch(name, edits):
    s = (src / name).read_text(encoding="utf-8")
    for old, new in edits:
        assert s.count(old) == 1, (name, s.count(old), old[:70])
        s = s.replace(old, new)
    (out / name).write_text(s, encoding="utf-8", newline="\n")
    print("patched", name)


# --------------------------------------------------------------------------- Dock.qml
patch("Dock.qml", [
    ("""  function entryForAppId(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry) return entry
""", """  // Visible entries that name the window class they open, by that class. A
  // hidden helper entry can share the class as its id (T3 Code's URL handler
  // does), and would otherwise take the window from the app's real entry.
  readonly property var classEntries: {
    var values = DesktopEntries.applications.values
    var out = {}
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      var cls = String(entry.startupClass || "")
      if (cls.length > 0 && !entry.noDisplay && !out[cls.toLowerCase()]) out[cls.toLowerCase()] = entry.id
    }
    return out
  }

  function entryForAppId(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry && !entry.noDisplay) return entry
    var claimed = root.classEntries[String(appId || "").toLowerCase()]
    if (claimed) {
      var visible = DesktopEntries.byId(claimed)
      if (visible) return visible
    }
    if (entry) return entry
"""),
    ("""  function quit(item) {""", """  function windowTarget(window) {
    var address = String(window.address || "").trim()
    if (address && address.indexOf("0x") !== 0) address = "0x" + address
    return /^0x[0-9a-f]+$/i.test(address) ? address : ""
  }

  // The window of an app a menu acts on: the focused one, else one on the
  // workspace in view, else the first.
  function mainWindow(item) {
    if (!item || item.windows.length === 0) return null
    var monitor = Hyprland.focusedMonitor
    var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    var onWorkspace = null
    for (var i = 0; i < item.windows.length; i++) {
      var window = item.windows[i]
      if (window.toplevel && window.toplevel.activated) return window
      if (!onWorkspace && !window.minimized && window.workspaceId === workspaceId) onWorkspace = window
    }
    return onWorkspace || item.windows[0]
  }

  function showItem(item) {
    var window = root.mainWindow(item)
    if (window) root.bringForward(window)
  }

  function allMinimized(item) {
    if (!item || item.windows.length === 0) return false
    for (var i = 0; i < item.windows.length; i++) {
      if (!item.windows[i].minimized) return false
    }
    return true
  }

  function minimizeWindow(window) {
    var address = root.windowTarget(window)
    if (address && !window.minimized) Util.execDetached("omarchy-hyprland-window-minimize " + address)
  }

  // A tap on a dock app. Not open: launch it. One window: bring it forward, or
  // put it away when it is already the one in front. Several: bring one
  // forward, and when one is already in front answer true, for the window list.
  function tapItem(item) {
    if (!item) return false
    // Omarchy's per-app click mode (a terminal opens a new window on every
    // click) is left out here: on the tablet a tap manages what is open, and
    // "New window" is in the menu.
    if (item.windows.length === 0) {
      root.launch(item)
      return false
    }
    var front = null
    for (var i = 0; i < item.windows.length; i++) {
      var candidate = item.windows[i]
      if (candidate.toplevel && candidate.toplevel.activated && !candidate.minimized) front = candidate
    }
    if (item.windows.length === 1) {
      if (front) root.minimizeWindow(front)
      else root.bringForward(item.windows[0])
      return false
    }
    if (front) return true
    root.showItem(item)
    return false
  }

  function minimizeItem(item) {
    if (!item) return
    for (var i = 0; i < item.windows.length; i++) {
      var window = item.windows[i]
      var address = root.windowTarget(window)
      if (!window.minimized && address) Util.execDetached("omarchy-hyprland-window-minimize " + address)
    }
  }

  function maximizeItem(item) {
    var window = root.mainWindow(item)
    if (!window) return
    root.bringForward(window)
    var address = root.windowTarget(window)
    if (address) Hyprland.dispatch("hl.dsp.window.fullscreen({ mode = \\"maximized\\", window = \\"address:" + address + "\\" })")
  }

  function quit(item) {"""),
])

TILE_GRIPS = r'''  // ---- Resize grips between tiled windows (finger or pen) ----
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
            if (y1 - y0 > 80 && cx > 20 && cx < right - 20)
              out.push({ vertical: true, x: cx, y: y0, len: y1 - y0, address: a.address })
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
    command: ["bash", "-c", "m=$(hyprctl monitors -j | jq -c '.[] | select(.focused) | {w:.width,h:.height,s:.scale,res:.reserved,ws:.activeWorkspace.id}'); hyprctl clients -j | jq -c --argjson m \"$m\" '{mon:$m, wins:[.[] | select(.workspace.id==$m.ws and .floating==false and .fullscreen==0 and .mapped==true and .hidden==false) | {address, x:.at[0], y:.at[1], w:.size[0], h:.size[1]}]}'"]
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

    visible: root.kbdVisible && !root.kbdLockMode && !root.kbdDragging && !root.kbdResizing && low && need > 0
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

        function along(mouse) { return grip.vertical ? mouse.x : mouse.y }

        function flush() {
          var step = Math.round(pending)
          if (step === 0) return
          pending -= step
          grip.shift += step
          if (grip.vertical) root.smartResizeWidth(step)
          else root.smartResizeHeight(step)
        }

        anchors.fill: parent
        preventStealing: true
        onPressed: function(mouse) {
          root.tileDragging = true
          last = along(mouse)
          pending = 0
          grip.shift = 0
          Hyprland.dispatch('hl.dsp.focus({ window = "address:' + grip.spec.address + '" })')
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

'''

# --------------------------------------------------------------------- DockWindow.qml
TASKBAR = r'''
  // ---- The tablet taskbar's two ends, on the same shelf as the apps ----
  readonly property var tablet: Commons.TabletBus.tablet
  readonly property color barText: Commons.Color.popups.text
  readonly property color hairline: Util.alpha(barText, 0.16)
  readonly property int keyCr: Math.max(0, Math.min(Style.cornerRadius, 4))

  // The touch keyboard stands in front of every other surface, a dock menu
  // included, so it steps aside while one is open and comes back after.
  property bool kbdHiddenForMenu: false
  onMenuOpenChanged: {
    Commons.TabletBus.holdAutoShow = window.menuOpen
    var board = Commons.TabletBus.tablet
    if (window.menuOpen) {
      if (board && board.kbdVisible) {
        window.kbdHiddenForMenu = true
        board.kbdVisible = false
      }
    } else if (window.kbdHiddenForMenu) {
      window.kbdHiddenForMenu = false
      if (board) board.kbdVisible = true
    }
  }
  readonly property int taskH: Math.max(36, Math.min(48, shelf.height - 12))

  component TaskBtn: Rectangle {
    id: taskBtn

    property string glyph: ""
    property string label: ""
    property bool selected: false
    property bool danger: false
    property int wide: 50
    property color tint: window.barText
    signal tapped()
    signal held()

    width: wide
    height: window.taskH
    // Omarchy's control states, as on the touch keyboard: square, a hairline
    // around a labelled key, and the shared pressed and selected fills.
    radius: window.keyCr
    color: taskMouse.pressed ? (danger ? Util.alpha(Commons.Color.urgent, 0.25) : Style.pressedFillFor(tint, Commons.Color.accent, Commons.Color.urgent))
      : selected ? Style.selectedFillFor(tint, Commons.Color.accent, Commons.Color.urgent)
      : label.length > 0 ? Style.normalFillFor(tint, Commons.Color.accent, Commons.Color.urgent)
      : "transparent"
    border.width: 1
    border.color: taskMouse.pressed && !danger ? Commons.Color.accent
      : selected ? Util.alpha(Commons.Color.accent, 0.6)
      : label.length > 0 ? window.hairline : "transparent"

    Text {
      anchors.centerIn: parent
      text: taskBtn.label.length > 0 ? taskBtn.label : taskBtn.glyph
      color: taskBtn.danger && taskMouse.pressed ? Commons.Color.urgent : (taskBtn.selected ? Commons.Color.accent : taskBtn.tint)
      font.family: Style.font.family
      font.pixelSize: taskBtn.label.length > 2 ? 12 : (taskBtn.label.length > 0 ? 15 : 20)
      font.capitalization: taskBtn.label.length > 2 ? Font.AllUppercase : Font.MixedCase
      font.letterSpacing: taskBtn.label.length > 2 ? 0.5 : 0
    }

    MouseArea {
      id: taskMouse
      anchors.fill: parent
      property bool wasHeld: false
      pressAndHoldInterval: 450
      onPressed: wasHeld = false
      onPressAndHold: { wasHeld = true; taskBtn.held() }
      onClicked: if (!wasHeld) taskBtn.tapped()
    }
  }

  component TaskDivider: Item {
    width: 9
    height: window.taskH
    Rectangle { anchors.centerIn: parent; width: 1; height: Math.round(parent.height * 0.5); color: window.hairline }
  }

  Row {
    id: leftGroup
    visible: !window.vertical && window.contentShown
    opacity: body.opacity
    x: window.taskbarMargin + Style.spacing.xs
    y: shelf.y + Math.round((shelf.height - height) / 2)
    spacing: 2

    // Omarchy menu (SUPER + SPACE); hold for the system menu.
    TaskBtn {
      glyph: String.fromCodePoint(0xf035c)
      onTapped: Util.execDetached("omarchy-menu toggle root")
      onHeld: Util.execDetached("omarchy-menu toggle system")
    }
    TaskDivider {}
    // Workspaces: previous, the one in view (tap goes to 1), next.
    TaskBtn { wide: 40; glyph: String.fromCodePoint(0xf0141); onTapped: Hyprland.dispatch('hl.dsp.focus({ workspace = "r-1" })') }
    TaskBtn {
      wide: 42
      label: window.workspaceId >= 1 ? String(window.workspaceId) : "·"
      onTapped: Hyprland.dispatch('hl.dsp.focus({ workspace = "1" })')
    }
    TaskBtn { wide: 40; glyph: String.fromCodePoint(0xf0142); onTapped: Hyprland.dispatch('hl.dsp.focus({ workspace = "r+1" })') }
    TaskDivider {}
    // Window to the left / right (SUPER + arrows); hold swaps the window that way.
    TaskBtn {
      glyph: String.fromCodePoint(0xf004d)
      onTapped: Hyprland.dispatch('hl.dsp.focus({ direction = "l" })')
      onHeld: Hyprland.dispatch('hl.dsp.window.swap({ direction = "l" })')
    }
    TaskBtn {
      glyph: String.fromCodePoint(0xf0054)
      onTapped: Hyprland.dispatch('hl.dsp.focus({ direction = "r" })')
      onHeld: Hyprland.dispatch('hl.dsp.window.swap({ direction = "r" })')
    }
  }

  Row {
    id: rightGroup
    visible: !window.vertical && window.contentShown
    opacity: body.opacity
    x: window.width - width - window.taskbarMargin - Style.spacing.xs
    y: shelf.y + Math.round((shelf.height - height) / 2)
    spacing: 2

    // Minimize, maximize (hold: fullscreen) and close the focused window.
    TaskBtn { glyph: String.fromCodePoint(0xf0374); onTapped: Util.execDetached("omarchy-hyprland-window-minimize") }
    TaskBtn {
      glyph: String.fromCodePoint(0xf0293)
      onTapped: Hyprland.dispatch('hl.dsp.window.fullscreen({ mode = "maximized" })')
      onHeld: Hyprland.dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })')
    }
    TaskBtn { glyph: String.fromCodePoint(0xf0156); danger: true; onTapped: Hyprland.dispatch("hl.dsp.window.close()") }
    TaskDivider {}
    // Back: Escape, or Alt + Left when held.
    TaskBtn {
      visible: !!window.tablet
      label: "esc"
      onTapped: if (window.tablet) window.tablet.sendKey(1, false)
      onHeld: if (window.tablet) window.tablet.sendCombo(4, 105)
    }
    // Windowing mode of this workspace: tap steps tile > scroll > float.
    TaskBtn {
      wide: 66
      readonly property string mode: window.dock ? (window.dock.modes[window.workspaceId] || "dwindle") : "dwindle"
      label: mode === "scrolling" ? "scroll" : mode === "floating" ? "float" : "tile"
      onTapped: Util.execDetached("omarchy-hyprland-workspace-layout-toggle " + (mode === "dwindle" ? "scrolling" : mode === "scrolling" ? "floating" : "dwindle"))
    }
    // Shortcuts and resize drawer.
    TaskBtn {
      visible: !!window.tablet
      glyph: String.fromCodePoint(0xf056e)
      selected: !!window.tablet && window.tablet.drawerOpen
      onTapped: if (window.tablet) window.tablet.drawerOpen = !window.tablet.drawerOpen
    }
    // Freesia dictation: tap starts or stops, hold cancels.
    TaskBtn {
      glyph: String.fromCodePoint(0xf036c)
      onTapped: Util.execDetached("freesia --dictate")
      onHeld: Util.execDetached("freesia --cancel")
    }
    // Touch keyboard; hold keeps it pinned open.
    TaskBtn {
      visible: !!window.tablet
      glyph: window.tablet && window.tablet.kbdPinned ? String.fromCodePoint(0xf0403) : String.fromCodePoint(0xf030c)
      selected: !!window.tablet && (window.tablet.kbdVisible || window.tablet.kbdPinned)
      onTapped: {
        if (!window.tablet) return
        if (window.tablet.kbdVisible) { window.tablet.kbdVisible = false; window.tablet.kbdPinned = false }
        else window.tablet.kbdVisible = true
      }
      onHeld: {
        if (!window.tablet) return
        window.tablet.kbdVisible = true
        window.tablet.kbdPinned = !window.tablet.kbdPinned
      }
    }
  }
'''

patch("DockWindow.qml", [
    # Icons shrink rather than run under the two ends when many apps are open.
    ("""  readonly property int iconInset: Style.spacing.md
""", """  readonly property int iconInset: window.vertical ? Style.spacing.md : Math.max(Style.spacing.md, 12)
"""),
    ("""  readonly property int iconSize: Math.round(36 * Style.fontScale)
""", """  readonly property int baseIconSize: Math.round((window.vertical ? 36 : 40) * Style.fontScale)
  readonly property int taskbarMargin: 10
  readonly property int slotCount: (dock ? dock.itemModel.count : 0) + 1
  readonly property real appsRoom: window.width - leftGroup.width - rightGroup.width - (taskbarMargin + Style.spacing.xs + Style.spacing.md) * 2
  readonly property int iconSize: window.vertical || window.width <= 0 ? baseIconSize
    : Math.max(20, Math.min(baseIconSize, Math.floor(appsRoom / slotCount) - iconInset * 2))
"""),
    # Room for the longer app menu.
    ("Style.spacing.popupRowHeight * 5 +", "Style.spacing.popupRowHeight * 8 + 44 * 6 +"),
    # Taps on the whole bar stay with the bar.
    ("""    item: window.contentShown ? body : null

""", """    item: window.contentShown ? body : null

    Region { item: window.contentShown && !window.vertical ? shelf : null }
"""),
    # The shelf is as tall as the slots, so icons keep room above and below.
    ("""    readonly property int inset: window.iconInset - Style.spacing.sm
""", """    readonly property int inset: window.vertical ? window.iconInset - Style.spacing.sm : 0
"""),
    # One shelf under everything, always there along the bottom or top.
    ("""    visible: on && window.present && body.tuck < window.slotSize + window.gap
    opacity: body.opacity
    color: Util.alpha(Commons.Color.background, 0.35)
    radius: Math.round(window.slotSize * 0.2)
    x: window.vertical ? body.x + window.leftInset : body.x - past
    y: window.vertical ? body.y - past : body.y + window.topInset + inset
    width: window.vertical ? window.slotSize : body.width + past * 2
""", """    visible: (on || !window.vertical) && window.present && body.tuck < window.slotSize + window.gap
    opacity: body.opacity
    color: window.vertical ? Util.alpha(Commons.Color.background, 0.35) : Util.alpha(Commons.Color.popups.background, 0.88)
    border.width: window.vertical ? 0 : Math.max(1, Style.normalBorderWidth)
    border.color: Commons.Color.popups.border
    radius: window.vertical ? Math.round(window.slotSize * 0.2) : Style.cornerRadius
    x: window.vertical ? body.x + window.leftInset : window.taskbarMargin
    y: window.vertical ? body.y - past : body.y + window.topInset + inset
    width: window.vertical ? window.slotSize : window.width - window.taskbarMargin * 2
"""),
    # App slots: state marks and the long-press menu.
    ("""    property point pressPoint
    property bool dragged: false
    property real pulse: 1
""", """    property point pressPoint
    property bool dragged: false
    property bool held: false
    property real pulse: 1

    readonly property var appWindows: modelData && modelData.windows ? modelData.windows : []
    readonly property bool running: appWindows.length > 0
    readonly property bool active: {
      for (var i = 0; i < appWindows.length; i++) {
        if (appWindows[i].toplevel && appWindows[i].toplevel.activated && !appWindows[i].minimized) return true
      }
      return false
    }
    readonly property bool allMinimized: {
      if (appWindows.length === 0) return false
      for (var i = 0; i < appWindows.length; i++) {
        if (!appWindows[i].minimized) return false
      }
      return true
    }

    mouse.pressAndHoldInterval: 420
    mouse.onPressAndHold: {
      if (window.dragging || appSlot.dragged) return
      appSlot.held = true
      window.openMenu(appSlot.modelData, appSlot)
    }
"""),
    ("""    mouse.onPressed: function(event) {
      appSlot.dragged = false
      if (event.button === Qt.LeftButton) appSlot.pressPoint = appSlot.bodyPoint(event)
    }
""", """    mouse.onPressed: function(event) {
      appSlot.dragged = false
      appSlot.held = false
      if (event.button === Qt.LeftButton) appSlot.pressPoint = appSlot.bodyPoint(event)
    }
"""),
    ("""      if (appSlot.dragged) {
        appSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openMenu(appSlot.modelData, appSlot)
        return
      }
""", """      if (appSlot.dragged) {
        appSlot.dragged = false
        return
      }
      // A long press has already opened the menu.
      if (appSlot.held) {
        appSlot.held = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openMenu(appSlot.modelData, appSlot)
        return
      }
"""),
    ("""    // Apps are drawn in full, running or not, and one that is starting pulses.
    AppIcon {
      x: window.leftInset + window.iconInset
      y: window.topInset + window.iconInset
""", """    // The focused app stands on a lit tile.
    Rectangle {
      visible: !window.vertical && appSlot.active
      x: window.leftInset + Math.round(window.iconInset / 2) - 1
      y: shelf.y - body.y + 4
      width: window.slotSize - window.iconInset + 2
      height: shelf.height - 8
      radius: window.keyCr
      color: Style.selectedFillFor(window.barText, Commons.Color.accent, Commons.Color.urgent)
      transform: Translate { x: appSlot.displayedShift }
    }

    // Under the icon: a bar for the focused app, a dot for each open window (up
    // to three), and a ring when every window is minimized.
    Row {
      visible: !window.vertical && appSlot.running
      spacing: 3
      x: window.leftInset + Math.round((window.slotSize - width) / 2)
      y: shelf.y - body.y + shelf.height - 5 - height - (appSlot.active ? 2 : 1)
      transform: Translate { x: appSlot.displayedShift }

      Repeater {
        model: appSlot.active ? 1 : Math.min(3, appSlot.appWindows.length)

        delegate: Rectangle {
          width: appSlot.active ? 16 : 4
          height: appSlot.active ? 2 : 4
          radius: Math.min(window.keyCr, height / 2)
          color: appSlot.allMinimized ? "transparent" : (appSlot.active ? Commons.Color.accent : window.barText)
          border.width: appSlot.allMinimized ? 1 : 0
          border.color: window.barText
        }
      }
    }

    // Apps are drawn in full, running or not, and one that is starting pulses.
    // Along the bottom they sit a little high, leaving the strip under them to
    // the marks.
    AppIcon {
      x: window.leftInset + window.iconInset
      y: window.topInset + window.iconInset - (window.vertical ? 0 : 3)
"""),
    # The app menu: window actions first.
    ("""      PopupMenuRow {
        visible: menu.hasEntry && menu.running
        text: Commons.I18n.t("dock.newWindow")""", """      // Each open window of the app: tap one to bring it forward; each has its
      // own minimize and close.
      Repeater {
        model: menu.running && menu.live ? menu.live.windows : []

        delegate: Item {
          id: winRow

          required property var modelData
          readonly property bool front: !!modelData.toplevel && modelData.toplevel.activated && !modelData.minimized
          readonly property int btn: 42

          implicitWidth: 340
          width: menuColumn.width
          height: 44

          Rectangle {
            anchors.fill: parent
            radius: Style.cornerRadius
            color: winMouse.pressed ? Style.hoverFill
              : winRow.front ? Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent, Commons.Color.urgent)
              : "transparent"
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            x: Style.spacing.controlPaddingX
            width: parent.width - x - winRow.btn * 2 - Style.spacing.sm
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: winRow.modelData.toplevel && winRow.modelData.toplevel.title ? winRow.modelData.toplevel.title : "Window"
            color: winRow.front ? Commons.Color.accent : Commons.Color.popups.text
            opacity: winRow.modelData.minimized ? 0.55 : 1
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          MouseArea {
            id: winMouse
            anchors.fill: parent
            anchors.rightMargin: winRow.btn * 2
            onClicked: {
              window.dock.bringForward(winRow.modelData)
              window.closeMenu()
            }
          }

          TaskBtn {
            x: parent.width - winRow.btn * 2
            anchors.verticalCenter: parent.verticalCenter
            wide: winRow.btn - 2
            height: 38
            tint: Commons.Color.popups.text
            glyph: String.fromCodePoint(0xf0374)
            selected: winRow.modelData.minimized
            onTapped: {
              if (winRow.modelData.minimized) window.dock.bringForward(winRow.modelData)
              else window.dock.minimizeWindow(winRow.modelData)
            }
          }

          TaskBtn {
            x: parent.width - winRow.btn
            anchors.verticalCenter: parent.verticalCenter
            wide: winRow.btn - 2
            height: 38
            tint: Commons.Color.popups.text
            danger: true
            glyph: String.fromCodePoint(0xf0156)
            onTapped: {
              var last = !menu.live || menu.live.windows.length <= 1
              if (winRow.modelData.toplevel) winRow.modelData.toplevel.close()
              if (last) window.closeMenu()
            }
          }
        }
      }

      Rectangle {
        visible: menu.running
        width: menuColumn.width
        height: visible ? 1 : 0
        color: window.hairline
      }

      PopupMenuRow {
        visible: menu.running
        text: "Show"
        onTriggered: {
          window.dock.showItem(menu.item)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.running && !window.dock.allMinimized(menu.item)
        text: "Minimize"
        onTriggered: {
          window.dock.minimizeItem(menu.item)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.running
        text: "Maximize"
        onTriggered: {
          window.dock.maximizeItem(menu.item)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.hasEntry && menu.running
        text: Commons.I18n.t("dock.newWindow")"""),
    # The two ends go in last, above the shelf.
    ("""  BorderSurface {
    id: menu

    readonly property var item: window.menuItem""", TASKBAR + """
  BorderSurface {
    id: menu

    // The app as the dock has it now, so its window list stays current.
    readonly property var live: item && window.dock ? (window.dock.itemFor(item.key) || item) : null
    readonly property var item: window.menuItem"""),
    # The window list needs room for a title beside its two buttons.
    ("""    width: Math.max(Style.space(140), menuColumn.implicitWidth) + padding * 2
    height: menuColumn.implicitHeight + padding * 2
    x: window.popupX(window.menuSlot, menu)""", """    width: Math.max(Style.space(140), menuColumn.implicitWidth, menu.running ? 340 : 0) + padding * 2
    height: menuColumn.implicitHeight + padding * 2
    x: window.popupX(window.menuSlot, menu)"""),
    # A tap on a running app: forward, away, or its window list.
    ("""      else window.dock.activate(appSlot.modelData)
""", """      else if (window.dock.tapItem(appSlot.modelData)) window.openMenu(appSlot.modelData, appSlot)
"""),
])

# ------------------------------------------------------------------------- Tablet.qml
patch("Tablet.qml", [
    # The width resize, for the drawer buttons and the grips.
    ("""    var frac = (deltaPx / 1472.0).toFixed(4)
    var expr =
      'local w = hl.get_active_window(); local ws = hl.get_active_workspace(); ' +
      'if w and not w.floating and ws and ws.tiled_layout == "scrolling" then ' +
      '  hl.dispatch(hl.dsp.layout("colresize ' + (deltaPx >= 0 ? "+" : "") + frac + '")) ' +
      'else ' +
      '  hl.dispatch(hl.dsp.window.resize({ x = ' + deltaPx + ', y = 0, relative = true })) ' +
      'end'
    Hyprland.dispatch(expr)
""", """    // One dispatcher for every layout: the scrolling layout resizes its column
    // from this too. (A dispatch takes a single dispatcher, not a Lua chunk,
    // so the earlier if/else here never ran.)
    Hyprland.dispatch('hl.dsp.window.resize({ x = ' + Math.round(deltaPx) + ', y = 0, relative = true })')
"""),
    # Resize grips between tiled windows.
    ("""  // Click-through-everywhere-else overlay with a centered 1-finger drag pill
""", TILE_GRIPS + """  // Click-through-everywhere-else overlay with a centered 1-finger drag pill
"""),
    ("""  PanelWindow {
    id: dockWindow
    visible: !root.sessionLocked
""", """  PanelWindow {
    id: dockWindow
    // Retired: these buttons now live on the unified taskbar (Omarchy dock).
    visible: false
"""),
    ("""  PanelWindow {
    id: rightDockWindow
    visible: !root.sessionLocked
""", """  PanelWindow {
    id: rightDockWindow
    // Retired: these buttons now live on the unified taskbar (Omarchy dock).
    visible: false
"""),
    ("""    anchors {
      bottom: true
      left: true
    }
    margins {
      bottom: 62
      left: 12
    }

    implicitWidth: drawerFrame.implicitWidth""", """    anchors {
      bottom: true
      right: true
    }
    margins {
      bottom: 66
      right: 12
    }

    implicitWidth: drawerFrame.implicitWidth"""),
    ("""          if (active) {
            hideDelay.stop()
            root.kbdVisible = true
          }""", """          if (active) {
            hideDelay.stop()
            if (!Commons.TabletBus.holdAutoShow) root.kbdVisible = true
          }"""),
    ("""  // ---- Shell IPC so Omarchy Settings can control touch keyboard ----""", """  // The unified taskbar (Omarchy dock) reaches the keyboard and drawer through here.
  Component.onCompleted: Commons.TabletBus.tablet = root
  Component.onDestruction: if (Commons.TabletBus.tablet === root) Commons.TabletBus.tablet = null

  // ---- Shell IPC so Omarchy Settings can control touch keyboard ----"""),
])

# ------------------------------------------------------------------------ AppGrid.qml
patch("AppGrid.qml", [
    ("""  function close() {
    if (root.dragging && root.dock) root.dock.endExternalDrag()
""", """  // The touch keyboard, brought up by a tap on the search line and put away
  // again with the grid unless it was already out.
  property bool kbdOpenedHere: false

  function showTouchKeyboard() {
    var tablet = Commons.TabletBus.tablet
    if (!tablet || tablet.kbdVisible) return
    tablet.kbdVisible = true
    root.kbdOpenedHere = true
  }

  function hideTouchKeyboard() {
    var tablet = Commons.TabletBus.tablet
    if (tablet && root.kbdOpenedHere && !tablet.kbdPinned) tablet.kbdVisible = false
    root.kbdOpenedHere = false
  }

  function close() {
    root.hideTouchKeyboard()
    if (root.dragging && root.dock) root.dock.endExternalDrag()
"""),
    ("""              searchInput.forceActiveFocus()
              Qt.inputMethod.show()
            }
          }
""", """              searchInput.forceActiveFocus()
              Qt.inputMethod.show()
              root.showTouchKeyboard()
            }
          }

          Text {
            visible: !clearBtn.visible && !!Commons.TabletBus.tablet
            anchors.right: parent.right
            anchors.rightMargin: Style.spacing.md + 4
            anchors.verticalCenter: parent.verticalCenter
            text: String.fromCodePoint(0xf030c)
            color: Commons.Color.menu.text
            opacity: 0.6
            font.family: Style.font.family
            font.pixelSize: Style.font.heading + 4
          }
"""),
])

# --------------------------------------------------------------------------- Menu.qml
patch("Menu.qml", [
    ("""  function close() {
    root.cancel()
  }
""", """  // The touch keyboard, toggled by the button beside the search line and put
  // away again with the menu unless it was already out.
  property bool kbdOpenedHere: false

  function toggleTouchKeyboard() {
    var tablet = Commons.TabletBus.tablet
    if (!tablet) return
    if (tablet.kbdVisible) {
      tablet.kbdVisible = false
      tablet.kbdPinned = false
      root.kbdOpenedHere = false
    } else {
      tablet.kbdVisible = true
      root.kbdOpenedHere = true
    }
    Qt.callLater(function() { filterInput.forceActiveFocus() })
  }

  function hideTouchKeyboard() {
    var tablet = Commons.TabletBus.tablet
    if (tablet && root.kbdOpenedHere && !tablet.kbdPinned) tablet.kbdVisible = false
    root.kbdOpenedHere = false
  }

  function close() {
    root.cancel()
  }
"""),
    ("""  onOpenedChanged: if (!opened) { deleteConfirmOpen = false; deleteTarget = null }
""", """  onOpenedChanged: {
    Commons.TabletBus.holdAutoShow = opened
    var tablet = Commons.TabletBus.tablet
    if (opened && tablet && tablet.kbdVisible && !tablet.kbdPinned) tablet.kbdVisible = false
    if (!opened) { deleteConfirmOpen = false; deleteTarget = null; hideTouchKeyboard() }
  }
"""),
    ("""            anchors.leftMargin: backButton.visible ? Style.spacing.sm : 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            keyHandler: keyCatcher""", """            anchors.leftMargin: backButton.visible ? Style.spacing.sm : 0
            anchors.right: touchKbdButton.visible ? touchKbdButton.left : parent.right
            anchors.verticalCenter: parent.verticalCenter
            keyHandler: keyCatcher"""),
    ("""            elide: Text.ElideRight
          }

        }
""", """            elide: Text.ElideRight
          }

          Rectangle {
            id: touchKbdButton
            visible: !!Commons.TabletBus.tablet
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: Math.max(36, parent.height)
            radius: root.cornerRadius
            color: touchKbdMouse.pressed ? Util.alpha(root.foreground, 0.18)
              : (Commons.TabletBus.tablet && Commons.TabletBus.tablet.kbdVisible ? Util.alpha(Commons.Color.accent, 0.22) : "transparent")

            Text {
              anchors.centerIn: parent
              text: String.fromCodePoint(0xf030c)
              color: root.foreground
              opacity: 0.8
              font.family: Style.font.family
              font.pixelSize: Style.font.heading + 4
            }

            MouseArea {
              id: touchKbdMouse
              anchors.fill: parent
              onClicked: root.toggleTouchKeyboard()
            }
          }

        }
"""),
])

(out / "TabletBus.qml").write_text("""pragma Singleton
import QtQuick

// Where the arash.tablet plugin announces itself, so the dock's taskbar buttons
// can drive its touch keyboard and shortcuts drawer in process.
QtObject {
  property var tablet: null
  // Set while a touch-first panel (the Omarchy menu) is open: its search line
  // holds text focus the whole time, and the keyboard popping up by itself
  // would cover the rows to tap. The panel's keyboard button still opens it.
  property bool holdAutoShow: false
}
""", encoding="utf-8", newline="\n")
print("wrote TabletBus.qml")
