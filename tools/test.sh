#!/usr/bin/env bash
# tools/test.sh — @kama/window's gate: the tests program built debug and release and run natively, the wasm leg built
# debug and release and run under node (its headless cases), and the browser leg: the same program built for the web,
# debug and release, with its own page (tests/web/shell.html) and run headless under `kama run --target WASM` in every
# browser tools/browsers.mjs finds (AGENTS.window.md items 10 and 12): Edge and Chrome as installed, and the pinned
# Firefox and Chrome for Testing (KAMA_BROWSER names one), each case run, the trusted ones through `std::app::runner`. A
# release page's JS is held to Closure's renaming (tools/closure-names.mjs).
# KAMA_BROWSER_LEGS=0 leaves the browser leg out, saying so, and =1 fails one it would skip, as CI's runners differ
# (kyoten's web-and-native.md § Decided, 2026-12-08, question 14); unset, a machine runs the browsers it has.
#
#   tools/test.sh
#
# Run it from msys2 UCRT64 on Windows (bash -lic, so emcc and node are on PATH for the wasm leg), or any shell
# elsewhere. Natively it opens a real window unless KAMA_WINDOW_NO_DISPLAY is set. Every failure is a FAIL line.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) PLAT="${MSYSTEM:-$(uname -s)}-$(uname -m)"; EXE=.exe ;;
    *) PLAT="$(uname -s)-$(uname -m)"; EXE= ;;
esac
if [ -n "${KAMA:-}" ]; then :
elif command -v kama >/dev/null 2>&1; then KAMA=kama
elif [ -x "$ROOT/../kama/out/$PLAT/kama$EXE" ]; then KAMA="$ROOT/../kama/out/$PLAT/kama$EXE"
else echo "test: no kama (set KAMA)" >&2; exit 1
fi

