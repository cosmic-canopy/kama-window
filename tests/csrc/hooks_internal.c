// hooks_internal.c: what hooks_x11.c and hooks_cocoa.m ask of GLFW's own state, which only GLFW's internal header shows, and
// that header names Xlib's functions as its own, so it has a file to itself: the GLFW window on a system's window, an X11
// window or an NSWindow's address, and the function every character reaches GLFW by.
#if defined(__APPLE__)
#define _GLFW_COCOA 1
#else
#define _GLFW_X11 1
#define _DEFAULT_SOURCE 1
#endif
#include "../../third_party/glfw/src/internal.h"

GLFWwindow *windowtests_glfw_window(unsigned long window);
void windowtests_glfw_char(GLFWwindow *window, uint32_t codepoint);
int32_t windowtests_glfw_up(void);

int32_t windowtests_glfw_up(void) { return _glfw.initialized ? 1 : 0; }

GLFWwindow *windowtests_glfw_window(unsigned long window) {
    for (_GLFWwindow *w = _glfw.windowListHead; w != NULL; w = w->next) {
#if defined(__APPLE__)
        if ((unsigned long)w->ns.object == window) return (GLFWwindow *)w;
#else
        if (w->x11.handle == (Window)window) return (GLFWwindow *)w;
#endif
    }
    return NULL;
}

void windowtests_glfw_char(GLFWwindow *window, uint32_t codepoint) {
    _glfwInputChar((_GLFWwindow *)window, codepoint, 0, GLFW_TRUE);
}
