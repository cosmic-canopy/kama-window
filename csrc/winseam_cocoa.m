// winseam_cocoa.m: what GLFW's Cocoa window needs from the seam on macOS (winseam.c calls it). It compiles with and
// without ARC, since a program's `objcflags` reach it: nothing here is released by hand.
#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>

void winseam_cocoa_prepare(void *ns_window);

static void (*g_insert)(id, SEL, id, NSRange);   // GLFW's own

// The text an input method commits, without a surrogate that has no other half. GLFW 3.5.1 takes the text a character at a
// time and never passes one NSString cannot encode, so a lone surrogate held the program for good (`insertText:`, its
// cocoa_window.m; the same on its main branch on 2027-01-01). It types nothing, as on every system (WIN-27).
static void insert_whole(id view, SEL command, id text, NSRange replaced) {
    NSString *given = [text isKindOfClass:[NSAttributedString class]] ? [(NSAttributedString *)text string] : (NSString *)text;
    NSMutableString *whole = nil;
    for (NSUInteger end = [given length]; end > 0; end--) {
        unichar unit = [given characterAtIndex:end - 1];
        if (!CFStringIsSurrogateHighCharacter(unit) && !CFStringIsSurrogateLowCharacter(unit)) continue;
        if (CFStringIsSurrogateLowCharacter(unit) && end > 1 && CFStringIsSurrogateHighCharacter([given characterAtIndex:end - 2])) {
            end--;   // a pair, kept
            continue;
        }
        if (whole == nil) whole = [NSMutableString stringWithString:given];
        [whole deleteCharactersInRange:NSMakeRange(end - 1, 1)];
    }
    g_insert(view, command, whole == nil ? text : whole, replaced);
}

// GLFW's view class takes its text through `insert_whole` from its first window on.
void winseam_cocoa_prepare(void *ns_window) {
    if (g_insert != NULL) return;
    Method takes = class_getInstanceMethod([[(__bridge NSWindow *)ns_window contentView] class], @selector(insertText:replacementRange:));
    if (takes != NULL) g_insert = (void (*)(id, SEL, id, NSRange))method_setImplementation(takes, (IMP)insert_whole);
}
