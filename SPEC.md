# @kama/window — the specification

What this package **is**, written after each piece lands. Never speculative: what is described here exists and is
tested. What comes next is [ROADMAP.md](ROADMAP.md), why the package departs from kama's design is
[AGENTS.window.md](AGENTS.window.md), and its history is the git log and [CHANGELOG.md](CHANGELOG.md).

**Where it stands** (0.1.1, published 2027-01-02; kama 0.10.0): a system window natively on Windows (GLFW 3.5.1, vendored and built
by kama since 2026-12-11), on the web the page's canvas, and a headless window on every target, each with a counted native record, so a
GPU surface holds its window; on Linux the same, on X11, and on macOS, on Cocoa. The mouse, touch and a pen are one stream of pointer events, as the W3C's Pointer Events
are. The window keeps what is held, and releases it on a focus change. Gamepads (2026-11-12): the browser's Gamepad API
on the web, SDL3 natively on Windows and Linux, as events and state, with rumble, the mapping database and a raw view.

## Using it

`import { window::Window, window::Event, window::Key, … }`. On the web the package links its own JS library
(`js/winseam.js`).

Natively the package compiles GLFW 3.5.1 itself, vendored in `third_party/glfw/` (`tools/vendor-glfw.sh`,
`third_party/glfw/VENDORED.md`: zlib/libpng), so a consumer installs no GLFW (WIN-14, 2026-12-11). Each OS builds the
backend GLFW's own CMake build gives it, with the same sources and defines: Win32 on Windows, linking the system's
`gdi32`; X11 on Linux, which needs X11's development headers to build (Debian's `libx11-dev`, `libxrandr-dev`,
`libxinerama-dev`, `libxcursor-dev`, `libxi-dev` and `libxext-dev`) and loads X11's libraries itself at run time, with
Wayland not built yet, so a Wayland desktop opens the window through XWayland (WIN-12); and Cocoa on macOS, linking
Cocoa, IOKit, QuartzCore and CoreFoundation. GLFW's defines (`_GLFW_WIN32`, `UNICODE`, …) are each source's own,
never a consumer's: each source compiles through a unit of its own in `third_party/glfw-config/<backend>/` that
defines them and includes it.

Natively on Windows and Linux the package also compiles SDL 3.4.18's gamepad subsystem, vendored in `third_party/` with
SDL_GameControllerDB's lines for each (`tools/vendor-sdl.sh`, `third_party/VENDORED.md`: zlib both); none of it reaches a
web build.
- **On Windows** it takes Microsoft's GameInput header too (MIT), and links C++'s runtime for SDL's GameInput layer. A
  program that wants GameInput on a machine without Microsoft's runtime installs Microsoft's redistributable itself,
  under Microsoft's license; without it, pads are read through XInput.
- **On Linux** a build needs no package for it, and links nothing: SDL opens `libudev.so.1` as the program runs. What its
  sources need of `<libudev.h>` is the package's own (`csrc/udev/`), which gives way to the system's where it is
  installed, since a package's include folders reach its program's C.

## Invariants

- **A `Window` has its own event queue,** so several windows work. A headless window is that queue and a size with
  nothing behind them: `post` fills it, for tests, replays and servers, and it never touches the system.
- **The queue is one fixed ring of 256 records per window, in C** (`csrc/winseam.c`), for every kind of window, so one
  queue is tested. It never allocates after the window opens.
- **On the web nothing calls into the program from outside.** The canvas's listeners queue records in JS, and `pump()`
  pulls them into the ring, as GLFW's callbacks run inside `glfwPollEvents`; so a listener can never reach a program
  that has quit, and the ring's rules are the same on every backend. The page's queue keeps them between pumps: one
  pointer's moves coalesce, scrolls of one unit sum, the sizes keep the last, and past 1024 records an event is counted
  into a `Dropped` where it happened, except an up, a cancel, a focus change, a lock and the sizes, which go on to 1536.
- **Events come out one at a time, in the order they happened,** so a resize and a click stay in order.
- **Each event comes out with the time it happened** (WIN-26), on kama's monotonic clock (below), and the times of the
  events the system sends never run backwards in the order they come out.
- **Nothing is dropped in silence.** A full ring keeps one slot for a `Dropped(n)` record, so a drop is reported where
  it happened, before anything that arrives once the reader makes room. Only an event that finds no free slot but the
  reserved ones is counted into the drop.
