# @kama/window

A window and its events, for [kama](https://kama-lang.org): several windows and a headless mode, one coalescing event
queue, physical keys and text, an explicit `pump()`, and gamepads.

**Status (0.1.1):** a system window on Windows and on Linux (X11), whose native handles a GPU surface is made from; the
page's canvas on the web; and a headless window on every target. On macOS a system window opens and gives its events,
but answers no native handles yet (WIN-12). Gamepads on Windows, Linux and the web.
[SPEC.md](SPEC.md) is what it is, and [ROADMAP.md](ROADMAP.md) what comes next. Natively it compiles GLFW 3.5.1,
vendored, so a program installs no GLFW (on Linux, building needs X11's development headers); and on Windows and Linux
SDL3's gamepad subsystem, vendored. The design is kama's (its `docs/ROADMAP_DETAIL.md` § 8, KR-26), and kyoten builds it as
its first consumer.

Licensed under either of [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option. The vendored libraries
keep their own licenses, each in its tree: GLFW's zlib/libpng license (`third_party/glfw/LICENSE.md`,
`third_party/glfw/VENDORED.md`), and SDL's, SDL_GameControllerDB's and GameInput's header's, zlib, zlib and MIT
(`third_party/VENDORED.md`).
