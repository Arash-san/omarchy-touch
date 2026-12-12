#!/usr/bin/env python3
"""Doze: the lock asks for deep sleep once it has kept the panel dark a while.

Usage: doze.py <lock-explorer Service.qml>   (idempotent; upgrades the first version)

How long is the setting dozeAfter (seconds, 0 = never) in
~/.config/omarchy-touch/tablet.json, which Omarchy Settings writes. See
power/omarchy-doze for the policy; this only adds the timer.
"""
import sys


def replace_once(text, old, new, what):
    if text.count(old) != 1:
        raise SystemExit("patch anchor '%s' found %d times" % (what, text.count(old)))
    return text.replace(old, new)


HOOK_V1 = (
    "  onScreenBlankedChanged: {\n"
    "    if (screenBlanked && lockRequested) dozeTimer.restart()\n"
    "    else dozeTimer.stop()\n"
    "  }\n"
)
HOOK = (
    "  onScreenBlankedChanged: {\n"
    "    if (screenBlanked && lockRequested && dozeAfterS > 0) dozeTimer.restart()\n"
    "    else dozeTimer.stop()\n"
    "  }\n"
    "\n"
    "  // Seconds of dark lock screen before deep sleep; 0 = never.\n"
    "  property int dozeAfterS: 60\n"
    "  onDozeAfterSChanged: if (dozeAfterS <= 0) dozeTimer.stop()\n"
    "  FileView {\n"
    "    path: Quickshell.env(\"HOME\") + \"/.config/omarchy-touch/tablet.json\"\n"
    "    watchChanges: true\n"
    "    printErrors: false\n"
    "    onFileChanged: reload()\n"
    "    onLoaded: {\n"
    "      try {\n"
    "        var conf = JSON.parse(text())\n"
    "        if (typeof conf.dozeAfter === \"number\") root.dozeAfterS = Math.max(0, Math.round(conf.dozeAfter))\n"
    "      } catch (e) {}\n"
    "    }\n"
    "  }\n"
)
TIMER_V1 = (
    "    id: dozeTimer\n"
    "    interval: 60000\n"
    "    onTriggered: if (root.screenBlanked && root.lockRequested) Quickshell.execDetached([\"/usr/local/bin/omarchy-doze\"])\n"
)
TIMER = (
    "    id: dozeTimer\n"
    "    interval: Math.max(15, root.dozeAfterS) * 1000\n"
    "    onTriggered: if (root.screenBlanked && root.lockRequested && root.dozeAfterS > 0) Quickshell.execDetached([\"/usr/local/bin/omarchy-doze\"])\n"
)


def main(path):
    src = open(path, encoding="utf-8").read()
    if "dozeAfterS" in src:
        print("doze: already patched")
        return
    if "id: dozeTimer" in src:
        src = replace_once(src, HOOK_V1, HOOK, "blank hook v1")
        src = replace_once(src, TIMER_V1, TIMER, "doze timer v1")
        open(path, "w", encoding="utf-8", newline="\n").write(src)
        print("doze: upgraded")
        return
    src = replace_once(
        src,
        "  function runBlank() {\n",
        "  // Doze, as a phone does: a lock screen that has been dark for a while\n"
        "  // sends the tablet to deep sleep, so a lock from the menu or a wake that\n"
        "  // nobody answered does not sit awake behind a black panel. The policy\n"
        "  // (stay-awake toggle, USB host, sound) is omarchy-doze's.\n"
        + HOOK
        + "\n"
        "  function runBlank() {\n",
        "blank hook",
    )
    src = replace_once(
        src,
        "  Timer {\n    id: fingerprintRetryTimer\n",
        "  Timer {\n" + TIMER + "  }\n"
        "\n"
        "  Timer {\n    id: fingerprintRetryTimer\n",
        "doze timer",
    )
    open(path, "w", encoding="utf-8", newline="\n").write(src)
    print("doze: patched")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    main(sys.argv[1])
