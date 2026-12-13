# Agent instructions: set this up for the user

You were given this repository so you can install a local Qwen4-35B-A3B coding model (served by Basalt) and connect
it to OpenCode on the user's machine. Do the whole setup yourself, step by step, until `scripts/check.sh` passes.
Ask the user only where a step below says so.

## Steps

1. **Check the machine** (read-only):
   `uname -sm; nvidia-smi --query-gpu=name,compute_cap,memory.total,driver_version --format=csv; ldd --version | head -1; python3 -V; free -g`
   Needed: Linux x86-64 (or arm64), an NVIDIA Blackwell GPU (compute capability 12.0, e.g. RTX 5070 Ti / 5080 /
   5090, or 12.1 on DGX Spark), a driver that supports CUDA 13, glibc 2.38+ (Ubuntu 24.04+), Python 3.12+ with venv,
   about 32 GB RAM. Tested on: RTX 5070 Ti 16 GB, 30 GB RAM, Ubuntu 24.04-based distro, OpenCode 2.5.1.
   Not Blackwell, or glibc older than 2.38: stop and tell the user. The prebuilt engine will not run there.

2. **Install** (one command, safe to re-run):
   `curl -fsSL https://raw.githubusercontent.com/Adin-bima/qwen-basalt-opencode/main/install.sh | bash`
   or from a clone: `./install.sh`.
   It downloads Basalt, creates its Python venv with the CUDA 13 runtime, writes the server configs to
   `~/.config/qwen-basalt/`, installs `qwen` and `qwen-swarm` to `~/.local/bin`, installs OpenCode if missing, and
   adds the `basalt` provider to `~/.config/opencode/opencode.json` (a backup is written next to it).
   A missing system package (e.g. `python3-venv`): tell the user the `sudo apt install ...` command and wait.

3. **Model download: the user does this.** It is 20-27 GB. Show them the commands from
   `~/.config/qwen-basalt/MODELS.txt` (NVFP4 pack is the default), then wait for them to say it finished.
   Do not start the download yourself unless the user asks you to; if they do, run it in the background.

4. **Start the server**: the user runs `qwen` in its own terminal (it stays in the foreground; ready in about
   1 minute when the log shows the server listening on 127.0.0.1:8094). If you run it yourself, run it in the
   background and read its log.

5. **Project rules: tell the user this clearly.** The model does not work well on a real codebase without
   written rules (it loops while waiting, over-thinks, edits the wrong place, ignores team conventions).
   The installer added the generic local-model rules. The user still needs their project's rules and
   conventions written down: code conventions (structure, naming, components/helpers/types to reuse, styling,
   i18n, error handling), test rules, git rules, ticket workflow, and what is forbidden, in the repo's `AGENTS.md`
   plus a task router:
   copy `opencode/task-router.example.md`, fill it in for their repo (task type -> files to read first -> hard
   rules, about 5 KB), and add its path to `instructions` in `~/.config/opencode/opencode.json`. Offer to draft it
   from their repo's AGENTS.md / docs; ask before writing it into their project.

6. **Verify**: `~/.local/share/qwen-basalt-opencode/scripts/check.sh` (or `scripts/check.sh` in the clone).
   Every line must say `ok`. Then tell the user to run `opencode` in a project folder.

## When something fails

- Server exits at start with an out-of-memory error: lower `max-context` (e.g. 262144) or `max-running` in the
  config it printed (`~/.config/qwen-basalt/qwen4-*.json`) and start again.
- `error while loading shared libraries: libcudart` / `libcublas`: the venv lacks the CUDA wheels; re-run install.
- `GLIBC_2.38 not found`: the OS is too old for the prebuilt engine; Basalt must be built from source
  (https://github.com/jesdga95/basalt, docs/building.md). Tell the user before doing that.
- Name a cause only with the error line that proves it.

## Usage summary for the user

- `qwen`: NVFP4 pack, 3 slots sharing 512k context (main agent + subagents). `qwen par`: 2 x 320k.
  `qwen swarm`: 4 x 128k for parallel batch jobs. `qwen stq ...`: same modes with the STQ pack.
  Only one runs at a time (all on port 8094).
- OpenCode models: `basalt/qwen4` (default), `basalt/qwen4-sub` (subagents), `basalt/qwen4-swarm` (with `qwen swarm`).
- `qwen-swarm -h`: run several prompt files in parallel against `qwen swarm`.
