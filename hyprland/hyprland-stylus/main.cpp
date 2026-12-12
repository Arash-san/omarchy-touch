// SPDX-License-Identifier: BSD-3-Clause
//
// stylus: pen behaviour for Hyprland, in front of the compositor's tablet
// handling. A pen wobbles where a mouse stands still, so:
//
//  - the tip's down is held back until the pen has left a small circle
//    around where it landed (a drag or a stroke), lifted inside it (a tap,
//    delivered as a press and release on the spot) or stayed inside it for
//    the hold time (a right click);
//  - a second tap near the first lands exactly on it, so it counts as a
//    double click;
//  - the barrel buttons are mouse buttons unless set to pass through;
//  - a pen in range has its own cursor.
//
// Everything else (pressure, tilt, hover, the tablet protocol to the client)
// stays the compositor's.

#define WLR_USE_UNSTABLE

#include <algorithm>
#include <chrono>
#include <cmath>
#include <linux/input-event-codes.h>

#include <aquamarine/input/Input.hpp>
#include <format>
#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/devices/ITouch.hpp>
#include <hyprland/src/desktop/state/ViewState.hpp>
#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowMetadata.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/config/values/types/BoolValue.hpp>
#include <hyprland/src/config/values/types/FloatValue.hpp>
#include <hyprland/src/config/values/types/IntValue.hpp>
#include <hyprland/src/config/values/types/StringValue.hpp>
#include <hyprland/src/devices/IPointer.hpp>
#include <hyprland/src/devices/Tablet.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopTimer.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/pointer/PointerManager.hpp>
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>

inline HANDLE PHANDLE = nullptr;

enum eTipState : uint8_t {
    TIP_UP = 0,
    // down on the glass, not yet told to the compositor
    TIP_PENDING,
    // down and told: a drag or a stroke
    TIP_DOWN,
    // down, and already answered with a click of its own; its lift is dropped
    TIP_CONSUMED,
    // instant ink: the pointer is on the contact point, the press follows in a frame of its own
    TIP_ARMING,
    // landed on window titlebar/border/CSD tab strip: tap clicks, drag moves/resizes
    TIP_WIN_PENDING,
    TIP_WIN_DRAG,
};

enum eChromeBtn : uint8_t {
    CHROME_BTN_NONE = 0,
    CHROME_BTN_MIN,
    CHROME_BTN_MAX,
    CHROME_BTN_CLOSE,
};

struct SStylusState {
    struct {
        SP<Config::Values::CBoolValue>   enabled;
        // off (the default): instant ink, the tip reaches the app the moment it lands;
        // on: the tip is held back to tell a tap from a press and hold (a right click)
        SP<Config::Values::CBoolValue>   holdClick;
        SP<Config::Values::CFloatValue>  tapSlop;
        SP<Config::Values::CIntValue>    holdMs;
        SP<Config::Values::CFloatValue>  doubleTapSlop;
        SP<Config::Values::CIntValue>    doubleTapMs;
        SP<Config::Values::CStringValue> cursor;
        SP<Config::Values::CStringValue> holdCursor;
        SP<Config::Values::CStringValue> button1;
        SP<Config::Values::CStringValue> button2;
    } config;

    struct {
        CHyprSignalListener tip, axis, button, proximity, touchDown, touchUp, mouseBtn;
    } listeners;

    eTipState           tip = TIP_UP;
    CTablet::STipEvent  down;
    Vector2D            pos;
    Vector2D            lastTap;
    Time::steady_tp     lastTapAt;
    bool                hadTap    = false;
    bool                replaying = false;
    bool                inRange   = false;
    PHLWINDOWREF        dragWin;
    eMouseBindMode      dragMode       = MBIND_MOVE;
    bool                dragAllowMove  = true;
    eChromeBtn          pendingBtn     = CHROME_BTN_NONE;
    int32_t             swallowTouchId = -1;
    bool                swallowMouseUp = false;
    // the mouse button each barrel button holds down, 0 for none
    uint32_t            held[2] = {0, 0};
    // the tip's pressure as last heard, sent with a down that was held back
    double              pressure = 0;
    // the hardest the tip pressed while held back, and when it landed
    double              peak = 0;
    Time::steady_tp     downAt;
    // instant ink: the tip is down and the pen has not left the tap circle yet
    bool                steady = false;
    bool                nudge  = false;
    // a proximity-out that came while a tap was being told, sent once the tap is out
    bool                outPending = false;
    CTablet::SProximityEvent out;
    std::chrono::milliseconds tapLength{30};
    // a tap being told: 0 none, 1 the pointer is on its spot, 2 the tip is down
    int                 tapping = 0;
    SP<CEventLoopTimer> holdTimer;
    // a tap's release follows its press in a frame of its own
    SP<CEventLoopTimer> tapTimer;
    // instant ink: the press, a frame after the pointer moved to where the tip landed
    SP<CEventLoopTimer> armTimer;
};

