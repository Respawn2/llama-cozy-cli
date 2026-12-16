# 🦙 llama-cozy-cli

**llama.cpp without the monster command lines.** A tiny, daemon-free launcher for local LLMs on Linux.

```console
$ ai qwen 8b          # chat with the model whose filename contains "qwen" and "8b"
$ ai serve qwen       # OpenAI-compatible API + web UI on localhost
$ ai pull unsloth/Qwen3-8B-GGUF:Q4_K_M
$ ailist
```

Ollama and LM Studio keep a service or an Electron app alive and hold on to VRAM. `llama-cozy` just starts the plain `llama-cli` / `llama-server` binary when you ask and **replaces itself with it** (`exec`), so when you hit `Ctrl+C` there is nothing left running and every byte of RAM/VRAM is back immediately.

## ✨ Features

- **Short commands** — `ai <words>` instead of a 200-character `llama-cli -m … -ngl 99 -c 4096 …`.
- **Fuzzy model matching** — case-insensitive, every word must match: `ai qwen 8b q4`. If several models match you get a picker (`fzf` if installed, a numbered menu otherwise) instead of a silent wrong guess.
- **Works in any shell** — it is a normal executable in `~/.local/bin`, not a shell function. fish, bash, zsh, nushell, dash… all behave identically. Tab-completion for fish, bash and zsh.
- **Works on any distro** — pure bash + coreutils. Optional extras: `curl` (for `pull`), `fzf` (nicer picker).
- **`ai setup` — zero manual work** — detects your GPU and downloads the right official llama.cpp build (CUDA / Vulkan / CPU) plus the CUDA libraries it needs. No compiling, no `LD_LIBRARY_PATH`, no copying files into `/usr`.
- **GPU-agnostic** — NVIDIA / AMD / Vulkan / CPU: whatever your llama.cpp build supports. By default `ai` does **not** pin GPU layers or context: llama.cpp's own `--fit` picks the biggest offload and context that fit your VRAM (partial offload for models bigger than your GPU, instead of an out-of-memory crash). `--cpu` forces CPU.
- **`serve`** — one command for `llama-server` (OpenAI API + web UI), picks a free port automatically.
- **`pull`** — download GGUFs straight from Hugging Face, resumable, handles split models, supports gated repos via `HF_TOKEN`.
- **One-shot & pipes** — `ai qwen -p "Explain TCP"` or `cat notes.txt | ai qwen`.
- **Resumes your last model** — plain `ai` re-opens the previous one.
- **`doctor`** — diagnoses missing binaries, CPU-only builds on GPU machines, wrong paths, leftovers.
- **Reuses existing model folders** (LM Studio, `~/.cache/llama.cpp`, …) — no duplicate multi-GB files. Multimodal `mmproj` files and extra shards of split models are hidden from the list automatically.
- **Safe installer** — idempotent, backs up shell rc files, never touches your models, full `--uninstall`.

## 📦 Install

Requirements: **bash ≥ 4.4** (every current distro), `find`, `du`, `curl`, `tar`. llama.cpp itself is optional: `ai setup` downloads it for you (or bring your own).

```bash
git clone https://github.com/<your-user>/llama-cozy-cli
cd llama-cozy-cli
./install.sh
```

