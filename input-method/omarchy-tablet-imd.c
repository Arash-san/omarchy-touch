// SPDX-License-Identifier: MIT
// Companion to Tablet.qml. Read commands from the shell's private stdin pipe.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/uinput.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <wayland-client.h>
#include "input-method-v2-client-protocol.h"

static volatile sig_atomic_t running = 1;
static int ufd = -1;
static void on_sig(int sig) { (void)sig; running = 0; }

static int uinput_init(void) {
    ufd = open("/dev/uinput", O_WRONLY | O_CLOEXEC);
    if (ufd < 0 || ioctl(ufd, UI_SET_EVBIT, EV_KEY) < 0) {
        perror("omarchy-tablet-imd: uinput");
        return -1;
    }
    for (int code = KEY_ESC; code < BTN_MISC; ++code) {
        if (ioctl(ufd, UI_SET_KEYBIT, code) < 0) {
            perror("omarchy-tablet-imd: key registration");
            return -1;
        }
    }
    struct uinput_setup usetup = {0};
    usetup.id.bustype = BUS_VIRTUAL;
    usetup.id.vendor  = 0x1d6b;
    usetup.id.product = 0x0733;
    usetup.id.version = 1;
    snprintf(usetup.name, UINPUT_MAX_NAME_SIZE, "Omarchy Tablet Virtual Keyboard");
    if (ioctl(ufd, UI_DEV_SETUP, &usetup) < 0 || ioctl(ufd, UI_DEV_CREATE) < 0) {
        fprintf(stderr, "omarchy-tablet-imd: UI_DEV_CREATE failed: %s\n", strerror(errno));
        close(ufd);
        ufd = -1;
        return -1;
    }
    return 0;
}

static void emit_ev(uint16_t type, uint16_t code, int32_t val) {
    if (ufd < 0) return;
    struct input_event ev;
    memset(&ev, 0, sizeof(ev));
    ev.type = type;
    ev.code = code;
    ev.value = val;
    ssize_t n;
    do { n = write(ufd, &ev, sizeof(ev)); } while (n < 0 && errno == EINTR);
    if (n != sizeof(ev)) running = 0;
}

static void emit_key(int code, int val) {
    emit_ev(EV_KEY, (uint16_t)code, val);
    emit_ev(EV_SYN, SYN_REPORT, 0);
}

static void handle_cmd(char *line) {
    char cmd[32];
    int a = 0, b = 0;
    char extra;
    int fields = sscanf(line, "%31s %4d %4d %c", cmd, &a, &b, &extra);
    if (!strcmp(cmd, "COMBO")) {
        if (fields != 3 || a < 0 || a > 15 || b < 1 || b >= BTN_MISC) return;
    } else if (fields != 2 || a < 1 || a >= BTN_MISC) return;

    if (strcmp(cmd, "TAP") == 0) {
        emit_key(a, 1);
        usleep(8000);
        emit_key(a, 0);
    } else if (strcmp(cmd, "SHIFT") == 0) {
        emit_key(KEY_LEFTSHIFT, 1);
        usleep(6000);
        emit_key(a, 1);
        usleep(8000);
        emit_key(a, 0);
        usleep(6000);
        emit_key(KEY_LEFTSHIFT, 0);
    } else if (strcmp(cmd, "COMBO") == 0) {
        /* a = modmask: 1=SHIFT, 2=CTRL, 4=ALT, 8=META; b = keycode */
        if (a & 1) emit_key(KEY_LEFTSHIFT, 1);
        if (a & 2) emit_key(KEY_LEFTCTRL, 1);
        if (a & 4) emit_key(KEY_LEFTALT, 1);
        if (a & 8) emit_key(KEY_LEFTMETA, 1);
        usleep(8000);
        emit_key(b, 1);
        usleep(10000);
        emit_key(b, 0);
        usleep(8000);
        if (a & 8) emit_key(KEY_LEFTMETA, 0);
        if (a & 4) emit_key(KEY_LEFTALT, 0);
        if (a & 2) emit_key(KEY_LEFTCTRL, 0);
        if (a & 1) emit_key(KEY_LEFTSHIFT, 0);
    } else if (strcmp(cmd, "DOWN") == 0) {
        emit_key(a, 1);
    } else if (strcmp(cmd, "UP") == 0) {
        emit_key(a, 0);
    }
}

/* ---- Wayland input-method-v2 listener ---- */
static struct wl_seat *seat = NULL;
static struct zwp_input_method_manager_v2 *im_mgr = NULL;
static struct zwp_input_method_v2 *im = NULL;
static bool pending_active = false;
static bool current_active = false;
static uint32_t pending_purpose = 0;

