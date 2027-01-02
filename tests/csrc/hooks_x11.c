// hooks_x11.c: hooks.h's window questions on Linux, on X11 (WIN-12). Each event is one the X server would send, sent to
// the window on GLFW's own connection and polled before the call returns, so GLFW's callback has run by then, as a Win32
// message's has in hooks.c. Linked against Xlib itself: GLFW's own names for Xlib's functions are gone once the last
// window is, which is when `windowtests_is_window` is asked last. What only GLFW knows is hooks_internal.c's.
#include "hooks.h"

#include <poll.h>
#include <pthread.h>
#include <stdatomic.h>
#include <string.h>
#include <time.h>

#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>

#include "glfwkeys.h"
#define GLFW_EXPOSE_NATIVE_X11
#include <GLFW/glfw3native.h>
#include "winseam.h"

GLFWwindow *windowtests_glfw_window(unsigned long xid);                     // hooks_internal.c
void windowtests_glfw_char(GLFWwindow *window, uint32_t codepoint);

// The tests' own connection, for what is asked when GLFW's is closed. GLFW's requests are taken by the server first.
static Display *asking(void) {
    static Display *own = NULL;
    if (own == NULL) own = XOpenDisplay(NULL);
    Display *glfw = windowtests_glfw_up() ? glfwGetX11Display() : NULL;
    if (glfw != NULL) XSync(glfw, False);
    return own;
}

static int g_refused;
static int refused(Display *d, XErrorEvent *e) { (void)d; (void)e; g_refused = 1; return 0; }

// The window's attributes: 1, or 0 when the server has no such window.
static int attributes(void *xid, XWindowAttributes *into) {
    Display *d = asking();
    if (d == NULL || xid == NULL) return 0;
    g_refused = 0;
    int (*was)(Display *, XErrorEvent *) = XSetErrorHandler(refused);
    int got = XGetWindowAttributes(d, (Window)(uintptr_t)xid, into);
    XSync(d, False);
    XSetErrorHandler(was);
    return got && !g_refused;
}

// A property of 32-bit values on `w`: its first value into `*value`, 1 when it is there.
static int property(Display *d, Window w, const char *name, unsigned long *value) {
    Atom atom = XInternAtom(d, name, True);
    if (atom == None) return 0;
    Atom type = None;
    int format = 0;
    unsigned long count = 0, after = 0;
    unsigned char *data = NULL;
    int ok = XGetWindowProperty(d, w, atom, 0, 1, False, AnyPropertyType, &type, &format, &count, &after, &data) == Success
             && type != None && format == 32 && count > 0;
    if (ok) *value = *(unsigned long *)data;
    if (data != NULL) XFree(data);
    return ok;
}

int32_t windowtests_system(void) { return 2; }

int32_t windowtests_is_window(void *xid) {
    XWindowAttributes a;
    return attributes(xid, &a) ? 1 : 0;
}

int32_t windowtests_is_visible(void *xid) {
    XWindowAttributes a;
    return attributes(xid, &a) && a.map_state != IsUnmapped ? 1 : 0;
}

// A window manager focuses a window after it is shown, so it is given a moment; with none (Xvfb) the server's word is
// taken at once.
int32_t windowtests_is_foreground(void *xid) {
    Display *d = asking();
    if (d == NULL) return 0;
    unsigned long active = 0;
    if (property(d, DefaultRootWindow(d), "_NET_SUPPORTING_WM_CHECK", &active)) {
        struct timespec moment = { 0, 300000000 };
        nanosleep(&moment, NULL);
        if (property(d, DefaultRootWindow(d), "_NET_ACTIVE_WINDOW", &active)) return active == (uintptr_t)xid ? 1 : 0;
    }
    Window focused = None;
    int revert = 0;
    XGetInputFocus(d, &focused, &revert);
    return focused == (Window)(uintptr_t)xid ? 1 : 0;
}

int32_t windowtests_focus_on_show(void *xid) {
    GLFWwindow *g = windowtests_glfw_window((unsigned long)(uintptr_t)xid);
    return g == NULL ? -1 : glfwGetWindowAttrib(g, GLFW_FOCUS_ON_SHOW) ? 1 : 0;
}

int32_t windowtests_asks_no_focus(void *xid) {
    Display *d = asking();
    unsigned long since = 1;
    return d != NULL && property(d, (Window)(uintptr_t)xid, "_NET_WM_USER_TIME", &since) && since == 0 ? 1 : 0;
}

// A window manager of the tests' own, on a thread and a connection of its own: the server asks it to show each window
// (MapRequest), so it reads what the window says at that moment, and only then shows it. GLFW waits for the window to be
// seen, so nothing it does after asking can come first.
static struct {
    pthread_t thread;
    Display *display;
    atomic_int running;
    atomic_int asked;   // what the last window shown had asked by then: 1 for no focus, 0 for nothing; -1 for none shown
} g_manager;

