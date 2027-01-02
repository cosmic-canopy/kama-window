# Changelog

All notable changes to `@kama/window`. The format is [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this
package follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.1] — 2027-01-02

### Added

- **X11's handle** (WIN-12, 2027-01-01): on Linux `nativeHandle()` answers `NativeKind::X11`, Xlib's `Display*` and its
  `Window`, where it answered `None`, so a GPU surface can be made on the window. `tests/` runs on X11 the cases it ran on
  Win32 alone: 315 under Xvfb, where it ran 264.
- **Gamepads on Linux** (WIN-12, 2027-01-01), through the SDL 3.4.18 that reads them on Windows: the events, the state,
  rumble, the mapping database (its 748 Linux lines), `addPadMappings` and the raw view, where a program read none. A
  build needs no package more, and a program runs without udev. 340 cases under Xvfb.

- **Cocoa's handle** (WIN-12, 2027-01-01): on macOS `nativeHandle()` answers `NativeKind::Cocoa` and the window's
  `NSWindow*`, where it answered `None`, so a GPU surface can be made on the window. `tests/` runs on macOS the cases it
  ran on Win32 and X11 alone, but the gamepads': 313, where it ran 264.

### Fixed

- **On macOS, text holding half a surrogate pair stopped the program for good:** GLFW takes such text in a loop that never
  passes it. The half pair now types nothing, as on every system, and the text around it types (WIN-12, 2027-01-01).
- **On X11 a window opened with `focused` false took the focus** under a window manager that gives it to a new window
  (GNOME's does). It now asks for none before it is shown (WIN-12, 2027-01-01). A program needs no change.

### Changed

- **It needs kama 0.9.1523 or later,** for kama's `const` rules (its KR-532): `UnsafeConstPtr<T>` is spelled
  `UnsafePtr<const T>` there, and no compiler reads both spellings. The types are the ones they were, so a program
  that names none of them changes nothing but its compiler.

## [0.1.0] — 2026-12-12

The first version, which needs kama 0.9.1126 or later. What it is is [SPEC.md](SPEC.md); each entry below is a piece as
it landed, newest first, with its date, the kama it was built on, and the names of its day.

- **GLFW vendored** (WIN-14, 2026-12-11, kama 0.9.1111): the package compiles GLFW 3.5.1 itself on every native
  target, so a program installs no GLFW, where Windows linked MSYS2's static library and Linux and macOS a system's.
  Each OS builds the backend GLFW's own CMake build gives it, with the same sources and defines, read from GLFW's
  `src/CMakeLists.txt` by `tools/vendor-glfw.sh` and checked against CMake's build: Win32 on Windows, Cocoa on macOS,
  and X11 on Linux, Wayland waiting for WIN-12. GLFW's defines stay its own sources', never a consumer's. A program
  needs no change; a machine building on Linux needs X11's development headers (Debian's `libx11-dev`,
  `libxrandr-dev`, `libxinerama-dev`, `libxcursor-dev`, `libxi-dev` and `libxext-dev`) in place of GLFW's. The gate
  holds that no manifest names a system GLFW and that every GLFW header reached is the vendored one
  (`tools/check-glfw.sh`).
- **Fixed: Firefox's mouse was pointer 0** (WIN-24, 2026-12-11, kama 0.9.1126). The W3C lets a browser number its
  mouse 0 or 1, and Firefox numbers it 0, so a program that held the mouse as pointer 1, as SPEC § Pointer says and
  natively it is, lost it in Firefox. The mouse is now pointer 1 in every browser, and a pen or touch the browser
  numbers 1 takes the 0 the mouse gave up, so no two pointers share an id. A program needs no change. Found by the
  browser leg's first trusted input in Firefox; `tests/` gains 2 cases in each browser.