failed=0
step() { echo; echo "== $*"; }
# Every failure the gate meets is a FAIL line, which CI annotates as it is printed (.github/annotate.awk): kama's own
# errors, a build's log and a program's crash print none. `must` runs a command the gate holds to pass and names it
# when it does not; `logged` does that for a program whose output the gate reads after, printing it as it comes and
# keeping it in a log; `buildFailed` shows a failed build's last lines, then names it. From kyoten's tools/test.sh.
must() {
    local what="$1"; shift
    "$@" && return 0
    echo "FAIL $what: exit $?"
    failed=1
}
logged() {
    local what="$1" log="$2" status=0; shift 2
    "$@" 2>&1 | tee "$log" || status="${PIPESTATUS[0]}"
    if [ "$status" != 0 ]; then echo "FAIL $what: exit $status"; failed=1; fi
}
buildFailed() {
    local what="$1" log="$2"
    tail -n 20 "$log"
    echo "FAIL $what did not build: its log is $log"
    failed=1
}
# `quiet` runs a command with its output dropped, so a FAIL line `must` prints for it is not.
quiet() { "$@" > /dev/null; }
gateCase() {
    local name="$1" want="$2" got="$3"
    if [ "$got" = "$want" ]; then echo "ok   gate: $name"
    else echo "FAIL gate: $name: said '$got', where '$want'"; failed=1; fi
}
# `fetchCases <fetch-browsers.sh>`: the pinned Firefox never updates itself (KYR-13; kama-graphics bd42661). The script
# writes Firefox's enterprise policy DisableAppUpdate beside a pinned Firefox, fetched or already there, and refuses a
# Firefox there that is no longer the pinned version, read from its own application.ini, as this Windows machine's had
# updated itself (2026-12-09), naming the folder to remove. Held on crafted folders holding the pinned versions in each
# platform's layout (KAMA_BROWSERS_PLATFORM), so nothing is fetched; each browser's program is an empty file, which
# tools/browsers.mjs then names.
fetchCases() {
    local script="$1" root="$ROOT/tests/out/fetch-browsers" chrome firefox policy n=0
    chrome="$(sed -n 's/^CHROME=//p' "$script")"
    firefox="$(sed -n 's/^FIREFOX=//p' "$script")"
    policy='{ "policies": { "DisableAppUpdate": true } }'
    rm -rf "$root"
    # A crafted folder, its Firefox of the version given (the pin's unless one is named), each application.ini as Firefox
    # writes it, the Windows one with CRLF line endings, so its layout's case holds the version read without its CR.
    craft() {
        local d="$1" version="${2:-$firefox}" c="$1/chrome-$chrome" f="$1/firefox-$firefox"
        mkdir -p "$c/chrome-linux64" "$c/chrome-mac-arm64/Google Chrome for Testing.app/Contents/MacOS" "$c/chrome-win64" \
                 "$f/firefox" "$f/Firefox.app/Contents/Resources" "$f/Firefox.app/Contents/MacOS" "$f/core"
        : > "$c/chrome-linux64/chrome"; : > "$c/chrome-win64/chrome.exe"
        : > "$c/chrome-mac-arm64/Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing"
        : > "$f/firefox/firefox"; : > "$f/Firefox.app/Contents/MacOS/firefox"; : > "$f/core/firefox.exe"
        printf '[App]\nVendor=Mozilla\nName=Firefox\nVersion=%s\n' "$version" > "$f/firefox/application.ini"
        printf '[App]\nVendor=Mozilla\nName=Firefox\nVersion=%s\n' "$version" > "$f/Firefox.app/Contents/Resources/application.ini"
        printf '[App]\r\nVendor=Mozilla\r\nName=Firefox\r\nVersion=%s\r\n' "$version" > "$f/core/application.ini"
    }
    # What a run on folder <d> as platform <p> says of itself, its exit status, then the policy beside the Firefox in the
    # layout <app>, or "no policy": the folder written as <dir>.
    fetched() {
        local d="$1" p="$2" app="$3" said status=0
        said="$(unset KAMA_BROWSER KAMA_BROWSER_LEGS; KAMA_BROWSERS_INSTALLED=0 KAMA_BROWSERS="$d" KAMA_BROWSERS_PLATFORM="$p" \
                "$script" 2>&1)" || status=$?
        grep '^fetch-browsers: ' <<< "$said" | tr -d '\r' | sed "s|$d|<dir>|g" || true
        echo "exit $status"
        cat "$d/firefox-$firefox/$app/distribution/policies.json" 2>/dev/null || echo "no policy"
    }
    local p app
    for p in Linux:firefox Darwin:Firefox.app/Contents/Resources MINGW64_NT-10.0:core; do
        app="${p#*:}"
        n=$((n + 1)); craft "$root/$n"
        gateCase "fetch-browsers writes Firefox's policy against updating itself beside a pinned Firefox, ${p%%:*}'s layout" \
            "fetch-browsers: Firefox $firefox never updates itself (<dir>/firefox-$firefox/$app/distribution/policies.json)"$'\n'"exit 0"$'\n'"$policy" \
            "$(fetched "$root/$n" "${p%%:*}" "$app")"
    done
    gateCase "fetch-browsers writes nothing beside a Firefox whose policy is there" "exit 0"$'\n'"$policy" \
        "$(fetched "$root/1" Linux firefox)"
    printf '{ "policies": {} }\n' > "$root/1/firefox-$firefox/firefox/distribution/policies.json"
    gateCase "fetch-browsers writes the policy again over one that says otherwise" \
        "fetch-browsers: Firefox $firefox never updates itself (<dir>/firefox-$firefox/firefox/distribution/policies.json)"$'\n'"exit 0"$'\n'"$policy" \
        "$(fetched "$root/1" Linux firefox)"
    n=$((n + 1)); craft "$root/$n" 161.0.1
    gateCase "fetch-browsers refuses a Firefox that updated itself, naming its version and the folder to remove, writing no policy" \
        "fetch-browsers: the Firefox in <dir>/firefox-$firefox is 161.0.1, not the pinned $firefox: it updated itself: remove <dir>/firefox-$firefox and run this again"$'\n'"exit 1"$'\n'"no policy" \
        "$(fetched "$root/$n" Linux firefox)"
    n=$((n + 1)); craft "$root/$n"; rm "$root/$n/firefox-$firefox/firefox/application.ini"
    gateCase "fetch-browsers refuses a Firefox with no application.ini, naming the folder to remove" \
        "fetch-browsers: Firefox $firefox has no <dir>/firefox-$firefox/firefox/application.ini to say its version: remove <dir>/firefox-$firefox and run this again"$'\n'"exit 1"$'\n'"no policy" \
        "$(fetched "$root/$n" Linux firefox)"
    n=$((n + 1)); craft "$root/$n"; : > "$root/$n/firefox-$firefox/firefox/distribution"
    gateCase "fetch-browsers refuses a Firefox whose policy it cannot write, naming the folder to remove" \
        "fetch-browsers: could not write <dir>/firefox-$firefox/firefox/distribution/policies.json, which keeps Firefox $firefox from updating itself: remove <dir>/firefox-$firefox and run this again"$'\n'"exit 1"$'\n'"no policy" \
        "$(fetched "$root/$n" Linux firefox)"
}
# Whether a log holds a line, as written or ending in a carriage return (Windows' programs print one), read from the file
# itself: through a pipe, `grep -q` stops at its first match and the writer is cut off, which pipefail reads as a failure
# where the log outgrows the pipe (macOS's runner; kyoten's KYR-13).
hasLine() { grep -qxF -e "$2" -e "$2"$'\r' "$1"; }
# A run, bounded, `boundedFor <seconds> <command>...`: `kama run` ends one whose browser never asks for the page (kyoten's
# KY-53, kama 0.9.938), and has no limit on a program that never ends. `timeout` where there is one. macOS has none, so
# there perl, which macOS has, does as it does: the run in a process group of its own, all of it stopped at the bound,
# whatever of it is still there 10 s later killed, since a browser left holding the log's pipe holds the gate as well, and
# status 124. As @kama/graphics' tools/legs.sh.
boundedFor() {
    local secs="$1"; shift
    if command -v timeout >/dev/null 2>&1; then timeout "$secs" "$@"
    else perl -e '
        my $secs = shift; my $late = 0;
        my $pid = fork; defined $pid or die "bounded: no fork: $!\n";
        if (!$pid) { setpgrp(0, 0); exec { $ARGV[0] } @ARGV or do { print STDERR "bounded: $ARGV[0]: $!\n"; exit 127 } }
        setpgrp($pid, $pid);
        $SIG{ALRM} = sub { if ($late++) { kill "KILL", -$pid } else { kill "TERM", -$pid; alarm 10 } };
        $SIG{$_} = sub { kill "TERM", -$pid; exit 130 } for qw(INT TERM HUP);
        alarm $secs;
        1 while waitpid($pid, 0) != $pid;
        my $status = $?;
        if ($late) { for (1 .. 20) { last unless kill 0, -$pid; select undef, undef, undef, 0.5 } kill "KILL", -$pid; exit 124 }
        exit($status & 127 ? 128 + ($status & 127) : $status >> 8);
    ' "$secs" "$@"
    fi
}
# A browser run, given 300 s.
bounded() { boundedFor 300 "$@"; }
wasm=0
if command -v emcc >/dev/null 2>&1 && command -v node >/dev/null 2>&1; then wasm=1; fi
mkdir -p tests/out

