# @kama/window roadmap, the detail

Each row's reasoning: what it builds, where it starts, what is open, and what done means. A row's questions are asked
when it comes up, and their answers are recorded here or, for a departure from kama's design, in
[AGENTS.window.md](AGENTS.window.md). When a row ships, its section goes: what was built is the [SPEC](SPEC.md), and
how it was decided is the git log. `tools/check-roadmap.sh` holds every section to a row.

**The browser is the reference.** Each row is designed against the browser's own API first, and native implements the
same `Event`s and methods. Where a platform cannot, the SPEC says so for that platform.

<a id="retire-driver"></a>
## WIN-24: the driver retired

`tools/webtest.mjs` is a stopgap (AGENTS.window.md item 10). It performs the trusted input the browser leg's driver
cases need, and it is how the pinned Chrome for Testing runs the leg at all. The device scale moved to
`kama run --scale 1.5` on 2026-11-12 (kama 0.9.938).

**Nothing here waits on kama any more** (checked 2026-12-10, against kama 0.9.1118). The row waited on two things,
and kama has shipped both:
- **Trusted input:** kama's KR-378, built in 0.9.967. A program under `kama run --target WASM` asks
  `std::app::runner`'s `input(steps:)`. The runner makes the steps over the DevTools protocol on Chromium and over
  WebDriver BiDi on Firefox (kama's SPEC, *Application loop*, and its `docs/targets.md`, *`kama run` in a browser*).
  kama's row stays open until this one ships. It owes "the consumer's proof": this package's 11 browser cases passing
  under `kama run`, with the driver retired. The cases are a click on an unfocused canvas, real keys and Tab, a key
  released elsewhere, a drag released outside, a touch drag, and pointer lock taken, moved, given back and refused again.
- **The pinned Chrome for Testing under `kama run`:** since kama 0.9.956 a run hands a browser the flags it names.
  `@kama/gpu` retired its own copy of the driver on that, in its `fba6beb` (2026-11-15). Its `tools/browsers.mjs` says
  what each browser is (`kind`) and what it is started with (`flags`). Chrome for Testing alone takes
  `--disable-features=NetworkServiceSandbox`, without which it loads no page. The flags go on the run's command line,
  never in the tests' `kama.json`, whose `chromiumArgs` would reach Edge too.

**The work:**
- `tests/src/web.kama`: each `webtest:` request becomes an `input(steps:)` call. `driven()`, the page's
  `?arg=--driver` and the driver's guard go, and no case skips for want of a driver.
- `tools/browsers.mjs`: `@kama/gpu`'s `kind` and `flags` ported, and the `driver` list dropped.
- `tools/test.sh`: the driver leg goes, with its own cases (`legsCase "driver, …"`). Every browser the run list finds
  runs every case under `kama run --scale 1.5`.
- `tools/webtest.mjs` is deleted.
- Firefox's own input is measured under `kama run`: a wheel in lines, and the order of its pointer-lock and focus
  events. A difference the cases cannot hold is recorded as a measured difference, as `@kama/gpu` records Firefox's.
- The owner is told that kama's KR-378 can close.

**Work in a git worktree,** not in this checkout, while kyoten is built on the same machine. kyoten's
`engine/kama.json` names this package by path, so a kyoten build compiles whatever this checkout holds, half-done work
included. Any machine with the pinned browsers (`tools/fetch-browsers.sh`) and emsdk can build the row, and CI holds the
other platforms.

**Done when:** every case is green in every browser, debug and release, with none skipped; `tools/webtest.mjs` is gone;
and CI is green on Linux, Windows and macOS.

<a id="pointer-samples"></a>
## WIN-19: every pointer sample

The ring keeps a move's last position and sums its motion (AGENTS.window.md item 8, decision 2.6), which a game and a
UI need. A drawing program needs every sample of a 240 Hz pen: the web's `getCoalescedEvents()` and
`getPredictedEvents()`, and natively each platform's high-rate input. How they reach a program without growing every
move's record is this row's question.

<a id="pad-sensors"></a>
## WIN-22: a pad's motion sensors, touchpad and lights

Decided on 2026-11-12 to follow the gamepads (AGENTS.window.md item 9, decision 7). Natively SDL3 gives a pad's
gyroscope and accelerometer, its touchpads, an RGB light bar and player lights: the 8BitDo, coming up briefly as a
Switch Pro pad through SDL's own driver, reported a gyroscope, an accelerometer, a player light and a Home light (item
9's measurements). The buttons past the standard 17 (a Share or Capture button, paddles, a touchpad's click) are this
row's too. The web's
Gamepad API gives none of them; only WebHID reaches them, in Chromium, per vendor protocol and behind a permission.
This row's questions: what the web half is, and whether sensors come as events, as state or both.

