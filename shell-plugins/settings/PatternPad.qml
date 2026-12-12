import QtQuick
import qs.Commons
import qs.Commons as Commons

// Reusable 3x3 Android-style 9-dot pattern pad (Omarchy monochrome style).
// Smooth 1-finger glide with automatic middle-dot interpolation.
Item {
  id: pad

  property color fg: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property color errorColor: Commons.Color.urgent
  property bool errorState: false
  property bool interactive: true
  property var sequence: []
  property bool drawing: false
  property real dragX: 0
  property real dragY: 0

  signal patternCompleted(string pattern)
  signal drawingStarted()

  implicitWidth: 252
  implicitHeight: 252

  function clear() {
    sequence = []
    drawing = false
    canvas.requestPaint()
  }

  function dotCenter(idx) {
    var col = idx % 3
    var row = Math.floor(idx / 3)
    var step = Math.min(width, height) / 3
    return { x: step * col + step * 0.5, y: step * row + step * 0.5 }
  }

  function middleDot(a, b) {
    var ra = Math.floor(a / 3), ca = a % 3
    var rb = Math.floor(b / 3), cb = b % 3
    if (((ra + rb) % 2) === 0 && ((ca + cb) % 2) === 0) {
      var rm = (ra + rb) / 2
      var cm = (ca + cb) / 2
      var m = rm * 3 + cm
      if (m !== a && m !== b) return m
    }
    return -1
  }

  function hitDot(px, py) {
    var step = Math.min(width, height) / 3
    var hitR = step * 0.34
    var hitR2 = hitR * hitR
    for (var i = 0; i < 9; i++) {
      var c = dotCenter(i)
      var dx = px - c.x
      var dy = py - c.y
      if (dx * dx + dy * dy <= hitR2) return i
    }
    return -1
  }

  function appendDot(idx) {
    if (idx < 0 || sequence.indexOf(idx) !== -1) return
    var next = sequence.slice()
    if (next.length > 0) {
      var mid = middleDot(next[next.length - 1], idx)
      if (mid >= 0 && next.indexOf(mid) === -1) next.push(mid)
    }
    next.push(idx)
    sequence = next
    canvas.requestPaint()
  }

  onErrorStateChanged: canvas.requestPaint()
  onWidthChanged: canvas.requestPaint()
  onHeightChanged: canvas.requestPaint()

  Canvas {
    id: canvas
    anchors.fill: parent
    antialiasing: true
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)

      var seq = pad.sequence
      var lineCol = pad.errorState ? pad.errorColor : pad.accent

      // Draw connecting lines
      if (seq.length > 0) {
        ctx.save()
        ctx.strokeStyle = Qt.rgba(lineCol.r, lineCol.g, lineCol.b, 0.85)
        ctx.lineWidth = 3.5
        ctx.lineCap = "round"
        ctx.lineJoin = "round"
        ctx.beginPath()
        var first = pad.dotCenter(seq[0])
        ctx.moveTo(first.x, first.y)
        for (var i = 1; i < seq.length; i++) {
          var pt = pad.dotCenter(seq[i])
          ctx.lineTo(pt.x, pt.y)
        }
        if (pad.drawing) ctx.lineTo(pad.dragX, pad.dragY)
        ctx.stroke()
        ctx.restore()
      }

      // Draw 9 dots
      for (var d = 0; d < 9; d++) {
        var c = pad.dotCenter(d)
        var active = seq.indexOf(d) !== -1

        // Outer halo ring when active
        ctx.beginPath()
        ctx.arc(c.x, c.y, active ? 20 : 14, 0, Math.PI * 2)
        if (active) {
          ctx.fillStyle = Qt.rgba(lineCol.r, lineCol.g, lineCol.b, 0.18)
          ctx.fill()
          ctx.lineWidth = 2
          ctx.strokeStyle = Qt.rgba(lineCol.r, lineCol.g, lineCol.b, 0.9)
          ctx.stroke()
        } else {
          ctx.lineWidth = 1.5
          ctx.strokeStyle = Qt.rgba(pad.fg.r, pad.fg.g, pad.fg.b, 0.28)
          ctx.stroke()
        }

        // Core dot
        ctx.beginPath()
        ctx.arc(c.x, c.y, active ? 7 : 5, 0, Math.PI * 2)
        ctx.fillStyle = active ? lineCol : Qt.rgba(pad.fg.r, pad.fg.g, pad.fg.b, 0.72)
        ctx.fill()
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    enabled: pad.interactive
    preventStealing: true
    onPressed: function(mouse) {
      pad.drawingStarted()
      pad.sequence = []
      pad.drawing = true
      pad.dragX = mouse.x
      pad.dragY = mouse.y
      var h = pad.hitDot(mouse.x, mouse.y)
      if (h >= 0) pad.appendDot(h)
      canvas.requestPaint()
    }
    onPositionChanged: function(mouse) {
      if (!pad.drawing) return
      pad.dragX = mouse.x
      pad.dragY = mouse.y
      var h = pad.hitDot(mouse.x, mouse.y)
      if (h >= 0) pad.appendDot(h)
      canvas.requestPaint()
    }
    onReleased: {
      if (!pad.drawing) return
      pad.drawing = false
      canvas.requestPaint()
      if (pad.sequence.length > 0) {
        pad.patternCompleted(pad.sequence.join("-"))
      }
    }
    onCanceled: {
      pad.drawing = false
      pad.sequence = []
      canvas.requestPaint()
    }
  }
}