- **The browser leg runs every case in every browser under `kama run`, and the driver is retired** (WIN-24,
  2026-12-11, AGENTS.window.md item 12). The trusted input (a click, keys, a drag, a touch, a wheel and pointer lock)
  is made by `kama run`'s runner through `std::app::runner`'s `input(steps:)` (kama's KR-378), in Chromium and in
  Firefox, whose own input had gone untested; the pinned Chrome for Testing runs under `kama run` with its own flags
  from `tools/browsers.mjs`. `tools/webtest.mjs` is gone, and a browser's run that skips a case fails. `tests/` gains
  a real wheel over the canvas, in each browser.
- **Fixed: a key whose code point is no Unicode scalar value ended the program** (WIN-27, 2026-11-22, kama 0.9.1027).
  Since kama 0.9.1023 `cast<char>` traps on a surrogate or a value past U+10FFFF (its KR-441), and a `Text` event's
  code point was read with one. A page's own key event can carry a `key` that is a lone surrogate, and natively GLFW
  3.5.1 hands an input method's `WM_UNICHAR` value on unchecked, so either ended the program. Such a key now types
  nothing, on every backend, as the owner decided: the page's `typed` and the native char callback pass no such value,
  and the ring's reader takes one with `try cast<char>` and passes it over, so no value from outside can end a program
  there. A program needs no change. `tests/` gains `scalar.kama`, each end held alone: 9 cases natively, 7 in each
  browser.
- **Each event's time** (WIN-26, 2026-11-21, kama 0.9.978), for kyoten's input, which splits a frame's input across the
  simulation steps it owes by each event's time (its `docs/design/input.md`, 2026-11-21). **Breaking:**
  `pollEvent()` hands back `Optional<TimedEvent>`, a plain value of `event` and `at` (an `Instant` on kama's monotonic
  clock), so a caller reads `t.event` where it read the event; `post(event:, at:)` and `postPad(slot:, pad:, at:)` take
  the time they post at, which the events keep. The time is the best each backend has: natively the moment GLFW's
  callback ran and the moment the pump read a pad; on the web the DOM event's `timeStamp` and a pad's
  `Gamepad.timestamp`, held to the pumps. The C seam reads kama's clock through kama's own binding of it, and a
  record carries its time (96 bytes, where it was 88). `tests/` gains `times.kama`: 46 cases natively, 32 under node, 49
  in each browser.
- **A key's and a button's name** (WIN-25, 2026-11-21, kama 0.9.978): `Key`, `PadButton`, `PadAxis` and
  `PointerButton` are read and written by their case's name (`@generate(Serializable, Deserializable)`), so a
  bindings record names `"ArrowUp"` or `"RightShoulder"` as this package does, with no second table of names, and a
  misspelling is refused with every name listed. For kyoten's bindings records (its `docs/design/input.md`,
  2026-11-21). `tests/` gains `names.kama`, 9 cases on every leg.
- **Fixed: a release build for the web lost its keyboard and a pad's rumble effects under Closure** (2026-11-17, kama
  0.9.966; AGENTS.window.md item 11). kama 0.9.966 runs Closure over a wasm release (KR-289). Closure renamed the
  DOM-code table's keys, so every key reached a program as `Key::Unknown`, and a pad's `effects`, so its trigger rumble
  went unreported. The table is now made by a function with its keys quoted, and `effects` is read by its quoted name.
  A program needs no change. The gate now runs every wasm leg in a release build too, and `tools/closure-names.mjs`
  holds the page's names to it.
