# @kama/window roadmap, the detail

Each row's reasoning: what it builds, where it starts, what is open, and what done means. A row's questions are asked
when it comes up, and their answers are recorded here or, for a departure from kama's design, in
[AGENTS.window.md](AGENTS.window.md). When a row ships, its section goes: what was built is the [SPEC](SPEC.md), and
how it was decided is the git log. `tools/check-roadmap.sh` holds every section to a row.

**The browser is the reference.** Each row is designed against the browser's own API first, and native implements the
same `Event`s and methods. Where a platform cannot, the SPEC says so for that platform.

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

<a id="minimised"></a>
## WIN-30: a minimised window says so

**What drives it:** on Win32 a minimised window has no area, so `@kama/gpu` answers `NoArea` and a program skips the
frame. On X11 it keeps its size and goes on taking frames at full cost: measured on 2027-01-01 for `@kama/gpu`'s GPU-11,
GNOME keeps a minimised window mapped, and wgpu answers `Occluded` on Metal alone. Only the window's owner can say it is
minimised. kyoten's owner took it on 2027-01-01 (kyoten's target-platforms.md § Decided).

**How others have it, read at source that day:** Godot 4.6 reads X11's `_NET_WM_STATE_HIDDEN`, and its `window_can_draw`
is then false; SDL 3.4 sends `WINDOW_MINIMIZED` and `WINDOW_OCCLUDED`; winit sends `Occluded` from X11's
VisibilityNotify; raylib's loop stops while its window is minimised.

- **Where it starts:** GLFW's own iconify callback and `GLFW_ICONIFIED`, which the vendored GLFW has on Win32, X11 and
  Cocoa. On the web a page's visibility is `std::app`'s `Suspended`.
- **Open, asked when it comes up:** whether the window says it as an `Event`, as a method, or both; and whether a window
  wholly covered says it too, which GLFW does not tell.
- **Done:** a window minimised and restored behind the program's back says each once on Win32, X11 and macOS, and
  `@kama/graphics` draws nothing into a minimised one.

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

Whether that is a patch to the vendored GLFW (`tools/vendor-glfw.sh`) or a backend of the package's own is this row's
question.

<a id="desktop-platforms"></a>
## WIN-12: Linux and macOS

Linux and macOS build the vendored GLFW's X11 and Cocoa backends and run the gate in CI, and `nativeHandle()` answers
on Win32, X11 and Cocoa (AGENTS.window.md items 13 and 15). This row:
- builds GLFW's Wayland backend beside X11, as GLFW's own build does on Linux: `tools/vendor-glfw.sh` generates its
  protocol headers with `wayland-scanner` and vendors them, and Linux then needs `wayland-client`'s and `xkbcommon`'s
  headers to build. The vendored GLFW builds X11 alone until then, so a Wayland desktop opens the window through
  XWayland (the owner, 2026-12-11: X11 first, as friendly-fire-department builds it);
- answers Wayland's handle through GLFW's native access, and turns on there the cases the tests drive a window for, as
  X11's are (`tests/csrc/hooks.h`);
- reads gamepads on macOS through SDL3, as Windows and, since 2027-01-01, Linux do: `tools/vendor-sdl.sh` gains a Mac's
  half, configured on a Mac. **It waits for kama** (kyoten's KY-114): SDL's Objective-C is compiled with ARC and GLFW's
  cannot be, and a manifest's `objcflags` reach every Objective-C file of a program;
- tries a real pad on Linux, by USB and by Bluetooth, a DualSense among them, which SDL reads through hidraw: the kernel
  pads the tests were proved with are an Xbox 360's, read by evdev;
- runs `tests/` on each, the Steam Deck among them;
- holds each in the gate where a machine can run it.

Each machine takes its own platform, its claim naming its half (the owner, 2027-01-01: "we do linux here and mac does
mac"): the Linux box Linux, X11 first and then Wayland, and the Mac macOS.
