#!/usr/bin/env bash
# One-command setup: Basalt (local inference engine) + Qwen4-35B-A3B configs + OpenCode provider.
# Everything except the model download (~20-27 GB): the end of the run prints the download commands.
#
#   curl -fsSL https://raw.githubusercontent.com/Adin-bima/qwen-basalt-opencode/main/install.sh | bash
#   or, from a clone:  ./install.sh
#
# Env overrides:
#   QWEN_BASALT_HOME  Basalt install folder        (default ~/opt/basalt)
#   QWEN_MODELS_DIR   folder for the .basalt packs (default ~/models/basalt)
#   QWEN_CONFIG_DIR   server configs               (default ~/.config/qwen-basalt)
#   QWEN_BIN_DIR      where qwen / qwen-swarm go   (default ~/.local/bin)
#   BASALT_VERSION    Basalt release tag           (default v0.7.3)
#   QWEN_SKIP_OPENCODE=1  do not install or configure OpenCode
#   QWEN_FORCE=1      skip the hardware checks (install anyway)
set -euo pipefail

REPO=${QWEN_SETUP_REPO:-Adin-bima/qwen-basalt-opencode}
BASALT_VERSION=${BASALT_VERSION:-v0.7.3}
BASALT_HOME=${QWEN_BASALT_HOME:-$HOME/opt/basalt}
MODELS_DIR=${QWEN_MODELS_DIR:-$HOME/models/basalt}
CONFIG_DIR=${QWEN_CONFIG_DIR:-$HOME/.config/qwen-basalt}
BIN_DIR=${QWEN_BIN_DIR:-$HOME/.local/bin}
OC_DIR=${OPENCODE_CONFIG_DIR:-$HOME/.config/opencode}

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarn:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

# --- run from a checkout (curl | bash clones the repo first) -------------------------------------
SRC=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "$(dirname "${BASH_SOURCE[0]}")/bin/qwen" ]; then
  SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
else
  command -v git >/dev/null || die "git is required"
  SRC=$HOME/.local/share/qwen-basalt-opencode
  if [ -d "$SRC/.git" ]; then git -C "$SRC" pull -q --ff-only; else git clone -q "https://github.com/$REPO.git" "$SRC"; fi
  exec bash "$SRC/install.sh" "$@"
fi

# --- 1. preflight ---------------------------------------------------------------------------------
say "Checking the machine"
[ "$(uname -s)" = Linux ] || die "Linux only (Basalt also has Windows builds; not covered by this script)"
arch=$(uname -m)
case $arch in
  x86_64) basalt_arch=x64 ;;
  aarch64) basalt_arch=arm64 ;;
  *) die "unsupported CPU: $arch" ;;
esac
for c in curl tar python3; do command -v "$c" >/dev/null || die "$c is required"; done

problems=()
if command -v nvidia-smi >/dev/null; then
  gpu=$(nvidia-smi --query-gpu=name,compute_cap,memory.total --format=csv,noheader,nounits | head -n 1)
  say "GPU: $gpu"
  cap=$(echo "$gpu" | awk -F', ' '{print $2}')
  vram=$(echo "$gpu" | awk -F', ' '{print $3}')
  case $cap in 12.0|12.1) ;; *) problems+=("GPU compute capability $cap: Basalt needs NVIDIA Blackwell (12.0, RTX 50xx / RTX PRO; 12.1 on DGX Spark)") ;; esac
  [ "${vram:-0}" -ge 15000 ] || warn "VRAM ${vram} MiB: the configs here are tuned for 16 GB; lower max-context in $CONFIG_DIR if the server fails to start"
else
  problems+=("nvidia-smi not found: install the NVIDIA driver (open kernel module, 575+ for CUDA 13)")
fi
glibc=$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{print $2}')
python3 -c 'import sys; sys.exit(0 if tuple(map(int, sys.argv[1].split(".")[:2])) >= (2, 38) else 1)' "${glibc:-0.0}" \
  || problems+=("glibc $glibc: the prebuilt Basalt needs glibc 2.38+ (Ubuntu 24.04+, not 22.04)")
python3 -c 'import sys; sys.exit(0 if sys.version_info>=(3,12) else 1)' \
  || problems+=("python3 $(python3 -V 2>&1): Python 3.12+ is required")
python3 -c 'import venv, ensurepip' 2>/dev/null \
  || problems+=("python3 venv module missing: sudo apt install python3-venv")
