#!/usr/bin/env bash
# Offline tests: search, pull (quant choice, split files, vision projector), architecture detection.
# Talks to tests/mock_hf.py instead of the real Hugging Face.
set -u
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d)
trap 'kill "$SRV" 2>/dev/null; rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME/stub"
unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME LLAMA_MODELS_DIR LLAMA_PROMPT

PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
python3 "$ROOT/tests/mock_hf.py" "$PORT" & SRV=$!
export HF_ENDPOINT="http://127.0.0.1:$PORT"
for _ in $(seq 50); do curl -fs "$HF_ENDPOINT/api/models" >/dev/null 2>&1 && break; sleep 0.1; done

# fake llama.cpp: prints its arguments; --help advertises the flags we probe for
cat > "$HOME/stub/llama-cli" <<'S'
#!/bin/bash
[ "$1" = "--help" ] && { echo "--mmproj FILE"; echo "--system-prompt P"; exit 0; }
echo "STUB-CLI:" "$@"
S
chmod +x "$HOME/stub/llama-cli"; export PATH="$HOME/stub:$PATH"

ai() { bash "$ROOT/bin/llama-cozy" "$@"; }
pass=0; fail=0
t() { local d=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $d"; pass=$((pass+1)); else echo "FAIL  $d"; fail=$((fail+1)); fi; }
M="$HOME/models"; ai config set MODELS_DIR "$M" >/dev/null 2>&1

echo "--- search"
out=$(ai search granite 4.2 2>&1)
t "search finds the repo (also for 'granite 4.2' with a space)" grep -q 'acme/Granite-4.2-GGUF' <<< "$out"
t "search shows downloads and likes" grep -q '↓12.3k' <<< "$out"

echo "--- pull: search + default quant without a terminal"
ai pull granite 4.2 </dev/null >/dev/null 2>&1
t "pull <words> searched, picked the only hit and used Q4_K_M" test -f "$M/acme/Granite-4.2-GGUF/Granite-4.2-Q4_K_M.gguf"
t "…and did not download other quants" test ! -e "$M/acme/Granite-4.2-GGUF/Granite-4.2-Q8_0.gguf"

echo "--- pull: choosing a quant"
ai pull acme/Granite-4.2-GGUF:Q8_0 </dev/null >/dev/null 2>&1
t "repo:Q8_0 downloads exactly that quant" test -f "$M/acme/Granite-4.2-GGUF/Granite-4.2-Q8_0.gguf"
out=$(ai pull acme/Granite-4.2-GGUF:Q </dev/null 2>&1); rc=$?
t "an ambiguous quant without a terminal fails and lists the options" test $rc -ne 0
t "…and names the variants with sizes" grep -q 'Q2_K' <<< "$out"
if command -v fzf >/dev/null 2>&1; then echo "SKIP  interactive menu (fzf installed)"; else
    LLAMA_MODELS_DIR="$T/m3" python3 "$ROOT/tests/pty_drive.py" 1 bash "$ROOT/bin/llama-cozy" pull acme/Granite-4.2-GGUF >/dev/null 2>&1
    t "interactive menu: choice 1 = smallest file (Q2_K)" test -f "$T/m3/acme/Granite-4.2-GGUF/Granite-4.2-Q2_K.gguf"
fi

echo "--- pull: a repo with only Q8_0 + vision projector"
ai pull acme/Qwen3-VL-GGUF </dev/null >/dev/null 2>&1
D="$M/acme/Qwen3-VL-GGUF"
t "only-Q8 repo works without asking (no Q4_K_M needed)" test -f "$D/Qwen3-VL-8B-Q8_0.gguf"
t "projector downloaded next to the model (F16 preferred)" test -f "$D/mmproj-F16.gguf"
t "…and only the best one" test ! -e "$D/mmproj-BF16.gguf"
LLAMA_MODELS_DIR="$T/m2" ai pull acme/Qwen3-VL-GGUF --no-vision </dev/null >/dev/null 2>&1
t "--no-vision skips the projector" test ! -e "$T/m2/acme/Qwen3-VL-GGUF/mmproj-F16.gguf"

echo "--- pull: split models"
ai pull acme/Split-GGUF:Q4_K_M </dev/null >/dev/null 2>&1
t "all parts downloaded" test -f "$M/acme/Split-GGUF/Big-Q4_K_M-00002-of-00002.gguf"
names=$(ai list --names)
t "list shows the split model once (first part)" grep -qx 'Big-Q4_K_M-00001-of-00002' <<< "$names"
t "…and not the other part" bash -c '! grep -q "00002-of" <<< "$0"' "$names"

echo "--- architecture + vision detection"
out=$(ai list 2>&1)
t "list shows the architecture" grep -q 'qwen3vl' <<< "$out"
t "list marks the vision model" grep -q '👁' <<< "$out"
out=$(ai info qwen3-vl 2>&1)
t "info: architecture" grep -q 'arch:    qwen3vl' <<< "$out"
t "info: projector" grep -q 'vision:  yes (mmproj-F16.gguf)' <<< "$out"
out=$(ai info granite q4 2>&1)
t "info: text model says text only" grep -q 'vision:  no (text only)' <<< "$out"

echo "--- run picks the projector up automatically"
out=$(ai qwen3-vl </dev/null 2>&1)
t "vision model → --mmproj added" grep -q -- '--mmproj .*mmproj-F16.gguf' <<< "$out"
out=$(ai qwen3-vl --text-only </dev/null 2>&1)
t "--text-only → no --mmproj" bash -c '! grep -q -- "--mmproj" <<< "$0"' "$out"
out=$(ai granite q4 </dev/null 2>&1)
t "text model → no --mmproj" bash -c '! grep -q -- "--mmproj" <<< "$0"' "$out"

echo "--- pairing in a shared folder"
F="$T/flat"; mkdir -p "$F"
python3 "$ROOT/tests/mkgguf.py" qwen2vl 3000 "$F/Alpha-VL-7B-Q4_K_M.gguf"
python3 "$ROOT/tests/mkgguf.py" llama   3000 "$F/Beta-3B-Q4_K_M.gguf"
python3 "$ROOT/tests/mkgguf.py" clip    1000 "$F/mmproj-Alpha-VL-7B-F16.gguf"
python3 "$ROOT/tests/mkgguf.py" llama   1000 "$F/mmproj-not-really.gguf"
out=$(LLAMA_MODELS_DIR="$F" ai info alpha 2>&1)
t "shared folder: the projector with the matching name is used" grep -q 'mmproj-Alpha-VL-7B-F16.gguf' <<< "$out"
out=$(LLAMA_MODELS_DIR="$F" ai info beta 2>&1)
t "shared folder: an unrelated model gets none (and the fake 'mmproj' is ignored)" grep -q 'vision:  no' <<< "$out"
echo "not a gguf" > "$F/junk.gguf"
out=$(LLAMA_MODELS_DIR="$F" ai info junk 2>&1)
t "unreadable header → arch unknown, no crash" grep -q 'arch:    unknown' <<< "$out"

echo; echo "passed: $pass   failed: $fail"
[ $fail -eq 0 ]