// A tap is told in three frames: the pointer on its spot, the press, the release. Told in
// one, the client sees the press where the pointer was before, or the release alone.
static constexpr auto TAP_SETTLE = std::chrono::milliseconds(8);
static constexpr auto TAP_LENGTH = std::chrono::milliseconds(30);
static constexpr auto ARM_DELAY  = std::chrono::milliseconds(2);

inline UP<SStylusState> g_pStylus;

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

static double distanceMm(const SP<CTablet>& tablet, const Vector2D& a, const Vector2D& b) {
    Vector2D size = tablet && tablet->aq() ? tablet->aq()->physicalSize : Vector2D{};
    // a tablet that does not say its size: a 12.7 inch 16:10 panel is the best guess here
    if (size.x <= 0 || size.y <= 0)
        size = {275, 172};
    return std::hypot((a.x - b.x) * size.x, (a.y - b.y) * size.y);
}

static uint32_t nowMs() {
    return std::chrono::duration_cast<std::chrono::milliseconds>(Time::steadyNow().time_since_epoch()).count();
}

static void setCursor(const std::string& shape) {
    if (shape.empty())
        Pointer::Cursor::overrideController->unsetOverride(Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN);
    else
        Pointer::Cursor::overrideController->setOverride(shape, Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN);
}

static void hoverCursor() {
    setCursor(g_pStylus->inRange ? std::string{g_pStylus->config.cursor->value()} : "");
}

static void click(uint32_t button, bool press, bool release) {
    if (press)
        g_pInputManager->onMouseButton(IPointer::SButtonEvent{.timeMs = nowMs(), .button = button, .state = WL_POINTER_BUTTON_STATE_PRESSED}, nullptr);
    if (release)
        g_pInputManager->onMouseButton(IPointer::SButtonEvent{.timeMs = nowMs(), .button = button, .state = WL_POINTER_BUTTON_STATE_RELEASED}, nullptr);
}

// Tells the compositor of the tip, as if the tablet had just said so
static void sendTip(CTablet::STipEvent e, const Vector2D& at, bool in) {
    e.tip    = at;
    e.in     = in;
    e.timeMs = nowMs();

    g_pStylus->replaying = true;
    g_pInputManager->onTabletTip(e);
    g_pStylus->replaying = false;

    // the pressure heard while the down was held back
    // a tap being told carries the hardest it pressed; a stroke, the pressure as last heard
    const double PRESSURE = g_pStylus->tapping ? g_pStylus->peak : g_pStylus->pressure;
    if (!in || !e.tool || PRESSURE <= 0)
        return;

    g_pStylus->replaying = true;
    g_pInputManager->onTabletAxis(CTablet::SAxisEvent{
        .tool        = e.tool,
        .tablet      = e.tablet,
        .timeMs      = e.timeMs,
        .updatedAxes = CTablet::HID_TABLET_TOOL_AXIS_PRESSURE,
        .pressure    = PRESSURE,
    });
    g_pStylus->replaying = false;
}

// Puts the pen, and with it the pointer, on a spot
static void sendMotion(const CTablet::STipEvent& e, const Vector2D& at) {
    g_pStylus->replaying = true;
    g_pInputManager->onTabletAxis(CTablet::SAxisEvent{
        .tool        = e.tool,
        .tablet      = e.tablet,
        .timeMs      = nowMs(),
        .updatedAxes = CTablet::HID_TABLET_TOOL_AXIS_X | CTablet::HID_TABLET_TOOL_AXIS_Y,
        .axis        = at,
    });
    g_pStylus->replaying = false;
}

// The next step of a tap; with finish, all that are left at once
static void stepTap(bool finish = false) {
    if (!g_pStylus || !g_pStylus->tapping)
        return;

    if (g_pStylus->tapping == 1) {
        g_pStylus->tapping = 2;
        sendTip(g_pStylus->down, g_pStylus->lastTap, true);
        g_pStylus->tapTimer->updateTimeout(g_pStylus->tapLength);
        if (!finish)
            return;
    }

    g_pStylus->tapping = 0;
    g_pStylus->tapTimer->updateTimeout(std::nullopt);
    sendTip(g_pStylus->down, g_pStylus->lastTap, false);

    // the pen left range while the tap was told: the client hears it only now, after the release
    if (g_pStylus->outPending) {
        g_pStylus->outPending = false;
        g_pStylus->replaying  = true;
        g_pInputManager->onTabletProximity(g_pStylus->out);
        g_pStylus->replaying = false;
    }
}