- **The window keeps what is held,** keys and each pointer's buttons, so the events pair up: every up follows its down,
  and every down is followed in time by its up or its pointer's cancel.
  - An up for a key or button the window does not hold is dropped, and so is a second down for a held button.
  - Each pointer holds its own buttons: the mouse's, each touch contact's (its `Left`) and a pen's. Up to 16 pointers
    hold a button at once; a down from a 17th is counted into the drop, so its up is dropped too.
  - A `PointerCancel` ends what its pointer holds, with no ups; one for a pointer holding nothing is dropped.
  - Every pointer event carries the buttons the window holds for its pointer after it, and a mouse's pressure from them:
    0.5 while a button is held, else 0, the W3C's rule for a device that reports none.
  - A key's down is a press (`repeat` false) when the key is not held, and holds it; it is a repeat when the key is
    held. The window says which, whatever the system said.
  - `Key::Unknown`, which names every key the table does not, is never held: its downs and ups pass as the system sends
    them.
- **A focus change, either way, releases everything held, then says `Focus`.**
  - Held pointers end first, in the order they went down: a mouse's buttons go up by number, and a touch or pen contact
    is cancelled, since it never lifted and a tap must not fire. Each is at its pointer's last position.
  - Then held keys go up by ascending HID id, so the eight modifiers go last: the action goes up before the modifier
    that chose it.
  - Each up carries the modifier bits of the keys still held after it, and the lock bits as the last key or button
    event reported them.
  - On a loss while locked, the lock is given back after the ups and before `Focus`.
  - It cannot be turned off: once the focus has gone the system sends the window no more key or button events.
- **No up or cancel is counted into a drop.** The ring keeps a slot for the end of each held key and button. A down
  that finds no room for itself and its up is counted into the drop and not held, so its up is dropped too, and the
  key, if still held, comes back as a press with its next repeat. While the ring overflows, an up or a cancel goes
  before the `Dropped` record, which stays last and goes on counting. `Focus` is an ordinary event: under overflow it may be counted into a drop
  after the ups.
- **What coalesces, and how.** A move, a scroll or a resize joins the newest unread record of its kind:
  - a pointer's move joins only that pointer's move (the same id and kind): it is the newer sample, its position,
    pressure and tilt, with the motion summed;
  - scrolls in the same unit sum;
  - resizes and scale changes keep the last.
- **`pump()` is explicit.** An implicit pump inside `pollEvent` could livelock under a high-rate mouse.
- **The mouse, touch and a pen are one stream of pointer events,** as the W3C's Pointer Events are: each carries its
  `Pointer`, and every button has its own down and up, a second button pressed while one is held included.
- **Keys are physical.** A `Key` is named as the DOM's `KeyboardEvent.code` names it and numbered by its USB HID usage
  id, whatever the layout. Typed text arrives separately, as `Text`.
- **Positions and sizes are logical,** and `scale()` converts them to pixels.
- **A window's native record is counted:** its `Window` holds it, and so does each `NativeWindow` taken from it. The
  record, and the system window behind it, go with the last of them, in either order, so a handle's display and window
  stay valid while it lives.
- **Dropping a `Window` closes it at once, as the user sees it:** natively it is hidden, and takes no more events.
  Its GLFW window is destroyed with the record's last holder.
- **A window is not `Sendable`, and neither is a `NativeWindow`:** they live on the thread that opened the window,
  which GLFW requires. `glfwInit` and `glfwTerminate` are counted across records, so GLFW is terminated with the last
  record that has a GLFW window, and a closed window still held keeps it up.

## Window

- **`Window.open(title:, width:, height:) -> Result<Window, WindowError>`:** a system window, `width` × `height`
  logical, opened with the default options. `WindowError::Refused(words)` gives the system's words when it will not
  open one.
  - **On the web, the page's `#canvas`,** emscripten's own name for a program's canvas. The canvas is the page's: the
    window never creates or removes one. It refuses, in these words, with no page (`no page: a window opens on a
    canvas, and this program is not running in a browser`), when nothing matches, when the element is not a canvas,
    when the canvas is already a window, and, under `sizedByPage`, when the page does not size the canvas (below). The
    title is the page's, so `title` goes unused.
  - At open the window sets the canvas's CSS size inline to `width` × `height` (unless `sizedByPage`), its backing
    store to the pixels, `touch-action: none`, and a `tabindex` of 0 when it has none; closing gives each back.
