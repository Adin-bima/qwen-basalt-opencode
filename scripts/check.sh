#!/usr/bin/env bash
# check.sh: verify the setup end to end. Run while `qwen` is running in another terminal.
set -uo pipefail
url=${QWEN_URL:-http://127.0.0.1:8094}
cfgdir=${QWEN_CONFIG_DIR:-$HOME/.config/qwen-basalt}
ok()   { printf '  \033[32mok\033[0m   %s\n' "$*"; }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$*"; fail=1; }
fail=0

command -v qwen >/dev/null && ok "qwen on PATH" || bad "qwen not on PATH"
command -v qwen-swarm >/dev/null && ok "qwen-swarm on PATH" || bad "qwen-swarm not on PATH"
ls "$cfgdir"/qwen4-*.json >/dev/null 2>&1 && ok "configs in $cfgdir" || bad "no configs in $cfgdir"

models=$(python3 -c 'import json,glob,sys
for f in glob.glob(sys.argv[1]+"/qwen4-*.json"): print(json.load(open(f))["models"][0]["model"])' "$cfgdir" | sort -u)
found=0
for m in $models; do [ -f "$m" ] && { ok "model pack $(basename "$m")"; found=1; }; done
[ $found = 1 ] || bad "no model pack downloaded (see $cfgdir/MODELS.txt)"

if served=$(curl -s -m 5 "$url/v1/models"); then
  ok "server answers at $url: $(echo "$served" | python3 -c 'import json,sys;print(", ".join(m["id"] for m in json.load(sys.stdin)["data"]))' 2>/dev/null)"
  reply=$(curl -s -m 120 "$url/v1/chat/completions" -H 'Content-Type: application/json' \
    -d '{"model":"qwen4","messages":[{"role":"user","content":"Reply with the single word: pong"}],"max_tokens":512}' \
    | python3 -c 'import json,sys;print(json.load(sys.stdin)["choices"][0]["message"]["content"])' 2>/dev/null)
  case $reply in *pong*|*Pong*) ok "chat completion: $reply" ;; *) bad "chat completion gave: ${reply:-no answer} (swarm mode serves alias qwen4-swarm, not qwen4)" ;; esac
else
  bad "no server at $url (start it with: qwen)"
fi

oc=$(command -v opencode || echo "$HOME/.opencode/bin/opencode")
if [ -x "$oc" ]; then
  ok "opencode $("$oc" --version 2>/dev/null)"
  "$oc" models 2>/dev/null | grep -q '^basalt/qwen4$' && ok "opencode sees basalt/qwen4" || bad "opencode does not list basalt/qwen4"
else
  bad "opencode not installed"
fi

[ $fail = 0 ] && echo "All checks passed." || { echo "Some checks failed."; exit 1; }
