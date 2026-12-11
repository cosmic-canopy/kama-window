# Gaps found in kama, from building @kama/window

What this package hits in kama. Each entry is reduced to the smallest program that shows it and **run** on the version
it names. Never edit `../kama` from here: this file is how kama hears about it, relayed by the owner.

**Current compiler:** kama 0.9.1126+gbe2d5e8c (`.kama-version`, 2026-12-11).

Ids are `KWIN-<n>` and are permanent. **Next id: KWIN-5**

## Open

None.

## Closed

A closed entry keeps one line here; its whole text and repro are in this file's history.

- **KWIN-2: a wheel step at a fractional position was refused by Firefox.** Found 2026-12-11 on 0.9.1111, fixed in
  0.9.1125 by kama KR-508 (`66175300`): the runner rounds a wheel's place to the nearest pixel. The workaround is
  retired: `tests/src/web.kama` hands the wheel the place it mapped, and Firefox makes it.
- **KWIN-3: Chromium refused pointer lock to the page `kama run` opened.** Found 2026-12-11 on 0.9.1111, fixed in
  0.9.1122 by kama KR-509 (`c3a88f3c`): an input run's page is made over the protocol, as the retired driver made it.
  Every lock case passes in Chrome for Testing with no patch.
- **KWIN-4: headless Firefox on macOS lost the page's focus a second and a half in.** Found 2026-12-11 on 0.9.1111,
  fixed in 0.9.1123 by kama KR-510 (`976449a9`): the runner gives the page the focus before each request. Every case
  passes in Firefox with no patch, its three differences of made input unchanged (AGENTS.window.md item 12).
- **KWIN-1: writing an `extern value`'s `InlineArray` field passed `kama check` and failed in C.** Found 2026-11-12 on
  0.9.911, fixed in 0.9.928 by kama KR-379 (`94b8025b`): an element write, a whole write and a whole read all build
  and run (kyoten's `.scratch/win4-gamepads/gap-extern-array-928/`). The workaround is retired: `Window.pad` assigns
  each array whole, and `Window.postPad` hands the seam a `winseam_pad` (`winseam_pad_sample`), so `winseam_pad_post`
  is gone.