// Instant ink: the pointer went to the contact point a frame ago; now the press, there.
// Told in one frame, the client would place the press where the pen hovered before
// (about 6 px off), and every dot would grow a short tail.
static void armDown() {
    if (!g_pStylus || g_pStylus->tip != TIP_ARMING)
        return;

    g_pStylus->tip    = TIP_DOWN;
    g_pStylus->steady = true;
    sendTip(g_pStylus->down, g_pStylus->down.tip, true);
}

static void endTap() {
    stepTap(true);
}

// Puts the pointer where the pen is held, for a click that is not the tip's
static void pointerTo(const CTablet::STipEvent& e, const Vector2D& at) {
    if (!e.tablet)
        return;

    Pointer::mgr()->warpAbsolute(at, e.tablet);
    g_pInputManager->simulateMouseMovement();
}

static void endHold() {
    if (g_pStylus->holdTimer)
        g_pStylus->holdTimer->updateTimeout(std::nullopt);
}

// The pen stayed put for the hold time: that is a right click, and the tip never went down
static void onHold() {
    if (!g_pStylus || g_pStylus->tip != TIP_PENDING)
        return;

    g_pStylus->tip = TIP_CONSUMED;
    pointerTo(g_pStylus->down, g_pStylus->down.tip);
    click(BTN_RIGHT, true, true);
    setCursor(g_pStylus->config.holdCursor->value());
}

static uint32_t buttonFor(const std::string& action) {
    if (action == "right")
        return BTN_RIGHT;
    if (action == "middle")
        return BTN_MIDDLE;
    if (action == "left")
        return BTN_LEFT;
    return 0;
}

static bool isBrowserApp(const std::string& appId) {
    return appId == "google-chrome" || appId == "Google-chrome" ||
           appId == "chromium" || appId == "Chromium" ||
           appId == "brave-browser" || appId == "vivaldi-stable" ||
           appId == "microsoft-edge";
}

// Detect clicks/taps on Chromium native CSD window buttons (−, □, ×) at top-right of tab strip.
// Works whether the window is floating, maximized, or tiled.
static eChromeBtn hitChromeButton(const Vector2D& mpos, PHLWINDOW& outWin) {
    if (!Desktop::viewState())
        return CHROME_BTN_NONE;

    auto win = Desktop::viewState()->hitTest().windowAt(
        mpos,
        Desktop::View::RESERVED_EXTENTS | Desktop::View::INPUT_EXTENTS | Desktop::View::ALLOW_FLOATING);
    if (!win || !isBrowserApp(win->metadata().appID()))
        return CHROME_BTN_NONE;

    if (Fullscreen::controller() && Fullscreen::controller()->isFullscreen(win, Fullscreen::FSMODE_FULLSCREEN))
        return CHROME_BTN_NONE;

    const CBox box = win->getWindowMainSurfaceBox();
    if (mpos.y < box.y || mpos.y >= box.y + 42.0)
        return CHROME_BTN_NONE;

    const double dx = (box.x + box.w) - mpos.x;
    if (dx < 0.0 || dx >= 100.0)
        return CHROME_BTN_NONE;

    outWin = win;
    if (dx < 35.0)
        return CHROME_BTN_CLOSE;
    if (dx < 67.0)
        return CHROME_BTN_MAX;
    return CHROME_BTN_MIN;
}

static void runChromeButton(const PHLWINDOW& win, eChromeBtn btn) {
    if (!win || btn == CHROME_BTN_NONE)
        return;

    const auto addr = std::format("0x{:x}", reinterpret_cast<uintptr_t>(win.get()));
    if (btn == CHROME_BTN_CLOSE) {
        win->sendClose();
    } else if (btn == CHROME_BTN_MAX) {
        HyprlandAPI::invokeHyprctlCommand(
            "dispatch",
            std::format(R"(hl.dsp.window.fullscreen({{ mode = "maximized", action = "toggle", window = "address:{}" }}))", addr));
    } else if (btn == CHROME_BTN_MIN) {
        HyprlandAPI::invokeHyprctlCommand(
            "dispatch",
            std::format(R"(hl.dsp.exec_cmd("omarchy-hyprland-window-minimize {}"))", addr));
    }
}