- **`Window.openWith(title:, width:, height:, options:)`** opens one as a `WindowOptions` says, named as kama names a
  build plus its settings (`connectWith`). `WindowOptions.make()` gives the defaults, and its fields are public:
  - `focused`, true by default: the window takes the keyboard focus as it opens, as a game should at launch. False
    leaves the focus where it is, as a tool's or a test's window should; natively both of GLFW's focus hints are set
    from it on every open, so one open's choice never leaks into the next. On X11 the focus is the window manager's to
    give, so an unfocused window also asks it for none before it is shown (`_NET_WM_USER_TIME` at 0). On macOS an
    unfocused window leaves the program that is at the front there. On the web the
    canvas is focused, or left until the user clicks it. Either way opening posts no `Focus`.
  - `sizedByPage`, false by default: on the web the page lays the canvas out, and `width` and `height` go unused.
    Natively, nothing.
    - **The page must size the canvas on at least one axis, and `open` refuses one it sizes on neither** (WIN-21). A
      canvas with no CSS size, or sized by its `width` and `height` attributes alone, is laid out at its pixel size,
      and the window sets the pixels from the layout × the device pixel ratio, so above a ratio of 1 it would grow
      each frame (to 33,554,432 pixels wide in 29 frames at 1.5, measured); one filling a parent sized by its children
      grows too, then stops. At a ratio of 1 nothing moves, so the mistake would hide on many screens.
    - **So, before touching anything of the canvas, `open` changes its pixels once, reads its layout, and puts them
      back.** When both axes followed, it refuses, in these words: ``the page does not size `#game`: its layout follows
      its pixels on both axes, so under sizedByPage it would grow each frame; give it a CSS width, and a height or an
      aspect-ratio, or leave sizedByPage off``.
    - **One axis following is allowed:** a CSS width with the height auto, or a height with the width auto, takes the
      other axis from the pixels' aspect, which the window keeps, and it holds (measured in Chrome for Testing and Edge
      157 at ratios of 1 and 1.5, and held by `tests/`). A `display: none` canvas follows neither and opens with no
      area.
    - **What it costs:** CSS that sizes the canvas only after `open` is refused, though the canvas would then have held,
      so the page sizes its canvas before the program opens it; so is `max-width` alone. A page that removes the
      canvas's size after `open` is not caught. The check's change clears what the page had drawn on the canvas, as the
      window's own setting of the pixels does.
- **`Window.openIn(canvas:, title:, width:, height:, options:)`** opens one as `openWith` does, on the web on the
  page's canvas that `canvas`, a CSS selector, names: which canvas is what the window is, so it is spelled, never
  defaulted. Several canvases are several windows, each with its own queue. Natively `canvas` goes unused, as the web
  leaves `title` to the page, so a program's canvases are its windows natively with the same code. `open` and
  `openWith` take `#canvas`.
- **`Window.headless(width:, height:)`.**
- **`pump()`** takes the system's pending events into the queue: every open window's, natively GLFW's and on the web
  the canvases' queues. Headless, nothing.
- **`pollEvent() -> Optional<TimedEvent>`:** the oldest event with its time, `t.event` and `t.at` (below), or `None`
  when the queue is empty.
- **`post(event:, at:)`:** an event into the queue as if the system had sent it at `at`, an `Instant`: coalesced like
  one, and moving what is held like one, so a posted `Focus` releases what is held first, at its time. A posted
  `Resize` also sets the size. A replayed stream releases nothing twice: its recorded ups release their keys, and its
  `Focus` then finds nothing held. The event keeps `at` as given, earlier than the one before it too, so a test or a
  replay places it where it wants.
- **`releaseHeld()`:** an up for everything held, as a focus change makes them, with no `Focus` after, at the call's
  time: a program's own release, for a reason only it knows (a remote desktop that drops key ups, a long stall).
- **Sizes:**
  - `size() -> Size`, logical: on the web the canvas's CSS content box, rounded;
  - `framebufferSize() -> Size`, in pixels: on the web the canvas's exact device pixels from its ResizeObserver's
    `devicePixelContentBoxSize`, or CSS size × scale where a browser lacks it, and its backing store is set to them;
  - `scale() -> float32`, pixels per logical unit: on the web the device pixel ratio, whose change a `matchMedia`
    query reports.
- **`setCursor(mode:)`:** `CursorMode::Normal`, `Hidden` or `Locked` (hidden, with raw and unbounded motion). A
  `PointerLock` event says when a lock takes hold. **Losing the focus while locked gives the pointer back,** as a
  browser does on blur.
  - **On the web a lock waits for a click:** a browser grants one only in a user gesture, so `Locked` is a wish the
    window asks for at the next pointer down on the canvas, with raw motion where offered. `PointerLock(true)` arrives
    when it takes; a refusal posts nothing, and the wish stands. When the browser gives the lock back (Escape, a tab
    switch), `PointerLock(false)` arrives and the mode falls back to `Normal`, so the program asks again.
- **`nativeHandle() -> NativeWindow`:** what a GPU surface is made from, holding the window's record. A headless
  window answers `NativeKind::None`, and a web window `NativeKind::Canvas`, its `window()` the canvas's selector as a
  C string. Natively Win32's, X11's and Cocoa's handles are answered.
- **Dropping a window closes it:** hidden at once, natively, with no more events; on the web its listeners go and the
  canvas is given back as it was found. A `NativeWindow` taken from it, or a
  GPU surface holding one, keeps its system window valid until the last of them is dropped, and reads it as closed.

## Event