ram_gb=$(awk '/MemTotal/ {printf "%d", $2/1048576}' /proc/meminfo)
[ "$ram_gb" -ge 28 ] || warn "RAM ${ram_gb} GB: tested with 32 GB; experts that do not fit in VRAM live in RAM"

if [ ${#problems[@]} -gt 0 ]; then
  for p in "${problems[@]}"; do printf '  - %s\n' "$p" >&2; done
  [ "${QWEN_FORCE:-0}" = 1 ] || die "machine check failed (QWEN_FORCE=1 to install anyway)"
  warn "QWEN_FORCE=1: continuing"
fi

# --- 2. Basalt ------------------------------------------------------------------------------------
dir=$BASALT_HOME/basalt-$BASALT_VERSION-linux-$basalt_arch
if [ -x "$dir/bin/basalt" ]; then
  say "Basalt $BASALT_VERSION already in $dir"
else
  say "Downloading Basalt $BASALT_VERSION ($basalt_arch)"
  mkdir -p "$BASALT_HOME"
  tgz=$BASALT_HOME/basalt-$BASALT_VERSION-linux-$basalt_arch.tar.gz
  curl -fL --progress-bar -o "$tgz" \
    "https://github.com/jesdga95/basalt/releases/download/$BASALT_VERSION/basalt-$BASALT_VERSION-linux-$basalt_arch.tar.gz"
  tar -xzf "$tgz" -C "$BASALT_HOME"
  rm -f "$tgz"
  [ -x "$dir/bin/basalt" ] || die "unexpected archive layout: $dir/bin/basalt not found"
fi

say "Python venv + CUDA 13 runtime (cudart, cuBLAS) in $dir/.venv"
[ -x "$dir/.venv/bin/python" ] || python3 -m venv "$dir/.venv"
"$dir/.venv/bin/python" -m pip install -q --upgrade pip
"$dir/.venv/bin/python" -m pip install -q -r "$dir/requirements.txt" \
  "nvidia-cuda-runtime==13.0.96" "nvidia-cublas==13.1.0.3"

cuda_lib=$(ls -d "$dir"/.venv/lib/python3*/site-packages/nvidia/cu13/lib | head -n 1)
if ! LD_LIBRARY_PATH="$cuda_lib" "$dir/bin/basalt" --help >/dev/null 2>&1; then
  warn "bin/basalt --help failed; run it by hand to see why:"
  warn "  cd $dir && LD_LIBRARY_PATH=$cuda_lib bin/basalt --help"
fi

# --- 3. server configs ----------------------------------------------------------------------------
say "Server configs in $CONFIG_DIR"
mkdir -p "$CONFIG_DIR" "$MODELS_DIR"
python3 - "$CONFIG_DIR" "$MODELS_DIR" <<'PY'
import json, os, sys
cfg_dir, models = sys.argv[1], sys.argv[2]
packs = {
    "nvfp4": ("Qwen4-35B-A3B-NVFP4.basalt", {"reasoning-budget-tokens": 8192}),
    "stq":   ("Qwen4-35B-A3B-STQ-3.000bpw-16GB.basalt", {}),
}
modes = {  # suffix: (alias, max-context, max-running)
    "":       ("qwen4", 524288, 3),   # one shared 512k KV pool, 3 slots (main agent + subagents)
    "-par":   ("qwen4", 327680, 2),
    "-swarm": ("qwen4-swarm", 128000, 4),
}
for pack, (fname, extra) in packs.items():
    for suffix, (alias, ctx, running) in modes.items():
        model = {"model": os.path.join(models, fname), "alias": alias, "gpu": 0, "kv": "nvfp4",
                 "max-context": ctx, "max-running": running, "ple-io": "direct", "vision": "dynamic", **extra}
        conf = {"version": 2, "models": [model],
                "server": {"host": "127.0.0.1", "port": 8094},
                # keep the expert cache in RAM small; without it the NVFP4 pack filled 29 of 30 GB RAM
                "engine": {"resident-budget-gib": 2}}
        with open(os.path.join(cfg_dir, f"qwen4-{pack}{suffix}.json"), "w") as f:
            json.dump(conf, f, indent=2)
            f.write("\n")
PY

cat >"$CONFIG_DIR/MODELS.txt" <<EOF
Download one model pack into $MODELS_DIR (resumable; needs the Hugging Face CLI: pip install -U huggingface_hub).

Recommended, NVFP4 (19.6 GB, used by: qwen, qwen par, qwen swarm):
  hf download jesdga/Qwen4-35B-A3B-Basalt Qwen4-35B-A3B-NVFP4.basalt --local-dir $MODELS_DIR
  page: https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt

Optional, community STQ 3.0 bpw (26.6 GB, used by: qwen stq, qwen stq par, qwen stq swarm):
  hf download florian862-art/Qwen4-35B-A3B-STQ-Basalt Qwen4-35B-A3B-STQ-3.000bpw-16GB.basalt --local-dir $MODELS_DIR
  page: https://huggingface.co/florian862-art/Qwen4-35B-A3B-STQ-Basalt

Without the hf CLI (browser or wget), the direct file URL:
  https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt/resolve/main/Qwen4-35B-A3B-NVFP4.basalt
EOF

# --- 4. commands ----------------------------------------------------------------------------------
say "Installing qwen and qwen-swarm into $BIN_DIR"
mkdir -p "$BIN_DIR"
install -m 755 "$SRC/bin/qwen" "$BIN_DIR/qwen"
install -m 755 "$SRC/bin/qwen-swarm" "$BIN_DIR/qwen-swarm"
case ":$PATH:" in *":$BIN_DIR:"*) ;; *) warn "$BIN_DIR is not on PATH; add: export PATH=\"$BIN_DIR:\$PATH\"" ;; esac