static bool hitWindowChrome(const CTablet::STipEvent& e, PHLWINDOW& outWin, eMouseBindMode& outMode, bool& outAllowMove, eChromeBtn& outBtn) {
    outBtn = CHROME_BTN_NONE;
    if (!e.tablet || !Desktop::viewState() || !g_layoutManager)
        return false;

    Pointer::mgr()->warpAbsolute(e.tip, e.tablet);
    const Vector2D mpos = g_pInputManager->getMouseCoordsInternal();

    // First check Chrome native CSD buttons (−, □, ×) even when maximized/tiled
    PHLWINDOW btnWin;
    eChromeBtn btn = hitChromeButton(mpos, btnWin);
    if (btn != CHROME_BTN_NONE) {
        outWin       = btnWin;
        outMode      = MBIND_MOVE;
        outAllowMove = false;
        outBtn       = btn;
        return true;
    }

    auto win = Desktop::viewState()->hitTest().windowAt(
        mpos,
        Desktop::View::RESERVED_EXTENTS | Desktop::View::INPUT_EXTENTS | Desktop::View::ALLOW_FLOATING);
    if (!win || !win->isFloating())
        return false;

    const CBox box = win->getWindowMainSurfaceBox();

    // Above client box => hyprbars titlebar (tap clicks bar buttons, drag moves window)
    if (mpos.y < box.y) {
        outWin       = win;
        outMode      = MBIND_MOVE;
        outAllowMove = true;
        return true;
    }

    // Outside left/right/bottom client box => floating resize border
    if (mpos.x < box.x || mpos.x > box.x + box.w || mpos.y > box.y + box.h) {
        outWin       = win;
        outMode      = MBIND_RESIZE;
        outAllowMove = true;
        return true;
    }

    // Inside top 42px native CSD tab strip of floating Chromium browsers
    if (isBrowserApp(win->metadata().appID()) && mpos.y < box.y + 42.0) {
        outWin       = win;
        outMode      = MBIND_MOVE;
        outAllowMove = true;
        return true;
    }

    return false;
}

static void endWinDrag() {
    if (g_layoutManager)
        g_layoutManager->endDragTarget();
    g_pStylus->dragWin.reset();
}

static void onTouchDownChrome(ITouch::SDownEvent e, Event::SCallbackInfo& info) {
    if (!e.device)
        return;
    Pointer::mgr()->warpAbsolute(e.pos, e.device);
    const Vector2D mpos = g_pInputManager->getMouseCoordsInternal();
    PHLWINDOW win;
    eChromeBtn btn = hitChromeButton(mpos, win);
    if (btn == CHROME_BTN_MIN || btn == CHROME_BTN_MAX) {
        info.cancelled            = true;
        g_pStylus->swallowTouchId = e.touchID;
        runChromeButton(win, btn);
    }
}

static void onTouchUpChrome(ITouch::SUpEvent e, Event::SCallbackInfo& info) {
    if (g_pStylus->swallowTouchId >= 0 && e.touchID == g_pStylus->swallowTouchId) {
        info.cancelled            = true;
        g_pStylus->swallowTouchId = -1;
    }
}

static void onMouseButtonChrome(IPointer::SButtonEvent e, Event::SCallbackInfo& info) {
    if (e.button != BTN_LEFT)
        return;
    if (e.state == WL_POINTER_BUTTON_STATE_RELEASED) {
        if (g_pStylus->swallowMouseUp) {
            info.cancelled            = true;
            g_pStylus->swallowMouseUp = false;
        }
        return;
    }
    const Vector2D mpos = g_pInputManager->getMouseCoordsInternal();
    PHLWINDOW win;
    eChromeBtn btn = hitChromeButton(mpos, win);
    if (btn == CHROME_BTN_MIN || btn == CHROME_BTN_MAX) {
        info.cancelled            = true;
        g_pStylus->swallowMouseUp = true;
        runChromeButton(win, btn);
    }
}

