# Omarchy Touch

![Omarchy Touch on the Lenovo Idea Tab Pro with the floating keyboard, pen toolbox and bottom dock open together.](assets/omarchy-touch.png)

**A touch and pen desktop for Omarchy and Hyprland.** Switch apps from the dock, type in a terminal with a floating keyboard, and pick up the pen to annotate the screen. [View the original screenshot](assets/screens/workbench.png)

[Keyboard](#a-keyboard-that-fits-around-your-work) · [Dock](#a-dock-for-touch) · [Pen](#from-pen-to-ink) · [Comparisons](#pen-comparisons) · [Fingerprint](#fingerprint-and-lock-screen) · [Get started](#get-started) · [Credits](CREDITS.md)

**Source preview** · [Build the keyboard helper](input-method/README.md) · [Integrate the shell components](INTEGRATION.md) · [Hypernova kernel and measurements](https://github.com/Arash-san/arm64-hypernova-kernel)

The screenshots show a customized tablet session. These components require a matching shell and compositor. There is no one-step installer.

## What changes on a touchscreen?

| Task | Original Omarchy dock on this tablet | Omarchy Touch |
| --- | --- | --- |
| Open an app’s menu | Right-click the app icon | Hold the icon for 420 ms or right-click |
| Search the app grid | Type with the grid focused | Tap the keyboard button beside the search field |
| Focus a neighboring window | Use Super + Left or Right | Tap the window arrows on the dock. Hold to swap windows. |
| Keep the keyboard open | No pin control on the dock | Hold the keyboard button to pin it |

This compares the tablet's original shell with the [taskbar changes](dock-redesign/unified_taskbar.py). Other Omarchy versions may differ.

## A keyboard that fits around your work

![The real on-screen keyboard with a developer row, number row, swipe typing and a resize grip.](assets/screens/keyboard.png)

The keyboard uses a [Wayland and uinput helper](input-method/README.md). Tap a text field to bring it up. Drag the header to move it, resize it from the corner, or pin it while you work. The developer row keeps **Esc**, **Tab**, **Ctrl**, **Alt**, **Super** and the arrow keys within reach.

- **Edit a command** by sliding along the spacebar to move the cursor.
- **Delete a word** by swiping left from Backspace.
- **Keep the text field visible** by moving the keyboard or shrinking the windows.

| Touch and layout | Display and theme |
| --- | --- |
| [![Touch settings with layout, keyboard position and size controls.](assets/screens/touch.png)](assets/screens/touch.png) | [![Dark display settings with brightness, night light, wallpaper and theme selection.](assets/screens/display.png)](assets/screens/display.png) |

[Keyboard source](shell-plugins/tablet/Tablet.qml) · [Swipe matcher](shell-plugins/tablet/SwipeDict.js) · [Settings](shell-plugins/settings/Settings.qml)

## A dock for touch

![The dock with workspace arrows on the left, app icons in the center and window and keyboard controls on the right.](assets/screens/dock.png)

Move between workspaces and windows from the left edge. Tap an app in the middle to focus it, or hold it for window actions. The right edge keeps minimize, maximize, close and keyboard controls available even with a maximized app.

<details open>
<summary><strong>Open the app grid and search without a physical keyboard</strong></summary>

![The app grid in the dark Omarchy theme with a keyboard button at the end of the search field.](assets/screens/launcher.png)

[Taskbar source](dock-redesign/unified_taskbar.py) · [Floating titlebars](hyprland/omarchy-hyprland-titlebars/) · [Touch move and resize](hyprland/0001-touch-xdg-toplevel-move-resize.patch)
</details>

## From pen to ink

<img src="assets/screens/pen.png" align="right" width="42%" alt="Pen toolbox with Easy jot, screenshots, search, magnifier, notes and color picker">

Bring the pen close to the display and tap the floating button. **Easy jot** opens the screen for annotation. The same menu can capture a region, magnify details, pick a color or open a note.

The [stylus plugin](hyprland/hyprland-stylus/) sends the press on contact by default. It anchors the pointer while the tip wobbles within **0.7 mm**, then follows the stroke. For a right click, use the lower barrel button or enable press and hold.

[Pen toolbox](shell-plugins/pen/Pen.qml) · [Actions](pen-menu/omarchy-pen-tool) · [Gesture settings](hyprland/hyprland-stylus/README.md#options)

<br clear="right">

### One stroke, 1,311 pen events

![Recorded pen path and pressure from one 11.73-second spiral on the Lenovo Idea Tab Pro.](assets/pen-trace.png)

The spiral follows the recorded coordinates in order. The pressure trace comes from the same stroke. [Inspect the samples](traces/omarchy-spiral.csv).

## Pen comparisons

### Omarchy and Android on the same tablet

![Median gaps between recorded pen events were shorter on Omarchy across all four tasks. Android had shorter 95th-percentile gaps in all four.](assets/intervals.png)

**Omarchy recorded points closer together most of the time. Android recorded them more consistently.** On slow lines, the median interval was **4.2 ms on Omarchy** and **8.3 ms on Android**. At the 95th percentile the order reversed, with **12.8 ms on Omarchy** and **8.6 ms on Android**.

These were two hand-drawn browser sessions on the same TB373FU. The Omarchy session used an earlier input configuration. The timestamps describe recorded events. Measuring how long ink takes to appear would require a separate test.

### Did the pen register each dot?

![Ten targets per test. The initial Omarchy session recorded eight light and six normal dots. Both later sessions recorded all ten in each task.](assets/dot-tests.png)

The early Omarchy test recorded **8 of 10 light dots** and **6 of 10 normal dots**. The instant ink and pressure update sessions each recorded **10 of 10** in both tasks. Contact durations were longer in those later sessions, so the counts alone cannot tell us how much the plugin changes helped.

[Inspect the pen traces and methods](traces/README.md) · [Dot contacts](traces/dot-contacts.csv)

## Fingerprint and lock screen

| Waiting for a touch | Retry feedback |
| --- | --- |
| ![Earlier lock screen prompting for a touch on the fingerprint sensor.](assets/screens/lock-prompt.png) | ![Earlier lock screen showing a retry after an unrecognized touch.](assets/screens/lock-retry.png) |

These prompts come from an earlier session on the Idea Tab Pro. The keyboard stays available for password entry.

![Lock and Security settings with fingerprint controls, password, pattern and PIN. The sensor is unavailable in this session.](assets/screens/fingerprint.png)

**Current status** — The settings screen above shows the driver waiting state. The fingerprint service reported no available device on this boot. The UI and the Goodix sensor driver are separate components. Keep a working password login while testing.

[Scanner UI](shell-plugins/settings/FingerprintScanner.qml) · [Lock overlay](lock-touch/TouchUnlockOverlay.qml) · [Integration notes](INTEGRATION.md)

## Get started

This collection was developed on a **Lenovo TB373FU**. Screenshots show the integrated tablet desktop. The keyboard needs the [included input-method helper](input-method/README.md), and the dock and power hooks depend on the shell version and device. Read the [integration guide](INTEGRATION.md) before installing components.

### Try the swipe matcher

With Node 22 or later, run this from the project root. The demo uses the key coordinates in the shipped dictionary and leaves your desktop unchanged.

```sh
node scripts/swipe-demo.mjs
```

### Build the stylus plugin

The reference build uses Hyprland **0.57.2**, CMake 3.27 or later, a C++23 compiler and the development packages in [CMakeLists.txt](hyprland/hyprland-stylus/CMakeLists.txt).

```sh
cmake -S hyprland/hyprland-stylus -B build/stylus -DCMAKE_BUILD_TYPE=Release
cmake --build build/stylus
```

This creates `build/stylus/stylus.so`. Build against the matching compositor version and use a disposable session for the first load.

## Development

Arash Ahmadi tested the desktop on the Idea Tab Pro. **Fable 5.2** and Claude Opus 5.5 worked on pen input, window management and the lock screen. **Gemini 4 Neon** contributed to the early touch interface and kernel optimization for the tablet.

[Report a gesture problem](CONTRIBUTING.md) · [People, models and upstream projects](CREDITS.md) · [Capture notes](traces/README.md)

### The kernel behind the test tablet

On this tablet, [Hypernova](https://github.com/Arash-san/arm64-hypernova-kernel) recorded the best three-run median on **[18 of 22 reported performance metrics](assets/kernel-profiles.png)** across three Linux builds. The other builds applied selected Arch Linux ARM and Debian 13 backports settings to the same kernel source and drivers.

The [comparison and limitations](https://github.com/Arash-san/arm64-hypernova-kernel/tree/main/results/profiles) include two historical sequential I/O results with unverified byte counts. Measuring the time from a tap or pen stroke to a visible response still requires a separate test.

[Battery measurements](https://github.com/Arash-san/arm64-hypernova-kernel/tree/main/results/battery) include an hour of Android standby. Its charge gauge stayed at 14%, so the tests cannot rank battery life.

Independent community project. [License](LICENSE) · [Attribution and third-party terms](CREDITS.md)
