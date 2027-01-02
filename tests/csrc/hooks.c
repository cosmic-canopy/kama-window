// hooks.c: hooks.h's bodies. Win32 answers the window's questions here on Windows, X11 in hooks_x11.c on Linux and
// Cocoa in hooks_cocoa.m on macOS; on the web every one answers -1.
#include "hooks.h"

#include <signal.h>

#include <string.h>

#ifndef __EMSCRIPTEN__
#include "winseam.h"
#include "kama_time.h"

void windowtests_shown_next(int32_t shown) { winseam_show_windows(shown); }

int32_t windowtests_ring_texts(winseam_window *w, int32_t *first) {
    winseam_event e;
    int32_t texts = 0;
    while (winseam_next(w, &e)) {
        if (e.kind != WINSEAM_TEXT) continue;
        if (texts == 0) *first = e.a;
        texts += 1;
    }
    return texts;
}

int32_t windowtests_ring_post_text(winseam_window *w, int32_t value) {
    winseam_event e;
    memset(&e, 0, sizeof e);
    e.kind = WINSEAM_TEXT;
    e.a = value;
    e.at = kama_now_mono_ns();
    winseam_post(w, &e);
    return 1;
}
#endif

#if defined(_WIN32)
#include <windows.h>
#include "glfwkeys.h"

int32_t windowtests_is_window(void *hwnd) { return IsWindow((HWND)hwnd) ? 1 : 0; }
int32_t windowtests_is_visible(void *hwnd) { return IsWindowVisible((HWND)hwnd) ? 1 : 0; }
int32_t windowtests_system(void) { return 1; }
int32_t windowtests_is_foreground(void *hwnd) { return GetForegroundWindow() == (HWND)hwnd ? 1 : 0; }
int32_t windowtests_focus_on_show(void *hwnd) {
    GLFWwindow *g = (GLFWwindow *)GetPropW((HWND)hwnd, L"GLFW");
    if (g == NULL) return -1;
    return glfwGetWindowAttrib(g, GLFW_FOCUS_ON_SHOW) ? 1 : 0;
}
int32_t windowtests_asks_no_focus(void *hwnd) { (void)hwnd; return -1; }
int32_t windowtests_manage(int32_t on) { (void)on; return -1; }
int32_t windowtests_managed_asked(void) { return -1; }
int32_t windowtests_send_key(void *hwnd, int32_t vk, int32_t up) {
    UINT scancode = MapVirtualKeyW((UINT)vk, MAPVK_VK_TO_VSC);
    LPARAM l = 1 | ((LPARAM)(scancode & 0xff) << 16);   // a repeat count of 1, and the scan code
    if (up) l |= ((LPARAM)1 << 30) | ((LPARAM)1 << 31);   // was down, and is going up
    SendMessageW((HWND)hwnd, up ? WM_KEYUP : WM_KEYDOWN, (WPARAM)vk, l);
    return 1;
}
int32_t windowtests_send_focus(void *hwnd, int32_t focused) {
    SendMessageW((HWND)hwnd, focused ? WM_SETFOCUS : WM_KILLFOCUS, 0, 0);
    return 1;
}
int32_t windowtests_resize(void *hwnd, int32_t width, int32_t height) {
    SetWindowPos((HWND)hwnd, NULL, 0, 0, width, height, SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOOWNERZORDER);
    return 1;
}
int32_t windowtests_send_char(void *hwnd, int32_t codepoint) {
    SendMessageW((HWND)hwnd, WM_CHAR, (WPARAM)codepoint, 1);
    return 1;
}
int32_t windowtests_send_mouse_move(void *hwnd, int32_t x, int32_t y) {
    SendMessageW((HWND)hwnd, WM_MOUSEMOVE, 0, MAKELPARAM(x, y));
    return 1;
}
int32_t windowtests_send_mouse_leave(void *hwnd) { (void)hwnd; return -1; }   // Windows posts its own
int32_t windowtests_send_wheel(void *hwnd, int32_t delta) {
    SendMessageW((HWND)hwnd, WM_MOUSEWHEEL, MAKEWPARAM(0, (WORD)(SHORT)delta), 0);
    return 1;
}
int32_t windowtests_send_close(void *hwnd) {
    SendMessageW((HWND)hwnd, WM_CLOSE, 0, 0);
    return 1;
}

