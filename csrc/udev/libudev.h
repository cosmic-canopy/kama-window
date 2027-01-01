// The little of <libudev.h> that SDL's sources need (AGENTS.window.md item 14). SDL opens libudev when the
// program runs and declares each function it calls itself, so its sources take only the types' names from the header, and
// one loop. With this, a game builds on a machine without udev's development package, and runs on one without udev.
//
// Ours, written from what SDL uses, and no copy of systemd's. Where the system's own header is installed it is that one
// that is read: a package's include folders reach its program's C too, which may use udev itself.
#if defined(__has_include_next)
#if __has_include_next(<libudev.h>)
#define WINSEAM_SYSTEM_LIBUDEV 1
#endif
#endif

#ifdef WINSEAM_SYSTEM_LIBUDEV
#undef WINSEAM_SYSTEM_LIBUDEV
#include_next <libudev.h>
#elif !defined(WINSEAM_LIBUDEV_H)
#define WINSEAM_LIBUDEV_H

#include <sys/types.h>

struct udev;
struct udev_device;
struct udev_enumerate;
struct udev_list_entry;
struct udev_monitor;

#define udev_list_entry_foreach(each, first) \
    for ((each) = (first); (each) != NULL; (each) = udev_list_entry_get_next(each))

#endif
