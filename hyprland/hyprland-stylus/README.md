# hyprland-stylus

Pen behaviour for Hyprland, as a plugin in front of the compositor's tablet handling.

A pen wobbles where a mouse stands still, so a tap easily turns into a small drag, a
double tap misses its own first tap, and there is no way to right click without a
second button. This plugin handles that for every app, whether or not the app speaks
the tablet protocol:

- **Tap and draw** — With the default instant ink mode, the press follows contact.
  The pointer stays anchored until it leaves the tap circle. Pressure and tilt
  continue while the point is anchored.
- **Press and hold** — Enable `hold_click` to delay the press while the plugin
  distinguishes a tap, a drag and a long press. A long press sends a right click.
- **Double tap**: a second tap near the first lands exactly on it.
- **Barrel buttons**: mouse buttons, unless set to pass through to the app.
- **Cursor**: a pen in range has its own cursor shape.

Pressure, tilt, hover and the tablet protocol to the client stay the compositor's.

## Options

| Option | Default | Meaning |
| --- | --- | --- |
| `plugin:stylus:enabled` | `true` | Turn the plugin's behaviour on or off |
| `plugin:stylus:hold_click` | `false` | Delay the press to recognize a hold as a right click |
| `plugin:stylus:tap_slop` | `0.7` | How far the tip may wander and still be a tap, in mm |
| `plugin:stylus:hold_ms` | `600` | How long the tip rests for a right click; `0` for never |
| `plugin:stylus:double_tap_slop` | `2.0` | How near a second tap lands on the first, in mm |
| `plugin:stylus:double_tap_ms` | `500` | How soon a second tap follows the first |
| `plugin:stylus:cursor` | `crosshair` | Cursor shape while a pen is in range; empty for the usual one |
| `plugin:stylus:hold_cursor` | `context-menu` | Cursor shape once a hold has clicked |
| `plugin:stylus:button1` | `right` | Lower barrel button: `right`, `middle`, `left` or `passthrough` |
| `plugin:stylus:button2` | `middle` | Upper barrel button |

## Build

```sh
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
ninja -C build
```

Built against Hyprland 0.57.2. After checking that the plugin matches the running
compositor, test in a disposable session with `hyprctl plugin load "$PWD/build/stylus.so"`.
Use `hyprctl plugin unload "$PWD/build/stylus.so"` to unload it.
