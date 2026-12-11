#!/bin/sh
# vendor-glfw.sh — GLFW, vendored (AGENTS.package.md, "Vendoring a C library"; ROADMAP_DETAIL.md § WIN-14), so a
# consumer installs no GLFW on any native target, and Windows links no MSYS2 library.
#
# It owns third_party/glfw/ and third_party/glfw-config/, and the entries of kama.json's `csources` array under them
# (fenced by its own `"csources": [` line and the `],` that closes it). Every other entry is kept as written; GLFW's
# stand where the first of them stood, or, the first time, after the package's own C and before any other vendored
# library's, so tools/vendor-sdl.sh, which appends its own, leaves them where they are. Nothing it writes is
# hand-edited: upgrading is a change to the constants below, a run, a read of the diff, and a version bump of the
# package.
#
# THE LISTS ARE UPSTREAM'S, read out of the tarball's src/CMakeLists.txt block by block, as friendly-fire-department's
# tools/vendor-glfw.sh reads its 3.4 (3.5 renamed cocoa_time.c macos_time.c), each file and define tagged with its block:
#
#   add_library(glfw …)                          every backend
#   if (APPLE) / elseif (WIN32) / else()         the OS's time, thread and module code
#   if (GLFW_BUILD_COCOA)                        macOS's backend, Cocoa
#   if (GLFW_BUILD_WIN32)                        Windows' backend, Win32 (two blocks: its sources, then UNICODE)
#   if (GLFW_BUILD_X11)                          Linux's backend, X11
#   if (GLFW_BUILD_X11 OR GLFW_BUILD_WAYLAND)    Linux's poll and joystick code
#   if (CMAKE_SYSTEM_NAME STREQUAL "Linux")      Linux's _DEFAULT_SOURCE
#
# Wayland is not built: X11 first, Wayland with WIN-12 (the owner, 2026-12-11), so a Wayland desktop opens the window
# through XWayland. The structure is read from column 0: every block taken is top-level, and a nested `if` is collected
# with its block (the X11-or-Wayland block's Linux `if`, which is Linux either way). The host's own backend is then
# checked against CMake's own build of it, the way msys2 and Homebrew build it: the same sources, with the same defines.
#
# THE DEFINES ARE NEVER IN cflags. A dependency's cflags reach every translation unit of its consumer's build
# (AGENTS.package.md), and `UNICODE` there would turn every Windows API name in the consumer's C into its wide one. So
# each source gets a unit of its own, third_party/glfw-config/<backend>/<file>, which defines its backend's macros and
# includes the pristine source, and is gated on its OS. The source then finds its own headers beside it, and GLFW's
# src/, whose header names are the most generic there are (internal.h, platform.h, mappings.h), is on no include path
# of anyone's. A config folder holds only those units, no header, so the `-iquote` kama gives it shadows nothing.
#
# Runs in a POSIX shell with curl, sha256sum (or shasum), tar, cmake, ninja and a C compiler (clang): msys2 UCRT64 on
# Windows, where the package's Win32 half was measured; the same run on Linux or macOS checks that host's backend.
set -eu

GLFW_VERSION=3.5.1
# GitHub's tag tarball, as Homebrew's glfw formula and msys2's PKGBUILD both pin it, by this same SHA-256 (2026-12-11).
GLFW_SHA256=5234f4f29473e9a06bc7847d8371858dd135d38466eeeaa652fdc9f8f9ff0c20
GLFW_URL="https://github.com/glfw/glfw/archive/refs/tags/$GLFW_VERSION.tar.gz"

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fail() { echo "vendor-glfw: $1" >&2; exit 1; }
sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
# A path as the host's tools write it: msys2's cmake and ninja name files C:/…, never /c/….
native() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }

curl -fsSL -o "$WORK/glfw.tar.gz" "$GLFW_URL" || fail "could not download $GLFW_URL"
[ "$(sha256 "$WORK/glfw.tar.gz")" = "$GLFW_SHA256" ] || fail "glfw.tar.gz is not the file pinned: its SHA-256 is not $GLFW_SHA256"
tar -xzf "$WORK/glfw.tar.gz" -C "$WORK"
SRC="$WORK/glfw-$GLFW_VERSION"
[ -f "$SRC/src/CMakeLists.txt" ] || fail "the tarball has no glfw-$GLFW_VERSION/src/CMakeLists.txt"

