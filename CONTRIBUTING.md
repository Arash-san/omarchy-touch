# Contributing to Omarchy Touch

For an input issue, include the device, pen model, Omarchy and Hyprland versions, display scale, input method and whether a hardware keyboard was attached. Describe the gesture, what happened and what you expected. A short trace of a geometric shape is more useful than handwriting.

For a keyboard change, run `node scripts/swipe-demo.mjs` and test typing and swiping. For a compositor change, build against the matching headers and test in a disposable session. Include before and after behavior for taps, slow strokes and window drags.

Keep private text, unlock patterns, fingerprint samples, addresses and notifications out of reports. See the [capture notes](traces/README.md) for the event format.
