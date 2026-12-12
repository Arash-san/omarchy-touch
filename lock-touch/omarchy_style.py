#!/usr/bin/env python3
"""Put the touch lock overlay on Omarchy's design tokens.

Usage: omarchy_style.py <TouchUnlockOverlay.qml>   (run after fp_feedback.py)

The overlay was drawn as rounded pills with its own fills. Omarchy's kit, and
the arash.tablet keyboard that sits beside it, use Style.cornerRadius (square
when Hyprland rounding is 0), the popup surface colour with the popup border,
and the shared normal / pressed / selected fills. This moves the mode bar, the
fingerprint chip, the pattern and PIN cards and their keys onto those.
"""
import re
import sys


def replace_once(text, old, new, what):
    if text.count(old) != 1:
        raise SystemExit("patch anchor '%s' found %d times" % (what, text.count(old)))
    return text.replace(old, new)


def main(path):
    src = open(path, encoding="utf-8").read()
    if "readonly property color panelBg" in src:
        print("style: already patched")
        return

    src = replace_once(
        src,
        "  readonly property int cr: Math.max(Style.cornerRadius, 14)\n",
        "  readonly property int cr: Style.cornerRadius\n"
        "  readonly property int keyCr: Math.max(0, Math.min(Style.cornerRadius, 4))\n"
        "  readonly property int bw: Math.max(1, Style.normalBorderWidth)\n"
        "  readonly property color panelBg: Util.alpha(Commons.Color.popups.background, 0.88)\n"
        "  readonly property color panelBorder: Commons.Color.popups.border\n"
        "  readonly property color hairline: Util.alpha(fg, 0.16)\n",
        "tokens",
    )

    # Containers follow the theme's corner radius, keys the keyboard's.
    src, n_big = re.subn(r"(\n\s+)radius: (20|22|23)\n", r"\1radius: overlay.cr\n", src)
    src, n_key = re.subn(r"(\n\s+)radius: (12|14|17)\n", r"\1radius: overlay.keyCr\n", src)
    print("style: %d containers, %d keys squared" % (n_big, n_key))

    # Mode bar: a popup surface, like the keyboard panel.
    src = replace_once(
        src,
        "    radius: overlay.cr\n"
        "    color: Util.alpha(overlay.bg, 0.88)\n"
        "    border.width: 1\n"
        "    border.color: Util.alpha(overlay.fg, 0.20)\n"
        "\n"
        "    Behavior on anchors.bottomMargin {\n",
        "    radius: overlay.cr\n"
        "    color: overlay.panelBg\n"
        "    border.width: overlay.bw\n"
        "    border.color: overlay.panelBorder\n"
        "\n"
        "    Behavior on anchors.bottomMargin {\n",
        "mode bar",
    )
    src = replace_once(
        src,
        "    width: modeRow.implicitWidth + 20\n    height: 46\n",
        "    width: modeRow.implicitWidth + 12\n    height: 46\n",
        "mode bar width",
    )

    # Fingerprint chip: the same surface; the border carries the answer.
    src = replace_once(
        src,
        "    color: Util.alpha(overlay.bg, good || bad ? 0.94 : 0.80)\n"
        "    border.width: good || bad ? 2 : 1\n"
        "    border.color: Util.alpha(tone, good || bad ? 0.90 : 0.20)\n",
        "    color: overlay.panelBg\n"
        "    border.width: overlay.bw\n"
        "    border.color: good || bad ? tone : overlay.panelBorder\n",
        "chip surface",
    )

    # Mode buttons: the kit's states, as on the keyboard's own header buttons.
    src = replace_once(
        src,
        "    color: active ? Util.alpha(overlay.accent, 0.24) : (mma.pressed ? Util.alpha(overlay.fg, 0.16) : \"transparent\")\n"
        "    border.width: active ? 1 : 0\n"
        "    border.color: overlay.accent\n",
        "    color: mma.pressed ? Style.pressedFillFor(overlay.fg, overlay.accent, overlay.errorColor)\n"
        "      : active ? Style.selectedFillFor(overlay.fg, overlay.accent, overlay.errorColor)\n"
        "      : \"transparent\"\n"
        "    border.width: 1\n"
        "    border.color: active ? Util.alpha(overlay.accent, 0.6) : \"transparent\"\n",
        "mode button",
    )

    open(path, "w", encoding="utf-8", newline="\n").write(src)
    print("style: patched")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    main(sys.argv[1])
