// hooks.h: what the tests ask the system about a window, from outside the package. Declares and never defines (kama emits
// each extern header into one shared header).
#ifndef WINDOWTESTS_HOOKS_H
#define WINDOWTESTS_HOOKS_H

#include <stdint.h>

// The window in each question here is a `NativeWindow.window()`: an HWND on Windows (hooks.c), an X11 window on Linux
// (hooks_x11.c), an NSWindow on macOS (hooks_cocoa.m; WIN-12). On the web a question is not answered, and says -1.
//
// 1 when `hwnd` is still a window, 0 when it is not.
int32_t windowtests_is_window(void *hwnd);
// 1 when `hwnd` is shown, 0 when it is hidden.
int32_t windowtests_is_visible(void *hwnd);
// Whose windows the questions here are answered for: 1 Win32's, 2 X11's, 3 Cocoa's, 0 none's.
int32_t windowtests_system(void);
// 1 when `hwnd` is the foreground window, the one taking the keyboard, or, on macOS, when the program is the frontmost
// one, whose windows do; 0 when not.
int32_t windowtests_is_foreground(void *hwnd);
// GLFW's FOCUS_ON_SHOW on the GLFW window behind `hwnd`: 1 when showing it would take the focus, 0 when not; -1 when no
// GLFW window is behind it.
int32_t windowtests_focus_on_show(void *hwnd);
// 1 when `hwnd` tells an X11 window manager to leave the focus where it is as it is shown (_NET_WM_USER_TIME at 0), 0
// when it does not; -1 on Windows and macOS, where the window itself decides.
int32_t windowtests_asks_no_focus(void *hwnd);
// The tests as X11's window manager (1) or not (0), where none runs (Xvfb): 1 when they are, or were; 0 when the server
// has one already, a desktop's. -1 off X11. And what the last window shown had asked it for by the time it was: 1 for no
// focus, 0 for nothing, -1 when none was shown.
int32_t windowtests_manage(int32_t on);
int32_t windowtests_managed_asked(void);
// Whether the windows opened from now on are shown (`winseam_show_windows`).
void windowtests_shown_next(int32_t shown);
// Sends `hwnd` a key as the system would, a letter's virtual key `vk` with its scan code: WM_KEYDOWN, or WM_KEYUP when
// `up`; X11's KeyPress or KeyRelease, or Cocoa's key event, whose press also types its text. GLFW handles it before the call returns, whether or
// not the window has the focus. 1 when sent.
int32_t windowtests_send_key(void *hwnd, int32_t vk, int32_t up);
// Sends `hwnd` WM_SETFOCUS when `focused`, else WM_KILLFOCUS; X11's FocusIn or FocusOut; Cocoa's two
// calls of the window's delegate: GLFW runs its focus path, while
// the window neither takes nor gives up the real focus. 1 when sent.
int32_t windowtests_send_focus(void *hwnd, int32_t focused);
// Sets `hwnd`'s size to `width` × `height` without moving, raising or activating it: Win32's outer size, whose WM_SIZE
// GLFW's window procedure takes, and its framebuffer callback runs at the next pump; X11's inner one, whose
// ConfigureNotify is taken here, and Cocoa's. 1 when set.
int32_t windowtests_resize(void *hwnd, int32_t width, int32_t height);
// WIN-26: more of the system's messages, each sent so GLFW's callback runs before the send returns: a typed character,
// the mouse moved to `x`, `y` in the client area (entering it first), a wheel's notches (`delta` in WHEEL_DELTA units),
// and a close request. The mouse leaving is X11's and Cocoa's: Windows posts its own after the move.
int32_t windowtests_send_char(void *hwnd, int32_t codepoint);
int32_t windowtests_send_mouse_move(void *hwnd, int32_t x, int32_t y);
int32_t windowtests_send_mouse_leave(void *hwnd);
int32_t windowtests_send_wheel(void *hwnd, int32_t delta);
int32_t windowtests_send_close(void *hwnd);
// WIN-27: a code point that is no Unicode scalar value. WM_UNICHAR is what an input method may send, and GLFW 3.5.1 hands
// its value to the char callback unchecked, where WM_CHAR joins surrogates first; on X11 it hands on a key's text and a
// keysym's code point as unchecked (hooks_x11.c); on macOS it takes them from an input method's string. 1 when sent.
int32_t windowtests_send_unichar(void *hwnd, uint32_t codepoint);
// What an input method on macOS commits, one string: "a", half a pair, "b", the other half alone, a whole pair (U+1F600),
// "c", and half a pair at its end. 1 when sent; -1 elsewhere, where each character is an event of its own.
int32_t windowtests_send_mixed(void *hwnd);
// The seam's own end, read past `eventOf`: sends the code point, then takes every record from the window's ring in C,
// before the program reads one. The count of Text records, and the first one's value in `*first`.
int32_t windowtests_unichar_ring(void *hwnd, uint32_t codepoint, int32_t *first);
// `eventOf`'s own end, past the seam's: a Text record of `value` posted into the window's ring as it is.
int32_t windowtests_post_text(void *hwnd, int32_t value);
// Those two's common half, on the window's record: its ring emptied, and a Text record posted.
struct winseam_window;
int32_t windowtests_ring_texts(struct winseam_window *w, int32_t *first);
int32_t windowtests_ring_post_text(struct winseam_window *w, int32_t value);
// 1 while GLFW is up (hooks_internal.c).
int32_t windowtests_glfw_up(void);

