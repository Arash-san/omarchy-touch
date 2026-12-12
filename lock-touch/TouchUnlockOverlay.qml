import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Crypto.js" as Crypto

// Touch-native Omarchy Lock Screen Overlay:
//   - Mode pill bar: 9-Dot Pattern | Touch PIN | Password | Touch Keyboard
//   - 9-Dot Android Pattern Grid (salted SHA-256 against ~/.config/omarchy-touch/lock.json)
//   - Touch PIN Pad (4-8 digits, instant unlock)
//   - Full-size tablet QWERTY + Number Row + Symbols keyboard for Password mode
//   - Live Goodix GF3956 Fingerprint badge active in parallel across all modes
Item {
  id: overlay

  property bool inputEnabled: true
  property bool fingerprintConfigured: false
  property bool fingerprintUnavailable: false
  property string passwordText: ""
  property string failureMessage: ""
  property bool authenticating: false

  signal unlocked()
  signal passwordEdited(string nextText)
  signal passwordSubmitted(string submittedText)
  signal activity()

  readonly property color fg: Commons.Color.lock.text
  readonly property color bg: Commons.Color.lock.background
  readonly property color accent: Commons.Color.accent
  readonly property color errorColor: Commons.Color.lock.textError
  readonly property color muted: Commons.Color.lock.placeholder
  readonly property color borderCol: Commons.Color.lock.borderActive
  readonly property int cr: Math.max(Style.cornerRadius, 14)
  readonly property string mono: Style.font.family
  readonly property string home: Quickshell.env("HOME")
  readonly property string lockConfigPath: home + "/.config/omarchy-touch/lock.json"

  property string mode: "password"         // pattern | pin | password
  property string patternSalt: ""
  property string patternHash: ""
  property string pinSalt: ""
  property string pinHash: ""
  property int    pinLength: 4
  readonly property bool hasPattern: patternHash.length > 0
  readonly property bool hasPin: pinHash.length > 0
  readonly property bool hidesPasswordField: (mode === "pattern" && hasPattern) || (mode === "pin" && hasPin)

  property string pinInput: ""
  property bool   touchError: false
  property string touchStatus: ""
  property bool   lockKbdOpen: false
  property int    shiftState: 0            // 0 = lower, 1 = one-shot Shift, 2 = Caps Lock
  property double lastShiftMs: 0
  property bool   lockKbdSym: false
  property bool   lockKbdReveal: false

  function notifyPinUnlockForFingerprintGrowth() {
    pinNotifyProc.exec(["bash", "-c", "[ -w /run/marathon/fingerprint/pin-unlock ] && printf '%s\\n' \"$USER\" > /run/marathon/fingerprint/pin-unlock || true"])
  }

  Process { id: pinNotifyProc }

  FileView {
    id: cfgView
    path: overlay.lockConfigPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var obj = JSON.parse(text())
        overlay.patternSalt = obj.patternSalt || ""
        overlay.patternHash = obj.patternHash || ""
        overlay.pinSalt = obj.pinSalt || ""
        overlay.pinHash = obj.pinHash || ""
        overlay.pinLength = obj.pinLength || 4
        var def = obj.defaultMode || "password"
        if (def === "pattern" && overlay.patternHash.length > 0) overlay.mode = "pattern"
        else if (def === "pin" && overlay.pinHash.length > 0) overlay.mode = "pin"
        else overlay.mode = "password"
      } catch (e) {
        overlay.mode = "password"
      }
    }
    onLoadFailed: overlay.mode = "password"
  }

  function resetOnShow() {
    cfgView.reload()
    pinInput = ""
    touchError = false
    touchStatus = ""
    lockKbdOpen = false
    shiftState = 0
    lastShiftMs = 0
    lockKbdSym = false
    lockKbdReveal = false
    lockPatternPad.clear()
  }

  onVisibleChanged: if (visible) resetOnShow()
  onInputEnabledChanged: if (inputEnabled) resetOnShow()

  function appendChar(ch) {
    overlay.activity()
    overlay.passwordEdited(overlay.passwordText + ch)
    if (overlay.shiftState === 1) overlay.shiftState = 0
  }

  function backspaceChar() {
    overlay.activity()
    if (overlay.passwordText.length > 0) {
      overlay.passwordEdited(overlay.passwordText.slice(0, -1))
    }
  }

  function toggleShift() {
    overlay.activity()
    var now = Date.now()
    if (overlay.shiftState === 2) {
      overlay.shiftState = 0
      overlay.lastShiftMs = 0
    } else if (overlay.shiftState === 1 && (now - overlay.lastShiftMs) < 380) {
      overlay.shiftState = 2
      overlay.lastShiftMs = 0
    } else if (overlay.shiftState === 1) {
      overlay.shiftState = 0
      overlay.lastShiftMs = 0
    } else {
      overlay.shiftState = 1
      overlay.lastShiftMs = now
    }
  }

  Timer {
    id: errorResetTimer
    interval: 520
    onTriggered: {
      overlay.touchError = false
      overlay.touchStatus = ""
      overlay.pinInput = ""
      lockPatternPad.clear()
    }
  }

  function tryPin(candidate) {
    if (Crypto.verifySecret(overlay.pinSalt, overlay.pinHash, candidate)) {
      overlay.pinInput = ""
      overlay.touchError = false
      overlay.notifyPinUnlockForFingerprintGrowth()
      overlay.unlocked()
    } else {
      overlay.touchError = true
      overlay.touchStatus = "Wrong PIN"
      errorResetTimer.restart()
    }
  }

  // ---- Centered Pattern / PIN Container (only shown in Pattern or PIN mode) ----
  Column {
    visible: overlay.hidesPasswordField
    anchors.centerIn: parent
    spacing: 14

    // ---- 1. 9-Dot Android Pattern View ----
    Rectangle {
      visible: overlay.mode === "pattern" && overlay.hasPattern
      anchors.horizontalCenter: parent.horizontalCenter
      width: 304
      height: 330
      radius: 20
      color: Util.alpha(overlay.bg, 0.92)
      border.width: 1
      border.color: overlay.touchError ? overlay.errorColor : Util.alpha(overlay.fg, 0.16)

      Column {
        anchors.centerIn: parent
        spacing: 10

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: overlay.touchStatus.length > 0 ? overlay.touchStatus : "Draw pattern to unlock"
          color: overlay.touchError ? overlay.errorColor : overlay.muted
          font.family: overlay.mono
          font.pixelSize: 13
        }

        PatternPad {
          id: lockPatternPad
          anchors.horizontalCenter: parent.horizontalCenter
          width: 256; height: 256
          fg: overlay.fg
          accent: overlay.accent
          errorColor: overlay.errorColor
          errorState: overlay.touchError
          interactive: overlay.inputEnabled
          onDrawingStarted: {
            overlay.activity()
            overlay.touchError = false
            overlay.touchStatus = ""
          }
          onPatternCompleted: function(seq) {
            overlay.activity()
            if (Crypto.verifySecret(overlay.patternSalt, overlay.patternHash, seq)) {
              lockPatternPad.clear()
              overlay.notifyPinUnlockForFingerprintGrowth()
              overlay.unlocked()
            } else {
              overlay.touchError = true
              overlay.touchStatus = "Wrong pattern"
              errorResetTimer.restart()
            }
          }
        }
      }
    }

    // ---- 2. Touch PIN Pad View ----
    Rectangle {
      visible: overlay.mode === "pin" && overlay.hasPin
      anchors.horizontalCenter: parent.horizontalCenter
      width: 292
      height: 356
      radius: 20
      color: Util.alpha(overlay.bg, 0.92)
      border.width: 1
      border.color: overlay.touchError ? overlay.errorColor : Util.alpha(overlay.fg, 0.16)

      Column {
        anchors.centerIn: parent
        spacing: 14

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: overlay.touchStatus.length > 0
            ? overlay.touchStatus
            : (overlay.pinInput.length > 0 ? "•".repeat(overlay.pinInput.length) : "Enter PIN")
          color: overlay.touchError ? overlay.errorColor : (overlay.pinInput.length > 0 ? overlay.fg : overlay.muted)
          font.family: overlay.mono
          font.pixelSize: overlay.pinInput.length > 0 && !overlay.touchError ? 24 : 14
          font.letterSpacing: overlay.pinInput.length > 0 && !overlay.touchError ? 8 : 0
        }

        Grid {
          anchors.horizontalCenter: parent.horizontalCenter
          columns: 3
          rowSpacing: 10
          columnSpacing: 10

          Repeater {
            model: ["1","2","3","4","5","6","7","8","9","⌫","0","✓"]
            delegate: Rectangle {
              id: pkey
              required property string modelData
              width: 76
              height: 58
              radius: 14
              color: pma.pressed ? Util.alpha(overlay.accent, 0.28) : Util.alpha(overlay.fg, 0.08)
              border.width: 1
              border.color: pma.pressed ? overlay.accent : Util.alpha(overlay.fg, 0.14)
              scale: pma.pressed ? 0.95 : 1.0
              Behavior on scale { NumberAnimation { duration: 70 } }

              Text {
                anchors.centerIn: parent
                text: pkey.modelData
                color: pkey.modelData === "✓" ? overlay.accent : overlay.fg
                font.family: overlay.mono
                font.pixelSize: 20
                font.weight: Font.DemiBold
              }
              MouseArea {
                id: pma
                anchors.fill: parent
                enabled: overlay.inputEnabled
                onClicked: {
                  overlay.activity()
                  overlay.touchError = false
                  overlay.touchStatus = ""
                  if (pkey.modelData === "⌫") {
                    overlay.pinInput = overlay.pinInput.slice(0, -1)
                  } else if (pkey.modelData === "✓") {
                    if (overlay.pinInput.length > 0) overlay.tryPin(overlay.pinInput)
                  } else if (overlay.pinInput.length < 8) {
                    overlay.pinInput += pkey.modelData
                    if (overlay.pinInput.length === overlay.pinLength && Crypto.verifySecret(overlay.pinSalt, overlay.pinHash, overlay.pinInput)) {
                      overlay.tryPin(overlay.pinInput)
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    // Fingerprint hint badge (shown when Pattern/PIN hides default field)
    Text {
      visible: overlay.hidesPasswordField && overlay.fingerprintConfigured
      anchors.horizontalCenter: parent.horizontalCenter
      text: overlay.fingerprintUnavailable ? "󰺱  Fingerprint sensor unavailable" : "󰈷  Touch fingerprint sensor to unlock"
      color: overlay.fingerprintUnavailable ? overlay.errorColor : overlay.muted
      font.family: overlay.mono
      font.pixelSize: 12
    }
  }

  // ---- 3. Bottom-Center Mode Switcher / Keyboard Pill ----
  // Positioned cleanly at bottom-center (never blocking the center wallpaper),
  // and slides above the keyboard dock when Pattern/PIN mode switching is available.
  Rectangle {
    id: modePill
    visible: !(overlay.mode === "password" && overlay.lockKbdOpen && !overlay.hasPattern && !overlay.hasPin)
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: (overlay.mode === "password" && overlay.lockKbdOpen)
      ? (kbdDock.height + 34)
      : 54
    width: modeRow.implicitWidth + 20
    height: 46
    radius: 23
    color: Util.alpha(overlay.bg, 0.88)
    border.width: 1
    border.color: Util.alpha(overlay.fg, 0.20)

    Behavior on anchors.bottomMargin {
      NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    Row {
      id: modeRow
      anchors.centerIn: parent
      spacing: 6

      ModeBtn {
        visible: overlay.hasPattern
        label: "󰹐  Pattern"
        active: overlay.mode === "pattern"
        onTapped: { overlay.activity(); overlay.mode = "pattern"; overlay.lockKbdOpen = false }
      }
      ModeBtn {
        visible: overlay.hasPin
        label: "󰎠  PIN"
        active: overlay.mode === "pin"
        onTapped: { overlay.activity(); overlay.mode = "pin"; overlay.lockKbdOpen = false }
      }
      ModeBtn {
        visible: overlay.hasPattern || overlay.hasPin
        label: "󰌋  Password"
        active: overlay.mode === "password"
        onTapped: { overlay.activity(); overlay.mode = "password" }
      }
      ModeBtn {
        visible: overlay.mode === "password"
        label: overlay.lockKbdOpen ? "󰌌  Hide Keyboard" : "󰌌  Keyboard"
        active: overlay.lockKbdOpen
        onTapped: { overlay.activity(); overlay.lockKbdOpen = !overlay.lockKbdOpen }
      }
    }
  }

  // ---- 4. Full-Size Tablet Lock-Screen Keyboard (Password Mode) ----
  // Uses explicit Column + fixed row heights so QtQuick can never collapse letter rows.
  Rectangle {
    id: kbdDock
    readonly property int pad: 14
    readonly property int rowGap: 8
    readonly property int keyGap: 7
    readonly property int topH: 46
    readonly property int numH: 48
    readonly property int keyH: 58
    readonly property int botH: 54

    property real shown: (overlay.mode === "password" && overlay.lockKbdOpen) ? 1 : 0
    Behavior on shown { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
    visible: shown > 0.01
    opacity: shown
    transform: Translate { y: Math.round((1 - kbdDock.shown) * 20) }

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 22
    width: Math.min(parent.width - 32, 920)
    height: pad * 2 + topH + numH + keyH * 3 + botH + rowGap * 5
    radius: 22
    color: Util.alpha(overlay.bg, 0.95)
    border.width: 1
    border.color: Util.alpha(overlay.fg, 0.18)

    // Absorb background taps inside the keyboard frame
    MouseArea { anchors.fill: parent; onPressed: overlay.activity() }

    Column {
      id: kbdCol
      anchors.fill: parent
      anchors.margins: kbdDock.pad
      spacing: kbdDock.rowGap

      // ---- Row 0: Password Preview Strip + Reveal / Clear / Dismiss ----
      RowLayout {
        width: parent.width
        height: kbdDock.topH
        spacing: kbdDock.keyGap

        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          radius: 12
          color: Util.alpha(overlay.fg, 0.07)
          border.width: 1
          border.color: (overlay.failureMessage.length > 0 && overlay.passwordText.length === 0)
            ? Util.alpha(overlay.errorColor, 0.8)
            : Util.alpha(overlay.fg, 0.14)

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            elide: Text.ElideLeft
            textFormat: Text.PlainText
            text: {
              if (overlay.authenticating) return "Checking password…"
              if (overlay.passwordText.length > 0) {
                return overlay.lockKbdReveal ? overlay.passwordText : "•".repeat(overlay.passwordText.length)
              }
              if (overlay.failureMessage.length > 0) return overlay.failureMessage
              return "Type password…"
            }
            color: {
              if (overlay.passwordText.length === 0 && overlay.failureMessage.length > 0 && !overlay.authenticating)
                return overlay.errorColor
              return overlay.passwordText.length === 0 ? overlay.muted : overlay.fg
            }
            font.family: overlay.mono
            font.pixelSize: overlay.passwordText.length > 0 && !overlay.lockKbdReveal ? 20 : 14
            font.letterSpacing: overlay.passwordText.length > 0 && !overlay.lockKbdReveal ? 4 : 0
          }
        }

        LockKey {
          label: overlay.lockKbdReveal ? "󰈉" : "󰈈"
          active: overlay.lockKbdReveal
          fireOnPress: false
          Layout.fillWidth: false
          Layout.preferredWidth: 52
          onTriggered: { overlay.activity(); overlay.lockKbdReveal = !overlay.lockKbdReveal }
        }
        LockKey {
          label: "Clear"
          subtle: true
          fireOnPress: false
          Layout.fillWidth: false
          Layout.preferredWidth: 74
          onTriggered: { overlay.activity(); overlay.passwordEdited("") }
        }
        LockKey {
          label: "⌄"
          subtle: true
          fireOnPress: false
          Layout.fillWidth: false
          Layout.preferredWidth: 52
          onTriggered: { overlay.activity(); overlay.lockKbdOpen = false }
        }
      }

      // ---- Row 1: Number Row (1-0) / Shifted Symbols (!-@) ----
      RowLayout {
        width: parent.width
        height: kbdDock.numH
        spacing: kbdDock.keyGap

        Repeater {
          model: (overlay.lockKbdSym || overlay.shiftState > 0)
            ? ["!","@","#","$","%","^","&","*","(",")"]
            : ["1","2","3","4","5","6","7","8","9","0"]
          delegate: LockKey {
            required property string modelData
            label: modelData
            subtle: !overlay.lockKbdSym && overlay.shiftState === 0
            fontPx: 17
            onTriggered: overlay.appendChar(modelData)
          }
        }
      }

      // ---- Row 2: QWERTYUIOP / Symbols ----
      RowLayout {
        width: parent.width
        height: kbdDock.keyH
        spacing: kbdDock.keyGap

        Repeater {
          model: overlay.lockKbdSym
            ? ["-","_","=","+","[","]","{","}","\\","|"]
            : ["q","w","e","r","t","y","u","i","o","p"]
          delegate: LockKey {
            required property string modelData
            readonly property string ch: (!overlay.lockKbdSym && overlay.shiftState > 0) ? modelData.toUpperCase() : modelData
            label: ch
            onTriggered: overlay.appendChar(ch)
          }
        }
      }

      // ---- Row 3: ASDFGHJKL / Symbols ----
      RowLayout {
        width: parent.width
        height: kbdDock.keyH
        spacing: kbdDock.keyGap

        Item {
          visible: !overlay.lockKbdSym
          Layout.fillWidth: false
          Layout.preferredWidth: 26
          Layout.fillHeight: true
        }

        Repeater {
          model: overlay.lockKbdSym
            ? ["`","~",";",":","'","\"",",",".","/","?"]
            : ["a","s","d","f","g","h","j","k","l"]
          delegate: LockKey {
            required property string modelData
            readonly property string ch: (!overlay.lockKbdSym && overlay.shiftState > 0) ? modelData.toUpperCase() : modelData
            label: ch
            onTriggered: overlay.appendChar(ch)
          }
        }

        Item {
          visible: !overlay.lockKbdSym
          Layout.fillWidth: false
          Layout.preferredWidth: 26
          Layout.fillHeight: true
        }
      }

      // ---- Row 4: Shift + ZXCVBNM + Backspace (or Symbols + Backspace) ----
      RowLayout {
        width: parent.width
        height: kbdDock.keyH
        spacing: kbdDock.keyGap

        LockKey {
          visible: !overlay.lockKbdSym
          label: overlay.shiftState === 2 ? "⇪" : "⇧"
          active: overlay.shiftState > 0
          primary: overlay.shiftState === 2
          subtle: overlay.shiftState === 0
          weight: 1.55
          fontPx: 20
          onTriggered: overlay.toggleShift()
        }

        Repeater {
          model: overlay.lockKbdSym
            ? ["<",">","1","2","3","4","5","6","7","8"]
            : ["z","x","c","v","b","n","m"]
          delegate: LockKey {
            required property string modelData
            readonly property string ch: (!overlay.lockKbdSym && overlay.shiftState > 0) ? modelData.toUpperCase() : modelData
            label: ch
            onTriggered: overlay.appendChar(ch)
          }
        }

        LockKey {
          label: "⌫"
          subtle: true
          repeatable: true
          weight: overlay.lockKbdSym ? 1.45 : 1.55
          fontPx: 20
          onTriggered: overlay.backspaceChar()
        }
      }

      // ---- Row 5: !?# / , / Space / . / Unlock ↵ ----
      RowLayout {
        width: parent.width
        height: kbdDock.botH
        spacing: kbdDock.keyGap

        LockKey {
          label: overlay.lockKbdSym ? "ABC" : "!?#"
          active: overlay.lockKbdSym
          subtle: !overlay.lockKbdSym
          weight: 1.55
          fontPx: 15
          onTriggered: { overlay.activity(); overlay.lockKbdSym = !overlay.lockKbdSym }
        }
        LockKey {
          label: overlay.lockKbdSym ? "9" : ","
          subtle: true
          weight: 0.9
          fontPx: 18
          onTriggered: overlay.appendChar(overlay.lockKbdSym ? "9" : ",")
        }
        LockKey {
          label: "space"
          weight: 5.0
          fontPx: 14
          onTriggered: overlay.appendChar(" ")
        }
        LockKey {
          label: overlay.lockKbdSym ? "0" : "."
          subtle: true
          weight: 0.9
          fontPx: 18
          onTriggered: overlay.appendChar(overlay.lockKbdSym ? "0" : ".")
        }
        LockKey {
          label: overlay.authenticating ? "…" : "Unlock ↵"
          primary: true
          active: overlay.passwordText.length > 0 && !overlay.authenticating
          fireOnPress: false
          weight: 2.15
          fontPx: 15
          onTriggered: {
            overlay.activity()
            var pw = overlay.passwordText
            if (pw.length > 0 && !overlay.authenticating) overlay.passwordSubmitted(pw)
          }
        }
      }
    }
  }

  component ModeBtn: Rectangle {
    id: mbtn
    property string label: ""
    property bool active: false
    signal tapped()
    width: mtxt.implicitWidth + 28
    height: 34
    radius: 17
    color: active ? Util.alpha(overlay.accent, 0.24) : (mma.pressed ? Util.alpha(overlay.fg, 0.16) : "transparent")
    border.width: active ? 1 : 0
    border.color: overlay.accent

    Text {
      id: mtxt
      anchors.centerIn: parent
      text: mbtn.label
      color: mbtn.active ? overlay.accent : overlay.fg
      font.family: overlay.mono
      font.pixelSize: 13
      font.weight: mbtn.active ? Font.DemiBold : Font.Medium
    }
    MouseArea { id: mma; anchors.fill: parent; onClicked: mbtn.tapped() }
  }

  component LockKey: Rectangle {
    id: lk
    property string label: ""
    property bool active: false
    property bool primary: false
    property bool subtle: false
    property bool repeatable: false
    property bool fireOnPress: true
    property real weight: 1.0
    property int fontPx: 19
    signal triggered()

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.preferredWidth: weight * 64
    radius: 12
    color: lma.pressed
      ? Util.alpha(overlay.accent, 0.36)
      : (primary && active
          ? Util.alpha(overlay.accent, 0.28)
          : (active
              ? Util.alpha(overlay.accent, 0.20)
              : (subtle ? Util.alpha(overlay.fg, 0.06) : Util.alpha(overlay.fg, 0.12))))
    border.width: 1
    border.color: (lma.pressed || (primary && active) || active)
      ? Util.alpha(overlay.accent, 0.85)
      : Util.alpha(overlay.fg, subtle ? 0.11 : 0.18)
    scale: lma.pressed ? 0.95 : 1.0
    Behavior on scale { NumberAnimation { duration: 55 } }

    Text {
      anchors.centerIn: parent
      text: lk.label
      textFormat: Text.PlainText
      color: (lk.primary && lk.active) || lk.active ? overlay.accent : overlay.fg
      font.family: overlay.mono
      font.pixelSize: lk.label.length > 2 ? Math.min(lk.fontPx, 15) : lk.fontPx
      font.weight: (lk.primary || lk.active) ? Font.DemiBold : Font.Medium
    }

    Timer {
      id: repDelay
      interval: 360
      repeat: false
      onTriggered: repTick.start()
    }
    Timer {
      id: repTick
      interval: 60
      repeat: true
      onTriggered: lk.triggered()
    }

    MouseArea {
      id: lma
      anchors.fill: parent
      enabled: overlay.inputEnabled
      onPressed: {
        if (lk.fireOnPress) lk.triggered()
        if (lk.repeatable) repDelay.start()
      }
      onReleased: {
        repDelay.stop()
        repTick.stop()
      }
      onCanceled: {
        repDelay.stop()
        repTick.stop()
      }
      onClicked: {
        if (!lk.fireOnPress) lk.triggered()
      }
    }
  }
}