- The tests program states its pace, `run(app:, pace: Pace::EveryRefresh)`, as kama 0.9.958's `std::app` asks
  (KR-281 4g), ticking as it did; its manifest needs kama 0.9.958 or later. Green on kama 0.9.960 at the same
  counts (2026-11-15). kama 0.9.958 also lets a window package install its own wait for an app on demand
  (`setEventWait`, GLFW's `glfwWaitEventsTimeout` and `glfwPostEmptyEvent`), which this package does not do yet.
- **Gamepads** (WIN-4, 2026-11-12, kama 0.9.911; AGENTS.window.md item 9). Sixteen slots per window: `Window.pad` (a
  `Gamepad`: the W3C standard gamepad's 17 buttons and 4 axes, untouched, a button pressed at 30 of 255),
  `PadConnected`, `PadDisconnected`, `PadButtonDown` and `PadButtonUp`, `padInfo`, `rumble` and `rumbleTriggers`,
  `padRaw` for a pad no mapping knows, `Window::addPadMappings`, `postPad`, and `WindowOptions.padsWhenUnfocused` with
  `setPadsWhenUnfocused`. A focus change releases pad buttons after the mouse's and before the keys, and stops the
  window's rumbles. On the web through the Gamepad API; natively through SDL 3.4.18, vendored with
  SDL_GameControllerDB's Windows lines and Microsoft's GameInput header, on Windows, GameInput where Microsoft's
  runtime is installed and XInput otherwise. **`Event` has four new cases:** an exhaustive `match` on it gains them.
  `tests/` gains 109 cases natively (249), 60 under node (163) and 75 in each browser (264).

- **Under `WindowOptions.sizedByPage`, `open` refuses a canvas the page sizes on neither axis** (WIN-21, 2026-11-11,
  kama 0.9.911). Such a canvas is laid out at its pixel size, and the window sets the pixels from the layout × the
  device pixel ratio, so above a ratio of 1 it grew each frame. Before touching anything of the canvas, `open` changes
  its pixels once, reads its layout, and puts them back, and refuses with `WindowError::Refused` in words naming the
  fix when both axes followed. A canvas the page sizes on one axis still opens: its pixels' aspect gives the other,
  and it holds. **Refused now, though it held before:** CSS that sizes the canvas only after `open`, and `max-width`
  alone. `tests/` gains 9 cases in each browser, 189 in all.
- **`NativeWindow.framebufferSize()`** (WIN-20, 2026-11-11, kama 0.9.911): the window's size in pixels through its
  handle, as `Window.framebufferSize()` gives it, so a GPU surface holding the handle configures at the window's size
  and the window stays the one writer of a canvas's pixels (`@kama/gpu`'s GPU-3, decision 2). 0 × 0 once the window is
  closed, and for an adopted handle. `tests/` gains 6 cases natively, 3 under node and 5 in a browser.
- The browser leg runs in every headless Chromium present: a Chrome for Testing pinned under `~/browsers`, Edge and
  Chrome. `KAMA_BROWSER` names one, in place of `KAMA_WINDOW_BROWSER`, and `tools/webtest.mjs --list` says which.

- **A window on the web: the page's `#canvas`** (WIN-3, 2026-11-11, kama 0.9.911; AGENTS.window.md item 8).
  - The package links a JS library (`js/winseam.js`) whose listeners queue records that `pump()` pulls into the ring,
    so nothing calls into the program from outside.
  - Keys come from `KeyboardEvent.code` through one table, `Text` from a keydown's `key`, and the window takes the
    defaults of the keys it names, a pointer down, the context menu and the wheel.
  - Focus is the canvas's, and `focused` focuses it at open; the window gives the canvas a `tabindex` and
    `touch-action: none`, and captures a pointer until its up.
  - The canvas's CSS size is set from `width` and `height`, unless `WindowOptions.sizedByPage`; its backing store
    follows its exact device pixels, and a change is a `Resize` or `ScaleChanged`.
  - `setCursor(Locked)` asks for the lock at the next click; the browser giving it back sets the mode to `Normal`.
  - `nativeHandle()` answers `NativeKind::Canvas` with the selector.
  - `Window.openIn(canvas:, title:, width:, height:, options:)` opens on the canvas a selector names, several canvases
    being several windows; natively the selector goes unused. `open` and `openWith` take `#canvas`.
  - `winseam_open` takes the canvas's selector and `sized_by_page`.
  - `tests/` runs in headless Edge: 175 cases there, 100 under node, 134 natively.

- **Breaking: the mouse, touch and a pen are one stream of pointer events,** as the W3C's Pointer Events are (WIN-3,
  2026-11-11, kama 0.9.911; AGENTS.window.md item 8, decision 2).
  - `PointerMove`, `PointerDown`, `PointerUp`, `PointerCancel`, `PointerEnter` and `PointerLeave` replace `MouseMove`
    and `MouseButton`, each carrying a `Pointer` (`id`, `kind`, `primary`, `x`, `y`, `buttons`, `pressure`, `tiltX`,
    `tiltY`, `twist`, `width`, `height`).
  - `PointerButton` replaces `MouseButton`, numbered as the W3C's `button` is: `Middle` is 1 and `Right` 2, and `Eraser`
    is 5.
  - The held set is per pointer, for up to 16 at once; a focus change cancels a held touch or pen contact rather than
    lifting it.
  - A move coalesces only with its own pointer's.
  - `Scroll(dx, dy, unit)` carries a `ScrollUnit`, `Lines` or `Pixels`; natively it is lines.
  - Natively the mouse is pointer 1, and GLFW's cursor-enter callback gives `PointerEnter` and `PointerLeave`.
  - `tests/` gains 36 cases.

