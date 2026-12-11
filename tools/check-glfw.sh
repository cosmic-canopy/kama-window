#!/usr/bin/env bash
# tools/check-glfw.sh — the vendored GLFW is the only GLFW (WIN-14; tools/vendor-glfw.sh). A machine with a system GLFW
# (msys2's mingw-w64-ucrt-x86_64-glfw, Ubuntu's libglfw3-dev, Homebrew's glfw) would otherwise build on it unseen, as
# this package did until then, and CI's runners, which have none, would not.
#
#   tools/check-glfw.sh [root]     # root: a checkout of the package, this one's by default
#
# - **No manifest names GLFW but by the vendored tree's paths** (`third_party/glfw/…`, `third_party/glfw-config/…`): no
#   library to link (`-l:libglfw3.a`, `glfw`), and no folder of a system's.
# - **Every GLFW header the C reaches on this host is under `third_party/`:** the package's C, the tests' C, and GLFW's
#   own units gated on this host, preprocessed as kama's build looks: `-iquote` each source's folder, `-I` each of the
#   manifests' cincludes this host takes. A header kama writes (`kama_time.h`) is not there, so it is taken as found
#   (`-MG`), and a GLFW header found nowhere is named bare, which is a failure too.
#
# Prints a line per verdict, `ok   …` or `FAIL …`, and exits 1 after a FAIL.
set -euo pipefail

ROOT="$(cd "${1:-$(dirname "$0")/..}" && pwd)"
cd "$ROOT"
failed=0
fail() { echo "FAIL $*"; failed=1; }

case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) host=OS_WINDOWS ;;
    Darwin) host=OS_MACOS ;;
    Linux) host=OS_LINUX ;;
    *) echo "skip the vendored GLFW: no backend of it is this package's on $(uname -s)"; exit 0 ;;
esac
cc=clang; command -v clang >/dev/null 2>&1 || cc=cc

manifests=(kama.json tests/kama.json tests/fixtures/*/kama.json)
named="$(grep -noE '"[^"]*[Gg][Ll][Ff][Ww][^"]*"' "${manifests[@]}" | grep -vE ':"third_party/glfw(-config)?/' || true)"
if [ -n "$named" ]; then
    echo "$named"
    fail "a manifest names GLFW but by the vendored tree's paths, above: a system GLFW, or a library to link"
else
    echo "ok   no manifest names GLFW but by the vendored tree's paths"
fi

# The entries of one array of a manifest, `<path> <gate>` a line, the gate's literals joined by commas, `-` when it has
# none: a string entry, or an object's `path` and `compileFor`, wherever the manifest breaks its lines.
entries() { # manifest, array
    tr '\r\n' '  ' < "$1" | awk -v key="\"$2\"" '
        function emit(e,   p, g) {
            gsub(/[ \t]/, "", e)
            if (e == "") return
            if (e ~ /^"/) { gsub(/"/, "", e); print e, "-"; return }
            p = e; sub(/.*"path":"/, "", p); sub(/".*/, "", p)
            g = "-"
            if (e ~ /"compileFor":\[/) { g = e; sub(/.*"compileFor":\[/, "", g); sub(/\].*/, "", g); gsub(/"/, "", g) }
            print p, g
        }
        {
            i = index($0, key ": [")
            if (!i) exit
            s = substr($0, i + length(key) + 3)
            depth = 0; item = ""
            for (k = 1; k <= length(s); k++) {
                c = substr(s, k, 1)
                if (c == "[" || c == "{") depth++
                if (c == "]" || c == "}") { if (depth == 0) { emit(item); break }; depth-- }
                if (c == "," && depth == 0) { emit(item); item = ""; continue }
                item = item c
            }
        }'
}
# Whether a gate holds on this host: each literal an OS, or wasm's, as these manifests write them.
holds() { # gate, comma-separated
    local lit
    [ "$1" = - ] && return 0
    for lit in ${1//,/ }; do
        case "$lit" in
            OS_*) [ "$lit" = "$host" ] || return 1 ;;
            '!OS_'*) [ "${lit#!}" != "$host" ] || return 1 ;;
            '!ARCH_WASM32') ;;
            *) return 1 ;;
        esac
    done
}
# Every entry of the array on this host, its path from the root: `<prefix><path>`.
active() { # manifest, array, prefix
    local path gate
    while read -r path gate; do
        holds "${gate:--}" && echo "$3$path"
    done < <(entries "$1" "$2")
}