# Every leg runs a debug build and a release build, natively and on the web (kyoten's rendering.md § Decided,
# 2026-11-17): a wasm release runs Closure over the page's JS since kama 0.9.966 (KR-289), which renames every name it
# cannot prove the browser's, and a game ships that build.
#
# Each run's first line is what its program was built as (`build: debug` or `build: release`), so a leg that lost its
# `--release` fails here rather than passing as the leg it names.
builtAs() {
    local log="$1" mode="$2" leg="$3"
    if hasLine "$log" "build: $mode"; then
        echo "ok   $leg ran a $mode build"
    else
        echo "FAIL $leg: its program never said \"build: $mode\", so the leg ran another build"
        failed=1
    fi
}
# A release build's JS that still names emscripten's `UTF8ToString` was never run through Closure: a root manifest's
# `"release": { "closure": false }` would do that, and the leg would test nothing of what a game ships.
closured() {
    local js="$1" leg="$2"
    if grep -q 'UTF8ToString' "$js"; then
        echo "FAIL $leg: $js still names UTF8ToString, so Closure never ran over it"
        failed=1
    else
        echo "ok   $leg: Closure ran over $js"
    fi
}
# What a browser's run tells the program its browser does differently (WIN-24, measured under `kama run` on 2026-12-11):
# Firefox measures a made move under pointer lock from the pointer it re-centred, holds a locked pointer at a whole device
# pixel, and keeps the lock through a made Escape, which reaches the page as a key. Chromium and the native legs need
# none. The program checks each difference as a case of its own, so the run still holds what Firefox does.
legDifferences() {
    case "$1" in
        firefox) printf '%s\n' --locked-move-from-centre --locked-at-whole-pixel --escape-keeps-lock ;;
        *) ;;
    esac
}
# A browser's run skips nothing: every case runs in every browser since the runner makes the trusted input (WIN-24), and
# the page is at a device scale of 1.5, so a skip means a run that lost its scale or the program a path.
ranEvery() {
    local log="$1" leg="$2" skipped
    skipped="$(tr -d '\r' < "$log" | grep '^skip ' || true)"
    if [ -n "$skipped" ]; then
        echo "FAIL $leg skipped a case, where a browser's run skips none:"
        echo "$skipped"
        failed=1
    else
        echo "ok   $leg skipped nothing"
    fi
}

# A native run skips nothing its system answers, and each of the three answers every case but SDL's virtual pad and its
# mappings, which a Mac has none of yet (WIN-12), so any other skipped here never ran. KAMA_WINDOW_NO_DISPLAY's skips are a
# runner's choice, and under a desktop's own window manager the tests cannot be one.
systemOf() { case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) echo Windows ;; Linux) echo Linux ;; Darwin) echo macOS ;; esac; }
systemRan() {
    local log="$1" leg="$2" host skipped notHere='KAMA_WINDOW_NO_DISPLAY'
    host="$(systemOf)"
    [ -n "$host" ] || return 0
    [ "$host" != macOS ] || notHere='SDL is vendored on Windows and Linux so far'
    skipped="$(tr -d '\r' < "$log" | grep '^skip ' \
        | grep -v -e 'KAMA_WINDOW_NO_DISPLAY' -e 'a window manager is running' -e "$notHere" || true)"
    if [ -n "$skipped" ]; then
        echo "FAIL $leg skipped a case on $host, where only another system's skip:"
        echo "$skipped"
        failed=1
    else
        echo "ok   $leg skipped nothing on $host"
    fi
}

step "the gate's own verdicts, crafted"
gateCase "a command that passes says nothing" "failed=0" "$(failed=0; must "a pass" true; echo "failed=$failed")"
gateCase "a command that fails is named with its exit status, and the gate goes on" \
    "FAIL a refusal: exit 3"$'\n'"failed=1" "$(failed=0; must "a refusal" sh -c 'exit 3'; echo "failed=$failed")"
gateCase "a quiet command's output is dropped, and its failure still named" \
    "FAIL a quiet refusal: exit 4"$'\n'"failed=1" \
    "$(failed=0; must "a quiet refusal" quiet sh -c 'echo said; exit 4'; echo "failed=$failed")"
gateCase "a logged program is printed as it runs and kept in its log" "said"$'\n'"said"$'\n'"failed=0" \
    "$(failed=0; logged "a pass" tests/out/crafted-run.log echo said; cat tests/out/crafted-run.log; echo "failed=$failed")"
gateCase "a logged program that fails is named with its own exit status, after its output" \
    "said"$'\n'"FAIL a crash: exit 134"$'\n'"said"$'\n'"failed=1" \
    "$(failed=0; logged "a crash" tests/out/crafted-run.log sh -c 'echo said; exit 134'
       cat tests/out/crafted-run.log; echo "failed=$failed")"
printf 'line %s\n' 1 2 3 > tests/out/crafted-build.log
gateCase "a failed build shows its log's end, then is named, and the gate goes on" \
    $'line 1\nline 2\nline 3\n'"FAIL the crafted program did not build: its log is tests/out/crafted-build.log"$'\n'"failed=1" \
    "$(failed=0; buildFailed "the crafted program" tests/out/crafted-build.log; echo "failed=$failed")"
printf 'ok   a\nskip a case (KAMA_WINDOW_NO_DISPLAY is set)\r\n' > tests/out/crafted-skips.log
printf 'skip what was asked: a window manager is running, and is told instead\r\n' >> tests/out/crafted-skips.log
host="$(systemOf)"
case "$host" in
    ?*)
        [ "$host" != macOS ] || printf "skip SDL's virtual pad (SDL is vendored on Windows and Linux so far, WIN-12)\n" >> tests/out/crafted-skips.log
        gateCase "on $host, a native run whose only skips are the runner's choice or its desktop's ran every case" \
            "ok   crafted skipped nothing on $host"$'\n'"failed=0" \
            "$(failed=0; systemRan tests/out/crafted-skips.log crafted; echo "failed=$failed")"
        printf 'skip the focus cases: another system answers them\r\n' >> tests/out/crafted-skips.log
        gateCase "on $host, a native run that skips a case for another system fails, naming it" \
            "FAIL crafted skipped a case on $host, where only another system's skip:"$'\n'"skip the focus cases: another system answers them"$'\n'"failed=1" \
            "$(failed=0; systemRan tests/out/crafted-skips.log crafted; echo "failed=$failed")" ;;
