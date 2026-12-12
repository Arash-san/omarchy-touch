#!/usr/bin/env python3
r"""Tablet.qml, after unified_taskbar.py: a keyboard that steps aside, settings,
and a divider between tiled windows that leaves their outer edges alone.

Usage: kbd_smart.py <Tablet.qml>   (in place, idempotent)

1. Keyboard placement. A touch moves Hyprland's pointer, so when a text box
   asks for the keyboard the pointer is on that box. If the keyboard would lie
   over it, the keyboard moves beside the window when there is room there,
   otherwise to the other end of the screen. The older behaviour (windows end
   above the keyboard) stays as the setting kbdAvoid = "room".
2. Size presets (small is the default) and the settings file
   ~/.config/omarchy-touch/tablet.json, written by Omarchy Settings.
3. Tile grips address windows instead of focusing them. In the scrolling
   layout a grip resizes one window only, the focused one when it touches the
   grip, as Super + plus and minus do; the others keep their width and slide.
"""
import sys

MARK = "// KBD_SMART"


def replace_once(text, old, new, what):
    if text.count(old) != 1:
        raise SystemExit("patch anchor '%s' found %d times" % (what, text.count(old)))
    return text.replace(old, new)


STATE = r'''  property int floatW: 660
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
    if (root.imActive && !Commons.TabletBus.holdAutoShow) root.kbdVisible = true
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
'''

OLD_STATE = '''  property int floatW: 840
  property int floatH: 356
  property int dockW: 1160
  property int dockH: 368
  property int floatX: 316
  property int floatY: 486
'''