static void *manage(void *unused) {
    (void)unused;
    Display *d = g_manager.display;
    while (atomic_load(&g_manager.running)) {
        while (XPending(d)) {
            XEvent e;
            XNextEvent(d, &e);
            if (e.type == MapRequest) {
                unsigned long since = 1;
                atomic_store(&g_manager.asked, property(d, e.xmaprequest.window, "_NET_WM_USER_TIME", &since) && since == 0);
                XMapWindow(d, e.xmaprequest.window);
            } else if (e.type == ConfigureRequest) {
                XWindowChanges c = { e.xconfigurerequest.x, e.xconfigurerequest.y, e.xconfigurerequest.width,
                                     e.xconfigurerequest.height, e.xconfigurerequest.border_width,
                                     e.xconfigurerequest.above, e.xconfigurerequest.detail };
                XConfigureWindow(d, e.xconfigurerequest.window, (unsigned)e.xconfigurerequest.value_mask, &c);
            }
        }
        XFlush(d);
        struct pollfd waiting = { ConnectionNumber(d), POLLIN, 0 };
        poll(&waiting, 1, 10);
    }
    return NULL;
}

int32_t windowtests_manage(int32_t on) {
    if (!on) {
        if (!atomic_exchange(&g_manager.running, 0)) return 0;
        pthread_join(g_manager.thread, NULL);
        XCloseDisplay(g_manager.display);
        return 1;
    }
    Display *d = XOpenDisplay(NULL);
    if (d == NULL) return 0;
    g_refused = 0;   // the server takes one window manager, and refuses a second
    int (*was)(Display *, XErrorEvent *) = XSetErrorHandler(refused);
    XSelectInput(d, DefaultRootWindow(d), SubstructureRedirectMask | SubstructureNotifyMask);
    XSync(d, False);
    XSetErrorHandler(was);
    if (g_refused) { XCloseDisplay(d); return 0; }
    g_manager.display = d;
    atomic_store(&g_manager.asked, -1);
    atomic_store(&g_manager.running, 1);
    if (pthread_create(&g_manager.thread, NULL, manage, NULL) == 0) return 1;
    atomic_store(&g_manager.running, 0);
    XCloseDisplay(d);
    return 0;
}

// Given two seconds, for a machine too busy to have run the thread yet.
int32_t windowtests_managed_asked(void) {
    struct timespec moment = { 0, 10000000 };
    for (int tries = 0; tries < 200 && atomic_load(&g_manager.asked) < 0; tries++) nanosleep(&moment, NULL);
    return atomic_load(&g_manager.asked);
}

// Sent to the client that made the window, GLFW's, whether or not it asked for the event; then GLFW takes it.
static int32_t send(void *xid, XEvent *e) {
    Display *d = glfwGetX11Display();
    if (d == NULL) return -1;
    e->xany.display = d;
    e->xany.window = (Window)(uintptr_t)xid;
    XSendEvent(d, e->xany.window, False, NoEventMask, e);
    XSync(d, False);
    glfwPollEvents();
    return 1;
}

// The server's clock as the sent events tell it: each event 100 ms after the last, so GLFW takes none for a key's repeat.
static Time later(void) {
    static Time now = 1000;
    now += 100;
    return now;
}

// Windows numbers a letter's virtual key by its ASCII code, as GLFW numbers its token.
int32_t windowtests_send_key(void *xid, int32_t vk, int32_t up) {
    XEvent e;
    memset(&e, 0, sizeof e);
    e.type = up ? KeyRelease : KeyPress;
    e.xkey.root = DefaultRootWindow(glfwGetX11Display());
    e.xkey.time = later();
    e.xkey.keycode = (unsigned)glfwGetKeyScancode(vk);
    e.xkey.same_screen = True;
    return send(xid, &e);
}

int32_t windowtests_send_focus(void *xid, int32_t focused) {
    XEvent e;
    memset(&e, 0, sizeof e);
    e.type = focused ? FocusIn : FocusOut;
    e.xfocus.mode = NotifyNormal;
    e.xfocus.detail = NotifyNonlinear;
    return send(xid, &e);
}