static void onTip(CTablet::STipEvent e, Event::SCallbackInfo& info) {
    if (g_pStylus->replaying || !g_pStylus->config.enabled->value() || !e.tablet || !e.tablet->m_enabled)
        return;

    if (e.in) {
        endTap();

        // a barrel button held as the tip lands: the button's click, at the tip
        for (const auto held : g_pStylus->held) {
            if (!held)
                continue;

            info.cancelled = true;
            g_pStylus->tip = TIP_CONSUMED;
            pointerTo(e, e.tip);
            return;
        }

        PHLWINDOW      chromeWin;
        eMouseBindMode chromeMode = MBIND_MOVE;
        bool           allowMove  = true;
        eChromeBtn     chromeBtn  = CHROME_BTN_NONE;
        if (hitWindowChrome(e, chromeWin, chromeMode, allowMove, chromeBtn)) {
            info.cancelled           = true;
            g_pStylus->tip           = TIP_WIN_PENDING;
            g_pStylus->down          = e;
            g_pStylus->pos           = e.tip;
            g_pStylus->dragWin       = chromeWin;
            g_pStylus->dragMode      = chromeMode;
            g_pStylus->dragAllowMove = allowMove;
            g_pStylus->pendingBtn    = chromeBtn;
            return;
        }

        // instant ink: the app hears the tip now, as Android does; only the pointer keeps
        // still while the pen stays inside the tap circle, so a tap on a button is a clean click
        if (!g_pStylus->config.holdClick->value()) {
            info.cancelled    = true;
            g_pStylus->tip    = TIP_ARMING;
            g_pStylus->down   = e;
            g_pStylus->pos    = e.tip;
            g_pStylus->downAt = Time::steadyNow();
            g_pStylus->peak   = g_pStylus->pressure;
            sendMotion(e, e.tip);
            g_pStylus->armTimer->updateTimeout(ARM_DELAY);
            return;
        }

        info.cancelled   = true;
        g_pStylus->tip   = TIP_PENDING;
        g_pStylus->down  = e;
        g_pStylus->pos   = e.tip;
        g_pStylus->peak  = g_pStylus->pressure;
        g_pStylus->downAt = Time::steadyNow();
        const auto HOLD  = g_pStylus->config.holdMs->value();
        if (HOLD > 0)
            g_pStylus->holdTimer->updateTimeout(std::chrono::milliseconds(HOLD));
        return;
    }

    endHold();
    g_pStylus->armTimer->updateTimeout(std::nullopt);
    const auto WAS    = g_pStylus->tip;
    g_pStylus->tip    = TIP_UP;
    g_pStylus->steady = false;

    if (WAS == TIP_WIN_DRAG) {
        info.cancelled = true;
        endWinDrag();
        hoverCursor();
        return;
    }

    if (WAS == TIP_WIN_PENDING) {
        info.cancelled = true;
        auto win = g_pStylus->dragWin.lock();
        eChromeBtn btn = g_pStylus->pendingBtn;
        g_pStylus->dragWin.reset();
        g_pStylus->pendingBtn = CHROME_BTN_NONE;
        if (btn != CHROME_BTN_NONE && win) {
            runChromeButton(win, btn);
        } else {
            g_pInputManager->onMouseWarp(IPointer::SMotionAbsoluteEvent{.timeMs = nowMs(), .absolute = g_pStylus->down.tip, .device = e.tablet, .mouse = true});
            g_pInputManager->onMouseButton(IPointer::SButtonEvent{.timeMs = nowMs(), .button = BTN_LEFT, .state = WL_POINTER_BUTTON_STATE_PRESSED, .mouse = true}, nullptr);
            g_pInputManager->onMouseButton(IPointer::SButtonEvent{.timeMs = nowMs(), .button = BTN_LEFT, .state = WL_POINTER_BUTTON_STATE_RELEASED, .mouse = true}, nullptr);
        }
        hoverCursor();
        return;
    }

    if (WAS == TIP_CONSUMED) {
        info.cancelled = true;
        hoverCursor();
        return;
    }

    // a lift before the press was out (under 2 ms) is told as a tap, like a held-back one
    if (WAS != TIP_PENDING && WAS != TIP_ARMING)
        return;

    // a tap: pressed and released on the spot, and on the last tap's spot when it is a second one
    info.cancelled    = true;
    auto       at     = g_pStylus->down.tip;
    const auto NOW    = Time::steadyNow();
    const bool SECOND = g_pStylus->hadTap && NOW - g_pStylus->lastTapAt < std::chrono::milliseconds(g_pStylus->config.doubleTapMs->value()) &&
        distanceMm(e.tablet, at, g_pStylus->lastTap) <= g_pStylus->config.doubleTapSlop->value();
    if (SECOND)
        at = g_pStylus->lastTap;

    g_pStylus->hadTap    = !SECOND;
    g_pStylus->lastTap   = at;
    g_pStylus->lastTapAt = NOW;

    // the tap is told as long as it really was (30 to 150 ms), at the hardest it pressed
    g_pStylus->tapLength = std::clamp(std::chrono::duration_cast<std::chrono::milliseconds>(NOW - g_pStylus->downAt), std::chrono::milliseconds(30),
                                      std::chrono::milliseconds(150));

    sendMotion(g_pStylus->down, at);
    g_pStylus->tapping = 1;
    g_pStylus->tapTimer->updateTimeout(TAP_SETTLE);
}

