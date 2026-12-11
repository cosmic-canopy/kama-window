# Vendored by tools/vendor-glfw.sh. Do not edit: run the script.

GLFW 3.5.1 (https://github.com/glfw/glfw/archive/refs/tags/3.5.1.tar.gz, SHA-256 5234f4f29473e9a06bc7847d8371858dd135d38466eeeaa652fdc9f8f9ff0c20), zlib/libpng license (`LICENSE.md`): its two public headers, and
the 54 files of `src/` that its `src/CMakeLists.txt` names for the backends built, byte for byte.

Each backend's sources compile through `../glfw-config/<backend>/`, a unit per source that gives it the defines GLFW's
CMake build gives it, gated on its OS:
- `win32`, Windows: 21 sources, defining `_GLFW_WIN32`, `UNICODE`, `_UNICODE`;
- `x11`, Linux: 23 sources, defining `_GLFW_X11`, `_DEFAULT_SOURCE`. Wayland is not built yet (WIN-12);
- `cocoa`, macOS: 21 sources, defining `_GLFW_COCOA`.

The win32 backend was checked against CMake's own build of it, on Windows: the same sources, with the same defines.