esac
if [ "$host" != macOS ]; then
    printf "skip SDL's virtual pad (SDL is vendored on Windows and Linux so far, WIN-12)\n" > tests/out/crafted-skips.log
    gateCase "on $host, which has SDL, a run that skips its virtual pad fails" \
        "FAIL crafted skipped a case on $host, where only another system's skip:"$'\n'"skip SDL's virtual pad (SDL is vendored on Windows and Linux so far, WIN-12)"$'\n'"failed=1" \
        "$(failed=0; systemRan tests/out/crafted-skips.log crafted; echo "failed=$failed")"
fi
# A log far past any pipe's size, its build line first, as a run's is: read through a pipe, `grep -q` cut the writer
# off and pipefail failed the line found (macOS's runner).
{ echo "build: debug"; head -c 2000000 /dev/zero | tr '\0' x | fold -w 100; } > tests/out/crafted-long.log
gateCase "a long log's first line is found in it" "ok   crafted ran a debug build"$'\n'"failed=0" \
    "$(failed=0; builtAs tests/out/crafted-long.log debug crafted; echo "failed=$failed")"
printf 'build: release\r\n' > tests/out/crafted-cr.log
gateCase "a line a Windows program ends in a carriage return is found" "ok   crafted ran a release build"$'\n'"failed=0" \
    "$(failed=0; builtAs tests/out/crafted-cr.log release crafted; echo "failed=$failed")"
printf 'build: debugger\n' > tests/out/crafted-more.log
gateCase "a line holding the one wanted and more is not it" \
    "FAIL crafted: its program never said \"build: debug\", so the leg ran another build"$'\n'"failed=1" \
    "$(failed=0; builtAs tests/out/crafted-more.log debug crafted; echo "failed=$failed")"
gateCase "a line the log does not hold is not found" \
    "FAIL crafted: its program never said \"build: debug\", so the leg ran another build"$'\n'"failed=1" \
    "$(failed=0; builtAs tests/out/crafted-cr.log debug crafted; echo "failed=$failed")"
# The bound where there is no `timeout`, as on macOS (boundedFor): `command` is a crafted function here that finds none,
# so a run is stopped by the other way, its children with it, and one that ends by itself keeps its status. On Windows
# msys2 always has `timeout`, and the perl a runner finds there makes no process group, so there the gate holds that
# alone.
case "$(uname -s)" in
MINGW*|MSYS*|CYGWIN*)
    gateCase "on Windows, timeout is on PATH, so no run is bounded the other way" "found" \
        "$(command -v timeout >/dev/null 2>&1 && echo found || echo missing)" ;;
*)
    noTimeout() { (command() { [ "$2" = timeout ] && return 1; builtin command "$@"; }; boundedFor "$@"); }
    gateCase "with no timeout on PATH, a run past its bound is stopped, what it started with it, and says 124" "status 124, in time, nothing left" \
        "$(began="$(date +%s)"; code=0; noTimeout 1 bash -c 'sleep 20 & echo $! > tests/out/bounded-child.pid; wait' || code=$?
           in="in time"; [ $(( $(date +%s) - began )) -lt 15 ] || in="late"
           left="nothing left"; ! kill -0 "$(cat tests/out/bounded-child.pid)" 2>/dev/null || left="its child left running"
           echo "status $code, $in, $left")"
    gateCase "with no timeout on PATH, what a run started that does not stop when asked is killed, so it holds no pipe" "ended in time" \
        "$(began="$(date +%s)"; noTimeout 1 bash -c '(trap "" TERM; sleep 40; sleep 40) & wait' | cat > /dev/null
           [ $(( $(date +%s) - began )) -lt 25 ] && echo "ended in time" || echo "late")"
    gateCase "with no timeout on PATH, a run that ends within its bound keeps its output and its status" "said it, status 7" \
        "$(code=0; said="$(noTimeout 20 bash -c 'echo said it; exit 7')" || code=$?; echo "$said, status $code")"
    # TERM, not ABRT: a bash that aborts is a crash of one of the system's programs, which Ubuntu tells its user of.
    gateCase "with no timeout on PATH, a run a signal ends says so as a shell does" "status 143" \
        "$(code=0; noTimeout 20 bash -c 'kill -TERM $$' 2>/dev/null || code=$?; echo "status $code")"
    ;;
esac

step "the roadmap"
must "tools/check-roadmap.sh" tools/check-roadmap.sh

step "kama check"
must "kama check kama.json" "$KAMA" check kama.json
must "kama pkg install tests/kama.json" quiet "$KAMA" pkg install tests/kama.json
must "kama check tests/kama.json" "$KAMA" check tests/kama.json

# The vendored SDL builds from its own tree (tools/vendor-sdl.sh): every header its sources reach under SDL3/ is one in
# third_party/, never a system SDL's. A machine with msys2's sdl3 package found SDL_revision.h there, which SDL's CMake
# writes into its build folder, and CI's Windows runner, with none, built nothing on the package natively. The compiler
# looks where kama's build does: `-iquote` each source's folder, `-I` each of kama.json's cincludes. Each system reads
# its own half, and the halves are one SDL's, whichever system the script ran on last.
step "the vendored SDL needs no system SDL"
sdl_releases="$(for d in third_party/sdl-config/*/; do
    echo "$(grep -oE '"SDL-release-[^" ]+"' "${d}SDL3/SDL_revision.h" 2> /dev/null || echo none) $d"; done)"
if [ "$(cut -d' ' -f1 <<< "$sdl_releases" | sort -u | grep -c .)" = 1 ]; then
    echo "ok   the vendored SDL is one release on all $(grep -c . <<< "$sdl_releases") systems: ${sdl_releases%% *}"
else
    echo "$sdl_releases"
    echo "FAIL the vendored SDL is not one release, above: run tools/vendor-sdl.sh on each system"
    failed=1
fi
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) sdl_os=OS_WINDOWS ;;
    Linux) sdl_os=OS_LINUX ;;
    *) sdl_os="" ;;
