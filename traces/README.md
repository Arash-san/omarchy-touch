# Pen capture notes

[Omarchy Touch](../README.md) · [Figure source](../scripts/figures.py)

A browser test on the Lenovo Idea Tab Pro recorded pointer events on December 9, 2026. The interval comparison uses the Android session and the Omarchy **mode 0** session. They were drawn by hand at different times during development. They do not establish the effect of the final plugin or a specific driver patch.

| Task | Intended strokes | Android contacts | Omarchy contacts | Median gap, Android / Omarchy | p95 gap, Android / Omarchy |
| --- | ---: | ---: | ---: | ---: | ---: |
| Slow lines | 5 | [5](android-slow-lines.csv) | [5](omarchy-slow-lines.csv) | 8.3 / 4.2 ms | 8.6 / 12.8 ms |
| Light lines | 5 | [5](android-light-lines.csv) | [6](omarchy-light-lines.csv) | 8.3 / 4.2 ms | 8.5 / 12.4 ms |
| Hard lines | 5 | [5](android-hard-lines.csv) | [5](omarchy-hard-lines.csv) | 8.3 / 4.2 ms | 8.6 / 16.2 ms |
| Spiral | 1 | [1](android-spiral.csv) | [1](omarchy-spiral.csv) | 8.3 / 5.2 ms | 8.7 / 25.1 ms |

The capture page requested coalesced pointer events when available. These extracts keep pen down, move and up events. Times are in milliseconds relative to the first contact in each task. The calculation takes the median of positive consecutive time differences within contacts. The 95th percentile uses the nearest rank, at position `ceil(0.95 × N)` in the sorted list counting from 1. Both statistics exclude zero intervals and gaps between strokes. The six contacts in the light-line test include one extra contact relative to the five intended strokes. A gap describes event timestamps, so it cannot measure screen latency or hardware polling frequency.

The [Omarchy spiral](omarchy-spiral.csv) also retains canvas coordinates in CSS pixels and normalized browser pressure from 0 to 1. The spiral plot fits both axes with a single scale factor and connects the points in order. The pressure plot uses elapsed time on the horizontal axis. The other interval files omit coordinates. No handwriting, device identifiers or browser strings are needed.

## Ten-dot trials

The [contact extract](dot-contacts.csv) covers the three completed Omarchy sessions using the dedicated ten-dot protocol. Each session requested ten light taps and ten normal taps. The Android drawing session used different prompts, so it is outside this comparison.

| Session | Light targets | Normal targets | Median recorded duration, light / normal |
| --- | ---: | ---: | ---: |
| Initial test (`dots`) | 8/10 | 6/10 | 29 / 21 ms |
| Instant ink (`instant`) | 10/10 | 10/10 | 89 / 325 ms |
| Pressure update (`nudge`) | 10/10 | 10/10 | 87 / 317 ms |

The browser drew two rows of five circles, each with a radius of 34 CSS pixels. Their centers were at 14%, 32%, 50%, 68% and 86% of the canvas width, at 33% and 67% of its height. A filled circle means at least one pen-down landed in that target. Empty circles indicate no recorded contact there. A blank target cannot establish whether a tap was attempted.

The CSV pairs each pen-down with the next pen-up for that pointer. The initial light and normal tasks also logged two and four unpaired pen-ups respectively. Those lack a starting point and are excluded. Times are relative to the first recorded pen event in each task. The chart uses completed exercises, excluding discarded attempts. Hand motion, contact duration and input processing varied between sessions.

## Reproduce the visuals

To regenerate all three plots, run `python3 scripts/figures.py` from the repository root with Python 3.10 or later, librsvg's `rsvg-convert`, Adwaita Sans and Adwaita Mono.

## Desktop screenshots

Run `node scripts/cover.mjs` with Node and librsvg to typeset the cover. Clicking the cover in the README opens the [original screenshot](../assets/screens/workbench.png).

The [gallery](../assets/screens/) contains captures from the actual TB373FU desktop. The desktop, dock, keyboard, pen menu, launcher and settings were captured using Wayland screen regions. The two lock prompts are crops of earlier captures with account details outside the selected area. The regions show the UI state at capture time, including the sensor waiting message in the later settings view.
