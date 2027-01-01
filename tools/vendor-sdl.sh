#!/bin/sh
# vendor-sdl.sh — SDL3's gamepad backend and Microsoft's GameInput header, vendored (AGENTS.package.md, "Vendoring a C
# library"; ROADMAP_DETAIL.md § WIN-4, its decisions 1 and 9 and the rule applied after them).
#
# It runs on each system SDL is vendored for, and writes that system's half: third_party/sdl-config/<system>/ and that
# system's `third_party/sdl/` and `third_party/sdl-db/` entries of kama.json's `csources` array (fenced by its own
# `"csources": [` line and the `],` that closes it). Every other entry in it is kept as written, another system's too.
# It owns third_party/sdl/, third_party/sdl-db/ and third_party/VENDORED.md, which every run writes whole for every
# system, from the files each lists (`sdl-config/<system>/files.txt`), and third_party/gameinput/, which a Windows run
# writes. Nothing it writes is hand-edited: upgrading is a change to the constants below, a run on each system, a read of
# the diff, and a version bump of the package. The gate fails until each system's half is the same SDL's.
#
# SDL is configured as WIN-4 measured it: static; audio, video, camera, dialogs and the tray off. The disabled
# subsystems' stubs still compile, since SDL's dynamic API refers to every public function. The sources copied are
# exactly the ones a configuration compiles, and the headers exactly the ones they include (ninja's record of the
# compiler's own dependency lists), byte for byte. The headers a configuration generates in its build folder and the
# sources reach, `SDL_build_config.h` and `SDL3/SDL_revision.h`, are kept for each system, with clang, the compiler kama
# drives; one the script does not know fails it, so none is left to a system SDL's copy (msys2's sdl3 package supplied
# SDL_revision.h on one machine, and CI's Windows runner, with none, built nothing).
#
# - Windows, in msys2 UCRT64 (curl, sha256sum, tar, unzip, cmake, ninja, clang, cygpath): GameInput on. SDL's CMake
#   looks for GameInput's header by compiling it as C, which the header refuses (`#error GameInput requires C++`), so
#   the check's answer is given (SDL's Visual Studio build uses `__has_include`).
# - Linux (curl, sha256sum, tar, cmake, ninja, clang): udev and hidraw on, both opened when the program runs; D-Bus,
#   IBus, libusb and io_uring off. `<libudev.h>` is csrc/udev/'s, so its development package is never needed, and the
#   library's name is given, since CMake looks for that package's link. What a C library has gained lately is answered
#   no, as a game may be built on an older one: strlcpy and its like came with glibc 2.38, and SDL has its own.
# - macOS comes with WIN-12, configured on a Mac.
set -eu
LC_ALL=C   # one order for the lists, whatever the system's locale
export LC_ALL

SDL_VERSION=3.4.18
SDL_SHA256=9c75cf16330322c217dedd2e0609f1124f1b54b8633e763467b4684d0f4334a3
SDL_URL="https://github.com/libsdl-org/SDL/releases/download/release-$SDL_VERSION/SDL3-$SDL_VERSION.tar.gz"
GAMEINPUT_VERSION=3.5.283
GAMEINPUT_SHA256=b5988cb8ff9d7009b6ddf6ad4e3ff87e91b00cc17ffcd5d628dabc21c208f100
GAMEINPUT_URL="https://api.nuget.org/v3-flatcontainer/microsoft.gameinput/$GAMEINPUT_VERSION/microsoft.gameinput.$GAMEINPUT_VERSION.nupkg"
# SDL_GameControllerDB, the pads' mappings (WIN-4, decision 3): each system's lines, shipped and loaded at each
# start of SDL.
GCDB_COMMIT=c0f11d40b91f57853ce9714c703e119d8243f91c
GCDB_SHA256=a2299ef257b68c62b9fcce39fc59b5fb3a5a7068214f766a96c21595b55a11c3
GCDB_LICENSE_SHA256=97f35b302b361680ec1e891e95d2d52097bb95abff361434916d99dc1305f127
GCDB_URL="https://raw.githubusercontent.com/mdqinc/SDL_GameControllerDB/$GCDB_COMMIT"

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fail() { echo "vendor-sdl: $1" >&2; exit 1; }
# A path as cmake and clang name it: on Windows with its drive, as msys2's tools do not.
native() { if command -v cygpath > /dev/null; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }

# The systems SDL is vendored for, in the order kama.json lists them, and the build flag each is gated by.
SYSTEMS="windows linux"
flag_of() { case "$1" in windows) echo OS_WINDOWS ;; linux) echo OS_LINUX ;; *) fail "no build flag for $1" ;; esac; }
platform_of() { case "$1" in windows) echo Windows ;; linux) echo Linux ;; *) fail "no platform of SDL's for $1" ;; esac; }
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) SYSTEM=windows ;;
  Linux) SYSTEM=linux ;;
  *) fail "SDL is vendored for Windows and Linux so far, each on its own system" ;;
