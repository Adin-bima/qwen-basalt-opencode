# Local Qwen4 for OpenCode (Basalt)

Run Qwen4-35B-A3B locally on one NVIDIA Blackwell GPU (16 GB is enough) and use it as the model in
[OpenCode](https://opencode.ai). Engine: [Basalt](https://github.com/jesdga95/basalt). Experts that do not fit in
VRAM stay in system RAM.

## Easiest: let your coding agent do it

Give your agent (Claude Code, OpenCode, Codex, ...) this message:

> Set up the local Qwen model from https://github.com/Adin-bima/qwen-basalt-opencode for me. Follow its AGENTS.md.

It checks your machine, runs the installer, gives you the model download command and verifies the result.

## Important: the model needs your project rules

Out of the box this model is **not** good enough to work on a real codebase unattended. Without written rules it
loops while "waiting" (calling tools that do nothing), burns hundreds of thousands of thinking tokens on
"Decision... no wait", reads files one by one instead of searching, edits the wrong checkout, rewrites existing
components instead of reusing them and ignores team conventions it was never shown. We saw every one of these.

What fixed it for us, and what you need too:

1. **Local-model rules** (installed for you): `~/.config/qwen-basalt/local-model-rules.md`, loaded in every
   OpenCode session. Waiting, stopping, edit budget, "decide once".
2. **Your project's rules and conventions, written down** (you write this): code conventions (folder structure,
   naming, which shared components / helpers / types to reuse, styling, i18n, error handling), test rules, git
   rules (branch, commit, PR), ticket workflow, and what is forbidden. Put the essentials in the repo's
   `AGENTS.md` and a small task router (about 5 KB) that maps each task type to the files the model must read
   first and the hard rules for it. Qwen in OpenCode only sees `AGENTS.md` and the
   `instructions` files; it does not discover skills, long docs or memory notes by itself.
   Start from [`opencode/task-router.example.md`](opencode/task-router.example.md), add its path to `instructions`
   in `~/.config/opencode/opencode.json`, and add one line each time the model makes a new mistake.
3. **Guard plugin** (installed for you): `noop-guard.js` refuses the no-op tool calls behind the waiting loop.

Skip step 2 and expect the model to get lost on anything bigger than a single-file change. A strong cloud model
guesses missing conventions from the code; this one does not. Whatever is not written down, it will do its own way.

## By hand

1. Install (everything except the model):

   ```sh
   curl -fsSL https://raw.githubusercontent.com/Adin-bima/qwen-basalt-opencode/main/install.sh | bash
   ```

2. Download the model pack (19.6 GB, resumable):

   ```sh
   pip install -U huggingface_hub
   hf download jesdga/Qwen4-35B-A3B-Basalt Qwen4-35B-A3B-NVFP4.basalt --local-dir ~/models/basalt
   ```

   Page: https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt. The installer prints the same command and an
   alternative pack (`~/.config/qwen-basalt/MODELS.txt`).

3. Start the server and check:

   ```sh
   qwen                                                      # terminal 1, ready in about 1 minute
   ~/.local/share/qwen-basalt-opencode/scripts/check.sh      # terminal 2 (or scripts/check.sh in a clone)
   opencode                                                  # use it
   ```

## Requirements

- Linux x86-64 or arm64, NVIDIA Blackwell GPU (RTX 50xx / RTX PRO Blackwell, compute capability 12.0; DGX Spark 12.1).
- NVIDIA driver with CUDA 13 support. The CUDA runtime itself comes from pip; no toolkit needed.
- glibc 2.38+ (Ubuntu 24.04 or newer), Python 3.12+ with `venv`, `curl`, `git`.
- About 32 GB RAM. Tested: RTX 5070 Ti 16 GB, 30 GB RAM, OpenCode 2.5.1, Basalt v0.7.3.

## What gets installed

| Where | What |
|---|---|
| `~/opt/basalt/basalt-v0.7.3-linux-x64/` | Basalt engine + `.venv` with the CUDA 13 runtime |
| `~/.config/qwen-basalt/` | server configs `qwen4-{nvfp4,stq}{,-par,-swarm}.json`, `MODELS.txt`, local-model rules |
| `~/.local/bin/qwen`, `qwen-swarm` | start the server; run prompt files in parallel |
| `~/.config/opencode/opencode.json` | provider `basalt` (merged, backup kept), default model `basalt/qwen4` |
| `~/.config/opencode/plugin/noop-guard.js` | stops Qwen looping on `return "end"` tool calls |

Paths can be changed with env vars; see the top of `install.sh`.

## Modes

| Command | Slots x context | Use |
|---|---|---|
| `qwen` | 3, sharing 512k | OpenCode: main agent + subagents |
| `qwen par` | 2 x 320k | two long sessions |
| `qwen swarm` | 4 x 128k | `qwen-swarm` batch jobs (model `basalt/qwen4-swarm`) |
| `qwen stq [par\|swarm]` | same | STQ 3.0 bpw pack instead of NVFP4 |

All modes use port 8094, so only one runs at a time.

Why NVFP4 is the default (measured on a 5070 Ti): 254 vs 186 tokens/s across 4 swarm slots, closer to BF16
(KLD 0.072 vs 0.133), about 40% fewer thinking tokens on the same coding eval. STQ is faster on a single slot
(380 vs 288 tokens/s). Thinking is capped at 8192 tokens per reply in the NVFP4 configs to stop long
"no wait..." loops.

## Credits

This repo only glues other people's work together. Nothing below is bundled here; the installer downloads each
piece from its own source, under its own license.

| Project | Used for | Source | License |
|---|---|---|---|
| Basalt, by Jesús Gulfo | inference engine and server | https://github.com/jesdga95/basalt ([site](https://basalt.jgulfo.com)) | MIT |
| Qwen4-35B-A3B, by the Qwen team (Alibaba) | the model | https://huggingface.co/Qwen/Qwen4-35B-A3B | Apache-2.0 |
| Qwen4-35B-A3B Basalt packs (NVFP4), by jesdga | default model pack | https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt | Apache-2.0 |
| Qwen4-35B-A3B STQ packs, by florian862-art | optional model pack | https://huggingface.co/florian862-art/Qwen4-35B-A3B-STQ-Basalt | Apache-2.0 |
| DFlash 2 drafter, by RadixArk | speculative decoding, inside the packs | https://huggingface.co/RadixArk/Qwen4-35B-A3B-NVFP4 | see source |
| OpenCode | coding agent that uses the model | https://github.com/anomalyco/opencode ([site](https://opencode.ai)) | MIT |
| NVIDIA CUDA runtime and cuBLAS wheels | GPU libraries in Basalt's venv | https://pypi.org/project/nvidia-cuda-runtime/, https://pypi.org/project/nvidia-cublas/ | NVIDIA license |
| Hugging Face Hub CLI (`hf`) | model download | https://github.com/huggingface/huggingface_hub | Apache-2.0 |

Basalt's Python dependencies come from its own `requirements.txt`; its third-party notices are in
`THIRD_PARTY_LICENSES` inside the Basalt release. Performance numbers in this README are our own measurements.

## License

MIT for the scripts and configs in this repo (see `LICENSE`). The projects above keep their own licenses.