units=() ours=() flags=()
while IFS= read -r f; do units+=("$f"); done < <(active kama.json csources "" | grep '^third_party/glfw-config/' || true)
[ "${#units[@]}" -gt 0 ] || fail "no GLFW unit is built on this host ($host): kama.json's csources gate none on it"
# Every C file of the package's and the tests' own that includes GLFW, header or source.
while IFS= read -r f; do ours+=("$f"); done < <(grep -lE '#[[:space:]]*include[[:space:]]*[<"]GLFW/' csrc/* tests/csrc/* | sort)
[ "${#ours[@]}" -gt 0 ] || fail "no C file of the package's or the tests' includes GLFW: this check read nothing"
for d in $( { active kama.json csources ""; active tests/kama.json csources tests/; } | xargs -n1 dirname | sort -u); do
    flags+=(-iquote "$d")
done
while IFS= read -r d; do flags+=(-I "$d"); done < <(active kama.json cincludes ""; active tests/kama.json cincludes tests/)

# A kama file reaches C headers through `extern "…";`, which kama's generated C includes in every unit of the program, as
# written: GLFW's header named there comes with no GLFW_INCLUDE_NONE, so it is named only through a C header of ours,
# which this check reads.
direct="$(grep -rnE 'extern[[:space:]]+"<?GLFW/' src tests/src || true)"
if [ -n "$direct" ]; then
    echo "$direct"
    fail "a kama file externs GLFW's header itself, above: extern a header of the package's or the tests' that includes it"
else
    echo "ok   no kama file externs GLFW's header itself"
fi

mkdir -p tests/out
log=tests/out/glfw-deps.log
: > "$log"
reached="" gl=""
for f in ${ours[@]+"${ours[@]}"} ${units[@]+"${units[@]}"}; do
    lang=(); case "$f" in *.m) lang=(-x objective-c) ;; *.h) lang=(-x c) ;; esac
    if deps="$("$cc" ${lang[@]+"${lang[@]}"} -std=gnu11 -M -MG ${flags[@]+"${flags[@]}"} "$f" 2>> "$log")"; then
        deps="$(tr ' \\' '\n\n' <<< "$deps" | grep -v -e '^$' -e ':$' || true)"
        reached+="$deps"$'\n'
        case "$f" in third_party/*) ;; *) gl+="$(grep -E '(^|/)(GL|GLES[0-9]*|OpenGL)/[^/]+\.h$' <<< "$deps" | sed "s|^|$f: |" || true)"$'\n' ;; esac
    else
        fail "$f does not preprocess as kama's build would ($log)"
    fi
done
# The package's C uses no OpenGL, so it includes GLFW with GLFW_INCLUDE_NONE: GLFW's header otherwise includes the
# system's OpenGL header, which a Linux machine has only with OpenGL's development package (Ubuntu's libglfw3-dev pulled
# it in, so the package needed it unseen). GLFW's own sources define GLFW_INCLUDE_NONE themselves, and refuse it from
# outside, so it is never a flag.
gl="$(grep -v '^$' <<< "$gl" || true)"
if [ -n "$gl" ]; then
    echo "$gl"
    fail "the package's or the tests' C reaches an OpenGL header, above: define GLFW_INCLUDE_NONE before GLFW/glfw3.h"
else
    echo "ok   the package's and the tests' C (${#ours[@]} files) reach no OpenGL header"
fi
# GLFW's files: its public headers, under a GLFW/ folder wherever one is found, and its sources' own, in its trees here.
glfw="$(grep -E '(^|/)GLFW/|^third_party/glfw(-config)?/' <<< "$reached" | sort -u || true)"
stray="$(grep -v '^third_party/' <<< "$glfw" | grep -v '^$' || true)"
if [ -n "$stray" ]; then
    echo "$stray"
    fail "the C reaches a GLFW header outside third_party/, above: a system GLFW's, or none"
elif [ -z "$glfw" ]; then
    fail "the C reaches no GLFW header at all: this check read nothing"
else
    echo "ok   the vendored GLFW: the package's C, the tests' and ${#units[@]} GLFW units reach $(grep -c . <<< "$glfw") GLFW files, each in third_party/"
fi
exit "$failed"
