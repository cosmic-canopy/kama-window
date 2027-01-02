// hooks_cocoa.m: hooks.h's window questions on macOS, on Cocoa (WIN-12). Each event is one AppKit would hand the window or
// its delegate, handed over by a call, so GLFW's callback has run by the time it returns, as a Win32 message's has in
// hooks.c, and the window is never brought to the front. What only GLFW knows is hooks_internal.c's. It compiles with and
// without ARC: a pointer crosses by `__bridge`, and nothing is released by hand.
#include "hooks.h"

#import <Cocoa/Cocoa.h>

#include "glfwkeys.h"
#include "winseam.h"

GLFWwindow *windowtests_glfw_window(unsigned long window);                  // hooks_internal.c
void windowtests_glfw_char(GLFWwindow *window, uint32_t codepoint);

int32_t windowtests_system(void) { return 3; }

// The program's window at `ns`, or nil: only its address is compared, since a window that is gone is no object to ask.
static NSWindow *window_at(void *ns) {
    for (NSWindow *w in [NSApp windows]) {
        if ((__bridge void *)w == ns) return w;
    }
    return nil;
}

int32_t windowtests_is_window(void *ns) {
    @autoreleasepool { return ns != NULL && window_at(ns) != nil ? 1 : 0; }
}

int32_t windowtests_is_visible(void *ns) {
    @autoreleasepool {
        NSWindow *w = window_at(ns);
        return w != nil && [w isVisible] ? 1 : 0;
    }
}

// The keyboard goes to the frontmost program, so a program brought to the front has taken it, whichever window it has: 1
// then too. macOS says so a moment after it is asked, and is given one.
int32_t windowtests_is_foreground(void *ns) {
    @autoreleasepool {
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
        NSWindow *w = window_at(ns);
        pid_t front = [[[NSWorkspace sharedWorkspace] frontmostApplication] processIdentifier];
        return [NSApp isActive] || front == [[NSProcessInfo processInfo] processIdentifier] || (w != nil && [w isKeyWindow]) ? 1 : 0;
    }
}

int32_t windowtests_focus_on_show(void *ns) {
    GLFWwindow *g = windowtests_glfw_window((unsigned long)(uintptr_t)ns);
    return g == NULL ? -1 : glfwGetWindowAttrib(g, GLFW_FOCUS_ON_SHOW) ? 1 : 0;
}

// X11's alone: here the program asks for the focus, or does not.
int32_t windowtests_asks_no_focus(void *ns) { (void)ns; return -1; }
int32_t windowtests_manage(int32_t on) { (void)on; return -1; }
int32_t windowtests_managed_asked(void) { return -1; }

// Windows numbers a letter's virtual key by its ASCII code, as GLFW numbers its token.
int32_t windowtests_send_key(void *ns, int32_t vk, int32_t up) {
    @autoreleasepool {
        NSWindow *w = window_at(ns);
        if (w == nil) return -1;
        NSString *typed = [[NSString stringWithFormat:@"%c", (char)vk] lowercaseString];
        [w sendEvent:[NSEvent keyEventWithType:up ? NSEventTypeKeyUp : NSEventTypeKeyDown
                                      location:NSZeroPoint
                                 modifierFlags:0
                                     timestamp:[[NSProcessInfo processInfo] systemUptime]
                                  windowNumber:[w windowNumber]
                                       context:nil
                                    characters:typed
                   charactersIgnoringModifiers:typed
                                     isARepeat:NO
                                       keyCode:(unsigned short)glfwGetKeyScancode(vk)]];
        return 1;
    }
}

// The delegate's own methods: a notification posted to the program would also tell AppKit, which then acts on it.
int32_t windowtests_send_focus(void *ns, int32_t focused) {
    @autoreleasepool {
        NSWindow *w = window_at(ns);
        if (w == nil) return -1;
        if (focused) [[w delegate] windowDidBecomeKey:[NSNotification notificationWithName:NSWindowDidBecomeKeyNotification object:w]];
        else [[w delegate] windowDidResignKey:[NSNotification notificationWithName:NSWindowDidResignKeyNotification object:w]];
        return 1;
    }
}

int32_t windowtests_resize(void *ns, int32_t width, int32_t height) {
    @autoreleasepool {
        NSWindow *w = window_at(ns);
        if (w == nil) return -1;
        [w setContentSize:NSMakeSize(width, height)];
        return 1;
    }
}

static NSEvent *crossing(NSWindow *w, NSEventType type, NSPoint at) {
    return [NSEvent enterExitEventWithType:type
                                  location:at
                             modifierFlags:0
                                 timestamp:[[NSProcessInfo processInfo] systemUptime]
                              windowNumber:[w windowNumber]
                                   context:nil
                               eventNumber:0
                            trackingNumber:0
                                  userData:NULL];
}