// 1 when the C string at `p` is `s`.
int32_t windowtests_cstr_is(const void *p, const char *s);

// A pad that SDL's own joystick layer reads, with no device: an SDL virtual gamepad named `name`, standard layout, for
// the package's SDL backend to find (WIN-4, decision 8). It needs SDL started, which the package does as its first
// system window opens. Its id, or 0 when SDL refused or is not here (on macOS, until WIN-12). Buttons and axes in
// SDL's own numbering (SDL_GamepadButton, SDL_GamepadAxis); an axis -32768 to 32767, a trigger 0 to 32767. It has two
// rumble motors, and a motor in each trigger when `trigger_motors` is 1.
uint32_t windowtests_virtual_pad(const char *name, int32_t trigger_motors);
int32_t windowtests_virtual_button(uint32_t id, int32_t button, int32_t down);
int32_t windowtests_virtual_axis(uint32_t id, int32_t axis, int32_t value);
void windowtests_virtual_detach(uint32_t id);
// The process's SIGINT handler as it stands, left in place: what a library that took the program's Ctrl+C would change.
void *windowtests_sigint_handler(void);
// 1 while SDL's gamepad subsystem is up, 0 when it is not; -1 on macOS and the web.
int32_t windowtests_sdl_running(void);
// How many rumble requests SDL handed the virtual pad `id`, and the last ones' motors as SDL handed them (0 to 65535);
// -1 when there is no such pad, or off Windows.
int32_t windowtests_virtual_rumbled(uint32_t id, int32_t *low, int32_t *high, int32_t *left, int32_t *right);
// A virtual pad SDL has no mapping for: a joystick of `buttons` buttons, `axes` axes and `hats` hats. Its id, or 0.
uint32_t windowtests_virtual_joystick(const char *name, int32_t buttons, int32_t axes, int32_t hats);
// A virtual pad's hat at `value` (SDL's bits: 1 up, 2 right, 4 down, 8 left).
int32_t windowtests_virtual_hat(uint32_t id, int32_t hat, int32_t value);
// A virtual pad's GUID as SDL writes it, 32 hex digits, into `into` (capacity at least 33); its length, or 0.
int32_t windowtests_virtual_guid(uint32_t id, char *into, int32_t capacity);
// 1 when SDL has a mapping for the pad with GUID `guid`, 0 when not; -1 on macOS and the web.
int32_t windowtests_mapping_known(const char *guid);

// On the web, the tests' own JS library (tests/js/windowtests.js): DOM events dispatched at the element a selector names,
// answering 1 when the event's default was left to the page and 0 when a listener prevented it, and what the window
// did to the element. Not defined natively.
int32_t windowtests_in_browser(void);
int32_t windowtests_key(const char *sel, const char *type, const char *code, const char *key, int32_t mods,
                        int32_t repeat);
// WIN-27: a key whose `key` is UTF-16 code units (`lo` 0 for one), which may be a lone surrogate; what the page's `typed`
// reads from such a keydown; and a Text record of `value` put into the window's queue past `typed`.
int32_t windowtests_key_units(const char *sel, const char *type, const char *code, int32_t hi, int32_t lo);
int32_t windowtests_typed(int32_t hi, int32_t lo);
int32_t windowtests_put_text(const char *sel, int32_t value);
int32_t windowtests_pointer(const char *sel, const char *type, int32_t id, int32_t kind, double x, double y,
                            int32_t button, int32_t buttons, float pressure, float tilt_x, float tilt_y, float twist,
                            float width, float height, int32_t primary);
int32_t windowtests_wheel(const char *sel, double dx, double dy, int32_t mode);
int32_t windowtests_context_menu(const char *sel);
void windowtests_focus(const char *sel);
int32_t windowtests_active(const char *sel);
int32_t windowtests_style_is(const char *sel, const char *prop, const char *value);
int32_t windowtests_attr_is(const char *sel, const char *name, const char *value);
void windowtests_set_style(const char *sel, const char *prop, const char *value);
void windowtests_backing(const char *sel, int32_t *width, int32_t *height);
void windowtests_client_at(const char *sel, double x, double y, double *cx, double *cy);
double windowtests_scrolled(void);
double windowtests_scrollable(void);
void windowtests_scroll_top(void);
void windowtests_exit_lock(void);
double windowtests_device_scale(void);
int32_t windowtests_locked(const char *sel);
int32_t windowtests_report_sizes(const char *sel, double width, double height, int32_t fw, int32_t fh, double scale);
// The tests' own pad at browser index `slot` (WIN-4): connected or gone, standard-mapped or not, its id, `nbuttons`
// button values and `naxes` axes, and `effects` (1 dual-rumble, 2 trigger-rumble) its actuator plays; and what it was
// asked to play.
void windowtests_web_pad(int32_t slot, int32_t connected, int32_t standard, const char *id, const float *buttons,
                         int32_t nbuttons, const float *axes, int32_t naxes, int32_t effects);
int32_t windowtests_web_rumbled(int32_t slot, float *motors, int32_t *milliseconds);
// WIN-26: the tests' pad at `slot` last updated at `ms`, on performance.now()'s timeline: its `Gamepad.timestamp`.
void windowtests_web_pad_at(int32_t slot, double ms);

#endif
