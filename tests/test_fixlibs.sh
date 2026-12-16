#!/usr/bin/env bash
# Tests `ai doctor --fix`: registering shared libraries the linker doesn't know, and the opt-in cleanup of
# stray llama.cpp files. It REALLY writes /etc/ld.so.conf.d and /usr/local, so it only runs in a
# disposable environment (CI, container):  COZY_TEST_SYSTEM=1 bash tests/test_fixlibs.sh
set -u
[ "${COZY_TEST_SYSTEM:-}" = 1 ] || { echo "SKIP  (set COZY_TEST_SYSTEM=1 — this test modifies system folders)"; exit 0; }
command -v gcc >/dev/null 2>&1 || { echo "SKIP  (no gcc)"; exit 0; }
SUDO=""; if [ "$(id -u)" != 0 ]; then command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null && SUDO=sudo || { echo "SKIP  (needs root or passwordless sudo)"; exit 0; }; fi

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
LDC=$(command -v ldconfig || echo /sbin/ldconfig)
T=$(mktemp -d); LIBDIR=/opt/llamacozy-test/lib; CONF=/etc/ld.so.conf.d/llama-cozy-cuda.conf
cleanup() { $SUDO rm -rf /opt/llamacozy-test /usr/local/lib/libggml-llamacozytest.so "$CONF" "$T"; $SUDO "$LDC" 2>/dev/null; }
trap cleanup EXIT
export HOME="$T/home"; mkdir -p "$HOME"; unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME LLAMA_MODELS_DIR
ai() { bash "$ROOT/bin/llama-cozy" "$@" </dev/null 2>&1; }
pass=0; fail=0
t() { local d=$1; shift; if "$@"; then echo "PASS  $d"; pass=$((pass+1)); else echo "FAIL  $d"; fail=$((fail+1)); fi; }
has() { grep -qF -- "$2" <<< "$1"; }

# --- build a "GPU backend" that needs libfakecuda.so.9, which lives in a folder the linker doesn't know
echo 'int fake(void){return 1;}' > "$T/f.c"; printf 'extern int fake(void);\nint main_(void){return fake();}\n' > "$T/b.c"
$SUDO mkdir -p "$LIBDIR"
$SUDO gcc -shared -fPIC -Wl,-soname,libfakecuda.so.9 -o "$LIBDIR/libfakecuda.so.9" "$T/f.c"
ENG="$T/engine"; mkdir -p "$ENG"
gcc -shared -fPIC -o "$ENG/libggml-cuda.so" "$T/b.c" -Wl,--no-as-needed -L"$LIBDIR" -l:libfakecuda.so.9
printf '#!/bin/sh\nexit 0\n' > "$ENG/llama-cli"; chmod +x "$ENG/llama-cli"
bash "$ROOT/bin/llama-cozy" config set BIN_DIR "$ENG" >/dev/null 2>&1

echo "--- registering a library the system has but the linker doesn't know"
out=$(ai doctor)
t "doctor reports the missing library" has "$out" "libfakecuda.so.9"
t "…and points to --fix" has "$out" "doctor --fix"
out=$(ai doctor --fix --yes)
t "--fix finds the folder by soname" has "$out" "$LIBDIR"
t "--fix registers it" test -f "$CONF"
t "the config file lists that folder" grep -qx "$LIBDIR" "$CONF"
t "the library now resolves" bash -c '! LD_LIBRARY_PATH= ldd "$1" | grep -q "not found"' _ "$ENG/libggml-cuda.so"
out=$(ai doctor)
t "doctor no longer complains" bash -c '! grep -q "can.t load" <<< "$0"' "$out"

echo "--- a library that exists nowhere"
$SUDO rm -f "$CONF"; $SUDO "$LDC"
$SUDO rm -f "$LIBDIR/libfakecuda.so.9"
out=$(ai doctor --fix --yes)
t "says it was not found anywhere" has "$out" "not found anywhere"
t "…and offers 'ai setup' instead" has "$out" "setup"
t "…and writes nothing" test ! -e "$CONF"

echo "--- stray files: only with a managed engine, only unowned, only after a yes"
M="$HOME/.local/share/llama-cozy/engines"; mkdir -p "$M/b1-cpu"
cp "$ENG/llama-cli" "$M/b1-cpu/llama-cli"; ln -sfn "$M/b1-cpu" "$M/current"
bash "$ROOT/bin/llama-cozy" config set BIN_DIR "" >/dev/null 2>&1
$SUDO sh -c 'echo x > /usr/local/lib/libggml-llamacozytest.so'
KEEP=0; if [ ! -e /usr/local/bin/llama-cozy ]; then $SUDO sh -c 'echo x > /usr/local/bin/llama-cozy'; KEEP=1; fi
PTY_PROMPT='\[y/N\]' python3 "$ROOT/tests/pty_drive.py" n bash "$ROOT/bin/llama-cozy" doctor --fix >/dev/null 2>&1
t "answering no keeps the file" test -e /usr/local/lib/libggml-llamacozytest.so
PTY_PROMPT='\[y/N\]' python3 "$ROOT/tests/pty_drive.py" y bash "$ROOT/bin/llama-cozy" doctor --fix >/dev/null 2>&1
t "answering yes removes it" test ! -e /usr/local/lib/libggml-llamacozytest.so
if [ $KEEP = 1 ]; then t "llama-cozy itself is never touched" test -e /usr/local/bin/llama-cozy; $SUDO rm -f /usr/local/bin/llama-cozy; fi
bash "$ROOT/bin/llama-cozy" config set BIN_DIR "$ENG" >/dev/null 2>&1
$SUDO sh -c 'echo x > /usr/local/lib/libggml-llamacozytest.so'
out=$(ai doctor --fix --yes)
t "with a manual BIN_DIR nothing is offered for removal" bash -c '! grep -q "no package owns" <<< "$0"' "$out"
t "--yes never deletes files" test -e /usr/local/lib/libggml-llamacozytest.so

echo; echo "passed: $pass   failed: $fail"
[ $fail -eq 0 ]
