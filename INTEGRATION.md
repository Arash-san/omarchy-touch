# Desktop integration

[Omarchy Touch](README.md) · [Test captures](traces/README.md)

Start with the swipe demo or the standalone stylus build. They require no changes to a running session. The full desktop uses a patched Omarchy shell, Hyprland 0.57 and additional device helpers. The tablet, settings and pen QML files match the captured session. The dock scripts describe earlier stages of that work.

## Shell components

| Entry point | What it expects |
| --- | --- |
| [Tablet.qml](shell-plugins/tablet/Tablet.qml) | Omarchy's `qs.Commons` and `qs.Ui`, Quickshell Wayland/Hyprland modules, and `/usr/local/bin/omarchy-tablet-imd` for input-method and uinput events. Build the [input helper](input-method/README.md) first. The shell must expose the [TabletBus singleton](shell-plugins/TabletBus.qml) in its `qs.Commons` module. |
| [Settings.qml](shell-plugins/settings/Settings.qml) | The same shell imports plus the [idle helper](shell-plugins/settings/omarchy-tablet-set) at `/usr/local/bin/omarchy-tablet-set` and fprintd. The fingerprint UI requires a working driver and service. |
| [TouchUnlockOverlay.qml](lock-touch/TouchUnlockOverlay.qml) | An enclosing lock surface that handles its signals and supplies authentication state. Stage [Crypto.js](shell-plugins/settings/Crypto.js) beside the overlay to satisfy its local import. |

The manifest IDs are [`arash.tablet`](shell-plugins/tablet/manifest.json) and [`arash.settings`](shell-plugins/settings/manifest.json). Keep these IDs consistent with the IPC targets. The [pen menu](shell-plugins/pen/manifest.json) uses `arash.pen`. A standalone QML viewer lacks the shell imports.

The lock overlay includes local PIN and pattern logic. It has no independent security review. Keep the system lock and a tested login route while working on its UI.

## Touch and window management

The [touch patch](hyprland/0001-touch-xdg-toplevel-move-resize.patch) covers both seat handling and window movement. It targets Hyprland 0.57.2 at [11cbc6c](https://github.com/hyprwm/Hyprland/commit/11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947). Run `git apply --check /path/to/0001-touch-xdg-toplevel-move-resize.patch` from that checkout and apply it once. The [titlebar plugin](hyprland/omarchy-hyprland-titlebars/) draws controls on floating windows. Confirm the compositor revision before combining them.

The [taskbar transformation](dock-redesign/unified_taskbar.py) expects local copies of `Dock.qml`, `DockWindow.qml` and `Tablet.qml`. It checks source text before writing a separate output directory. It targets a previous version of the tablet plugin. Do not reapply its edits to the captured QML. Use the scripts only on disposable copies of the matching shell sources.

## Lenovo-specific examples

- [Pen actions](pen-menu/omarchy-pen-tool) depend on desktop tools and the [pen toolbox](shell-plugins/pen/Pen.qml). Lens sends the selected image to a third party. The [legacy pen remote](pen-menu/omarchy-pen-remote) defaults to UID 1000. Override the username with `OMARCHY_TOUCH_USER`. Pair devices with your existing Bluetooth manager. This preview excludes the Lenovo-specific HID pairing service and its keyboard connection card backend.
- [Sleep and wake](power/) assume UID 1000, a specific backlight device and a Hyprland session. Review these paths on each target. Keep device services disabled during UI testing.

## Manual checks for a port

1. Use the keyboard, try a terminal shortcut and move the cursor with the spacebar.
2. Drag a floating window by its titlebar. Check tap, double tap and division between tiled windows.
3. Draw slow lines, very light strokes, dots and a spiral. Check for a split where the tip stayed down.
4. Repeat with a physical keyboard attached. Report any unwanted on-screen keyboard or lost focus.