static void onAxis(CTablet::SAxisEvent e, Event::SCallbackInfo& info) {
    if (e.updatedAxes & CTablet::HID_TABLET_TOOL_AXIS_PRESSURE) {
        g_pStylus->pressure = e.pressure;
        if ((g_pStylus->tip == TIP_PENDING || g_pStylus->tip == TIP_ARMING) && !g_pStylus->replaying)
            g_pStylus->peak = std::max(g_pStylus->peak, e.pressure);
    }

    if (g_pStylus->replaying || !g_pStylus->config.enabled->value())
        return;

    // the press is about to go out where the tip landed: the pointer waits for it
    if (g_pStylus->tip == TIP_ARMING) {
        info.cancelled = true;
        return;
    }

    // the pointer holds still until a tap's release is out
    if (g_pStylus->tapping) {
        info.cancelled = true;
        return;
    }

    if (g_pStylus->tip == TIP_WIN_PENDING) {
        info.cancelled = true;
        if (e.updatedAxes & CTablet::HID_TABLET_TOOL_AXIS_X)
            g_pStylus->pos.x = e.axis.x;
        if (e.updatedAxes & CTablet::HID_TABLET_TOOL_AXIS_Y)
            g_pStylus->pos.y = e.axis.y;
        if (!g_pStylus->dragAllowMove || distanceMm(e.tablet, g_pStylus->pos, g_pStylus->down.tip) <= 1.5)
            return;
        auto win = g_pStylus->dragWin.lock();
        if (win && win->layoutTarget() && g_layoutManager) {
            Pointer::mgr()->warpAbsolute(g_pStylus->down.tip, e.tablet);
            g_layoutManager->bringTargetToTop(win->layoutTarget());
            g_layoutManager->beginDragTarget(win->layoutTarget(), g_pStylus->dragMode);
            Pointer::mgr()->warpAbsolute(g_pStylus->pos, e.tablet);
            g_layoutManager->moveMouse(g_pInputManager->getMouseCoordsInternal());
            g_pStylus->tip = TIP_WIN_DRAG;
        } else {
            g_pStylus->tip = TIP_CONSUMED;
        }
        return;
    }

    if (g_pStylus->tip == TIP_WIN_DRAG) {
        info.cancelled = true;
        if (e.updatedAxes & CTablet::HID_TABLET_TOOL_AXIS_X)
            g_pStylus->pos.x = e.axis.x;
        if (e.updatedAxes & CTablet::HID_TABLET_TOOL_AXIS_Y)
            g_pStylus->pos.y = e.axis.y;
        if (e.tablet && g_layoutManager) {
            Pointer::mgr()->warpAbsolute(g_pStylus->pos, e.tablet);
            g_layoutManager->moveMouse(g_pInputManager->getMouseCoordsInternal());
        }
        return;
    }

    // instant ink, pen still inside the tap circle: pressure and tilt go on, the position stays
    if (g_pStylus->tip == TIP_DOWN && g_pStylus->steady) {
        if (e.updatedAxes & CTablet::HID_TABLET_TOOL_AXIS_X)
            g_pStylus->pos.x = e.axis.x;
        if (e.updatedAxes & CTablet::HID_TABLET_TOOL_AXIS_Y)
            g_pStylus->pos.y = e.axis.y;

        if (distanceMm(e.tablet, g_pStylus->pos, g_pStylus->down.tip) > g_pStylus->config.tapSlop->value()) {
            g_pStylus->steady = false;
            return;
        }

        info.cancelled = true;
        auto rest      = e;
        rest.updatedAxes &= ~(CTablet::HID_TABLET_TOOL_AXIS_X | CTablet::HID_TABLET_TOOL_AXIS_Y);
        if (rest.updatedAxes) {
            // Chromium only turns a frame with motion into a pointer event: pressure alone would
            // never reach the page. A nudge of ~0.05 px, back and forth, carries it there.
            g_pStylus->nudge = !g_pStylus->nudge;
            rest.updatedAxes |= CTablet::HID_TABLET_TOOL_AXIS_X | CTablet::HID_TABLET_TOOL_AXIS_Y;
            rest.axis = g_pStylus->down.tip + Vector2D{g_pStylus->nudge ? 2e-5 : 0.0, 0.0};
            g_pStylus->replaying = true;
            g_pInputManager->onTabletAxis(rest);
            g_pStylus->replaying = false;
        }
        return;
    }

    if (g_pStylus->tip != TIP_PENDING)
        return;

    if (e.updatedAxes & CTablet::HID_TABLET_TOOL_AXIS_X)
        g_pStylus->pos.x = e.axis.x;
    if (e.updatedAxes & CTablet::HID_TABLET_TOOL_AXIS_Y)
        g_pStylus->pos.y = e.axis.y;

    if (distanceMm(e.tablet, g_pStylus->pos, g_pStylus->down.tip) <= g_pStylus->config.tapSlop->value()) {
        // still on the spot: the pointer stays there too
        info.cancelled = true;
        return;
    }

    // the pen left the spot: the tip goes down where it landed, and this motion follows
    endHold();
    g_pStylus->tip    = TIP_DOWN;
    g_pStylus->hadTap = false;
    sendTip(g_pStylus->down, g_pStylus->down.tip, true);
}