# --- 5. OpenCode ----------------------------------------------------------------------------------
if [ "${QWEN_SKIP_OPENCODE:-0}" != 1 ]; then
  if ! command -v opencode >/dev/null && [ ! -x "$HOME/.opencode/bin/opencode" ]; then
    say "Installing OpenCode"
    curl -fsSL https://opencode.ai/install | bash
  fi
  say "OpenCode provider 'basalt' in $OC_DIR/opencode.json"
  mkdir -p "$OC_DIR/plugin"
  install -m 644 "$SRC/opencode/plugin/noop-guard.js" "$OC_DIR/plugin/noop-guard.js"
  install -m 644 "$SRC/opencode/local-model-rules.md" "$CONFIG_DIR/local-model-rules.md"
  [ -f "$OC_DIR/opencode.json" ] && cp "$OC_DIR/opencode.json" "$OC_DIR/opencode.json.bak-$(date +%Y%m%d-%H%M%S)"
  python3 - "$OC_DIR/opencode.json" "$CONFIG_DIR/local-model-rules.md" <<'PY'
import json, os, sys
path, rules = sys.argv[1], sys.argv[2]
conf = {}
if os.path.exists(path):
    with open(path) as f:
        conf = json.load(f)
conf.setdefault("$schema", "https://opencode.ai/config.json")
mods = {"input": ["text", "image"], "output": ["text"]}
conf.setdefault("provider", {})["basalt"] = {
    "npm": "@ai-sdk/openai-compatible",
    "name": "Basalt (local)",
    "options": {"baseURL": "http://127.0.0.1:8094/v1"},
    "models": {
        "qwen4": {"name": "Qwen4-35B-A3B (Basalt)", "tool_call": True, "attachment": True,
                  "limit": {"context": 524288, "output": 32768}, "modalities": mods},
        # same server model, smaller window: subagents share the 3-slot pool with the main agent
        "qwen4-sub": {"id": "qwen4", "name": "Qwen4-35B-A3B subagent (Basalt, 128k)", "tool_call": True,
                      "attachment": True, "limit": {"context": 128000, "output": 16384}, "modalities": mods},
        "qwen4-swarm": {"name": "Qwen4-35B-A3B swarm (Basalt, 4 x 128k)", "tool_call": True, "attachment": True,
                        "limit": {"context": 128000, "output": 16384}, "modalities": mods},
    },
}
conf.setdefault("model", "basalt/qwen4")
agents = conf.setdefault("agent", {})
for name in ("general", "explore"):
    agents.setdefault(name, {}).setdefault("model", "basalt/qwen4-sub")
instr = conf.setdefault("instructions", [])
if rules not in instr:
    instr.append(rules)
with open(path, "w") as f:
    json.dump(conf, f, indent=1)
    f.write("\n")
print("  default model:", conf["model"])
PY
fi

# --- done -----------------------------------------------------------------------------------------
say "Setup done. One step left: download a model pack."
echo
cat "$CONFIG_DIR/MODELS.txt"
echo
echo "Then:"
echo "  qwen                 # start the server (ready in about 1 minute; Ctrl+C stops it)"
echo "  $SRC/scripts/check.sh   # in a second terminal: checks the server and OpenCode"
echo "  opencode             # use it"