| Event | Carries |
|---|---|
| `KeyDown(key, mods, repeat)` | the physical key, the modifier bits, and whether it is a repeat: the key was already held |
| `KeyUp(key, mods)` | |
| `Text(c)` | one codepoint of typed text, a Unicode scalar value: a key whose code point is none (a lone surrogate, or past U+10FFFF) types nothing, on every backend (WIN-27) |
| `PointerMove(pointer, dx, dy)` | the pointer, its position logical, and the motion; while locked, the position means nothing and `dx`, `dy` are raw |
| `PointerDown(pointer, button, mods)` | a button pressed: a mouse's, a touch contact (`Left`), a pen's tip (`Left`), barrel (`Right`) or eraser |
| `PointerUp(pointer, button, mods)` | |
| `PointerCancel(pointer)` | the pointer's buttons ended with no up: the system took it, or a focus change ended a touch or pen contact |
| `PointerEnter(pointer)`, `PointerLeave(pointer)` | the pointer came over the window, or left it |
| `Scroll(dx, dy, unit)` | positive is left and up, as GLFW and winit report; `unit` is `Lines` or `Pixels`, as the system said |
| `Resize(width, height)` | logical |
| `ScaleChanged(scale)` | pixels per logical unit, when the window's scale changes: another display, or the system's setting |
| `Focus(focused)` | |
| `PointerLock(locked)` | |
| `CloseRequested` | |
| `PadConnected(slot)` | a pad in `slot`, 0 to 15: a new connection, never silently the old pad |
| `PadDisconnected(slot)` | after an up for each button it held |
| `PadButtonDown(slot, button)`, `PadButtonUp(slot, button)` | a pad's button, paired as a key's: an up only after its down |
| `Dropped(count)` | the queue was full, and this many events were lost |

- **`TimedEvent`** is a plain value, the `event` and `at`, the time it happened (WIN-26): an `Instant` on kama's
  monotonic clock, `std::time`'s, so it compares with `monotonicNow()` and with a frame's time, and a program can tell
  which of its simulation steps an input belongs to. The C seam reads that clock through kama's own binding of it
  (`kama_now_mono_ns`, which `std::time` reads), so the seam and the program read one clock. The time is the best each
  backend has:
  - **natively,** the moment GLFW's callback ran (GLFW gives no time of its own, and calls back inside `pump()`, or
    at once for a message sent to the window), and for a pad, the moment the pump read it;
  - **on the web,** the browser's own: a DOM event's `timeStamp` and a pad's `Gamepad.timestamp`, on
    `performance.now()`'s timeline, which kama's clock reads there, each held between the start of the pump before
    and the start of the pump that takes it; a size report, which no event carries, the moment the page observed it.
    A pad is read after the page's events in a pump, and a call's time is no earlier than what came before it, so a
    time is raised to the one before it where the browser's would run backwards;
  - **what the window makes takes its cause's time:** the releases and the lock given back that a `Focus` makes, the
    `Focus`'s; a pad's connect, downs, ups and disconnect, its sample's; `releaseHeld()`'s ups, a headless window's
    `PointerLock` and the pads let go by `setPadsWhenUnfocused(on: false)`, the call's;
  - **a posted event keeps the time it is posted with** (`post(event:, at:)`, `postPad(slot:, pad:, at:)`).

  A coalesced move or scroll takes the newest sample's time and a resize or scale change its last's; a `Dropped` the
  time of the first event it counts, or, while the ring overflows, that of the up it keeps before it.