def main(path):
    src = open(path, encoding="utf-8").read()
    if MARK in src:
        print("kbd_smart: already patched")
        return

    src = replace_once(src, OLD_STATE, STATE, "keyboard state")

    # A text box asks for the keyboard.
    src = replace_once(
        src,
        "            if (!Commons.TabletBus.holdAutoShow) root.kbdVisible = true\n",
        "            if (!Commons.TabletBus.holdAutoShow && (root.kbdAuto || root.kbdVisible || root.kbdLockMode)) root.askPlace()\n",
        "auto show",
    )

    # Windows make room only when that is the chosen behaviour.
    src = replace_once(
        src,
        "    visible: root.kbdVisible && !root.kbdLockMode && !root.kbdDragging && !root.kbdResizing && low && need > 0\n",
        "    visible: root.kbdAvoid === \"room\" && root.kbdVisible && !root.kbdLockMode && !root.kbdDragging && !root.kbdResizing && low && need > 0\n",
        "room option",
    )

    # Position: home, or where it stepped to.
    src = replace_once(
        src,
        "        } else if (root.kbdFloating) {\n"
        "          x = Math.max(8, Math.min(kbdWindow.width - width - 8, root.floatX))\n"
        "          y = Math.max(44, Math.min(kbdWindow.height - height - 8, root.floatY))\n"
        "        } else {\n",
        "        } else if (root.kbdFloating) {\n"
        "          var away = root.kbdAvoid === \"move\"\n"
        "          x = Math.max(8, Math.min(kbdWindow.width - width - 8, away && root.dodgeX >= 0 ? root.dodgeX : homeX()))\n"
        "          y = Math.max(44, Math.min(kbdWindow.height - height - 8, away && root.dodgeY >= 0 ? root.dodgeY : homeY()))\n"
        "        } else {\n",
        "sync position",
    )
    src = replace_once(
        src,
        "      Component.onCompleted: syncPosition()\n"
        "      onWidthChanged: syncPosition()\n"
        "      onHeightChanged: syncPosition()\n",
        "      function homeX() { return root.kbdHomed ? Math.round((kbdWindow.width - width) / 2) : root.floatX }\n"
        "      function homeY() { return root.kbdHomed ? kbdWindow.height - height - 78 : root.floatY }\n"
        "\n"
        "      // It slides when it steps aside while open; it never slides in from\n"
        "      // where it was last time.\n"
        "      readonly property bool glide: shown > 0.99 && !root.kbdDragging && !root.kbdResizing\n"
        "      Behavior on x { enabled: kbdFrame.glide; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }\n"
        "      Behavior on y { enabled: kbdFrame.glide; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }\n"
        "\n"
        "      Component.onCompleted: syncPosition()\n"
        "      onWidthChanged: syncPosition()\n"
        "      onHeightChanged: syncPosition()\n",
        "home position",
    )

    # Dragging it somewhere makes that its place.
    src = replace_once(
        src,
        "                  root.floatX = Math.max(8, Math.min(kbdWindow.width - kbdFrame.width - 8, Math.round(kbdFrame.x)))\n"
        "                  root.floatY = Math.max(44, Math.min(kbdWindow.height - kbdFrame.height - 8, Math.round(kbdFrame.y)))\n"
        "                  root.kbdDragging = false\n",
        "                  root.floatX = Math.max(8, Math.min(kbdWindow.width - kbdFrame.width - 8, Math.round(kbdFrame.x)))\n"
        "                  root.floatY = Math.max(44, Math.min(kbdWindow.height - kbdFrame.height - 8, Math.round(kbdFrame.y)))\n"
        "                  root.kbdHomed = false\n"
        "                  root.dodgeX = -1\n"
        "                  root.dodgeY = -1\n"
        "                  root.kbdDragging = false\n",
        "drag end",
    )
    # The dock/float button also sends it home again.
    src = replace_once(
        src,
        "            onTapped: root.kbdFloating = !root.kbdFloating\n",
        "            onTapped: {\n"
        "              root.kbdFloating = !root.kbdFloating\n"
        "              root.kbdHomed = true\n"
        "              root.dodgeX = -1\n"
        "              root.dodgeY = -1\n"
        "              kbdFrame.syncPosition()\n"
        "            }\n",
        "float button",
    )
    # Resizing starts from where it is now.
    src = replace_once(
        src,
        "            initW = root.floatW\n"
        "            initH = root.floatH\n"
        "            root.kbdResizing = true\n",
        "            initW = root.floatW\n"
        "            initH = root.floatH\n"
        "            root.floatX = Math.round(kbdFrame.x)\n"
        "            root.floatY = Math.round(kbdFrame.y)\n"
        "            root.kbdHomed = false\n"
        "            root.dodgeX = -1\n"
        "            root.dodgeY = -1\n"
        "            root.kbdResizing = true\n",
        "resize start",
    )

    # ---- Tile grips ----
    src = replace_once(
        src,
        "hyprctl clients -j | jq -c --argjson m \\\"$m\\\" '{mon:$m, wins:",
        "l=$(hyprctl activeworkspace -j | jq -r .tiledLayout); f=$(hyprctl activewindow -j | jq -r .address); hyprctl clients -j | jq -c --argjson m \\\"$m\\\" --arg l \\\"$l\\\" --arg f \\\"$f\\\" '{mon:$m, layout:$l, focus:$f, wins:",
        "tile query",
    )
    src = replace_once(
        src,
        "      var right = mon.w / mon.s\n",
        "      var right = mon.w / mon.s\n"
        "      var scrolling = data.layout === \"scrolling\"\n",
        "tile layout",
    )
    src = replace_once(
        src,
        "            if (y1 - y0 > 80 && cx > 20 && cx < right - 20)\n"
        "              out.push({ vertical: true, x: cx, y: y0, len: y1 - y0, address: a.address })\n",
        "            if (y1 - y0 > 80 && cx > 20 && cx < right - 20) {\n"
        "              var own = scrolling && b.address === data.focus\n"
        "              out.push({ vertical: true, x: cx, y: y0, len: y1 - y0, address: own ? b.address : a.address, flip: own })\n"
        "            }\n",
        "tile pair",
    )
    src = replace_once(
        src,
        "          if (grip.vertical) root.smartResizeWidth(step)\n"
        "          else root.smartResizeHeight(step)\n",
        "          if (!held) return\n"
        "          if (grip.vertical) root.tileResize(held, step, 0)\n"
        "          else root.tileResize(held, 0, step)\n",
        "grip resize",
    )
    # A refresh that was already under way when the finger came down may swap
    # the grip's window in mid-drag: the drag keeps the one it started with.
    src = replace_once(
        src,
        "        property real last: 0\n"
        "        property real pending: 0\n"
        "\n"
        "        function along(mouse) { return grip.vertical ? mouse.x : mouse.y }\n",
        "        property real last: 0\n"
        "        property real pending: 0\n"
        "        property var held: null\n"
        "\n"
        "        function along(mouse) { return grip.vertical ? mouse.x : mouse.y }\n",
        "grip held",
    )
    src = replace_once(
        src,
        "          root.tileDragging = true\n"
        "          last = along(mouse)\n",
        "          root.tileDragging = true\n"
        "          held = grip.spec\n"
        "          last = along(mouse)\n",
        "grip press",
    )
    src = replace_once(
        src,
        "          grip.shift = 0\n"
        "          Hyprland.dispatch('hl.dsp.focus({ window = \"address:' + grip.spec.address + '\" })')\n",
        "          grip.shift = 0\n",
        "grip focus",
    )

    open(path, "w", encoding="utf-8", newline="\n").write(src)
    print("kbd_smart: patched")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    main(sys.argv[1])