// WIN-27. A window's record is GLFW's user pointer (winseam.c's `of`), and its GLFW window the HWND's "GLFW" property.
static winseam_window *seam_of(void *hwnd) {
    GLFWwindow *g = (GLFWwindow *)GetPropW((HWND)hwnd, L"GLFW");
    return g == NULL ? NULL : (winseam_window *)glfwGetWindowUserPointer(g);
}
int32_t windowtests_send_unichar(void *hwnd, uint32_t codepoint) {
    SendMessageW((HWND)hwnd, WM_UNICHAR, (WPARAM)codepoint, 0);
    return 1;
}
int32_t windowtests_send_mixed(void *hwnd) { (void)hwnd; return -1; }
int32_t windowtests_unichar_ring(void *hwnd, uint32_t codepoint, int32_t *first) {
    winseam_window *w = seam_of(hwnd);
    *first = 0;
    if (w == NULL) return -1;
    SendMessageW((HWND)hwnd, WM_UNICHAR, (WPARAM)codepoint, 0);
    return windowtests_ring_texts(w, first);
}
int32_t windowtests_post_text(void *hwnd, int32_t value) {
    winseam_window *w = seam_of(hwnd);
    return w == NULL ? -1 : windowtests_ring_post_text(w, value);
}

#elif defined(__EMSCRIPTEN__)
int32_t windowtests_is_window(void *hwnd) { (void)hwnd; return -1; }
int32_t windowtests_is_visible(void *hwnd) { (void)hwnd; return -1; }
int32_t windowtests_system(void) { return 0; }
int32_t windowtests_is_foreground(void *hwnd) { (void)hwnd; return -1; }
int32_t windowtests_focus_on_show(void *hwnd) { (void)hwnd; return -1; }
int32_t windowtests_asks_no_focus(void *hwnd) { (void)hwnd; return -1; }
int32_t windowtests_manage(int32_t on) { (void)on; return -1; }
int32_t windowtests_managed_asked(void) { return -1; }
void windowtests_shown_next(int32_t shown) { (void)shown; }
int32_t windowtests_send_key(void *hwnd, int32_t vk, int32_t up) { (void)hwnd; (void)vk; (void)up; return -1; }
int32_t windowtests_send_focus(void *hwnd, int32_t focused) { (void)hwnd; (void)focused; return -1; }
int32_t windowtests_resize(void *hwnd, int32_t width, int32_t height) { (void)hwnd; (void)width; (void)height; return -1; }
int32_t windowtests_send_char(void *hwnd, int32_t codepoint) { (void)hwnd; (void)codepoint; return -1; }
int32_t windowtests_send_mouse_move(void *hwnd, int32_t x, int32_t y) { (void)hwnd; (void)x; (void)y; return -1; }
int32_t windowtests_send_mouse_leave(void *hwnd) { (void)hwnd; return -1; }
int32_t windowtests_send_wheel(void *hwnd, int32_t delta) { (void)hwnd; (void)delta; return -1; }
int32_t windowtests_send_close(void *hwnd) { (void)hwnd; return -1; }
int32_t windowtests_send_unichar(void *hwnd, uint32_t codepoint) { (void)hwnd; (void)codepoint; return -1; }
int32_t windowtests_send_mixed(void *hwnd) { (void)hwnd; return -1; }
int32_t windowtests_unichar_ring(void *hwnd, uint32_t codepoint, int32_t *first) {
    (void)hwnd; (void)codepoint; *first = 0; return -1;
}
int32_t windowtests_post_text(void *hwnd, int32_t value) { (void)hwnd; (void)value; return -1; }
#endif