- **`Mods`** are bits: `Shift`, `Control`, `Alt`, `Super`, `CapsLock` and `NumLock`, as in `(mods & Mods::Shift) != 0`.
- **`Pointer`** is a plain value, a W3C PointerEvent's fields: `id` (the mouse is 1 on every backend, Firefox's too,
  which numbers its own 0, and a pen or touch the browser numbers 1 is 0; each touch contact has its own, never reused), `kind` (`PointerKind::Mouse`, `Touch` or `Pen`), `primary`, `x`, `y`, `buttons` (a bit per
  `PointerButton`, what the window holds), `pressure` (0 to 1), `tiltX`, `tiltY` (degrees), `twist` (degrees), `width`
  and `height` (the contact's size). `Pointer.at(id:, kind:, x:, y:)` is a primary pointer of one unit, at rest, for
  `post`; `pressed(button:)` reads `buttons`.
- **`PointerButton`** is numbered as the W3C's `button` is: `Left` 0, `Middle` 1, `Right` 2, `Back` 3, `Forward` 4,
  `Eraser` 5, then `Sixth`, `Seventh` and `Eighth`. GLFW's mouse buttons translate through one table.
- **`ScrollUnit`** is `Lines` (a wheel's notches natively) or `Pixels`. Nothing converts one into the other.
- **`Key`** has 119 keys, each the DOM's `code` name with its HID id: letters, digits, the editing and navigation keys,
  F1 to F24, the keypad, the modifiers left and right, and the international keys. GLFW's key tokens translate through
  one table; a token the table does not map is `Key::Unknown`, and no two map to one `Key`.
- **The names are read and written** (WIN-25): `Key`, `PadButton`, `PadAxis` and `PointerButton` each serialize as
  their case's name, through `@generate(Serializable, Deserializable)`, so `"ArrowUp"` reads as `Key::ArrowUp` in any
  of kama's formats, and a bindings record or a rebinding screen names a control as this package does. A name no case
  has is refused, the reader listing every name (``Arrowup` is not a `Key`: expected …``), and so is a number in a
  name's place. The names are a contract, as the numbers are: a case renamed would leave a saved binding unread.

## Gamepads

Each window has 16 pad slots, 0 to 15 (`Window::PadSlots`). Natively the system's pads come from SDL3, on the web from
the browser's Gamepad API; a headless window has none of its own, and takes what a program posts. One pump of any
system window reads the system's pads once and hands each slot to every open system window, as GLFW's events are.
- **`pad(slot:) -> Gamepad`:** the pad as of the last `pump()`: `connected`, and the W3C's standard gamepad, its 17
  buttons' travel (`value(button:)`, 0 to 1) and 4 axes (`axis(axis:)`, -1 to 1, right and down positive), as the
  device reports them, with no dead zone: shaping a value (a dead zone, drift, a curve) is the consumer's. A button is
  `pressed` at `Gamepad::PressedAt`, 30 of 255 of its travel, on every backend, whatever a browser calls pressed.
- **`padAt(slot:) -> Instant`:** when the reading `pad(slot:)` shows was read, the time its events carry, held to the
  pumps and in order as they are, so a stick and a button read together share one time (WIN-28). Natively a system pad
  is read at every pump, an empty slot too, at the pump's moment; on the web at its `Gamepad.timestamp`. A reading that
  moves only a stick or a trigger makes no event and still moves it. A posted pad's is `postPad`'s `at`, and a
  release's (a focus loss, `releaseHeld`, `setPadsWhenUnfocused(on: false)`) the release's, from which it reads
  neutral. A slot no reading has reached, or one outside 0 to 15, is at the clock's start, `rawNanos` 0.
- **`PadButton`** names the face buttons by their place (`South`, `East`, `West`, `North`), as `Key` names keys: Xbox's
  A, PlayStation's Cross and Nintendo's B are each `South`. Then `LeftShoulder`, `RightShoulder`, `LeftTrigger`,
  `RightTrigger`, `Back`, `Start`, `LeftStick`, `RightStick`, `DpadUp`, `DpadDown`, `DpadLeft`, `DpadRight` and `Guide`,
  numbered as the W3C's standard gamepad. `PadAxis` is `LeftX`, `LeftY`, `RightX` and `RightY`.
- **A pad's events:** a new pad takes the lowest free slot and keeps it while it stays. Its buttons' downs and ups are
  events, the ups of a sample before its downs, each by number; its sticks and triggers' travel are state. A connect or
  a down that finds the queue full is made again by the pad's next sample; the queue keeps a slot for each held
  button's up and each pad's disconnect.
- **Focus:** while the window is unfocused a pad reads neutral and makes no button events, unless
  `WindowOptions.padsWhenUnfocused` (or `setPadsWhenUnfocused(on:)`) asks for pads in the background; turned off while
  unfocused, what the pads hold is released at once. A focus change releases the mouse's buttons, then each pad's held
  buttons slot by slot, then the keys, then says `Focus`; after a gain a button still held comes back as a down with
  the pad's next sample. `releaseHeld()` lets go of the pads too, which then read neutral until their next sample.
- **`padInfo(slot:) -> Optional<PadInfo>`:** what the system says of the pad, while the window knows one there:
  `name()`, `vendor()` and `product()` (0 where not given), `serial()` (empty where it has none), `id()` (the system's
  own name for the device; on Windows' GameInput the same for a pad across replugs and runs), `rumble()`,
  `triggerRumble()` and `mapped()`. None for an empty slot, and always for a headless window.
- **`rumble(slot:, strong:, weak:, milliseconds:) -> bool`** plays the low-frequency (`strong`) and high-frequency
  (`weak`) motors, and **`rumbleTriggers(slot:, left:, right:, milliseconds:)`** the triggers', each clamped to 0 to 1;
  all 0 stops. False with no such motor, no pad, a headless window, or pads reading neutral; a focus loss that closes
  the pads stops each rumble the window started.
- **`padRaw(slot:) -> PadRaw`:** the pad's controls as the system numbers them: up to 32 buttons, 8 axes and 4 hats
  (`button(index:)`, `axis(index:)`, `hat(index:)`, each with its count). A pad no mapping knows (`mapped()` false) has
  only this: its standard view stays at rest and its buttons make no events.
- **`Window::addPadMappings(text:) -> int32`:** mappings in SDL's text format, a mapping a line. Natively they are
  kept and applied at once and at each start of SDL, so a pad they name is mapped in its slot, and the number taken
  is returned; 0 when no system window is open (they apply when one opens), and on the web, where the browser maps.
- **`postPad(slot:, pad:, at:)`:** a sample as if the system had read it at `at`, for tests and replays, each event it
  makes at `at`. A posted `PadConnected`,
  `PadButtonDown`, `PadButtonUp` or `PadDisconnected` moves the pad as the system would: a down presses its button all
  the way. `Gamepad.neutral()` is a pad at rest, `Gamepad.disconnected()` an empty slot, and `press`, `release`,
  `setValue` and `setAxis` set one.

## NativeWindow

A window's system handles, holding its native record. It is a resource, and `Copyable`: a copy is another hold.
- **`kind() -> NativeKind`:** `None`, `Win32`, `X11`, `Wayland`, `Cocoa` or `Canvas`, saying whose handles
  `display()` and `window()` are (the module or display, and the window: an HINSTANCE and an HWND on Win32; Xlib's
  `Display*` and its `Window` on X11, which is a number and not an address, so it is the pointer's value; on Cocoa an
  `NSWindow*`, and no display, which is null).
- **`isOpen()`:** false once the window's `Window` is dropped. The handles stay valid while the `NativeWindow` lives,
  but nothing should present to the window again.
- **`framebufferSize() -> Size`:** the window's size in pixels, as `Window.framebufferSize()` gives it, as of the last
  `pump()`: what a GPU surface holding the handle configures at, so the window stays the one writer of a canvas's
  pixels. 0 × 0 once the window is closed, and for an adopted handle.
- **`NativeWindow.adopt(kind:, display:, window:)`:** the handles of a window made elsewhere. It holds nothing, so its
  maker keeps the window alive, and it is always open.

## Plain values

- **`Size`:** `width` and `height`, made memberwise: `Size.of(width:, height:)`.

## What each backend does that the others do not

- **Pointers, natively: a mouse alone.** GLFW reports no touch or pen (WIN-11): the mouse is pointer 1, primary, one
  unit across, its enter and leave from GLFW's cursor-enter callback.
- **Text, natively: GLFW's char callback.** GLFW 3.5.1 joins a `WM_CHAR` surrogate pair and drops a lone one, but hands
  `WM_UNICHAR`'s value, which an input method may send, on unchecked; the seam passes no value that is no Unicode
  scalar value, so such a key types nothing, as on the web. On macOS GLFW would never return from text that holds a
  lone surrogate, so the package takes it out first and the rest of the text types.
- **The web:**
  - **Keys and pointers are the canvas's while it has the focus.** Keys typed in the page's text field beside it are
    the page's; a pointer down on the canvas focuses it, and holds the pointer until its up (pointer capture), as a
    native window captures the mouse. Clicking elsewhere on the page takes the keys away, as clicking another window
    does natively.
  - **The window takes from the page:** the default of every key `Key` names (Tab, F1 to F24, Space and the arrows
    included; Ctrl+S is the program's), a pointer down's, the context menu's and the wheel's over the canvas. A key
    `Key` does not name is left to the page. The browser keeps the few chords no page can take (Ctrl+W, Ctrl+T), and
    keyboard page zoom does not work while the canvas has the focus.
  - **`Text` comes from a keydown's `key`:** one printable character, typed with neither Control nor Meta unless
    AltGraph made it; a dead key and an IME's types nothing yet (WIN-5). A `key` that is a lone surrogate, which a
    page's own event can carry, types nothing.
  - **Escape while locked is the browser's:** it gives the lock back, and the program sees no Escape.
  - **A tab switch while locked:** the browser gives the lock back before the blur, so `PointerLock(false)` comes
    before the focus change's ups, not after them as natively.
  - **No `CloseRequested`:** a page's close never waits for the program. Its visibility is `std::app`'s `Suspended`.
  - **A wheel's unit is the browser's** (`Pixels` in Chromium; `Lines` where a browser says lines), and a page's worth
    is the canvas's height in pixels.
- **Pads, natively: SDL3, on Windows and Linux** (macOS with WIN-12). Its gamepad subsystem runs alone beside GLFW's
  windows, starting with the first system window and stopping with the last. A pad reports in the background; the
  window's rule decides what it reads. SDL never takes the program's Ctrl+C.
  - **Windows:** GameInput where Microsoft's runtime (1.1 or newer) is installed and XInput where it is not; while
    GameInput is usable XInput is off, since SDL 3.4 with both adds a replugged pad twice (the stopgap, WIN-23).
  - **Linux:** the kernel's input events (`/dev/input/event*`), and `/dev/hidraw*` for the pads SDL has a driver of its own
    for. Pads are found through udev, or by watching `/dev/input` where there is no udev library. What the user may not
    open is no pad: a desktop's login gives its user the pads, and a service or a container may have none. `PadInfo.id`
    is the device's path, which another pad may take once it is gone.
- **Pads on the web: the Gamepad API.** A browser lists no pad until the user presses one with the page focused. A
  slot is the pad's browser index. A pad's `id` is its name, its vendor and product read from it where Chromium or
  Firefox writes them, with no serial, no device id and no hats. Chromium gives no pad input while the page is unfocused
  or hidden; Firefox gives it while the page is visible. Rumble is the actuator's `dual-rumble` and `trigger-rumble`
  (Chromium, Safari); Firefox has none. A pad the browser does not map is read raw.
- **Held keys and buttons: nothing.** Every backend gives the same events. GLFW releases the keys and buttons it holds
  itself, after the focus callback and only on a loss, each with mods 0; the window has released them by then, so each
  of those ups is dropped (measured on GLFW 3.5.1, AGENTS.window.md item 5). A browser sends no `keyup` after a blur.

## Tests

`tools/test.sh` is the gate. It runs:
- `kama check` on the package and its tests;
- `tools/check-glfw.sh`: no manifest names GLFW but by the vendored tree's paths, and every GLFW header the package's C,
  the tests' and GLFW's units for the host reach, preprocessed as kama's build looks, is in `third_party/`, never a
  system GLFW's;
- `tests/`, one program, natively, debug and release: 313 cases. They cover:
  - the queue's order, coalescing and drops on a headless window;
  - what is held, on a headless window (`tests/src/held.kama`): the pairing of ups and downs, `Key::Unknown`, the
    release's order and bits, the room kept for ups in a full ring, a replayed stream, and `releaseHeld`;
  - pointer events, on a headless window (`tests/src/pointers.kama`): coalescing per pointer, the buttons and a mouse's
    pressure the window says a pointer holds, a pen's fields, pairing per pointer and button, cancels, a focus change
    cancelling contacts in the order they went down, 16 pointers held at once, the room kept for a cancel, and
    scrolls by unit;
  - GLFW's own focus path on a hidden system window, driven by the system's own events sent to it, so it never takes the focus:
    GLFW's ups after the focus callback dropped, a key released once, either way;
  - the plain values;
  - the times (`tests/src/times.kama`), on a headless window: a posted time kept as given; the newest sample's time
    for a coalesced move or scroll and the last for a resize; a full ring's events each at their own and its
    `Dropped` at the first it counts; the up the ring keeps before its `Dropped`; a focus loss's releases, a touch's
    cancel and the lock it gives back at the `Focus`'s time; a posted pad's events at its sample's; a pad's reading at
    its events' time (`padAt`), a reading that moves only a stick too, a release's at the release's, a posted one
    after a call at its own, and a slot no reading reached, or past the slots, at 0; and a call's releases and lock at
    the call's time. Natively, on a hidden window driven by the system's own events, a key, typed text, a
    mouse move, the wheel, a close request, a resize and a focus loss each at the moment its callback ran, the leave
    Windows posts after a move at the pump's, and a system pad, its reading and an empty slot's at the moment the pump
    read it, its events at exactly its reading's;
  - the scalar values (`tests/src/scalar.kama`), on a hidden window driven by the system's own events, each end alone: a
    surrogate, a value one past U+10FFFF and the largest `WM_UNICHAR` carries put no `Text` record in the ring, read
    in C before the program reads it, while U+10FFFF and U+E000 do; through the whole path, such a value types nothing
    and the program goes on, and U+1F600 types; and a record of such a value put into the ring past the seam is
    skipped, the next event coming out; and on macOS a text with half a pair in it types every whole character around;
  - the names (`tests/src/names.kama`): every `Key`, `PadButton`, `PadAxis` and `PointerButton` read from its name and
    written as it, against a table of names and numbers in the test, a misspelling of each refused with the names
    listed, and a key's number refused in its name's place;
  - the GLFW key table, swept through the externed translator (118 keys mapped, none twice), and its button table;
  - the native record's count, read through the seam's `winseam_live_records()`: a handle outliving its window and
    reading it as closed, copies, either drop order, and an adopted handle;
  - a handle's pixel size: the window's while it is open, 0 × 0 closed or adopted;
  - a system window, and its handle outliving it, still a window and hidden, and its handle's pixel size through a
    resize the system makes, through the tests' own hooks on each system (Win32, X11, Cocoa);
  - the options: an unfocused window shown without taking the foreground, and, on hidden windows read through GLFW's
    `FOCUS_ON_SHOW`, an unfocused open asking for no focus and a plain open after it asking for the focus again, and
    `openIn` opening a system window, its canvas unused;
  - pads on a headless window (`tests/src/pads.kama`): connects, downs and ups, the threshold, a disconnect's release,
    the focus release's order, neutral while unfocused and after a release, pads in the background, posted pad events,
    the slots, and the room kept in a full ring;
  - the system's pads natively (`tests/src/systempads.kama`), with the system's read replaced for the whole run so no
    case depends on the pads plugged in: one pump filling every system window, `padInfo`, rumble and its refusals and
    stops (the focus given and taken by window messages), and SDL's own path through SDL's virtual pads: the standard
    layout, rumble reaching SDL, the slots, the shipped database, a pad read raw and mapped in place, a remapping, and
    mappings kept across SDL's restarts.

  The system windows are skipped when `KAMA_WINDOW_NO_DISPLAY` is set. **A test run never takes the keyboard:** every
  window it shows opens with `focused: false` (`tests/src/quiet.kama`), only after the hidden cases have passed, and
  the program shows no more once one has taken the foreground;
- the same program under node: 204 cases, the headless ones, the DOM key table, and checks that opening a window
  refuses with no page.
- the same program built for the web with its own page, `tests/web/shell.html`, in every browser `tools/browsers.mjs`
  finds (`KAMA_BROWSER` names one): Edge and Chrome as installed, and the pinned Firefox and Chrome for Testing, each
  headless under `kama run --target WASM --scale 1.5 --window 1280x1024`, every case run: 355 in Chromium, and 356 in
  Firefox, which checks one of its differences twice (below). Beside the headless ones (`tests/src/web.kama`):
  - the DOM key table, every key `Key` names against its DOM code, and none other (`tests/src/keys_web.kama`);
  - the browser's times (`tests/src/times.kama`): a key, its text, a pointer, two wheels coalesced, a size report, a
    blur and a focus each at its own time, two keys 30 ms apart keeping the gap, a page older than 4.3 s so a time fills both halves of
    the record, an event taken after a call no earlier than the call, and a pad's `Gamepad.timestamp`: kept between
    the pumps, held to the pump before when stale and to its pump when later, and raised to a key's taken before it,
    `padAt` with it, and a reading that moves only a stick at its own;
  - a window on `#canvas`: its sizes at a scale of 1.5, what it sets on the canvas and gives back at close, focus,
    keys and the defaults taken, text, the window's own repeat, a blur's release, the page's field kept apart,
    pointers in the content box, chorded buttons, a touch's cancel, a pen's fields, the wheel's units, the page's
    queue past its cap, the cursor, a canvas refused as a window twice, and what follows a size report (a new ratio, new
    pixels alone, a new CSS size); dispatched as DOM events, in-process;
  - the scalar values (`tests/src/scalar.kama`), each end alone: the page's `typed` reading nothing from a `key` that
    is a lone surrogate, high or low, and a pair's scalar value; a page's key event with such a `key` giving its down and
    up and no `Text`, and a pair typing U+1F600; and a `Text` record of such a value put into the page's queue past
    `typed` skipped, the next coming out;
  - `openIn`: its refusals, two canvases as two windows each with its own queue, a canvas's own tabindex kept, and a
    canvas the page lays out (`sizedByPage`);
  - the page's pads through a `navigator.getGamepads` of the tests' own (`tests/src/webpads.kama`): a slot by its
    browser index, the browser's values untouched and its `pressed` overruled at 30 of 255, Chromium's and Firefox's
    vendor and product, a pad the browser does not map read raw, rumble through the actuator, the focus release and the
    actuator's reset, and disconnects;
  - `sizedByPage` on canvases the page does not size (WIN-21): one with no CSS size, one sized by its attributes alone
    and one filling a parent sized by its children, each refused in the words below and left with its pixels and
    styles as they were, and still a window without `sizedByPage`; one sized by its width alone and one by its height
    alone, each opened at its layout;
  - then, as an App between frames: a resize from the ResizeObserver, and the browser's own input, which `kama run`'s
    runner makes as the user's (`std::app::runner`'s `input(steps:)`): a click, keys, a key let go on the canvas after
    it was pressed in the field, a drag released outside the canvas, a touch drag, a wheel over the canvas (a `Scroll`
    in pixels, the page not scrolled), pointer lock at a click, a locked move, Escape, and no lock after the browser
    gave it back, with a window on a canvas the page sizes on one axis open throughout, which must hold still (at least
    30 frames).

  **What Firefox's made input does differently, the run tells the program** (`tools/test.sh`'s `legDifferences`, after
  `--`), and each is a case of its own: a made move under pointer lock is measured from the pointer Firefox re-centred,
  so only its motion is checked; a locked pointer is held at a whole device pixel; and a made Escape keeps the lock and
  reaches the page as a key, so the program gives the lock back itself. A scale case at any scale but 1.5 is skipped,
  saying so, and `tools/test.sh` fails a browser's run that skips any case. Skipped, and said so, with no browser,
  `emcc` or `node`.