esac

fetch() {   # url, sha256, file
  curl -fsSL -o "$WORK/$3" "$1" || fail "could not download $1"
  echo "$2  $WORK/$3" | sha256sum -c - >/dev/null 2>&1 || fail "$3 is not the file pinned: its SHA-256 is not $2"
}
fetch "$SDL_URL" "$SDL_SHA256" sdl.tar.gz
fetch "$GCDB_URL/gamecontrollerdb.txt" "$GCDB_SHA256" gamecontrollerdb.txt
fetch "$GCDB_URL/LICENSE" "$GCDB_LICENSE_SHA256" gamecontrollerdb-LICENSE
tar -xzf "$WORK/sdl.tar.gz" -C "$WORK"
SRC="$WORK/SDL3-$SDL_VERSION"

# Configure and build once, to learn what the configuration compiles and what that includes.
case "$SYSTEM" in
  windows)
    fetch "$GAMEINPUT_URL" "$GAMEINPUT_SHA256" gameinput.nupkg
    mkdir -p "$WORK/gameinput"
    unzip -q "$WORK/gameinput.nupkg" 'native/include/GameInput.h' -d "$WORK/gameinput"
    GAMEINPUT_H="$WORK/gameinput/native/include"
    DRIVER=gameinput
    set -- -DHAVE_GAMEINPUT_H=1 "-DCMAKE_CXX_FLAGS=-I$(cygpath -m "$GAMEINPUT_H")" ;;
  linux)
    DRIVER='hidapi linux'
    set -- -DSDL_UNIX_CONSOLE_BUILD=ON -DSDL_DBUS=OFF -DSDL_IBUS=OFF -DSDL_HIDAPI_LIBUSB=OFF -DSDL_LIBURING=OFF \
      -DSDL_LIBUDEV=ON -DUDEV_LIB=libudev.so.1 "-DCMAKE_C_FLAGS=-I$ROOT/csrc/udev" \
      -DLIBC_HAS_STRLCPY=0 -DLIBC_HAS_STRLCAT=0 -DLIBC_HAS_WCSLCPY=0 -DLIBC_HAS_WCSLCAT=0 ;;
esac
BUILD="$WORK/build"
cmake -S "$SRC" -B "$BUILD" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
  -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TEST_LIBRARY=OFF -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF \
  -DSDL_AUDIO=OFF -DSDL_VIDEO=OFF -DSDL_CAMERA=OFF -DSDL_DIALOG=OFF -DSDL_TRAY=OFF \
  "$@" > "$WORK/configure.log" 2>&1 \
  || { tail -20 "$WORK/configure.log" >&2; fail "SDL's configure failed"; }
grep -q "Joystick drivers:.*$DRIVER" "$WORK/configure.log" || fail "SDL configured without its $DRIVER driver"
if [ "$SYSTEM" = linux ]; then
  CONFIG="$BUILD/include-config-release/build_config/SDL_build_config.h"
  grep -q '^#define HAVE_LIBUDEV_H 1' "$CONFIG" || fail "SDL configured without udev, and so without hidraw"
  if grep -E '^#define HAVE_(STRLCPY|STRLCAT|WCSLCPY|WCSLCAT) ' "$CONFIG"; then fail "SDL configured for glibc 2.38 or newer"; fi
fi
ninja -C "$BUILD" SDL3-static > "$WORK/build.log" 2>&1 || { tail -20 "$WORK/build.log" >&2; fail "SDL's build failed"; }

MSRC=$(native "$SRC")
ninja -C "$BUILD" -t commands SDL3-static | grep -oE "$MSRC/src/[A-Za-z0-9_/.+-]+\.(c|cpp)" | sed "s|^$MSRC/||" \
  | sort -u > "$WORK/sources"