// The server's own resize, polled until the window has the size asked. With no window manager the server has told of it by
// the sync. One that is running may change it again as it takes a new window over (GNOME's did, in a third of the runs
// under load), so there the size must also have stayed for a fifth of a second. One that never agrees is given three.
int32_t windowtests_resize(void *xid, int32_t width, int32_t height) {
    GLFWwindow *g = windowtests_glfw_window((unsigned long)(uintptr_t)xid);
    if (g == NULL) return -1;
    Display *d = glfwGetX11Display();
    unsigned long manager = 0;
    const double stays = property(d, DefaultRootWindow(d), "_NET_SUPPORTING_WM_CHECK", &manager) ? 0.2 : 0.0;
    XResizeWindow(d, (Window)(uintptr_t)xid, (unsigned)width, (unsigned)height);
    XSync(d, False);
    const double from = glfwGetTime();
    double since = -1.0;   // when the window was first seen with the size asked, and has had it from then on
    for (double now = from; now - from < 3.0; now = glfwGetTime()) {
        int w = 0, h = 0;
        glfwPollEvents();
        glfwGetWindowSize(g, &w, &h);
        if (w != width || h != height) since = -1.0;
        else if (since < 0.0) since = now;
        if (since >= 0.0 && now - since >= stays) break;
        glfwWaitEventsTimeout(0.05);
    }
    return 1;
}

int32_t windowtests_send_mouse_move(void *xid, int32_t x, int32_t y) {
    XEvent e;
    memset(&e, 0, sizeof e);
    e.type = EnterNotify;
    e.xcrossing.time = later();
    e.xcrossing.x = x;
    e.xcrossing.y = y;
    e.xcrossing.mode = NotifyNormal;
    e.xcrossing.same_screen = True;
    if (send(xid, &e) < 0) return -1;
    memset(&e, 0, sizeof e);
    e.type = MotionNotify;
    e.xmotion.time = later();
    e.xmotion.x = x;
    e.xmotion.y = y;
    e.xmotion.same_screen = True;
    return send(xid, &e);
}

int32_t windowtests_send_mouse_leave(void *xid) {
    XEvent e;
    memset(&e, 0, sizeof e);
    e.type = LeaveNotify;
    e.xcrossing.time = later();
    e.xcrossing.mode = NotifyNormal;
    e.xcrossing.same_screen = True;
    return send(xid, &e);
}

// X11 has no wheel event: a notch up is button 4, one down button 5.
int32_t windowtests_send_wheel(void *xid, int32_t delta) {
    for (int32_t left = delta < 0 ? -delta : delta; left >= 120; left -= 120) {
        XEvent e;
        memset(&e, 0, sizeof e);
        e.type = ButtonPress;
        e.xbutton.time = later();
        e.xbutton.button = delta > 0 ? Button4 : Button5;
        e.xbutton.same_screen = True;
        if (send(xid, &e) < 0) return -1;
    }
    return 1;
}

int32_t windowtests_send_close(void *xid) {
    Display *d = glfwGetX11Display();
    XEvent e;
    memset(&e, 0, sizeof e);
    e.type = ClientMessage;
    e.xclient.message_type = XInternAtom(d, "WM_PROTOCOLS", False);
    e.xclient.format = 32;
    e.xclient.data.l[0] = (long)XInternAtom(d, "WM_DELETE_WINDOW", False);
    e.xclient.data.l[1] = (long)later();
    return send(xid, &e);
}

// A character with no key, as an input method commits one. GLFW decodes a key's text, or its keysym, and hands the code
// point to `_glfwInputChar` unchecked, so a value is handed to that function itself: a keysym that means a surrogate
// would first have to be mapped to a key, on every program of the server's.
int32_t windowtests_send_unichar(void *xid, uint32_t codepoint) {
    GLFWwindow *g = windowtests_glfw_window((unsigned long)(uintptr_t)xid);
    if (g == NULL) return -1;
    windowtests_glfw_char(g, codepoint);
    return 1;
}

int32_t windowtests_send_mixed(void *xid) { (void)xid; return -1; }

int32_t windowtests_send_char(void *xid, int32_t codepoint) { return windowtests_send_unichar(xid, (uint32_t)codepoint); }

// WIN-27. A window's record is GLFW's user pointer (winseam.c's `of`).
static winseam_window *seam_of(void *xid) {
    GLFWwindow *g = windowtests_glfw_window((unsigned long)(uintptr_t)xid);
    return g == NULL ? NULL : (winseam_window *)glfwGetWindowUserPointer(g);
}

int32_t windowtests_unichar_ring(void *xid, uint32_t codepoint, int32_t *first) {
    winseam_window *w = seam_of(xid);
    *first = 0;
    if (w == NULL) return -1;
    windowtests_send_unichar(xid, codepoint);
    return windowtests_ring_texts(w, first);
}

int32_t windowtests_post_text(void *xid, int32_t value) {
    winseam_window *w = seam_of(xid);
    return w == NULL ? -1 : windowtests_ring_post_text(w, value);
}
