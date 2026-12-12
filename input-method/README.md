# Touch keyboard input helper

[Tablet.qml](../shell-plugins/tablet/Tablet.qml) starts this process and owns its input pipe. The Wayland input-method-v2 listener reports focus changes to the shell. The helper sends key events through Linux uinput. It ignores surrounding text.

From the repository root, run `make -C input-method` with a C compiler, Make, pkg-config, wayland-scanner, the Wayland client headers and Linux input headers. On Arch Linux the relevant packages include `base-devel`, `wayland` and `linux-api-headers`. The build creates `input-method/omarchy-tablet-imd` without installing or launching it.

The plugin expects a trusted binary at `/usr/local/bin/omarchy-tablet-imd`. Use a dedicated test session with a compositor that exposes input-method-v2. Only one input method can own the seat. Configure access to `/dev/uinput` for the trusted session. This permission allows synthetic keyboard input across applications. Do not make the device world-writable or run the desktop as root.

The shell sends newline-delimited `TAP code`, `SHIFT code` and `COMBO mask code` commands using Linux key codes. The mask bits are Shift (1), Ctrl (2), Alt (4) and Super (8). `IM_ACTIVE 1` and `IM_ACTIVE 0` report activation changes. If the compositor rejects the input method, check for `IM_UNAVAILABLE`.

This version reconstructs the missing initialization from the tablet implementation and tightens command parsing. It has been compiled but still needs a live session test. Verify input in a disposable text field before trying any lock-screen integration. Keep a physical keyboard and a working password login available.
