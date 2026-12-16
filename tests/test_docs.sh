#!/usr/bin/env bash
# Keeps the documentation honest: no repeated lines in --help, every command / option / setting is in the
# man page, the man page is valid and installs (and uninstalls) cleanly.
set -u
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
MAN="$ROOT/man/llama-cozy.1"; BIN="$ROOT/bin/llama-cozy"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
t() { local d=$1; shift; if "$@"; then echo "PASS  $d"; pass=$((pass+1)); else echo "FAIL  $d"; fail=$((fail+1)); fi; }
HELP=$(bash "$BIN" --help 2>&1)

echo "--- --help"
dups=$(grep -v '^$' <<< "$HELP" | sort | uniq -d)
t "no line appears twice" test -z "$dups"
# only the command list under "Usage:" (up to the first blank line), not the examples below it
cmds=$(awk '/^Usage:/{u=1; next} u && /^$/{exit} u && /^  llama-cozy /{print $2}' <<< "$HELP" | grep -v '^\[')
dupcmd=$(sort <<< "$cmds" | uniq -d)
t "no command is listed twice (even with different wording)" test -z "$dupcmd"
[ -n "$dupcmd" ] && echo "      repeated: $dupcmd"
t "mentions the manual" grep -q 'man llama-cozy' <<< "$HELP"

echo "--- man page covers the program"
missing=""; for c in $cmds; do grep -qF "\\fB$c\\fR" "$MAN" || missing="$missing $c"; done
t "every command in --help is documented" test -z "$missing"
[ -n "$missing" ] && echo "      missing in man page:$missing"
keys=$(sed -n 's/^CONFIG_KEYS="\(.*\)"/\1/p' "$BIN")
missing=""; for k in $keys; do grep -qx "\\.B $k" "$MAN" || missing="$missing $k"; done
t "every configuration key is documented" test -z "$missing"
[ -n "$missing" ] && echo "      missing in man page:$missing"
# not ours: fzf's --reverse, and llama.cpp's own --n-gpu-layers that `bench` merely recognises
opts=$(grep -oE '(^|[ |;])--[a-z][a-z-]*\)' "$BIN" | tr -d ' |;)' | sort -u | grep -vxE -- '--reverse|--n-gpu-layers')
missing=""; for o in $opts; do e=${o//-/\\-}; grep -qF -- "$e" "$MAN" || missing="$missing $o"; done
t "every option the program parses is documented" test -z "$missing"
[ -n "$missing" ] && echo "      missing in man page:$missing"

echo "--- man page validity"
if command -v mandoc >/dev/null 2>&1; then
    t "mandoc -Tlint reports nothing" mandoc -Tlint -Wwarning "$MAN"
else echo "SKIP  mandoc not installed"; fi
if command -v groff >/dev/null 2>&1; then
    t "groff reports no warnings" bash -c '[ -z "$(groff -man -ww -z "$1" 2>&1)" ]' _ "$MAN"
else echo "SKIP  groff not installed"; fi

echo "--- install / uninstall"
export HOME="$T/home"; mkdir -p "$HOME"; unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME MANPATH
bash "$ROOT/install.sh" --yes --no-setup --prefix "$T/p" --models-dir "$T/m" >/dev/null 2>&1
t "installer puts llama-cozy.1 into share/man/man1" test -f "$T/p/share/man/man1/llama-cozy.1"
t "…and the ai.1 / ailist.1 aliases" bash -c '[ -L "$1/ai.1" ] && [ -L "$1/ailist.1" ]' _ "$T/p/share/man/man1"
if command -v man >/dev/null 2>&1; then
    for n in ai ailist llama-cozy; do
        t "man $n finds the page" bash -c 'MANPATH="$1" man -w "$2" >/dev/null 2>&1' _ "$T/p/share/man" "$n"
    done
else echo "SKIP  man not installed"; fi
bash "$ROOT/install.sh" --uninstall --prefix "$T/p" >/dev/null 2>&1
t "uninstall removes the man pages" bash -c '[ ! -e "$1/llama-cozy.1" ] && [ ! -e "$1/ai.1" ]' _ "$T/p/share/man/man1"

echo; echo "passed: $pass   failed: $fail"
[ $fail -eq 0 ]