ninja -C "$BUILD" -t deps | grep -oE "$MSRC/[A-Za-z0-9_/.+-]+" | sed "s|^$MSRC/||" | sort -u > "$WORK/closure"
cat "$WORK/sources" >> "$WORK/closure"
sort -u "$WORK/closure" -o "$WORK/closure"
[ -s "$WORK/sources" ] || fail "no sources found in the build's commands"
# What the sources reach in the build folder, by its path there: the configuration's generated headers. ninja lists a
# dependency as the compiler named it, under the build folder's full path or relative to it; a full path elsewhere is
# the system's or GameInput's, kept apart. CMakeFiles/ is CMake's own, its precompiled header's wrapper
# (`cmake_pch.h`), which its build hands the compiler with `-include` and no source includes; kama's build has none.
MBUILD=$(native "$BUILD")
ninja -C "$BUILD" -t deps | awk -v src="$MSRC/" -v build="$MBUILD/" '
  /^ / { sub(/^ +/, ""); sub(/\r$/, "")
         if (index($0, build) == 1) print substr($0, length(build) + 1)
         else if (index($0, src) != 1 && $0 !~ /^([A-Za-z]:)?\//) print }' | grep -v '^CMakeFiles/' | sort -u > "$WORK/generated"
grep -qx 'include-config-release/build_config/SDL_build_config.h' "$WORK/generated" \
  || fail "the build's dependencies name no generated header, not even SDL_build_config.h: the script misread them"
# Each under the path it is included by: `"SDL_build_config.h"` from its build_config folder, `"SDL3/SDL_revision.h"`
# from include-revision. One the script does not know fails it here, before the trees are touched.
: > "$WORK/placed"
while IFS= read -r g; do
  case "$g" in
    include-config-release/build_config/*) to=${g#include-config-release/build_config/} ;;
    include-revision/*) to=${g#include-revision/} ;;
    *) fail "the sources reach $g, which SDL's configuration generates and this script does not know: keep it as these are" ;;
  esac
  echo "$g $to" >> "$WORK/placed"
done < "$WORK/generated"

# This system's half: the files it takes, and the generated headers, each under the path it is included by. Each removal
# stops the script if what it is built from is empty.
CONFIGS="${ROOT:?}/third_party/sdl-config"
rm -rf "${CONFIGS:?}/${SYSTEM:?}"
mkdir -p "$CONFIGS/$SYSTEM"
cp "$WORK/closure" "$CONFIGS/$SYSTEM/files.txt"
while read -r g to; do
  mkdir -p "$CONFIGS/$SYSTEM/$(dirname "$to")"
  cp "$BUILD/$g" "$CONFIGS/$SYSTEM/$to"
done < "$WORK/placed"

# The tree, pristine: what any system takes.
cat "$CONFIGS"/*/files.txt | sort -u > "$WORK/files"
while IFS= read -r f; do
  [ -f "$SRC/$f" ] || fail "SDL $SDL_VERSION has no $f, which another system's files.txt lists: run this on that system first"
done < "$WORK/files"
rm -rf "${ROOT:?}/third_party/sdl"
mkdir -p "$ROOT/third_party/sdl"
while IFS= read -r f; do
  mkdir -p "$ROOT/third_party/sdl/$(dirname "$f")"
  cp "$SRC/$f" "$ROOT/third_party/sdl/$f"
done < "$WORK/files"
cp "$SRC/LICENSE.txt" "$ROOT/third_party/sdl/LICENSE.txt"
if [ "$SYSTEM" = windows ]; then
  # Under the name SDL includes it by (`<gameinput.h>`), so a case-sensitive file system finds it too.
  rm -rf "${ROOT:?}/third_party/gameinput"
  mkdir -p "$ROOT/third_party/gameinput"
  cp "$GAMEINPUT_H/GameInput.h" "$ROOT/third_party/gameinput/gameinput.h"
fi

# The database's lines for each system, as one C string. Each line becomes a literal of its own; none may hold a quote or
# a backslash, which would need escaping. SDL skips a line whose platform no comma ends, as three of Linux's are written
# (two of 8BitDo's pads and one of Vivo's), so it is added.
rm -rf "${ROOT:?}/third_party/sdl-db"
mkdir -p "$ROOT/third_party/sdl-db"
GCDB_ALL=$(wc -l < "$WORK/gamecontrollerdb.txt" | tr -d ' ')
for system in $SYSTEMS; do
  platform=$(platform_of "$system")
  tr -d '\r' < "$WORK/gamecontrollerdb.txt" | sed "s/platform:$platform\$/&,/" | grep "platform:$platform," > "$WORK/$system.txt"
  if grep -q '["\\]' "$WORK/$system.txt"; then fail "a mapping line holds a quote or a backslash"; fi
  {
    echo "// Written by tools/vendor-sdl.sh: SDL_GameControllerDB $GCDB_COMMIT's $platform lines ($(wc -l < "$WORK/$system.txt" | tr -d ' ') of $GCDB_ALL),"
    echo "// zlib license (LICENSE.txt beside it). Do not edit: run the script."
    echo "#include <stddef.h>"
    echo ""
    echo "const char winseam_gamecontrollerdb[] ="
    sed 's/.*/    "&\\n"/' "$WORK/$system.txt"
    echo "    ;"
    echo "const size_t winseam_gamecontrollerdb_size = sizeof winseam_gamecontrollerdb - 1;"
  } > "$ROOT/third_party/sdl-db/gamecontrollerdb_$system.c"
done
cp "$WORK/gamecontrollerdb-LICENSE" "$ROOT/third_party/sdl-db/LICENSE.txt"

# kama.json's csources: this system's SDL and database entries regenerated, every other entry kept, each system's in
# SYSTEMS' order after the package's own.
KJ="$ROOT/kama.json"
grep -q '^  "csources": \[$' "$KJ" || fail 'kama.json has no `  "csources": [` line of its own'
sed -n '/^  "csources": \[$/,/^  \],*$/p' "$KJ" | sed 's/,$//' > "$WORK/array"
: > "$WORK/vendored"
for system in $SYSTEMS; do
  gate=$(flag_of "$system")
  if [ "$system" = "$SYSTEM" ]; then
    { sed 's|^|third_party/sdl/|' "$WORK/sources"; echo "third_party/sdl-db/gamecontrollerdb_$system.c"; } \
      | sed "s|.*|    { \"path\": \"&\", \"compileFor\": [\"$gate\"] }|" > "$WORK/entries-$system"
  else
    grep -E 'third_party/sdl(-db)?/' "$WORK/array" | grep -F "[\"$gate\"]" > "$WORK/entries-$system" || true
  fi
  cat "$WORK/entries-$system" >> "$WORK/vendored"
done
awk -v list="$WORK/vendored" '
  /^  "csources": \[$/ { print; inside = 1; next }
  inside && /^  \],?$/ {
    while ((getline entry < list) > 0) { printf "%s%s", (kept ? ",\n" : ""), entry; kept = 1 }
    printf "\n"; print; inside = 0; next
  }
  inside && /third_party\/sdl(-db)?\// { next }
  inside { sub(/,$/, ""); printf "%s%s", (kept ? ",\n" : ""), $0; kept = 1; next }
  { print }
' "$KJ" > "$WORK/kama.json"
mv "$WORK/kama.json" "$KJ"

sources_of() { grep -c 'third_party/sdl/' "$WORK/entries-$1" || true; }
{
  echo "# Vendored by tools/vendor-sdl.sh. Do not edit: run the script."
  echo ""
  echo "- \`sdl/\`: SDL $SDL_VERSION ($SDL_URL, SHA-256 $SDL_SHA256), zlib license"
  echo "  (\`sdl/LICENSE.txt\`): the sources a build with only the joystick, haptic, HIDAPI, power and sensor subsystems"
  echo "  compiles, and the files they include, $(wc -l < "$WORK/files" | tr -d ' ') in all."
  for system in $SYSTEMS; do
    [ -d "$CONFIGS/$system" ] || continue
    case "$system" in
      windows) on="msys2 UCRT64's clang" ;;
      linux) on="clang, with udev and hidraw opened when the program runs" ;;
    esac
    echo "- \`sdl-config/$system/\`: $(platform_of "$system") ($on): its $(sources_of "$system") sources and the files they include,"
    echo "  $(wc -l < "$CONFIGS/$system/files.txt" | tr -d ' ') in all (\`files.txt\`), and the headers its configuration generates and they reach, \`SDL_build_config.h\`"
    echo "  and \`SDL3/SDL_revision.h\`."
  done
  echo "- \`sdl-db/\`: SDL_GameControllerDB $GCDB_COMMIT ($GCDB_URL/gamecontrollerdb.txt,"
  echo "  SHA-256 $GCDB_SHA256), zlib license (\`sdl-db/LICENSE.txt\`): each"
  echo "  system's lines of its $GCDB_ALL, as one C string, loaded at each start of SDL:$(for system in $SYSTEMS; do
    printf ' %s %s,' "$(wc -l < "$WORK/$system.txt" | tr -d ' ')" "$(platform_of "$system")"; done | sed 's/,$/./')"
  echo "- \`gameinput/\`: Microsoft's \`GameInput.h\`, as \`gameinput.h\` (the name SDL includes), from the NuGet package"
  echo "  Microsoft.GameInput $GAMEINPUT_VERSION ($GAMEINPUT_URL,"
  echo "  SHA-256 $GAMEINPUT_SHA256), MIT license (in the header)."
  echo "  Microsoft's GameInput runtime itself is not here: it is a program's to install, under Microsoft's redistributable"
  echo "  license."
} > "$ROOT/third_party/VENDORED.md"

echo "vendor-sdl: SDL $SDL_VERSION for $SYSTEM, $(wc -l < "$WORK/sources" | tr -d ' ') sources and $(wc -l < "$WORK/closure" | tr -d ' ') files, $(wc -l < "$WORK/files" | tr -d ' ') with every system's"
for system in $SYSTEMS; do
  grep -q "SDL-release-$SDL_VERSION-" "$CONFIGS/$system/SDL3/SDL_revision.h" 2> /dev/null \
    || echo "vendor-sdl: sdl-config/$system/ is not SDL $SDL_VERSION's: run this on $(platform_of "$system") too"
done