# Every file and define the blocks above name, as `<block> file <name>` and `<block> define <NAME>`, in upstream's
# order. A token with `${` in it is one of the two public headers, copied from include/ apart.
awk '
  function take(line,   n, i, t, toks) {
    n = split(line, toks, /[[:space:]()]+/)
    for (i = 1; i <= n; i++) {
      t = toks[i]; gsub(/"/, "", t)
      if (t == "" || t ~ /\$\{/) continue
      if (kind == "file" && t ~ /\.(c|m|h)$/) print blk, "file", t
      else if (kind == "define" && t != "PRIVATE" && t ~ /^[A-Za-z_][A-Za-z0-9_]*$/) print blk, "define", t
    }
  }
  /^add_library\(glfw /                            { blk = "all"; kind = "file"; on = 1; chain = ""
                                                     sub(/^add_library\(glfw[[:space:]]+\$\{GLFW_LIBRARY_TYPE\}/, "") }
  /^if \(APPLE\)$/                                 { blk = "macos";   chain = "os"; next }
  /^elseif \(WIN32\)$/ && chain == "os"            { blk = "windows"; next }
  /^else\(\)$/ && chain == "os"                    { blk = "unix";    next }
  /^else/                                          { blk = "";        next }
  /^if \(GLFW_BUILD_COCOA\)$/                      { blk = "cocoa";   chain = ""; next }
  /^if \(GLFW_BUILD_WIN32\)$/                      { blk = "win32";   chain = ""; next }
  /^if \(GLFW_BUILD_X11\)$/                        { blk = "x11";     chain = ""; next }
  /^if \(GLFW_BUILD_X11 OR GLFW_BUILD_WAYLAND\)$/  { blk = "x11wl";   chain = ""; next }
  /^if \(CMAKE_SYSTEM_NAME STREQUAL "Linux"\)$/    { blk = "linux";   chain = ""; next }
  /^if /                                           { blk = "";        chain = ""; next }
  /^endif\(\)/                                     { blk = "";        chain = ""; next }
  blk != "" && blk != "all" && /target_sources\(glfw PRIVATE/             { on = 1; kind = "file";   sub(/.*PRIVATE/, "") }
  blk != "" && blk != "all" && /target_compile_definitions\(glfw PRIVATE/ { on = 1; kind = "define"; sub(/.*PRIVATE/, "") }
  on { take($0); if ($0 ~ /\)/) on = 0 }
' "$SRC/src/CMakeLists.txt" > "$WORK/tagged"

# backend, the blocks it takes, the OS it is gated on.
BACKENDS="win32:all,windows,win32:OS_WINDOWS x11:all,unix,x11,x11wl,linux:OS_LINUX cocoa:all,macos,cocoa:OS_MACOS"
# What one backend takes of kind <file|define>, each once, in upstream's order.
taken() {
  awk -v blocks="$2" -v kind="$3" 'BEGIN { n = split(blocks, b, ","); for (i = 1; i <= n; i++) want[b[i]] = 1 }
    ($1 in want) && $2 == kind && !seen[$3]++ { print $3 }' "$WORK/tagged"
}
for spec in $BACKENDS; do
  backend=${spec%%:*}; rest=${spec#*:}; blocks=${rest%%:*}
  taken "$backend" "$blocks" file > "$WORK/$backend.files"
  taken "$backend" "$blocks" define > "$WORK/$backend.defines"
  grep -E '\.(c|m)$' "$WORK/$backend.files" > "$WORK/$backend.sources" || true
  [ -s "$WORK/$backend.sources" ] || fail "src/CMakeLists.txt's blocks name no source for $backend: the script misread them"
  grep -qx "_GLFW_$(echo "$backend" | tr a-z A-Z)" "$WORK/$backend.defines" \
    || fail "src/CMakeLists.txt's blocks name no _GLFW_ define for $backend: the script misread them"
done

# The host's backend, checked against CMake's own build of it: GLFW's defaults, but static and with Wayland off, as
# above. Its compile commands name the same sources, and each carries the same defines but the build type's NDEBUG.
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) host=win32; hostname=Windows ;;
  Darwin) host=cocoa; hostname=macOS ;;
  Linux) host=x11; hostname=Linux ;;
  *) fail "no backend of GLFW's is this package's on $(uname -s)" ;;
esac
cmake -S "$SRC" -B "$WORK/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=clang -DBUILD_SHARED_LIBS=OFF \
  -DGLFW_BUILD_EXAMPLES=OFF -DGLFW_BUILD_TESTS=OFF -DGLFW_BUILD_DOCS=OFF -DGLFW_INSTALL=OFF -DGLFW_BUILD_WAYLAND=OFF \
  > "$WORK/configure.log" 2>&1 || { tail -20 "$WORK/configure.log" >&2; fail "GLFW's configure failed"; }
MSRC=$(native "$SRC")
ninja -C "$WORK/build" -t commands glfw | tr -d '\r' | grep -E -- " -c [^ ]*$MSRC/src/" > "$WORK/commands" || true
[ -s "$WORK/commands" ] || fail "CMake's build of $host compiles no source of the tarball's: the script misread its commands"
sed -E "s|.* -c [^ ]*$MSRC/src/([^ ]+)\$|\\1|" "$WORK/commands" | sort > "$WORK/cmake.sources"
sort "$WORK/$host.sources" > "$WORK/read.sources"
diff "$WORK/read.sources" "$WORK/cmake.sources" > "$WORK/sources.diff" \
  || { cat "$WORK/sources.diff" >&2; fail "the sources read for $host (<) are not the ones CMake's build compiles (>)"; }
while IFS= read -r line; do
  printf '%s\n' "$line" | tr ' ' '\n' | sed -n 's/^-D//p' | grep -vx NDEBUG | sort | paste -sd' ' -
done < "$WORK/commands" | sort -u > "$WORK/cmake.defines"
sort "$WORK/$host.defines" | paste -sd' ' - > "$WORK/read.defines"
diff "$WORK/read.defines" "$WORK/cmake.defines" > "$WORK/defines.diff" \
  || { cat "$WORK/defines.diff" >&2; fail "the defines read for $host (<) are not the ones CMake's build gives every source (>)"; }

# The tree, pristine: the license, the public headers, and the src/ files any backend takes.
rm -rf "$ROOT/third_party/glfw" "$ROOT/third_party/glfw-config"
mkdir -p "$ROOT/third_party/glfw/include/GLFW" "$ROOT/third_party/glfw/src"
cp "$SRC/LICENSE.md" "$ROOT/third_party/glfw/LICENSE.md"
cp "$SRC/include/GLFW/glfw3.h" "$SRC/include/GLFW/glfw3native.h" "$ROOT/third_party/glfw/include/GLFW/"
for spec in $BACKENDS; do cat "$WORK/${spec%%:*}.files"; done | sort -u > "$WORK/files"
while IFS= read -r f; do cp "$SRC/src/$f" "$ROOT/third_party/glfw/src/$f"; done < "$WORK/files"

# A unit per source per backend, and the csources entries naming them, in upstream's order.
: > "$WORK/entries"
for spec in $BACKENDS; do
  backend=${spec%%:*}; gate=${spec##*:}
  mkdir -p "$ROOT/third_party/glfw-config/$backend"
  while IFS= read -r f; do
    {
      echo "// Written by tools/vendor-glfw.sh: GLFW $GLFW_VERSION's src/$f, with the defines its CMake build gives the $backend"
      echo "// backend's sources (src/CMakeLists.txt). Do not edit: run the script."
      sed 's/.*/#define & 1/' "$WORK/$backend.defines"
      echo "#include \"../../glfw/src/$f\""
    } > "$ROOT/third_party/glfw-config/$backend/$f"
    printf '{ "path": "third_party/glfw-config/%s/%s", "compileFor": ["%s"] }\n' "$backend" "$f" "$gate" >> "$WORK/entries"
  done < "$WORK/$backend.sources"
done

summary() { # backend
  echo "$(wc -l < "$WORK/$1.sources" | tr -d ' ') sources, defining $(sed 's/.*/`&`/' "$WORK/$1.defines" | paste -sd, - | sed 's/,/, /g')"
}
cat > "$ROOT/third_party/glfw/VENDORED.md" <<EOF
# Vendored by tools/vendor-glfw.sh. Do not edit: run the script.

GLFW $GLFW_VERSION ($GLFW_URL, SHA-256 $GLFW_SHA256), zlib/libpng license (\`LICENSE.md\`): its two public headers, and
the $(wc -l < "$WORK/files" | tr -d ' ') files of \`src/\` that its \`src/CMakeLists.txt\` names for the backends built, byte for byte.

Each backend's sources compile through \`../glfw-config/<backend>/\`, a unit per source that gives it the defines GLFW's
CMake build gives it, gated on its OS:
- \`win32\`, Windows: $(summary win32);
- \`x11\`, Linux: $(summary x11). Wayland is not built yet (WIN-12);
- \`cocoa\`, macOS: $(summary cocoa).

The $host backend was checked against CMake's own build of it, on $hostname: the same sources, with the same defines.
EOF

# kama.json's csources: GLFW's entries regenerated, where they stood, every other entry kept.
KJ="$ROOT/kama.json"
grep -q '^  "csources": \[$' "$KJ" || fail 'kama.json has no `  "csources": [` line of its own'
grep -q '"third_party/glfw/include"' "$KJ" || fail 'kama.json has no `cincludes` entry for third_party/glfw/include'
awk -v list="$WORK/entries" '
  function out(s) { printf "%s%s", (n++ ? ",\n" : ""), s }
  function ours() { if (done) return; while ((getline f < list) > 0) out("    " f); done = 1 }
  /^  "csources": \[$/ { print; inside = 1; next }
  inside && /^  \],?$/ { ours(); printf "\n"; print; inside = 0; next }
  inside && /third_party\/glfw(-config)?\// { ours(); next }
  inside && /third_party\// { ours() }
  inside { sub(/,$/, ""); out($0); next }
  { print }
' "$KJ" > "$WORK/kama.json"
mv "$WORK/kama.json" "$KJ"
echo "vendor-glfw: GLFW $GLFW_VERSION, $(wc -l < "$WORK/files" | tr -d ' ') files; win32 $(summary win32); x11 $(summary x11); cocoa $(summary cocoa); $host checked against CMake's build"