esac
case "$sdl_os" in
    ?*)
        sdl_c=() sdl_cxx=() sdl_flags=()
        while IFS= read -r f; do
            case "$f" in *.cpp) sdl_cxx+=("$f") ;; *) sdl_c+=("$f") ;; esac
        done < <(grep -F "\"$sdl_os\"" kama.json | grep -oE '"third_party/sdl/src/[^"]+\.(c|cpp)"' | tr -d '"')
        for d in $(printf '%s\n' "${sdl_c[@]}" "${sdl_cxx[@]}" | xargs -n1 dirname | sort -u); do sdl_flags+=(-iquote "$d"); done
        # Every build's folders and this system's, in their order.
        while IFS= read -r d; do sdl_flags+=(-I "$d"); done < <(sed -n '/^  "cincludes": \[$/,/^  \],$/p' kama.json \
            | awk -v os="\"$sdl_os\"" '!/"OS_/ || index($0, os)' \
            | sed -E -n 's/^ *(\{ *"path": *)?"([^"]+)".*/\2/p' | grep -v '^cincludes$')
        # Each batch of sources writes its own list, so batches run at once never interleave theirs; the folders are a
        # response file, one a line, which each batch reads.
        sdl_ok=1
        rm -rf tests/out/sdl-deps
        mkdir -p tests/out/sdl-deps
        printf '%s\n' "${sdl_flags[@]}" > tests/out/sdl-deps/folders.rsp
        printf '%s\n' "${sdl_c[@]}" | xargs -P 8 -n 16 sh -c \
            'clang -std=gnu11 -M @tests/out/sdl-deps/folders.rsp "$@" > "$(mktemp tests/out/sdl-deps/c.XXXXXX)"' sh \
            2> tests/out/sdl-deps.log || sdl_ok=0
        [ "${#sdl_cxx[@]}" = 0 ] || printf '%s\n' "${sdl_cxx[@]}" | xargs -P 8 -n 16 sh -c \
            'clang++ -std=gnu++17 -M @tests/out/sdl-deps/folders.rsp "$@" > "$(mktemp tests/out/sdl-deps/cxx.XXXXXX)"' sh \
            2>> tests/out/sdl-deps.log || sdl_ok=0
        # An empty list, every source refused, is the failure below, never the gate stopping here under pipefail.
        sdl_reached="$(cat tests/out/sdl-deps/c.* tests/out/sdl-deps/cxx.* 2> /dev/null | tr ' \\' '\n\n' \
            | grep -v -e '^$' -e ':$' | sort -u || true)"
        sdl_stray="$(grep 'SDL3/' <<< "$sdl_reached" | grep -v '^third_party/' || true)"
        if [ "$sdl_ok" = 0 ]; then
            head -n 20 tests/out/sdl-deps.log
            echo "FAIL the vendored SDL: its sources do not preprocess from the vendored tree (tests/out/sdl-deps.log)"
            failed=1
        elif [ -n "$sdl_stray" ]; then
            echo "$sdl_stray"
            echo "FAIL the vendored SDL reaches a header under SDL3/ outside third_party/, above: tools/vendor-sdl.sh did not keep it"
            failed=1
        else
            echo "ok   the vendored SDL: ${#sdl_c[@]} C and ${#sdl_cxx[@]} C++ sources reach $(grep -c . <<< "$sdl_reached") files, each SDL3/ header in third_party/"
        fi
        ;;
    *) echo "skip the vendored SDL: it is built on Windows and Linux, until WIN-12's macOS half" ;;
esac

# The vendored GLFW is the only GLFW (WIN-14, tools/vendor-glfw.sh): no manifest names a GLFW library or a system's, and
# every GLFW header the package's C, the tests' and GLFW's units for this host reach is in third_party/. A machine with
# a system GLFW (msys2's, Ubuntu's, Homebrew's) would otherwise build on it unseen, as this package did until WIN-14.
step "the vendored GLFW is the only GLFW"
must "tools/check-glfw.sh" tools/check-glfw.sh

for mode in debug release; do
    step "native, $mode"
    flag=""
    [ "$mode" = release ] && flag="--release"
    out="tests/out/native-$mode/windowtests$EXE"
    if "$KAMA" build tests/kama.json $flag -o "$out" > "tests/out/build-$mode.log" 2>&1; then
        logged "native, $mode" "tests/out/native-$mode.log" "$out"
        builtAs "tests/out/native-$mode.log" "$mode" "native, $mode"
        systemRan "tests/out/native-$mode.log" "native, $mode"
    else
        buildFailed "the tests program, native, $mode," "tests/out/build-$mode.log"
    fi
done

for mode in debug release; do
    step "wasm leg, $mode, under node"
    if [ "$wasm" = 1 ]; then
        flag=""
        [ "$mode" = release ] && flag="--release"
        out="tests/out/wasm-$mode/windowtests.js"
        if "$KAMA" build tests/kama.json $flag --target WASM -o "$out" > "tests/out/build-wasm-$mode.log" 2>&1; then
            logged "the wasm leg, $mode" "tests/out/wasm-$mode.log" env KAMA_WINDOW_NO_DISPLAY=1 node "$out"
            builtAs "tests/out/wasm-$mode.log" "$mode" "the wasm leg, $mode"
            if [ "$mode" = release ]; then closured "$out" "the wasm leg, release"; fi
        else
            buildFailed "the tests program, wasm, $mode," "tests/out/build-wasm-$mode.log"
        fi
    else
        echo "skip no emcc or node on PATH (run from an interactive UCRT64 shell, bash -lic)"
    fi
