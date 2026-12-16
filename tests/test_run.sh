#!/usr/bin/env bash
# Offline tests for how `ai` builds the llama.cpp command line (auto memory fit, explicit values, old builds).
set -u
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME/stub" "$HOME/models"
unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME LLAMA_MODELS_DIR LLAMA_PROMPT

# Fake llama.cpp tools. STUB_FIT=1 → they advertise --fit like a modern build.
for tool in llama-cli llama-server llama-bench llama-fit-params; do
cat > "$HOME/stub/$tool" <<S
#!/bin/bash
if [ "\$1" = "--list-devices" ]; then [ -n "\${STUB_GPU:-}" ] && echo "  CUDA0: Fake GPU (4096 MiB)"; exit 0; fi
if [ "\$1" = "--help" ]; then
    [ -n "\${STUB_FIT:-}" ] && { echo "-fit, --fit [on|off]"; echo "-fitt, --fit-target MiB"; echo "-st, --single-turn"; }
    echo "--system-prompt P"; exit 0
fi
printf '$tool:'; printf ' [%s]' "\$@"; echo
S
chmod +x "$HOME/stub/$tool"; done
printf '#!/bin/sh\necho "GPU 0: Fake"\n' > "$HOME/stub/nvidia-smi"; chmod +x "$HOME/stub/nvidia-smi"
export PATH="$HOME/stub:$PATH"
: > "$HOME/models/Test-Q4_K_M.gguf"

ai() { bash "$ROOT/bin/llama-cozy" "$@" </dev/null 2>&1; }
pass=0; fail=0
has()  { grep -qF -- "$1" <<< "$2"; }
t() { local d=$1; shift; if "$@"; then echo "PASS  $d"; pass=$((pass+1)); else echo "FAIL  $d"; fail=$((fail+1)); fi; }
nothas() { ! has "$1" "$2"; }
ai config set MODELS_DIR "$HOME/models" >/dev/null

echo "--- modern llama.cpp (has --fit)"
export STUB_FIT=1
out=$(ai test)
t "auto: no -ngl is passed (llama.cpp's --fit decides)" nothas '[-ngl]' "$out"
t "auto: no -c is passed" nothas '[-c]' "$out"
t "auto: the info line says so" has 'auto' "$out"
out=$(ai test -c 8192)
t "explicit -c is passed through" has '[-c] [8192]' "$out"
t "…and -ngl is still left to --fit" nothas '[-ngl]' "$out"
out=$(ai test --cpu)
t "--cpu forces -ngl 0" has '[-ngl] [0]' "$out"
ai config set GPU_LAYERS 20 >/dev/null
out=$(ai test)
t "GPU_LAYERS=20 in the config is passed" has '[-ngl] [20]' "$out"
ai config set GPU_LAYERS auto >/dev/null
ai config set FIT_TARGET 512 >/dev/null
out=$(ai test)
t "FIT_TARGET is passed to --fit-target" has '[--fit-target] [512]' "$out"
ai config set FIT_TARGET "" >/dev/null

out=$(ai test -p "hello")
t "one-shot uses -st on a modern build" has '[-st]' "$out"
t "…and not the removed -no-cnv" nothas '[-no-cnv]' "$out"

echo "--- old llama.cpp (no --fit)"
unset STUB_FIT
out=$(ai test)
t "falls back to -ngl 99" has '[-ngl] [99]' "$out"
t "falls back to -c 4096" has '[-c] [4096]' "$out"
out=$(ai test -p "hello")
t "one-shot falls back to -no-cnv on an old build" has '[-no-cnv]' "$out"
ai config set FIT_TARGET 512 >/dev/null
out=$(ai test)
t "FIT_TARGET is not passed (the flag would be unknown)" nothas '--fit-target' "$out"
ai config set FIT_TARGET "" >/dev/null

echo "--- server, bench, fit"
export STUB_FIT=1
out=$(ai serve test --port 18999)
t "serve: auto leaves -ngl/-c unset" nothas '[-ngl]' "$out"
t "serve: still passes the alias and port" has '[--port] [18999]' "$out"
out=$(ai bench test)
t "bench: auto leaves -ngl unset" nothas '[-ngl]' "$out"
ai config set GPU_LAYERS 33 >/dev/null; out=$(ai bench test)
t "bench: explicit GPU_LAYERS is used" has '[-ngl] [33]' "$out"
ai config set GPU_LAYERS auto >/dev/null
out=$(ai fit test -c 16384)
t "fit: asks llama-fit-params about the model" has 'llama-fit-params: [-m]' "$out"
t "fit: passes the requested context" has '[-c] [16384]' "$out"
t "fit warns when an NVIDIA GPU exists but llama.cpp cannot see it" has 'not visible to llama.cpp' "$out"
out=$(STUB_GPU=1 ai fit test)
t "fit: no warning when llama.cpp sees the GPU" nothas 'not visible' "$out"

echo "--- config validation"
t "CTX=banana is rejected" bash -c '! bash "$1" config set CTX banana >/dev/null 2>&1' _ "$ROOT/bin/llama-cozy"
t "CTX=auto is accepted" bash -c 'bash "$1" config set CTX auto >/dev/null 2>&1' _ "$ROOT/bin/llama-cozy"
t "CTX=32768 is accepted" bash -c 'bash "$1" config set CTX 32768 >/dev/null 2>&1' _ "$ROOT/bin/llama-cozy"

echo; echo "passed: $pass   failed: $fail"
[ $fail -eq 0 ]