- **Breaking: the window keeps what is held, and releases it on a focus change** (WIN-2, 2026-11-10, kama 0.9.911;
  AGENTS.window.md item 5).
  - An up for a key or button not held is dropped, as is a second down for a held button.
  - A key's `repeat` is the window's: a down for a key not held is a press, and one for a held key a repeat.
    `Key::Unknown` is never held.
  - A focus change, either way, releases every held button, then every held key by HID id, before `Focus`. Each up
    carries the modifiers still held after it. GLFW's own releases are dropped.
  - The ring keeps a slot for each held key's or button's up, so no up is counted into a drop.
  - `post` follows the same rules, and `Window.releaseHeld()` releases on a program's request.
  - `tests/` gains 36 cases.
- **A window can open without taking the focus** (WIN-16, 2026-11-10, kama 0.9.911; AGENTS.window.md item 6):
  `Window.openWith(title:, width:, height:, options:)` takes a `WindowOptions` (`WindowOptions.make()`, its fields
  public), whose `focused` is true by default. `Window.open` is unchanged and takes the defaults. `tests/` opens every
  window through it, in place of GLFW hints of its own, and gains 5 cases.
- **Breaking: a window's native record is counted, and `NativeWindow` holds it** (WIN-1, 2026-11-10, kama 0.9.911;
  AGENTS.window.md item 6).
  - `NativeWindow` is a `Copyable` resource: `kind()`, `display()`, `window()` and `isOpen()` replace its public
    fields, and `NativeWindow.adopt(kind:, display:, window:)` replaces `NativeWindow.of`.
  - A handle keeps its window's system window valid after the `Window` is dropped, which now hides the window at once
    and destroys it with the last handle, so a GPU surface holding one drops safely in either order.
  - `tests/` gains 18 cases.
- **Breaking:** the two plain values are made memberwise, by kama's rule (2026-11-10, kama 0.9.911, its SPEC
  § Construction, KR-367): `Size.make(width:, height:)` is `Size.of(…)`, and `NativeWindow.make(kind:, display:,
  window:)` is `NativeWindow.of(…)`, each written by `@generate(of)`. `Window.open` and `Window.headless` keep their
  names. Entries below keep the names of their day.
- Fixed (2026-11-08, found by kama's review): the event ring counted an event into a trailing `Dropped` record
  even after the reader had made room, so a key up arriving then was lost. It now goes after the drop; only an event
  that finds no free slot but the reserved one is counted in. Two tests hold it: a partial drain, then a key up that
  must arrive, and the boundary where only the reserved slot is free.

- The native window and the headless one (2026-11-07, kama 0.9.874): `Window` (`open`, `headless`, `pump`,
  `pollEvent`, `post`, `size`, `framebufferSize`, `scale`, `setCursor`, `nativeHandle`), `Event`, `Key` (USB HID ids,
  DOM `code` names), `MouseButton`, `Mods` and `CursorMode`, over a C seam (`csrc/winseam.c`): one fixed event ring
  per window that coalesces moves, scrolls and resizes and reports `Dropped(n)` in order, filled natively by a GLFW
  window's callbacks through its user pointer and by `post` on a headless one. `tests/` passes natively (33 cases,
  debug and release, a real window included) and under node (17, the headless ones). On the web, opening a window
  refuses until the html5 half is built. Windows links MSYS2's static GLFW 3.5.1; vendoring GLFW comes before
  publishing.
- Seeded with `kama seed` on kama 0.9.831 (2026-11-03).