done

# A program that depends on the package and reaches none of it still links (WIN-26): kama compiles and links a
# dependency's C whether or not its kama is reached, so the C names nothing that lives only in the package's kama. Found
# when an `expose fn` the C called was missing from kyoten's frame guard; natively, and for the web under node.
step "a program that reaches none of the package links (tests/fixtures/unreached)"
must "kama pkg install tests/fixtures/unreached/kama.json" quiet "$KAMA" pkg install tests/fixtures/unreached/kama.json
unreachedRan() {
    local log="$1" leg="$2"
    if hasLine "$log" "unreached: linked"; then echo "ok   $leg: a program reaching none of the package links and runs"
    else echo "FAIL $leg: a program reaching none of the package did not link and run"; tail -5 "$log"; failed=1; fi
}
if "$KAMA" build tests/fixtures/unreached/kama.json -o "tests/out/unreached/unreached$EXE" > tests/out/unreached-build.log 2>&1; then
    "tests/out/unreached/unreached$EXE" > tests/out/unreached-native.log 2>&1 || true
    unreachedRan tests/out/unreached-native.log "natively"
else
    tail -5 tests/out/unreached-build.log
    echo "FAIL natively: a program reaching none of the package did not link"
    failed=1
fi
if command -v emcc >/dev/null 2>&1 && command -v node >/dev/null 2>&1; then
    if "$KAMA" build tests/fixtures/unreached/kama.json --target WASM -o tests/out/unreached-wasm/unreached.js \
            > tests/out/unreached-wasm-build.log 2>&1; then
        node tests/out/unreached-wasm/unreached.js > tests/out/unreached-wasm.log 2>&1 || true
        unreachedRan tests/out/unreached-wasm.log "on wasm"
    else
        tail -5 tests/out/unreached-wasm-build.log
        echo "FAIL on wasm: a program reaching none of the package did not link"
        failed=1
    fi
else
    echo "skip no emcc or node on PATH (run from an interactive UCRT64 shell, bash -lic)"
fi

# The browsers the leg names (tools/browsers.mjs): KAMA_BROWSERS_INSTALLED=0 leaves Edge and Chrome as installed out,
# since they run as a player's, on a real GPU, which a hosted runner has none of (kyoten's web-and-native.md § Decided,
# 2026-12-08); the pinned browsers stay. Held with nothing pinned: it names none.
step "the browsers the leg names (tools/browsers.mjs)"
if command -v node >/dev/null 2>&1; then
    mkdir -p tests/out/browsers-none
    said="$(unset KAMA_BROWSER KAMA_BROWSER_LEGS
            KAMA_BROWSERS_INSTALLED=0 KAMA_BROWSERS=tests/out/browsers-none node tools/browsers.mjs run 2>/dev/null; echo "exit $?")"
    if [ "$said" = "exit 3" ]; then
        echo "ok   browsers: KAMA_BROWSERS_INSTALLED=0 names no browser as installed, so with none pinned it names none"
    else
        echo "FAIL browsers: KAMA_BROWSERS_INSTALLED=0 with none pinned said '$said', where 'exit 3'"
        failed=1
    fi
    if [ "${KAMA_BROWSERS_INSTALLED:-}" = 0 ]; then
        echo "skip Edge and Chrome as installed: KAMA_BROWSERS_INSTALLED=0, a runner with no GPU (kyoten's web-and-native.md § Decided, 2026-12-08)"
    fi
    # tools/fetch-browsers.sh fills the folder tools/browsers.mjs reads, $KAMA_BROWSERS unset: under msys2 its $HOME
    # is msys2's own, not the Windows profile node reads, and a fetch there was never found. $HOME is a crafted folder
    # here, so the case holds whatever home the shell was started with; elsewhere node reads $HOME too.
    samePath() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }
    pinned="$(unset KAMA_BROWSERS; HOME="$ROOT/tests/out/home" node tools/browsers.mjs dir 2>/dev/null | tr -d '\r' || true)"
    gateCase "tools/browsers.mjs names the folder it reads the pinned browsers from" "a folder" "${pinned:+a folder}"
    gateCase "tools/fetch-browsers.sh fills the folder tools/browsers.mjs reads" "$(samePath "$pinned")" \
        "$(samePath "$(unset KAMA_BROWSERS; HOME="$ROOT/tests/out/home" tools/fetch-browsers.sh --dir 2>&1)")"
    if command -v cygpath >/dev/null 2>&1; then
        gateCase "under msys2, tools/fetch-browsers.sh writes that folder as msys2's tools take it" "/" \
            "$(unset KAMA_BROWSERS; tools/fetch-browsers.sh --dir 2>&1 | cut -c1)"
    fi
    fetchCases tools/fetch-browsers.sh
else
    echo "skip no node on PATH"
fi

