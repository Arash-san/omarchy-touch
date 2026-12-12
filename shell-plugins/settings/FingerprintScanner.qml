import QtQuick
import qs.Commons
import qs.Commons as Commons

// Animated iOS/Android-style monochrome fingerprint enrollment visual for Omarchy.
// Draws concentric biometric ridge curves that progressively fill in as touches
// register (0.0 -> 1.0), with a radial progress ring and expanding touch pulse.
Item {
  id: scanner

  property real  progress: 0.0          // 0.0 .. 1.0
  property bool  scanning: false
  property bool  errorFlash: false
  property bool  completed: false
  property color fg: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property color errorColor: Commons.Color.urgent

  property real  animProgress: 0.0
  property real  pulseRadius: 0.0
  property real  pulseAlpha: 0.0

  implicitWidth: 164
  implicitHeight: 164

  function triggerPulse() {
    pulseAnim.restart()
  }

  Behavior on animProgress {
    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
  }
  onProgressChanged: {
    animProgress = Math.max(0, Math.min(1, progress))
    canvas.requestPaint()
  }
  onAnimProgressChanged: canvas.requestPaint()
  onPulseRadiusChanged: canvas.requestPaint()
  onPulseAlphaChanged: canvas.requestPaint()
  onErrorFlashChanged: canvas.requestPaint()
  onCompletedChanged: canvas.requestPaint()
  onScanningChanged: canvas.requestPaint()

  ParallelAnimation {
    id: pulseAnim
    NumberAnimation {
      target: scanner; property: "pulseRadius"
      from: 42; to: 78; duration: 420; easing.type: Easing.OutCubic
    }
    NumberAnimation {
      target: scanner; property: "pulseAlpha"
      from: 0.55; to: 0.0; duration: 420; easing.type: Easing.OutQuad
    }
  }

  // Subtle idle breathing pulse while waiting for next finger press
  SequentialAnimation {
    running: scanner.scanning && !scanner.completed
    loops: Animation.Infinite
    NumberAnimation { target: idleGlow; property: "opacity"; from: 0.06; to: 0.18; duration: 950; easing.type: Easing.InOutSine }
    NumberAnimation { target: idleGlow; property: "opacity"; from: 0.18; to: 0.06; duration: 950; easing.type: Easing.InOutSine }
  }

  Rectangle {
    id: idleGlow
    anchors.centerIn: parent
    width: 112; height: 112; radius: 56
    color: scanner.errorFlash ? scanner.errorColor : scanner.accent
    opacity: 0.08
    visible: scanner.scanning || scanner.completed
  }

  Canvas {
    id: canvas
    anchors.fill: parent
    antialiasing: true

    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)

      var cx = width * 0.5
      var cy = height * 0.5
      var ringR = Math.min(width, height) * 0.44
      var p = scanner.animProgress
      var activeCol = scanner.errorFlash ? scanner.errorColor : scanner.accent

      // 1. Expanding touch-registered ripple
      if (scanner.pulseAlpha > 0.01) {
        ctx.save()
        ctx.beginPath()
        ctx.arc(cx, cy, scanner.pulseRadius, 0, Math.PI * 2)
        ctx.strokeStyle = Qt.rgba(activeCol.r, activeCol.g, activeCol.b, scanner.pulseAlpha)
        ctx.lineWidth = 2.5
        ctx.stroke()
        ctx.restore()
      }

      // 2. Outer track circle
      ctx.save()
      ctx.beginPath()
      ctx.arc(cx, cy, ringR, 0, Math.PI * 2)
      ctx.strokeStyle = Qt.rgba(scanner.fg.r, scanner.fg.g, scanner.fg.b, 0.14)
      ctx.lineWidth = 4
      ctx.stroke()

      // 3. Outer radial progress arc
      if (p > 0.005) {
        ctx.beginPath()
        ctx.arc(cx, cy, ringR, -Math.PI * 0.5, -Math.PI * 0.5 + Math.PI * 2 * p)
        ctx.strokeStyle = Qt.rgba(activeCol.r, activeCol.g, activeCol.b, 0.95)
        ctx.lineWidth = 4.5
        ctx.lineCap = "round"
        ctx.stroke()
      }
      ctx.restore()

      // 4. Concentric stylized fingerprint ridge arcs (11 progressive ridges!)
      // Each ridge illuminates as progress crosses its threshold (center -> outer edges)
      var ridges = [
        // [rx, ry, yOff, startAng, endAng, threshold]
        [ 7, 12,  4, -2.55,  0.75, 0.04],
        [13, 19,  3, -2.70,  0.85, 0.12],
        [19, 26,  2, -2.85,  0.95, 0.20],
        [25, 33,  1, -2.95,  0.75, 0.28],
        [31, 39,  0, -2.85,  0.45, 0.36],
        [37, 45,  0, -2.65,  0.15, 0.46],
        // Lower-left / lower-right edge ridges (captured during "edges" phase!)
        [16, 22,  5,  1.15,  2.65, 0.56],
        [23, 30,  4,  1.05,  2.78, 0.66],
        [30, 38,  3,  0.75,  2.85, 0.76],
        [37, 45,  2,  0.42,  2.75, 0.86],
        [43, 50,  1, -2.25, -0.35, 0.94]
      ]

      ctx.save()
      ctx.lineWidth = 3.0
      ctx.lineCap = "round"

      for (var i = 0; i < ridges.length; i++) {
        var r = ridges[i]
        var lit = scanner.completed || p >= r[5]
        ctx.beginPath()
        ctx.save()
        ctx.translate(cx, cy + r[2])
        ctx.scale(r[0], r[1])
        ctx.arc(0, 0, 1.0, r[3], r[4])
        ctx.restore()

        if (lit) {
          ctx.strokeStyle = Qt.rgba(activeCol.r, activeCol.g, activeCol.b, 0.96)
        } else {
          ctx.strokeStyle = Qt.rgba(scanner.fg.r, scanner.fg.g, scanner.fg.b, 0.22)
        }
        ctx.stroke()
      }
      ctx.restore()

      // 5. Center check dot on completion
      if (scanner.completed) {
        ctx.save()
        ctx.beginPath()
        ctx.arc(cx, cy, 16, 0, Math.PI * 2)
        ctx.fillStyle = Qt.rgba(activeCol.r, activeCol.g, activeCol.b, 0.20)
        ctx.fill()
        ctx.restore()
      }
    }
  }
}