<a id="sdl-gameinput-fix"></a>
## WIN-23: SDL's own switch from XInput to GameInput

The gamepads' stopgap (AGENTS.window.md item 9, decision 9): with GameInput and XInput both on, SDL 3.4.18 adds a
replugged pad twice, so the package turns XInput off itself while GameInput is usable (`csrc/winseam_gameinput.cpp`). SDL's main branch does that inside SDL (XInput's and
DirectInput's init check `SDL_UsingGameInputForXInputControllers()`); no release has it yet (3.4.20, 2026-11-03).
When one does, the vendored SDL moves to it and the package's switch goes, with the duplicate's test kept.

<a id="ime"></a>
## WIN-5: text input turned on and off, IME composition, and an on-screen keyboard

On the web, `compositionstart`, `compositionupdate` and `compositionend`, the composed text coming out as `Text`. A
program says where the caret is, so the IME's window sits beside it. Natively, what GLFW gives for an IME's
composition is to be measured before the design, and the platform's own API used where it gives none.

**Widened by kyoten** (its docs/design/input.md § Decided, 2026-11-25, the fifth part's question 2, the owner's (A)): a
program turns text input on and off, as SDL3's `SDL_StartTextInput` does, where text input is "not received by default"
and starting it turns on an IME and shows a screen keyboard where no physical one is.
- **Off:** no `Text`, and no IME, so an IME left on cannot swallow a game's keys as it composes (winit's
  `set_ime_allowed`, off by default: "Not allowing IME is useful for games").
- **On:** the IME, its window beside the box the program names; and an on-screen keyboard where there is no physical
  one. On the web that is a focused editable element, its `inputmode` choosing the keyboard (or an `EditContext` where a
  browser has one); natively the platform's, Steam's floating keyboard on SteamOS as SDL3 opens it
  (`steam://open/keyboard`). Valve's Deck Verified asks games to "automatically display an on-screen keyboard when
  requiring the user to input text".
- **What it takes from the program:** on or off, and with WIN-5 the field's purpose (text, a number, an email, a
  password), its longest length, its lines and its box. kyoten's `Platform.textEntry` calls it, a stopgap that does
  nothing until this row is built.

<a id="international-keys"></a>
## WIN-17: keyboards beyond the US layout

The owner, 2026-11-10, deciding the release of held keys (AGENTS.window.md item 5): kyoten will handle locale and
localization, so the package does too. Two parts:
- **The keys of other keyboards, named.** Japanese, Korean and Brazilian keyboards have keys `Key` does not name yet:
  Henkan, Muhenkan, Kana, Yen, the ABNT2 key, Lang1 and Lang2 (USB HID International1 to 5 and Lang1 to 9; the DOM's
  `Convert`, `NonConvert`, `KanaMode`, `IntlYen`, `IntlRo`, `Lang1`, `Lang2`). Today each is `Key::Unknown`. GLFW has
  no token for them and reports each as `GLFW_KEY_UNKNOWN` with its scancode (measured, AGENTS.window.md item 5), so natively
  they are mapped by scancode, on each system. Media and launch keys sit on HID's consumer page, and whether `Key`
  names them is this row's question.
- **Each key's label in the player's layout,** for prompts and rebinding screens. `Key` names a position, so the key
  in W's place is `KeyW` everywhere, and on AZERTY it reads "Z". The web's `navigator.keyboard.getLayoutMap()` gives
  the label, in Chromium alone; GLFW's `glfwGetKeyName` gives it natively. A browser without the layout map, and a
  label that changes with the layout, are this row's questions.

Translating a program's own text is not this package's: in kyoten it is the engine's.

<a id="clipboard"></a>
## WIN-6: the clipboard

The web's asynchronous Clipboard API, which a browser grants only with permission or on a gesture, so a read is
polled, as `@kama/gpu`'s requests are. Natively, GLFW's clipboard string. Text first; images and other types are this
row's question.

<a id="cursor-shapes"></a>
## WIN-7: cursor shapes

The CSS cursor keywords on the web, and GLFW's standard cursors natively, named once for both. A cursor from an image
is this row's question.

<a id="fullscreen"></a>
## WIN-8: fullscreen

The web's Fullscreen API, which a browser grants only on a gesture, its change reported as an event. Natively, GLFW's
fullscreen on a monitor, and a borderless window the size of the display.

<a id="several-windows"></a>
## WIN-9: several windows natively, tested