The installer asks for your models folder (it suggests `~/.lmstudio/models`, `~/.cache/llama.cpp`, … if they exist), installs to `~/.local/bin`, adds it to your `PATH` if needed and sets up tab-completion for the shells you have. Then open a new terminal and run `ai doctor`. The manual is installed too: `man ai` (or `man llama-cozy`; if `man` can't find it, the installer prints the `MANPATH` line to add).

| Option | Meaning |
|---|---|
| `-y, --yes` | non-interactive, use sensible defaults |
| `--models-dir DIR` | models folder |
| `--prompt TEXT` | default system prompt |
| `--prefix DIR` | install elsewhere, e.g. `--prefix /usr/local` (uses `sudo` only if required) |
| `--uninstall [--purge]` | remove everything (`--purge` also deletes settings) |

> **Upgrading from the first version** (fish functions / `~/.llama-cozy-env`)? Just run `./install.sh` again — the old functions, rc blocks and env file are removed (with `.cozy-bak` backups) and your old models path and prompt are carried over. Old fish functions would otherwise shadow the new command.

### 🚀 Get llama.cpp automatically

```bash
ai setup                      # auto-detect: NVIDIA → CUDA, AMD/Intel GPU → Vulkan (ROCm on request), else CPU
ai setup --backend vulkan     # force a backend (Vulkan ≈ 40 MB, CUDA ≈ 700 MB, ROCm ≈ 290 MB)
ai setup --backend rocm       # AMD: needs the ROCm runtime installed (see below)
ai setup --dry-run            # show what would be downloaded
ai update                     # newest build, same backend
```

`setup` picks the newest official build that exists for your platform, chooses the CUDA version your driver supports, downloads it into `~/.local/share/llama-cozy/engines/`, checks that it starts and that it sees the GPU, and removes the previous engine. Everything stays inside your home directory; nothing is installed system-wide. Linux x86_64 and arm64.

**AMD users:** the default is Vulkan, which needs nothing extra. `--backend rocm` downloads the official ROCm build, but it does **not** bundle ROCm itself: install your distro's ROCm runtime first (`ai doctor` / `ai setup` tell you exactly which libraries are missing). Which backend is faster depends on the model and GPU, so try both with `ai bench`.

**Already have your own llama.cpp build?** Skip `setup` and point to it: `ai config set BIN_DIR ~/llama.cpp/build/bin`.

## 🕹️ Usage

```text
ai [model words…]            chat (no words = last used model, or a picker)
ai run <model> [options]     same, with options
ai list                      show local models          (also: ailist)
ai web <model>               chat in your browser (= serve --open)
ai serve <model>             OpenAI-compatible server + web UI
ai search <words>            search Hugging Face for GGUF models
ai pull <repo[:quant]|words> download from Hugging Face (search, quant menu, vision projector)
ai info <model>              size, quantization, architecture, vision support
ai rm <model> [-y]           delete a model (all shards)
ai fit <model> [-c N]        dry run: what llama.cpp would offload and which context fits
ai bench <model> [-- …]      llama-bench; raw flags after --, e.g. ai bench lfm -- -t 4,6,8
ai setup [--backend X]       download the right llama.cpp for this PC (also: ai update)
ai doctor                    check the setup
ai config [show|get K|set K V|edit|path]
```

**Run options**

| Option | |
|---|---|
| `-c, --ctx N` | context size (default `auto`: llama.cpp picks what fits) |
| `-s, --system TEXT` | system prompt for this session |
| `-p, --prompt TEXT` | answer once and exit (stdin also works) |
| `--cpu` | no GPU offload |
| `-- …` | everything after is passed to llama.cpp untouched, e.g. `ai qwen -- --temp 0.3 --top-p 0.9` |

**Server**

```bash
ai serve qwen                       # http://127.0.0.1:8080  (UI at /, API at /v1)
ai serve qwen --port 9000 --host 0.0.0.0 -- --api-key SECRET
ai serve qwen --open                # also opens the web UI in your browser
```

Point any OpenAI-compatible client at `http://127.0.0.1:8080/v1`. Binding beyond localhost prints a warning — use `--api-key`.

**Use it from other tools (editors, chat UIs, agents)**

`ai serve` speaks the OpenAI API, so anything that lets you set a custom endpoint works: base URL `http://127.0.0.1:8080/v1`, model name = the model's file name (printed on start), API key = anything. For tool-calling, make sure the server runs with chat templates enabled (newer llama.cpp does by default; otherwise `ai config set EXTRA_ARGS "--jinja"`).

> ⚠️ **Autonomous agents** (OpenClaw and similar) are demanding: they typically want a context of 64k+ tokens and a model strong enough at tool calling, and they get shell/file access. Small models on small GPUs are a poor match; start with a plain chat client and raise `-c` only as far as your VRAM allows.

**Find and download models**

```bash
ai search granite 4.2                       # look on Hugging Face (GGUF repos, most downloaded first)
ai pull granite 4.2                         # same search, then pick from the list and download
ai pull unsloth/Qwen3-8B-GGUF               # a repo: shows the available quants with sizes, you pick
ai pull unsloth/Qwen3-8B-GGUF:Q6_K          # or name the quant (substring: ":q6" works too)
ai pull https://huggingface.co/user/repo/blob/main/model-Q8_0.gguf   # a link copied from the website
HF_TOKEN=hf_xxx ai pull org/gated-model-GGUF:Q4_K_M
```

When a repo has several quantizations you get a menu (`fzf` if installed, a numbered list otherwise) with file sizes and a ★ on the usual good default `Q4_K_M`. A repo that only has `Q8_0` simply works — nothing is assumed. Without a terminal (scripts, CI) `ai pull repo` takes `Q4_K_M` if it exists and otherwise asks you to name a quant. Split models (`…-00001-of-00003.gguf`) are downloaded completely. Files land in `<MODELS_DIR>/<user>/<repo>/`; interrupted downloads resume when you run the same command again. `HF_ENDPOINT` points to a mirror (default `https://huggingface.co`).

**Vision models** (they come with a separate `mmproj` projector file)

`ai pull` fetches the best projector (F16 preferred) automatically and puts it next to the model; `--no-vision` skips it. When you run or serve a model, `ai` looks for a projector next to it (also one folder up), checks that it really is one by reading its GGUF header (`general.architecture = clip`), and enables vision. In a folder shared by many models the projector's file name has to match the model. No projector → text-only, silently. Projectors take extra VRAM: `--text-only` ignores it (`ai web qwen-vl --text-only`).

```bash
ai list              # shows size, quantization, architecture and 👁 for models that can see images
ai info qwen3-vl     # details for one model: architecture, projector, vision yes/no
```

## ⚙️ Configuration

Stored in `~/.config/llama-cozy/config` (plain `KEY=value`, parsed — never `source`d). Manage it with `ai config`.

| Key | Default | |
|---|---|---|
| `MODELS_DIR` | `~/.local/share/llama-cozy/models` | where `.gguf` files live (searched recursively) |
| `SYSTEM_PROMPT` | short helpful-assistant prompt | |
| `CTX` | `auto` | context size; `auto` = let llama.cpp fit it to your memory, or a number |
| `GPU_LAYERS` | `auto` | layers on the GPU; `auto` = let llama.cpp decide, `0` = CPU only, or a number |
| `FIT_TARGET` | *(empty)* | MiB of VRAM `--fit` keeps free (llama.cpp's default is 1024; try `512` on a small GPU) |
| `HOST` / `PORT` | `127.0.0.1` / `8080` | for `ai serve` |
| `BIN_DIR` | *(empty)* | folder with `llama-cli` / `llama-server` if not in `PATH` |
| `EXTRA_ARGS` | *(empty)* | always appended, e.g. `-fa on --temp 0.7` |

Flash attention and colors are left to llama.cpp's own defaults (modern builds enable what your hardware supports). Force it with `ai config set EXTRA_ARGS "-fa on"`.

## 🧩 How it works

`ai` is a symlink to a single bash script. It reads the config, resolves the model, builds the right `llama-cli`/`llama-server` command line and `exec`s it. No daemon, no background process, no shell-specific code — which is why it behaves the same everywhere. Detection for the system-prompt flag (`--system-prompt` vs. the older `-cnv -p`) is automatic.

## 🩹 Repairing library problems

`ai doctor` names every shared library a GPU backend can't find (for example `libcublas.so.13`). `ai doctor --fix` then:

1. looks for exactly that library (matched by its full name, so a `libcublas.so.12` is never mistaken for the `.13` your engine needs) in the usual places (`/usr/local`, `/opt`, `/usr/lib*`) — for instance a CUDA toolkit you installed with `dnf`/`apt`;
2. if found, shows you the folder and offers to list it in `/etc/ld.so.conf.d/llama-cozy-cuda.conf` and run `ldconfig` (asks for `sudo`; undo with `sudo rm /etc/ld.so.conf.d/llama-cozy-cuda.conf && sudo ldconfig`);
3. if not found anywhere, tells you so — `ai setup` downloads the CUDA libraries together with llama.cpp, no root needed;
4. when you use the managed engine, lists old `llama-*` / `libggml*` / `libllama*` files you copied by hand into `/usr/local` or `/usr/lib64` that no package owns, and removes them **only if you say yes** (`--yes` never deletes anything).

`ai` never installs third-party repositories or toolkits for you, and never touches `LD_LIBRARY_PATH` outside the programs it starts.

## 🔧 Troubleshooting

| Symptom | Fix |
|---|---|
| `ai: command not found` | open a new terminal; or add `~/.local/bin` to `PATH`; run `./install.sh` again |
| Old behaviour / wrong `ai` | `ai doctor` reports shadowing functions or another `ai` binary |
| Runs on CPU despite a GPU | `ai doctor` shows it (add `--fix` for library path problems). Run `ai setup` (or `ai setup --backend vulkan`). After a driver update, **reboot** — `nvidia-smi: Driver/library version mismatch` means the old kernel module is still loaded |
| `out of memory` | smaller quant, `-c 2048`, or fewer layers: `ai config set GPU_LAYERS 20`; or keep more VRAM free for other apps: `ai config set FIT_TARGET 1536`. `ai fit <model>` shows what llama.cpp would choose. Older llama.cpp builds without `--fit` get the fixed `-ngl 99 -c 4096` |
| Model not listed | check `ai config get MODELS_DIR`; `mmproj*` files and non-first shards are hidden on purpose |

## 🗺️ Roadmap

- [ ] per-model presets (context, prompt, sampling)
- [ ] repetition-safe sampling presets (`--repeat-penalty`, DRY) per model
- [ ] packaging: COPR (Fedora), AUR, `.deb`

PRs and issues welcome.

## ⚖️ License

[MIT](LICENSE)