#if defined(_WIN32) || defined(__linux__)
// SDL's virtual pads, each held open here so its state can be set.
#include <SDL3/SDL.h>
#define VIRTUAL_PADS 8
static struct {
    SDL_JoystickID id;
    SDL_Joystick *joystick;
    int32_t rumbles;                     // how many rumble requests SDL handed the pad, dual and trigger
    int32_t low, high, left, right;      // the last ones' motors, as SDL handed them, 0 to 65535
} g_virtual[VIRTUAL_PADS];

static bool SDLCALL virtual_rumble(void *userdata, Uint16 low, Uint16 high) {
    int i = (int)(intptr_t)userdata;
    g_virtual[i].rumbles += 1; g_virtual[i].low = low; g_virtual[i].high = high;
    return true;
}

static bool SDLCALL virtual_rumble_triggers(void *userdata, Uint16 left, Uint16 right) {
    int i = (int)(intptr_t)userdata;
    g_virtual[i].rumbles += 1; g_virtual[i].left = left; g_virtual[i].right = right;
    return true;
}
static Uint16 g_virtual_product = 0x7000;   // each pad its own product, so SDL keeps each one's name: it keys a pad's mapping, name and all, by vendor and product

static SDL_Joystick *virtual_of(uint32_t id) {
    for (int i = 0; i < VIRTUAL_PADS; i++) if (g_virtual[i].joystick != NULL && g_virtual[i].id == id) return g_virtual[i].joystick;
    return NULL;
}

uint32_t windowtests_virtual_pad(const char *name, int32_t trigger_motors) {
    if (!SDL_WasInit(SDL_INIT_GAMEPAD)) return 0;
    for (int i = 0; i < VIRTUAL_PADS; i++) {
        if (g_virtual[i].joystick != NULL) continue;
        SDL_VirtualJoystickDesc desc;
        SDL_INIT_INTERFACE(&desc);
        desc.type = SDL_JOYSTICK_TYPE_GAMEPAD;
        desc.naxes = SDL_GAMEPAD_AXIS_COUNT;
        desc.nbuttons = SDL_GAMEPAD_BUTTON_COUNT;
        desc.name = name;
        desc.vendor_id = 0x1209;
        desc.product_id = g_virtual_product++;
        desc.Rumble = virtual_rumble;
        desc.RumbleTriggers = trigger_motors ? virtual_rumble_triggers : NULL;
        desc.userdata = (void *)(intptr_t)i;
        g_virtual[i].rumbles = 0;
        g_virtual[i].low = g_virtual[i].high = g_virtual[i].left = g_virtual[i].right = 0;
        SDL_JoystickID id = SDL_AttachVirtualJoystick(&desc);
        if (id == 0) return 0;
        g_virtual[i].joystick = SDL_OpenJoystick(id);
        if (g_virtual[i].joystick == NULL) { SDL_DetachVirtualJoystick(id); return 0; }
        g_virtual[i].id = id;
        return (uint32_t)id;
    }
    return 0;
}

uint32_t windowtests_virtual_joystick(const char *name, int32_t buttons, int32_t axes, int32_t hats) {
    if (!SDL_WasInit(SDL_INIT_GAMEPAD)) return 0;
    for (int i = 0; i < VIRTUAL_PADS; i++) {
        if (g_virtual[i].joystick != NULL) continue;
        SDL_VirtualJoystickDesc desc;
        SDL_INIT_INTERFACE(&desc);
        desc.type = SDL_JOYSTICK_TYPE_UNKNOWN;
        desc.nbuttons = (Uint16)buttons;
        desc.naxes = (Uint16)axes;
        desc.nhats = (Uint16)hats;
        desc.name = name;
        desc.vendor_id = 0x1209;
        desc.product_id = g_virtual_product++;
        SDL_JoystickID id = SDL_AttachVirtualJoystick(&desc);
        if (id == 0) return 0;
        g_virtual[i].joystick = SDL_OpenJoystick(id);
        if (g_virtual[i].joystick == NULL) { SDL_DetachVirtualJoystick(id); return 0; }
        g_virtual[i].id = id;
        g_virtual[i].rumbles = 0;
        return (uint32_t)id;
    }
    return 0;
}