Each window is its own ring, filled through GLFW's user pointer, and `pump()` takes every open window's events, since
GLFW polls for the whole process. No test opens two windows yet. Done: two windows open at once, each event in the
queue of the window it happened to, and closing one leaving the other working.

<a id="file-drop"></a>
## WIN-10: file drop

The web's drag and drop hands over files' contents, never their paths; GLFW's drop callback hands over paths. How one
`Event` serves both, and what a program reads a dropped file through, is this row's question.

<a id="native-pointers"></a>
## WIN-11: touch and pen natively

GLFW reports a mouse alone. Pointer Events' model (AGENTS.window.md item 8) natively needs each platform's own input:
- Windows' pointer messages;
- touch on Wayland and X11;
- macOS' trackpad and pen.

Whether that is a patch to the vendored GLFW (WIN-14) or a backend of the package's own is this row's question.

<a id="desktop-platforms"></a>
## WIN-12: Linux and macOS

Linux and macOS link a system GLFW today, untried, and `nativeHandle()` answers on Win32 alone. This row:
- answers X11's, Wayland's and Cocoa's handles through GLFW's native access;
- runs `tests/` on each, the Steam Deck among them;
- holds each in the gate where a machine can run it.

<a id="vendored-glfw"></a>
## WIN-14: GLFW vendored

`AGENTS.package.md` asks a package to vendor the C library it needs. Today Windows links MSYS2's static GLFW 3.5.1
(`-l:libglfw3.a`), and Linux and macOS link the system's (`link: glfw`). A consumer must install it, and so must CI
(`mingw-w64-ucrt-x86_64-glfw`, `libglfw3-dev`, `brew install glfw`). This row brings GLFW's source into the package,
built by kama on every native target, with GLFW's zlib notice beside it, so a consumer installs nothing.

- **Which GLFW:** 3.5.1 (2026-07-31), the newest release. It is the one Windows links now, so the Windows behaviour
  `AGENTS.window.md` measured does not move.
- **Where it starts:** friendly-fire-department's `gfx/tools/vendor-glfw.sh` vendors GLFW 3.4 by URL and SHA-256.
  - It reads the source lists from GLFW's `src/CMakeLists.txt` (its Cocoa and X11 blocks), copies the headers those
    lists name, and writes `VENDORED`.
  - friendly-fire-department builds Cocoa and X11 from that source today, and still links MSYS2's library on Windows.
  - This package's `tools/vendor-sdl.sh` is the style to follow. The script owns `third_party/glfw/` and the GLFW part
    of `kama.json`, and nothing it writes is edited by hand.
- **What is new:**
  - the Win32 backend, in place of `-l:libglfw3.a`: GLFW's `win32_*` sources and the contexts it builds on Windows,
    with the system libraries they need (`gdi32`, `user32`, `shell32`);
  - 3.5's source lists, which may differ from 3.4's.
- **Linux, asked when the row comes up:** friendly-fire-department builds X11 alone (`-D_GLFW_X11`). Wayland needs
  headers generated by `wayland-scanner`, which the script would generate and vendor. The recommendation is X11 first,
  as friendly-fire-department builds it, and Wayland with WIN-12. Either way, X11's development headers stay a build
  requirement on Linux. CI's Linux step installs them in place of `libglfw3-dev`.
- **The notice:** GLFW's `LICENSE.md` (zlib) ships in the package, and the README's licence line names it.
- **Best built on Windows:** the Win32 half is the new part, and it is quick to fix there, under MSYS2 UCRT64, where
  kyoten's FPS example can try the vendored build. CI holds macOS and Linux.
- **Work in a git worktree,** as WIN-24 says: kyoten builds this package from this checkout.

**Done when:** `tools/test.sh` is green on Linux, Windows and macOS in CI, with none of CI's three GLFW installs left;
and `kama.json` names no GLFW library to link.

<a id="publish"></a>
## WIN-15: the first publish

kama's floor for a first publish is `tests/` green on every target the package claims, and `AGENTS.package.md` has the
rest. Before it:
- WIN-24: every browser case green under `kama run`, in Chromium and Firefox, and the driver gone;
- WIN-14: GLFW vendored.

It is published before `@kama/gpu`, which then depends on its version, so a consumer names one dependency. gpu's own
items before its publish are done: its Firefox leg joined its gate on 2026-11-13, and its driver retired on
2026-11-15. So `@kama/gpu`, and `@kama/graphics` after it, wait on this publish first. The README's status and the
manifest's description, which names gamepads, are made true for the registry, which cannot be changed after. The
registry publishes with a released kama at or above `kama.json`'s minimum.