// Cocoa counts a window's height from its bottom.
int32_t windowtests_send_mouse_move(void *ns, int32_t x, int32_t y) {
    @autoreleasepool {
        NSWindow *w = window_at(ns);
        if (w == nil) return -1;
        NSPoint at = NSMakePoint(x, [[w contentView] frame].size.height - y);
        [[w contentView] mouseEntered:crossing(w, NSEventTypeMouseEntered, at)];
        [w sendEvent:[NSEvent mouseEventWithType:NSEventTypeMouseMoved
                                        location:at
                                   modifierFlags:0
                                       timestamp:[[NSProcessInfo processInfo] systemUptime]
                                    windowNumber:[w windowNumber]
                                         context:nil
                                     eventNumber:0
                                      clickCount:0
                                        pressure:0]];
        return 1;
    }
}

int32_t windowtests_send_mouse_leave(void *ns) {
    @autoreleasepool {
        NSWindow *w = window_at(ns);
        if (w == nil) return -1;
        [[w contentView] mouseExited:crossing(w, NSEventTypeMouseExited, NSMakePoint(-5, 10))];
        return 1;
    }
}

int32_t windowtests_send_wheel(void *ns, int32_t delta) {
    @autoreleasepool {
        NSWindow *w = window_at(ns);
        CGEventRef notches = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitLine, 1, delta / 120);
        if (w == nil || notches == NULL) return -1;
        [[w contentView] scrollWheel:[NSEvent eventWithCGEvent:notches]];
        CFRelease(notches);
        return 1;
    }
}

int32_t windowtests_send_close(void *ns) {
    @autoreleasepool {
        NSWindow *w = window_at(ns);
        if (w == nil) return -1;
        [[w delegate] windowShouldClose:w];
        return 1;
    }
}

static void commit(NSWindow *w, const unichar *units, NSUInteger count) {
    id<NSTextInputClient> view = (id<NSTextInputClient>)[w contentView];
    [view insertText:[NSString stringWithCharacters:units length:count] replacementRange:NSMakeRange(NSNotFound, 0)];
}

// What an input method commits is a string of UTF-16, so a surrogate is a string of its one unit. A value past U+10FFFF
// has none: it is handed to the function GLFW hands each character, which takes any.
int32_t windowtests_send_unichar(void *ns, uint32_t codepoint) {
    @autoreleasepool {
        NSWindow *w = window_at(ns);
        GLFWwindow *g = windowtests_glfw_window((unsigned long)(uintptr_t)ns);
        if (w == nil || g == NULL) return -1;
        if (codepoint > 0x10FFFFu) { windowtests_glfw_char(g, codepoint); return 1; }
        unichar units[2] = { (unichar)codepoint, 0 };
        NSUInteger count = 1;
        if (codepoint > 0xFFFFu) {
            units[0] = (unichar)(0xD800u + ((codepoint - 0x10000u) >> 10));
            units[1] = (unichar)(0xDC00u + ((codepoint - 0x10000u) & 0x3FFu));
            count = 2;
        }
        commit(w, units, count);
        return 1;
    }
}

int32_t windowtests_send_mixed(void *ns) {
    @autoreleasepool {
        NSWindow *w = window_at(ns);
        if (w == nil) return -1;
        const unichar units[] = { 'a', 0xD83D, 'b', 0xDE00, 0xD83D, 0xDE00, 'c', 0xD83D };
        commit(w, units, sizeof units / sizeof units[0]);
        return 1;
    }
}

int32_t windowtests_send_char(void *ns, int32_t codepoint) { return windowtests_send_unichar(ns, (uint32_t)codepoint); }

// WIN-27. A window's record is GLFW's user pointer (winseam.c's `of`).
static winseam_window *seam_of(void *ns) {
    GLFWwindow *g = windowtests_glfw_window((unsigned long)(uintptr_t)ns);
    return g == NULL ? NULL : (winseam_window *)glfwGetWindowUserPointer(g);
}

int32_t windowtests_unichar_ring(void *ns, uint32_t codepoint, int32_t *first) {
    winseam_window *w = seam_of(ns);
    *first = 0;
    if (w == NULL) return -1;
    windowtests_send_unichar(ns, codepoint);
    return windowtests_ring_texts(w, first);
}

int32_t windowtests_post_text(void *ns, int32_t value) {
    winseam_window *w = seam_of(ns);
    return w == NULL ? -1 : windowtests_ring_post_text(w, value);
}
