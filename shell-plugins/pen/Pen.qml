import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// arash.pen: a pen button at the right edge of the screen, after Lenovo's
// floating pen icon. The Hyprland stylus plugin posts "stylus>>in" and
// "stylus>>out" on socket2; the button shows when the pen comes near and
// fades a few seconds after it leaves. Tapping it opens the pen toolbox;
// every tool runs /usr/local/bin/omarchy-pen-tool <action>.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property bool sessionLocked: !!(shell && shell.sessionLocked)
  readonly property color fg: Commons.Color.popups.text
  readonly property color bg: Commons.Color.popups.background
  readonly property color accent: Commons.Color.accent
  readonly property color popupBorder: Commons.Color.popups.border
  readonly property color hairline: Util.alpha(fg, 0.16)
  readonly property int bw: Math.max(1, Style.normalBorderWidth)
  readonly property int cr: Style.cornerRadius
  readonly property string mono: Style.font.family

  readonly property string icPen:     String.fromCodePoint(0xf03ea) // md-pen
  readonly property string icJot:     String.fromCodePoint(0xf0f49) // md-draw
  readonly property string icCrop:    String.fromCodePoint(0xf019e) // md-crop
  readonly property string icLens:    String.fromCodePoint(0xf09f6) // md-google_lens
  readonly property string icZoom:    String.fromCodePoint(0xf06ed) // md-magnify_plus_outline
  readonly property string icNote:    String.fromCodePoint(0xf039d) // md-note_plus_outline
  readonly property string icPick:    String.fromCodePoint(0xf020a) // md-eyedropper
  readonly property string icHold:    String.fromCodePoint(0xf0d77) // md-gesture_tap_hold
  readonly property string icBattery: String.fromCodePoint(0xf0079) // md-battery
  readonly property string icCharging: String.fromCodePoint(0xf0084) // md-battery_charging
  readonly property string icClose:   String.fromCodePoint(0xf0156) // md-close
  readonly property string icSlides:  String.fromCodePoint(0xf0429) // md-presentation_play
  readonly property string icMedia:   String.fromCodePoint(0xf040e) // md-play_pause

  property bool penNear: false
  property bool menuOpen: false
  property bool lingering: false        // pen left, button stays a moment
  // a tool that grabs the screen (picker, area, jot) is running: the button
  // stays and turns into a cancel button
  readonly property bool busy: toolProc.running
  readonly property bool shown: !sessionLocked && (penNear || lingering || menuOpen || busy)

  // where the button sits on the right edge (fraction of the height); drag to move
  property real btnFrac: 0.42

  // toggles shown in the toolbox, read from omarchy-pen-tool state
  property bool zoomOn: false
  property bool holdOn: false
  property string penBattery: ""         // filled when the pen is paired over Bluetooth
  property bool penCharging: false
  property string buttonMode: "slides"   // what the pen's own button does (omarchy-pen-remote)

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name !== "stylus") return
      if (event.data === "in") {
        root.penNear = true
        root.lingering = false
        lingerTimer.stop()
      } else if (event.data === "out") {
        root.penNear = false
        root.lingering = true
        lingerTimer.restart()
      }
    }
  }

  Timer {
    id: lingerTimer
    interval: 4000
    onTriggered: root.lingering = false
  }

  // the toolbox closes itself when nothing is tapped for a while
  Timer {
    id: menuTimer
    interval: 12000
    running: root.menuOpen
    onTriggered: root.menuOpen = false
  }

  onSessionLockedChanged: if (sessionLocked) menuOpen = false

  Process {
    id: stateProc
    command: ["omarchy-pen-tool", "state"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var s = JSON.parse(text)
          root.zoomOn = !!s.zoom
          root.holdOn = !!s.holdClick
          root.penBattery = s.battery !== undefined && s.battery !== null ? String(s.battery) : ""
          root.buttonMode = s.button === "media" ? "media" : "slides"
          root.penCharging = s.charging === true
        } catch (e) {}
      }
    }
  }

  function openMenu() {
    menuOpen = true
    stateProc.running = true
  }

  Process { id: toolProc }

  // tools that take over the screen run here, so the button knows to offer cancel
  readonly property var grabbing: ["jot", "shot", "lens", "pick"]

  function run(action) {
    menuOpen = false
    if (grabbing.indexOf(action) >= 0) {
      if (toolProc.running) return
      toolProc.command = ["omarchy-pen-tool", action]
      toolProc.running = true
      raiseTimer.restart()
    } else {
      Quickshell.execDetached(["omarchy-pen-tool", action])
    }
  }

  function cancel() {
    Quickshell.execDetached(["omarchy-pen-tool", "cancel"])
  }

  // the picker and area selection open their own full-screen overlay on top of
  // ours; map the button again once they are up so it stays above them
  property bool remap: false
  Timer {
    id: raiseTimer
    interval: 900
    onTriggered: { root.remap = true; remapBack.restart() }
  }
  Timer { id: remapBack; interval: 60; onTriggered: root.remap = false }

  // the pen's own button (held) and anything else: omarchy-shell arash.pen toggle
  ShellIpc {
    target: "arash.pen"
    function toggle(): void {
      if (root.busy) root.cancel()
      else if (root.menuOpen) root.menuOpen = false
      else root.openMenu()
    }
    function cancel(): void { root.cancel() }
    // from omarchy-bt-hid: offer | connecting | code | connected | failed | hide
    function keyboard(state: string, name: string, detail: string): void {
      root.showKeyboard(state, name, detail)
    }
  }

  // ---- "keyboard nearby" card -------------------------------------------
  readonly property string icKeyboard: String.fromCodePoint(0xf030c) // md-keyboard
  readonly property string icCheck:    String.fromCodePoint(0xf012c) // md-check
  readonly property string icAlert:    String.fromCodePoint(0xf0026) // md-alert
  property string kbdState: ""
  property string kbdName: ""
  property string kbdDetail: ""

  function showKeyboard(state, name, detail) {
    if (state === "hide") { kbdState = ""; return }
    kbdName = name
    kbdDetail = detail
    kbdState = state
    // map the card again so it sits above the touch keyboard and other overlays
    kbdRemap = true
    kbdRemapBack.restart()
    kbdTimer.interval = state === "offer" ? 30000 : state === "connected" ? 4000
                      : state === "failed" ? 9000 : state === "code" ? 90000 : 70000
    kbdTimer.restart()
  }

  function kbdRequest(what) {
    Quickshell.execDetached(["omarchy-pen-tool", "kbd", what, kbdName])
    if (what === "later") kbdState = ""
  }

  Timer { id: kbdTimer; onTriggered: root.kbdState = "" }
  property bool kbdRemap: false
  Timer { id: kbdRemapBack; interval: 40; onTriggered: root.kbdRemap = false }

  PanelWindow {
    id: kbdWindow
    visible: !root.kbdRemap && !root.sessionLocked && (root.kbdState !== "" || kbdCard.opacity > 0.01)
    WlrLayershell.namespace: "omarchy-keyboard-card"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    anchors { bottom: true }
    margins { bottom: 92 }
    implicitWidth: 600
    implicitHeight: 196

    BorderSurface {
      id: kbdCard
      width: parent.width
      height: parent.height
      radius: Math.max(root.cr, 14)
      color: Util.alpha(root.bg, 0.97)
      borderSpec: Border.flat(root.kbdState === "failed" ? Commons.Color.urgent : root.accent, 2)
      opacity: root.kbdState !== "" ? 1 : 0
      y: root.kbdState !== "" ? 0 : 40
      Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
      Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

      RowLayout {
        anchors { fill: parent; leftMargin: 26; rightMargin: 26; topMargin: 20; bottomMargin: 20 }
        spacing: 22

        Rectangle {
          Layout.preferredWidth: 84
          Layout.preferredHeight: 84
          Layout.alignment: Qt.AlignVCenter
          radius: 42
          color: Util.alpha(root.kbdState === "failed" ? Commons.Color.urgent : root.accent, 0.16)
          Text {
            anchors.centerIn: parent
            text: root.kbdState === "connected" ? root.icCheck
                : root.kbdState === "failed" ? root.icAlert : root.icKeyboard
            color: root.kbdState === "failed" ? Commons.Color.urgent : root.accent
            font.family: root.mono
            font.pixelSize: 46
          }
          SequentialAnimation on opacity {
            running: root.kbdState === "connecting"
            loops: Animation.Infinite
            NumberAnimation { to: 0.45; duration: 650 }
            NumberAnimation { to: 1; duration: 650 }
            onRunningChanged: if (!running) parent.opacity = 1
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.alignment: Qt.AlignVCenter
          spacing: 6

          Text {
            Layout.fillWidth: true
            text: root.kbdState === "offer" ? root.kbdName + " is nearby"
                : root.kbdState === "connecting" ? "Connecting " + root.kbdName + "…"
                : root.kbdState === "code" ? "Type this on the keyboard"
                : root.kbdState === "connected" ? root.kbdName + " connected"
                : "Could not connect " + root.kbdName
            color: root.fg
            font.family: root.mono
            font.pixelSize: 22
            font.weight: Font.DemiBold
            elide: Text.ElideRight
          }
          Text {
            visible: root.kbdState === "code"
            text: root.kbdDetail.split("").join(" ")
            color: root.accent
            font.family: root.mono
            font.pixelSize: 40
            font.weight: Font.Bold
          }
          Text {
            Layout.fillWidth: true
            text: root.kbdState === "offer" ? "Connect it to this tablet?"
                : root.kbdState === "connecting" ? "Keep the keyboard close."
                : root.kbdState === "code" ? "then press Enter"
                : root.kbdState === "connected" ? "Ready to type."
                : root.kbdDetail
            color: Util.alpha(root.fg, 0.65)
            font.family: root.mono
            font.pixelSize: 15
            wrapMode: Text.WordWrap
          }

          RowLayout {
            visible: root.kbdState === "offer" || root.kbdState === "failed"
            spacing: 12
            Layout.topMargin: 6
            CardButton {
              label: root.kbdState === "failed" ? "OK" : "Not now"
              onTapped: root.kbdState === "failed" ? (root.kbdState = "") : root.kbdRequest("later")
            }
            CardButton {
              visible: root.kbdState === "offer"
              label: "Connect"
              primary: true
              onTapped: root.kbdRequest("connect")
            }
          }
        }
      }
    }
  }

  component CardButton: BorderSurface {
    id: cb
    property string label: ""
    property bool primary: false
    signal tapped()
    Layout.preferredWidth: 150
    Layout.preferredHeight: 48
    radius: Math.max(0, Math.min(Style.cornerRadius, 10))
    color: cma.pressed ? Style.pressedFillFor(root.fg, root.accent, Commons.Color.urgent)
                       : (primary ? root.accent : Util.alpha(root.fg, 0.08))
    borderSpec: Border.flat(primary ? root.accent : root.hairline, 1)
    Text {
      anchors.centerIn: parent
      text: cb.label
      color: cb.primary ? root.bg : root.fg
      font.family: root.mono
      font.pixelSize: 17
      font.weight: Font.DemiBold
    }
    MouseArea { id: cma; anchors.fill: parent; onClicked: cb.tapped() }
  }

  PanelWindow {
    id: penWindow
    visible: !root.remap && (root.shown || btn.opacity > 0.01)
    WlrLayershell.namespace: "omarchy-pen-button"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors { top: true; bottom: true; left: true; right: true }

    // input only over the button, plus the whole screen while the toolbox is open
    // (a tap outside it closes it)
    mask: Region {
      Region { item: btnHit }
      Region { item: catcherHit }
    }

    Item {
      id: catcherHit
      width: root.menuOpen ? parent.width : 0
      height: root.menuOpen ? parent.height : 0
      MouseArea {
        anchors.fill: parent
        enabled: root.menuOpen
        onPressed: root.menuOpen = false
      }
    }

    Item {
      id: btnHit
      x: btn.x - 6
      y: btn.y - 6
      width: root.shown ? btn.width + 12 : 0
      height: root.shown ? btn.height + 12 : 0
    }

    // ---- the pen button --------------------------------------------------
    BorderSurface {
      id: btn
      width: 52
      height: 52
      radius: 26
      x: parent.width - width + (root.shown ? -10 : 30)
      y: Math.round(Math.max(60, Math.min(parent.height - 120, parent.height * root.btnFrac - height / 2)))
      opacity: root.shown ? 1 : 0
      color: bma.pressed ? Style.pressedFillFor(root.fg, root.accent, Commons.Color.urgent)
                         : (root.busy ? Util.alpha(Commons.Color.urgent, 0.92)
                         : (root.menuOpen ? Util.alpha(root.accent, 0.95) : Util.alpha(root.bg, 0.92)))
      borderSpec: Border.flat(root.menuOpen ? root.accent : root.popupBorder, root.bw)

      Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
      Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

      Text {
        anchors.centerIn: parent
        text: root.busy ? root.icClose : root.icPen
        color: (root.menuOpen || root.busy) ? root.bg : root.fg
        font.family: root.mono
        font.pixelSize: 24
      }

      MouseArea {
        id: bma
        anchors.fill: parent
        property real pressY: 0
        property bool dragged: false
        onPressed: function (m) { pressY = m.y; dragged = false }
        onPositionChanged: function (m) {
          if (!pressed) return
          if (!dragged && Math.abs(m.y - pressY) < 10) return
          dragged = true
          var h = penWindow.height
          var ny = btn.y + (m.y - pressY)
          root.btnFrac = Math.max(0.08, Math.min(0.9, (ny + btn.height / 2) / h))
        }
        onReleased: {
          if (dragged) return
          if (root.busy) root.cancel()
          else if (root.menuOpen) root.menuOpen = false
          else root.openMenu()
        }
      }
    }

    // ---- the toolbox -----------------------------------------------------
    BorderSurface {
      id: menu
      width: 248
      height: col.implicitHeight + 16
      radius: root.cr
      x: btn.x - width - 10 + (root.menuOpen ? 0 : 16)
      y: Math.round(Math.max(12, Math.min(parent.height - height - 12, btn.y + btn.height / 2 - height / 2)))
      opacity: root.menuOpen ? 1 : 0
      visible: opacity > 0.01
      color: Util.alpha(root.bg, 0.96)
      borderSpec: Border.flat(root.popupBorder, root.bw)

      Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
      Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

      // taps inside the card must not reach the catcher behind it
      MouseArea { anchors.fill: parent; onPressed: function (m) { m.accepted = true } }

      ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
        spacing: 2

        Text {
          text: "Pen"
          color: Util.alpha(root.fg, 0.6)
          font.family: root.mono
          font.pixelSize: 12
          font.weight: Font.DemiBold
          Layout.leftMargin: 10
          Layout.topMargin: 2
          Layout.bottomMargin: 2
        }

        ToolRow { glyph: root.icJot;  label: "Easy jot";          hint: "Write on the screen"; onTapped: root.run("jot") }
        ToolRow { glyph: root.icCrop; label: "Partial screenshot"; hint: "Saved and copied";    onTapped: root.run("shot") }
        ToolRow { glyph: root.icLens; label: "Circle to search";   hint: "Google Lens";         onTapped: root.run("lens") }
        ToolRow { glyph: root.icZoom; label: "Magnifier"; on: root.zoomOn; hint: root.zoomOn ? "On" : "Off"; onTapped: root.run("zoom") }
        ToolRow { glyph: root.icNote; label: "New note";           hint: "Sepia";               onTapped: root.run("note") }
        ToolRow { glyph: root.icPick; label: "Colour picker";      hint: "Copies the hex";      onTapped: root.run("pick") }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; Layout.margins: 4; color: root.hairline }

        ToolRow {
          glyph: root.icHold
          label: "Hold for right click"
          on: root.holdOn
          hint: root.holdOn ? "On" : "Off: instant ink"
          onTapped: { root.holdOn = !root.holdOn; Quickshell.execDetached(["omarchy-pen-tool", "holdclick"]) }
        }

        ToolRow {
          visible: root.penBattery !== ""
          glyph: root.buttonMode === "media" ? root.icMedia : root.icSlides
          label: "Pen button: " + (root.buttonMode === "media" ? "media" : "slides")
          hint: root.buttonMode === "media" ? "Click play/pause, double next track" : "Click next slide, double previous"
          onTapped: { root.buttonMode = root.buttonMode === "media" ? "slides" : "media"; Quickshell.execDetached(["omarchy-pen-tool", "button"]) }
        }

        Text {
          visible: root.penBattery !== ""
          text: (root.penCharging ? root.icCharging : root.icBattery) + "  Pen battery " + root.penBattery + "%" + (root.penCharging ? " · charging" : "")
          color: Util.alpha(root.fg, 0.7)
          font.family: root.mono
          font.pixelSize: 12
          Layout.leftMargin: 10
          Layout.topMargin: 4
        }
      }
    }
  }

  component ToolRow: BorderSurface {
    id: tr
    property string glyph: ""
    property string label: ""
    property string hint: ""
    property bool on: false
    signal tapped()

    Layout.fillWidth: true
    Layout.preferredHeight: 50
    radius: Math.max(0, Math.min(Style.cornerRadius, 6))
    color: tma.pressed ? Style.pressedFillFor(root.fg, root.accent, Commons.Color.urgent)
                       : (on ? Style.selectedFillFor(root.fg, root.accent, Commons.Color.urgent) : "transparent")
    borderSpec: Border.flat("transparent", 1)

    RowLayout {
      anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
      spacing: 12

      Text {
        text: tr.glyph
        color: tr.on ? root.accent : root.fg
        font.family: root.mono
        font.pixelSize: 21
        Layout.preferredWidth: 24
        horizontalAlignment: Text.AlignHCenter
      }
      ColumnLayout {
        spacing: 0
        Layout.fillWidth: true
        Text {
          text: tr.label
          color: root.fg
          font.family: root.mono
          font.pixelSize: 14
          Layout.fillWidth: true
          elide: Text.ElideRight
        }
        Text {
          visible: tr.hint !== ""
          text: tr.hint
          color: tr.on ? root.accent : Util.alpha(root.fg, 0.55)
          font.family: root.mono
          font.pixelSize: 11
          Layout.fillWidth: true
          elide: Text.ElideRight
        }
      }
    }

    MouseArea {
      id: tma
      anchors.fill: parent
      onClicked: tr.tapped()
    }
  }
}