# The browser legs, and what the gate says when one does not run (browserLegs, below): KAMA_BROWSER_LEGS=0 leaves each
# out, saying so, as CI's Linux and Windows runners run; =1 fails a leg that would be skipped, as CI's macOS runner runs,
# which holds them (kyoten's web-and-native.md § Decided, 2026-12-08, question 14); unset, each machine runs the
# browsers it has. From kyoten's tools/test.sh. Held on a crafted folder with a pinned Firefox and Chrome for Testing in
# it, and on an empty one.
step "the browser legs switch (KAMA_BROWSER_LEGS, browserLegs), crafted"
LEGS_LEFT_OUT="KAMA_BROWSER_LEGS=0, left out on this runner (kyoten's web-and-native.md § Decided, 2026-12-08)"
# browserLegs <leg>: $browsers is what tools/browsers.mjs names, else empty, the gate saying why.
browserLegs() {
    local leg="$1" which=run said status=0
    browsers=""
    if ! command -v node >/dev/null 2>&1; then
        if [ "${KAMA_BROWSER_LEGS:-}" = 1 ]; then echo "FAIL $leg: KAMA_BROWSER_LEGS=1, and there is no node on PATH"; failed=1
        else echo "skip $leg: no node on PATH"; fi
        return 0
    fi
    said="$(node tools/browsers.mjs "$which" 2> "tests/out/browsers-$which.err")" || status=$?
    case "$status" in
        0)  if [ "$wasm" = 1 ]; then browsers="$(tr -d '\r' <<< "$said")"
            elif [ "${KAMA_BROWSER_LEGS:-}" = 1 ]; then
                echo "FAIL $leg: KAMA_BROWSER_LEGS=1, and there is no emcc on PATH to build its page"; failed=1
            else echo "skip $leg: no emcc or node on PATH (run from an interactive UCRT64 shell, bash -lic)"; fi ;;
        3)  echo "skip $leg: tools/browsers.mjs $which finds no browser (pin one under ~/browsers, or set KAMA_BROWSER)" ;;
        4)  echo "skip $leg: $LEGS_LEFT_OUT" ;;
        5)  echo "FAIL $leg: KAMA_BROWSER_LEGS=1, and tools/browsers.mjs $which finds no browser"; failed=1 ;;
        *)  echo "FAIL tools/browsers.mjs $which: exit $status: $(head -n 1 "tests/out/browsers-$which.err" | tr -d '\r')"
            failed=1 ;;
    esac
}
if command -v node >/dev/null 2>&1; then
    ff=tests/out/browsers-fake/firefox-160.0
    cft=tests/out/browsers-fake/chrome-157.0.8103.50
    cftMac="$cft/chrome-mac-arm64/Google Chrome for Testing.app/Contents/MacOS"
    mkdir -p "$ff/core" "$ff/firefox" "$ff/Firefox.app/Contents/MacOS" "$cft/chrome-win64" "$cft/chrome-linux64" "$cftMac" \
        tests/out/browsers-none
    : > "$ff/core/firefox.exe"; : > "$ff/firefox/firefox"; : > "$ff/Firefox.app/Contents/MacOS/firefox"
    : > "$cft/chrome-win64/chrome.exe"; : > "$cft/chrome-linux64/chrome"; : > "$cftMac/Google Chrome for Testing"
    # A case: its name, what the gate must say, then KAMA_BROWSER_LEGS (or "unset"), the pinned folder, $wasm, and the
    # browser KAMA_BROWSER names, if any.
    legsCase() {
        local name="$1" want="$2" legs="$3" pinned="$4" haswasm="$5" named="${6:-}"
        gateCase "$name" "$want" "$(failed=0; wasm="$haswasm"
            if [ -n "$named" ]; then export KAMA_BROWSER="$named"; else unset KAMA_BROWSER; fi
            export KAMA_BROWSERS_INSTALLED=0 KAMA_BROWSERS="$pinned"
            if [ "$legs" = unset ]; then unset KAMA_BROWSER_LEGS; else export KAMA_BROWSER_LEGS="$legs"; fi
            browserLegs leg > tests/out/legs-said.txt
            cat tests/out/legs-said.txt; echo "failed=$failed named=$(grep -c . <<< "$browsers" || true)")"
    }
    fake=tests/out/browsers-fake none=tests/out/browsers-none
    leftOut="skip leg: $LEGS_LEFT_OUT"$'\n'"failed=0 named=0"
    legsCase "unset: the pinned Firefox and Chrome for Testing are both named" "failed=0 named=2" unset "$fake" 1
    legsCase "unset, none pinned: the leg is skipped, saying so" \
        "skip leg: tools/browsers.mjs run finds no browser (pin one under ~/browsers, or set KAMA_BROWSER)"$'\n'"failed=0 named=0" \
        unset "$none" 1
    legsCase "0 leaves the leg out though browsers are pinned, saying so" "$leftOut" 0 "$fake" 1
    legsCase "0 leaves it out with no emcc too, saying why" "$leftOut" 0 "$fake" 0
    legsCase "0 leaves out a browser KAMA_BROWSER names" "$leftOut" 0 "$none" 1 "$ff/core/firefox.exe"
    legsCase "unset: KAMA_BROWSER alone is named" "failed=0 named=1" unset "$fake" 1 "$ff/core/firefox.exe"
    legsCase "1 with pinned browsers names them" "failed=0 named=2" 1 "$fake" 1
    legsCase "1 with none pinned fails" \
        "FAIL leg: KAMA_BROWSER_LEGS=1, and tools/browsers.mjs run finds no browser"$'\n'"failed=1 named=0" 1 "$none" 1
    legsCase "1 with no emcc fails, a skipped leg" \
        "FAIL leg: KAMA_BROWSER_LEGS=1, and there is no emcc on PATH to build its page"$'\n'"failed=1 named=0" 1 "$fake" 0
    legsCase "unset with no emcc skips, saying so" \
        "skip leg: no emcc or node on PATH (run from an interactive UCRT64 shell, bash -lic)"$'\n'"failed=0 named=0" \
        unset "$fake" 0
    legsCase "another value is refused, never read as unset" \
        "FAIL tools/browsers.mjs run: exit 2: browsers: KAMA_BROWSER_LEGS is '2', where 0, 1 or unset"$'\n'"failed=1 named=0" \
        2 "$fake" 1
    # What each pinned browser is, in each platform's folder layout, and so which differences and flags its run takes.
    for b in "$ff/core/firefox.exe" "$ff/firefox/firefox" "$ff/Firefox.app/Contents/MacOS/firefox"; do
        gateCase "a pinned Firefox is firefox: its run takes Firefox's differences (${b#"$ff/"})" "firefox" \
            "$(node tools/browsers.mjs kind "$b" | tr -d '\r')"
    done
    for b in "$cft/chrome-win64/chrome.exe" "$cft/chrome-linux64/chrome" "$cftMac/Google Chrome for Testing"; do
        gateCase "a pinned Chrome for Testing is chrome-for-testing (${b#"$cft/"})" "chrome-for-testing" \
            "$(node tools/browsers.mjs kind "$b" | tr -d '\r')"
    done
    gateCase "Chrome for Testing runs at the scale and window, its network service unsandboxed, so it loads the page" \
        "--scale 1.5 --window 1280x1024 --chromium-arg --disable-features=NetworkServiceSandbox" \
        "$(node tools/browsers.mjs flags "$cft/chrome-win64/chrome.exe" | tr -d '\r' | tr '\n' ' ' | sed 's/ $//')"
    gateCase "Firefox and Edge run at the scale and window alone" \
        "--scale 1.5 --window 1280x1024|--scale 1.5 --window 1280x1024" \
        "$(node tools/browsers.mjs flags "$ff/core/firefox.exe" | tr -d '\r' | tr '\n' ' ' | sed 's/ $//')|$(node tools/browsers.mjs flags 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe' | tr -d '\r' | tr '\n' ' ' | sed 's/ $//')"
    gateCase "an installed Edge is edge, and Chrome chrome: neither takes Firefox's differences" "edge chrome" \
        "$(node tools/browsers.mjs kind 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe' | tr -d '\r') $(node tools/browsers.mjs kind '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' | tr -d '\r')"
    gateCase "Firefox's run tells the program what Firefox does differently" \
        "--locked-move-from-centre --locked-at-whole-pixel --escape-keeps-lock" \
        "$(legDifferences firefox | tr '\n' ' ' | sed 's/ $//')"
    gateCase "Chromium's runs, the pinned and the installed, tell the program nothing" "||" \
        "$(legDifferences chrome-for-testing)|$(legDifferences edge)|$(legDifferences chrome)"
    printf 'build: debug\r\nok   a case\r\n' > tests/out/crafted-browser.log
    gateCase "a browser's run that skips nothing passes" "ok   crafted skipped nothing"$'\n'"failed=0" \
        "$(failed=0; ranEvery tests/out/crafted-browser.log crafted; echo "failed=$failed")"
    printf 'skip a case: it needs a device scale of 1.5, and the page is at 1\r\n' >> tests/out/crafted-browser.log
    gateCase "a browser's run that skips a case fails, naming it" \
        "FAIL crafted skipped a case, where a browser's run skips none:"$'\n'"skip a case: it needs a device scale of 1.5, and the page is at 1"$'\n'"failed=1" \
        "$(failed=0; ranEvery tests/out/crafted-browser.log crafted; echo "failed=$failed")"