int32_t windowtests_virtual_hat(uint32_t id, int32_t hat, int32_t value) {
    SDL_Joystick *j = virtual_of(id);
    return j != NULL && SDL_SetJoystickVirtualHat(j, hat, (Uint8)value) ? 1 : 0;
}

int32_t windowtests_virtual_guid(uint32_t id, char *into, int32_t capacity) {
    if (capacity < 33 || virtual_of(id) == NULL) return 0;
    SDL_GUIDToString(SDL_GetJoystickGUIDForID((SDL_JoystickID)id), into, capacity);
    return (int32_t)strlen(into);
}

int32_t windowtests_mapping_known(const char *guid) {
    char *mapping = SDL_GetGamepadMappingForGUID(SDL_StringToGUID(guid));
    if (mapping == NULL) return 0;
    SDL_free(mapping);
    return 1;
}

int32_t windowtests_virtual_button(uint32_t id, int32_t button, int32_t down) {
    SDL_Joystick *j = virtual_of(id);
    return j != NULL && SDL_SetJoystickVirtualButton(j, button, down != 0) ? 1 : 0;
}

int32_t windowtests_virtual_axis(uint32_t id, int32_t axis, int32_t value) {
    SDL_Joystick *j = virtual_of(id);
    return j != NULL && SDL_SetJoystickVirtualAxis(j, axis, (Sint16)value) ? 1 : 0;
}

int32_t windowtests_sdl_running(void) { return SDL_WasInit(SDL_INIT_GAMEPAD) != 0 ? 1 : 0; }

int32_t windowtests_virtual_rumbled(uint32_t id, int32_t *low, int32_t *high, int32_t *left, int32_t *right) {
    for (int i = 0; i < VIRTUAL_PADS; i++) {
        if (g_virtual[i].joystick == NULL || g_virtual[i].id != id) continue;
        *low = g_virtual[i].low; *high = g_virtual[i].high; *left = g_virtual[i].left; *right = g_virtual[i].right;
        return g_virtual[i].rumbles;
    }
    return -1;
}

void windowtests_virtual_detach(uint32_t id) {
    for (int i = 0; i < VIRTUAL_PADS; i++) {
        if (g_virtual[i].joystick == NULL || g_virtual[i].id != id) continue;
        SDL_CloseJoystick(g_virtual[i].joystick);
        g_virtual[i].joystick = NULL;
        SDL_DetachVirtualJoystick(id);
    }
}
#else
uint32_t windowtests_virtual_pad(const char *name, int32_t trigger_motors) { (void)name; (void)trigger_motors; return 0; }
int32_t windowtests_virtual_button(uint32_t id, int32_t button, int32_t down) { (void)id; (void)button; (void)down; return 0; }
int32_t windowtests_virtual_axis(uint32_t id, int32_t axis, int32_t value) { (void)id; (void)axis; (void)value; return 0; }
void windowtests_virtual_detach(uint32_t id) { (void)id; }
int32_t windowtests_sdl_running(void) { return -1; }
uint32_t windowtests_virtual_joystick(const char *name, int32_t buttons, int32_t axes, int32_t hats) {
    (void)name; (void)buttons; (void)axes; (void)hats; return 0;
}
int32_t windowtests_virtual_hat(uint32_t id, int32_t hat, int32_t value) { (void)id; (void)hat; (void)value; return 0; }
int32_t windowtests_virtual_guid(uint32_t id, char *into, int32_t capacity) { (void)id; (void)into; (void)capacity; return 0; }
int32_t windowtests_mapping_known(const char *guid) { (void)guid; return -1; }
int32_t windowtests_virtual_rumbled(uint32_t id, int32_t *low, int32_t *high, int32_t *left, int32_t *right) {
    (void)id; (void)low; (void)high; (void)left; (void)right; return -1;
}
#endif

int32_t windowtests_cstr_is(const void *p, const char *s) { return p != NULL && strcmp((const char *)p, s) == 0; }

void *windowtests_sigint_handler(void) {
    void (*now)(int) = signal(SIGINT, SIG_DFL);
    signal(SIGINT, now);
    return (void *)now;
}
