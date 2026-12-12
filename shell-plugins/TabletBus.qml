pragma Singleton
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