else
    echo "skip no node on PATH"
fi

step "browser leg, headless"
browserLegs "the browser leg under kama run"
if [ "$wasm" = 0 ]; then
    echo "skip the web pages: no emcc or node on PATH (run from an interactive UCRT64 shell, bash -lic)"
elif ! "$KAMA" build tests/kama.json --target WASM -o tests/out/web-debug/windowtests.html > tests/out/build-web-debug.log 2>&1; then
    buildFailed "the web page, debug," tests/out/build-web-debug.log
elif ! "$KAMA" build tests/kama.json --release --target WASM -o tests/out/web-release/windowtests.html \
        > tests/out/build-web-release.log 2>&1; then
    buildFailed "the web page, release," tests/out/build-web-release.log
else
    # The release page's JS: run through Closure, and every name js/winseam.js hands the browser kept, since most of the
    # paths that read them (a pad's rumble, pointer lock's raw motion) no headless case reaches. The tests' own JS too:
    # its fake pads stand in for the browser's.
    closured tests/out/web-release/windowtests.js "the release page"
    must "the release page keeps js/winseam.js's names" \
        node tools/closure-names.mjs js/winseam.js tests/out/web-release/windowtests.js
    must "the release page keeps tests/js/windowtests.js's names" \
        node tools/closure-names.mjs tests/js/windowtests.js tests/out/web-release/windowtests.js
    # Under `kama run`, bounded since it has no time limit of its own, in every browser the leg names, at a device scale
    # of 1.5 in a 1280 x 1024 window with each browser's own flags (tools/browsers.mjs flags), every case run: the
    # trusted ones through the runner's input(steps:) (kama's KR-378, WIN-24), each run told what its browser does
    # differently (legDifferences, above), and held to skip nothing (ranEvery).
    if [ -n "$browsers" ]; then
        while IFS= read -r browser; do
            name="${browser##*[/\\]}"
            flags=()
            while IFS= read -r f; do [ -n "$f" ] && flags+=("$f"); done < <(node tools/browsers.mjs flags "$browser" | tr -d '\r')
            kind="$(node tools/browsers.mjs kind "$browser" | tr -d '\r')"
            differences=()
            while IFS= read -r f; do [ -n "$f" ] && differences+=("$f"); done < <(legDifferences "$kind")
            for mode in debug release; do
                flag=""
                [ "$mode" = release ] && flag="--release"
                echo "-- kama run, $browser, $mode${flags[*]:+ ${flags[*]}}${differences[*]:+ -- ${differences[*]}}"
                log="tests/out/kama-run-$mode.log"
                logged "kama run, $name, $mode" "$log" bounded env KAMA_BROWSER="$browser" "$KAMA" run tests/kama.json \
                    $flag --target WASM --headless ${flags[@]+"${flags[@]}"} -- ${differences[@]+"${differences[@]}"}
                builtAs "$log" "$mode" "kama run, $name, $mode"
                ranEvery "$log" "kama run, $name, $mode"
            done
        done <<< "$browsers"
    fi
fi

echo
if [ "$failed" = 0 ]; then echo "test: all passed"; else echo "test: FAILED" >&2; fi
exit "$failed"