static void onButton(CTablet::SButtonEvent e, Event::SCallbackInfo& info) {
    if (!g_pStylus->config.enabled->value())
        return;

    const int IDX = e.button == BTN_STYLUS ? 0 : e.button == BTN_STYLUS2 ? 1 : -1;
    if (IDX < 0)
        return;

    const uint32_t BUTTON = e.down ? buttonFor(IDX == 0 ? g_pStylus->config.button1->value() : g_pStylus->config.button2->value()) : g_pStylus->held[IDX];
    if (!BUTTON)
        return;

    info.cancelled = true;

    if (!e.down) {
        g_pStylus->held[IDX] = 0;
        click(BUTTON, false, true);
        return;
    }

    // pressed with the tip resting on the glass: the tip's own press is dropped for the button's
    if (g_pStylus->tip == TIP_PENDING) {
        endHold();
        g_pStylus->tip = TIP_CONSUMED;
        pointerTo(g_pStylus->down, g_pStylus->down.tip);
    }

    g_pStylus->held[IDX] = BUTTON;
    click(BUTTON, true, false);
}

static void onProximity(CTablet::SProximityEvent e, Event::SCallbackInfo& info) {
    if (g_pStylus->replaying)
        return;

    // the pen back in range before a held-back proximity-out was sent: the client never saw it leave
    if (e.in && g_pStylus->outPending) {
        info.cancelled        = true;
        g_pStylus->outPending = false;
        g_pStylus->inRange    = true;
        return;
    }

    g_pStylus->inRange = e.in;

    // out of range while a tap is told: told at once, the press and release would share one
    // frame and the client would see the release alone, so the proximity-out waits for the tap
    if (!e.in && g_pStylus->tapping) {
        info.cancelled        = true;
        g_pStylus->outPending = true;
        g_pStylus->out        = e;
        g_pStylus->tip        = TIP_UP;
        if (g_pStylus->config.enabled->value())
            hoverCursor();
        return;
    }

    if (!e.in) {
        g_pStylus->steady = false;
        g_pStylus->armTimer->updateTimeout(std::nullopt);
        endTap();
        // out of range with the tip never told: nothing was pressed, nothing to release
        endHold();
        if (g_pStylus->tip == TIP_WIN_DRAG)
            endWinDrag();
        else
            g_pStylus->dragWin.reset();
        g_pStylus->pendingBtn = CHROME_BTN_NONE;
        g_pStylus->tip = TIP_UP;
        for (auto& held : g_pStylus->held) {
            if (held)
                click(held, false, true);
            held = 0;
        }
    }

    if (g_pStylus->config.enabled->value())
        hoverCursor();
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;

    const std::string HASH        = __hyprland_api_get_hash();
    const std::string CLIENT_HASH = __hyprland_api_get_client_hash();
    if (HASH != CLIENT_HASH) {
        HyprlandAPI::addNotification(PHANDLE, "[stylus] Built for another Hyprland version", CHyprColor{1.0, 0.2, 0.2, 1.0}, 5000);
        throw std::runtime_error("[stylus] Version mismatch");
    }

    auto state = makeUnique<SStylusState>();

    state->config.enabled       = makeShared<Config::Values::CBoolValue>("plugin:stylus:enabled", "Pen taps, holds, buttons and cursor", true);
    state->config.holdClick     = makeShared<Config::Values::CBoolValue>("plugin:stylus:hold_click", "Hold the tip back to tell a tap from a press and hold (a right click); off = instant ink", false);
    state->config.tapSlop       = makeShared<Config::Values::CFloatValue>("plugin:stylus:tap_slop", "How far the tip may wander and still be a tap, in mm", 0.7F);
    state->config.holdMs        = makeShared<Config::Values::CIntValue>("plugin:stylus:hold_ms", "How long the tip rests for a right click, 0 for never", 600);
    state->config.doubleTapSlop = makeShared<Config::Values::CFloatValue>("plugin:stylus:double_tap_slop", "How near a second tap lands on the first, in mm", 2.0F);
    state->config.doubleTapMs   = makeShared<Config::Values::CIntValue>("plugin:stylus:double_tap_ms", "How soon a second tap follows the first", 500);
    state->config.cursor        = makeShared<Config::Values::CStringValue>("plugin:stylus:cursor", "Cursor shape while a pen is in range, empty for the usual one", "crosshair");
    state->config.holdCursor    = makeShared<Config::Values::CStringValue>("plugin:stylus:hold_cursor", "Cursor shape once a hold has clicked", "context-menu");
    state->config.button1       = makeShared<Config::Values::CStringValue>("plugin:stylus:button1", "Lower barrel button: right, middle, left or passthrough", "right");
    state->config.button2       = makeShared<Config::Values::CStringValue>("plugin:stylus:button2", "Upper barrel button: right, middle, left or passthrough", "middle");

    const SP<Config::Values::IValue> VALUES[] = {
        state->config.enabled,    state->config.holdClick, state->config.tapSlop, state->config.holdMs,  state->config.doubleTapSlop, state->config.doubleTapMs,
        state->config.cursor,     state->config.holdCursor, state->config.button1, state->config.button2,
    };
    for (const auto& value : VALUES) {
        if (!HyprlandAPI::addConfigValueV2(PHANDLE, value))
            throw std::runtime_error("[stylus] Could not register a config value");
    }

    state->holdTimer = makeShared<CEventLoopTimer>(std::nullopt, [](SP<CEventLoopTimer> self, void* data) { onHold(); }, nullptr);
    g_pEventLoopManager->addTimer(state->holdTimer);
    state->armTimer = makeShared<CEventLoopTimer>(std::nullopt, [](SP<CEventLoopTimer> self, void* data) { armDown(); }, nullptr);
    g_pEventLoopManager->addTimer(state->armTimer);
    state->tapTimer = makeShared<CEventLoopTimer>(std::nullopt, [](SP<CEventLoopTimer> self, void* data) { stepTap(); }, nullptr);
    g_pEventLoopManager->addTimer(state->tapTimer);

    g_pStylus = std::move(state);

    g_pStylus->listeners.tip       = Event::bus()->m_events.input.tablet.tip.listen([](CTablet::STipEvent e, Event::SCallbackInfo& info) { onTip(e, info); });
    g_pStylus->listeners.axis      = Event::bus()->m_events.input.tablet.axis.listen([](CTablet::SAxisEvent e, Event::SCallbackInfo& info) { onAxis(e, info); });
    g_pStylus->listeners.button    = Event::bus()->m_events.input.tablet.button.listen([](CTablet::SButtonEvent e, Event::SCallbackInfo& info) { onButton(e, info); });
    g_pStylus->listeners.proximity = Event::bus()->m_events.input.tablet.proximity.listen([](CTablet::SProximityEvent e, Event::SCallbackInfo& info) { onProximity(e, info); });
    g_pStylus->listeners.touchDown = Event::bus()->m_events.input.touch.down.listen([](ITouch::SDownEvent e, Event::SCallbackInfo& info) { onTouchDownChrome(e, info); });
    g_pStylus->listeners.touchUp   = Event::bus()->m_events.input.touch.up.listen([](ITouch::SUpEvent e, Event::SCallbackInfo& info) { onTouchUpChrome(e, info); });
    g_pStylus->listeners.mouseBtn  = Event::bus()->m_events.input.mouse.button.listen([](IPointer::SButtonEvent e, Event::SCallbackInfo& info) { onMouseButtonChrome(e, info); });

    return {"stylus", "Pen taps, press and hold, barrel buttons and a pen cursor", "Arash Ahmadi", "0.1"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    if (!g_pStylus)
        return;

    endTap();
    for (const auto& timer : {g_pStylus->holdTimer, g_pStylus->tapTimer, g_pStylus->armTimer}) {
        if (!timer)
            continue;

        timer->cancel();
        g_pEventLoopManager->removeTimer(timer);
    }
    setCursor("");
    g_pStylus.reset();
}