static void im_activate(void *d, struct zwp_input_method_v2 *m) {
    (void)d; (void)m;
    pending_active = true;
}
static void im_deactivate(void *d, struct zwp_input_method_v2 *m) {
    (void)d; (void)m;
    pending_active = false;
}
static void im_surrounding(void *d, struct zwp_input_method_v2 *m, const char *t, uint32_t c, uint32_t a) {
    (void)d; (void)m; (void)t; (void)c; (void)a;
}
static void im_cause(void *d, struct zwp_input_method_v2 *m, uint32_t cause) {
    (void)d; (void)m; (void)cause;
}
static void im_content_type(void *d, struct zwp_input_method_v2 *m, uint32_t hint, uint32_t purpose) {
    (void)d; (void)m; (void)hint;
    pending_purpose = purpose;
}
static void im_done(void *d, struct zwp_input_method_v2 *m) {
    (void)d; (void)m;
    if (pending_active != current_active) {
        current_active = pending_active;
        printf("IM_ACTIVE %d %u\n", current_active ? 1 : 0, pending_purpose);
        fflush(stdout);
    }
}
static void im_unavailable(void *d, struct zwp_input_method_v2 *m) {
    (void)d; (void)m;
    fprintf(stderr, "omarchy-tablet-imd: input_method unavailable (another IM active?)\n");
    printf("IM_UNAVAILABLE\n");
    fflush(stdout);
}

static const struct zwp_input_method_v2_listener im_listener = {
    .activate = im_activate,
    .deactivate = im_deactivate,
    .surrounding_text = im_surrounding,
    .text_change_cause = im_cause,
    .content_type = im_content_type,
    .done = im_done,
    .unavailable = im_unavailable,
};

static void reg_global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t ver) {
    (void)d; (void)ver;
    if (strcmp(iface, wl_seat_interface.name) == 0 && !seat) {
        seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
    } else if (strcmp(iface, zwp_input_method_manager_v2_interface.name) == 0 && !im_mgr) {
        im_mgr = wl_registry_bind(r, name, &zwp_input_method_manager_v2_interface, 1);
    }
}
static void reg_remove(void *d, struct wl_registry *r, uint32_t n) { (void)d; (void)r; (void)n; }
static const struct wl_registry_listener reg_listener = { reg_global, reg_remove };

int main(void) {
    signal(SIGINT, on_sig);
    signal(SIGTERM, on_sig);
    signal(SIGPIPE, SIG_IGN);

    if (uinput_init() < 0) return 1;

    struct wl_display *display = wl_display_connect(NULL);
    int wl_fd = -1;
    if (display) {
        struct wl_registry *reg = wl_display_get_registry(display);
        wl_registry_add_listener(reg, &reg_listener, NULL);
        wl_display_roundtrip(display);
        if (seat && im_mgr) {
            im = zwp_input_method_manager_v2_get_input_method(im_mgr, seat);
            zwp_input_method_v2_add_listener(im, &im_listener, NULL);
            wl_display_roundtrip(display);
            printf("READY 1\n");
        } else {
            printf("READY 0\n");
        }
        fflush(stdout);
        wl_fd = wl_display_get_fd(display);
    } else {
        printf("READY 0\n");
        fflush(stdout);
    }

    int flags = fcntl(STDIN_FILENO, F_GETFL, 0);
    fcntl(STDIN_FILENO, F_SETFL, flags | O_NONBLOCK);

    char buf[4096];
    size_t blen = 0;

    while (running) {
        if (display) {
            while (wl_display_prepare_read(display) != 0) {
                wl_display_dispatch_pending(display);
            }
            wl_display_flush(display);
        }

        struct pollfd fds[2] = {0};
        int nfds = 0;
        fds[nfds].fd = STDIN_FILENO;
        fds[nfds].events = POLLIN;
        nfds++;
        if (wl_fd >= 0) {
            fds[nfds].fd = wl_fd;
            fds[nfds].events = POLLIN;
            nfds++;
        }

        int ret = poll(fds, nfds, 250);
        if (display) {
            if (ret > 0 && nfds > 1 && (fds[1].revents & POLLIN)) {
                wl_display_read_events(display);
                wl_display_dispatch_pending(display);
            } else {
                wl_display_cancel_read(display);
            }
            if (nfds > 1 && (fds[1].revents & (POLLERR | POLLHUP))) {
                break;
            }
        }

        if (ret < 0 && errno != EINTR) break;
        if (ret > 0 && (fds[0].revents & POLLIN)) {
            ssize_t n = read(STDIN_FILENO, buf + blen, sizeof(buf) - blen - 1);
            if (n == 0) break; /* stdin closed -> parent exited */
            if (n > 0) {
                blen += (size_t)n;
                buf[blen] = '\0';
                char *start = buf, *nl;
                while ((nl = strchr(start, '\n')) != NULL) {
                    *nl = '\0';
                    handle_cmd(start);
                    start = nl + 1;
                }
                size_t rem = blen - (size_t)(start - buf);
                if (rem > 0 && start != buf) memmove(buf, start, rem);
                blen = rem;
                if (blen == sizeof(buf) - 1) break;
            }
        }
        if (ret > 0 && (fds[0].revents & POLLHUP)) break;
    }

    if (im) zwp_input_method_v2_destroy(im);
    if (display) wl_display_disconnect(display);
    if (ufd >= 0) {
        ioctl(ufd, UI_DEV_DESTROY);
        close(ufd);
    }
    return 0;
}
