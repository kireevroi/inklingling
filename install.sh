#!/usr/bin/env bash
# inklingling installer for Linux (Ubuntu/Debian, incl. WSL).
# usage: ./install.sh [--project DIR] [--no-polystrata] [--no-prime] [--no-docker] [--model NAME] [--win-llm-launcher 'C:\path\to\start.cmd']
# Re-running it updates an existing install and keeps your config and current project.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
CFG_DIR="$HOME/.config/inklingling"; CFG="$CFG_DIR/config.sh"
PROJECT=""; WANT_POLY=1; WANT_DOCKER=1; WIN_LAUNCHER=""; WANT_PRIME=1; MODEL_NAME=""
[ -f "$CFG" ] && WANT_POLY=0   # re-install/update: don't touch the model server setup
while [ $# -gt 0 ]; do
  case "$1" in
    --project) PROJECT="$2"; shift 2;;
    --no-polystrata) WANT_POLY=0; shift;;
    --polystrata) WANT_POLY=1; shift;;
    --no-prime) WANT_PRIME=0; shift;;
    --model) MODEL_NAME="$2"; shift 2;;
    --no-docker) WANT_DOCKER=0; shift;;
    --win-llm-launcher) WIN_LAUNCHER="$2"; WANT_POLY=0; shift 2;;
    *) echo "unknown option $1"; exit 1;;
  esac
done
step() { echo; echo -e "\e[1;36m==> $*\e[0m"; }
LOG="/tmp/inklingling-install.log"; : > "$LOG"
# run "label" cmd...  -> spinner while it runs, output goes to $LOG, shows the tail on failure
run() {
  local label="$1"; shift
  ( "$@" ) >>"$LOG" 2>&1 &
  local pid=$! i=0 sp='|/-\' t0=$SECONDS
  while kill -0 "$pid" 2>/dev/null; do
    printf '\r  %s %s (%ss)' "${sp:i++%4:1}" "$label" $((SECONDS - t0)); sleep 0.2
  done
  if wait "$pid"; then printf '\r  \e[32mok\e[0m %s (%ss)      \n' "$label" $((SECONDS - t0))
  else printf '\r  \e[31mFAILED\e[0m %s\n' "$label"; tail -n 20 "$LOG"; echo "Full log: $LOG"; return 1; fi
}
# ask for the sudo password once, up front, and keep it fresh so the spinner never hides a prompt
echo "inklingling needs sudo for system packages. Enter your Linux password if asked (typing is invisible)."
sudo -v
( while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit; done ) 2>/dev/null &
[ "$(id -u)" -ne 0 ] || { echo "Run as your normal user, not root (Claude Code refuses to skip permissions as root)."; exit 1; }
if [ -z "$PROJECT" ]; then PROJECT="$(cat "$CFG_DIR/current" 2>/dev/null || echo "$HOME/my-project")"; fi

step "System packages"
run "updating package lists" sudo apt-get update -qq
run "installing git, jq, tmux, curl, imagemagick, python3" sudo apt-get install -y -qq git jq tmux curl ca-certificates imagemagick python3 procps openssl

step "Node.js 22+"
if ! command -v node >/dev/null || [ "$(node -p 'process.versions.node.split(".")[0]')" -lt 20 ]; then
  run "adding the Node.js 22 repository" bash -c 'curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -'
  run "installing Node.js" sudo apt-get install -y -qq nodejs
fi
node -v

step "Claude Code"
export PATH="$HOME/.local/bin:$PATH"
command -v claude >/dev/null || run "installing Claude Code" bash -c 'curl -fsSL https://claude.ai/install.sh | bash'
claude --version || true

step "Headless Chromium libraries (screenshots)"
run "installing Chromium libraries (can take a few minutes)" sudo npx -y playwright@latest install-deps chromium || echo "  screenshots may not work"

if [ $WANT_DOCKER -eq 1 ]; then
  step "Docker + SearXNG (search engine for the agent)"
  if ! command -v docker >/dev/null; then
    run "installing Docker" sudo apt-get install -y -qq docker.io
    sudo usermod -aG docker "$USER"
    run "starting Docker" bash -c 'sudo systemctl enable --now docker 2>/dev/null || sudo service docker start'
  fi
  DOCKER="docker"; docker ps >/dev/null 2>&1 || DOCKER="sudo docker"
  mkdir -p "$HOME/searxng"
  if [ ! -f "$HOME/searxng/settings.yml" ]; then
    cat > "$HOME/searxng/settings.yml" <<EOF
use_default_settings: true
server:
  secret_key: "$(openssl rand -hex 32)"
  limiter: false
  bind_address: "0.0.0.0"
search:
  formats:
    - html
    - json
EOF
  fi
  $DOCKER rm -f searxng >/dev/null 2>&1 || true
  run "starting SearXNG on 127.0.0.1:8888 (first time downloads the image)" $DOCKER run -d --name searxng --restart unless-stopped -p 127.0.0.1:8888:8080 -v "$HOME/searxng:/etc/searxng" searxng/searxng
fi

if [ $WANT_POLY -eq 1 ]; then
  step "PolyStrata (local model server)"
  POLY="$HOME/PolyStrata"
  [ -d "$POLY" ] || run "downloading PolyStrata" git clone -q https://github.com/simplexai-labs/PolyStrata "$POLY"
  if [ $WANT_PRIME -eq 1 ]; then
    step "Inkling 2 Mini Prime (the model inklingling is tuned for)"
    MD="$HOME/models"; mkdir -p "$MD"
    HF="https://huggingface.co/nokeepai/Inkling-2-Mini-Prime-GGUF/resolve/main"
    for f in Inkling-2-Mini-Prime-IQ3_M.gguf mmproj-Inkling-2-Mini-Q8_0.gguf; do
      if [ -s "$MD/$f" ] && [ "$(stat -c %s "$MD/$f")" -gt 50000000 ]; then echo "  ok $f already downloaded"; continue; fi
      echo "  downloading $f (Prime is ~13 GB; re-running resumes)"
      curl -L -C - --fail --progress-bar -o "$MD/$f" "$HF/$f"
    done
    if ! ls "$POLY"/terminal/strata-*prime*.json >/dev/null 2>&1; then
      echo -e "\e[33m  PolyStrata will ask a few questions. Answer: Images y; Context 128K if your RAM allows (Claude Code compacts at 100K), else 64K; Conversation cache y\e[0m"
      (cd "$POLY" && ./setup.sh --custom-gguf "$MD/Inkling-2-Mini-Prime-IQ3_M.gguf" --no-start) </dev/tty || echo "  PolyStrata setup didn't finish; run it yourself: cd $POLY && ./setup.sh --custom-gguf $MD/Inkling-2-Mini-Prime-IQ3_M.gguf"
    fi
    PCFG=$(ls "$POLY"/terminal/strata-*prime*.json 2>/dev/null | head -1)
    if [ -n "$PCFG" ]; then
      tmp=$(mktemp) && jq '.aliases=["inkling-2-mini-prime"] | .switch_on_request=true | .sampling={"temperature":0.6,"top_p":1.0} | .reasoning_effort=0.9 | .reasoning_budget_tokens=4096' "$PCFG" > "$tmp" && mv "$tmp" "$PCFG"
      echo "  configured $(basename "$PCFG"): alias inkling-2-mini-prime, temp 0.6, effort 0.9, thinking budget 4096"
      MODEL_NAME="inkling-2-mini-prime"
    fi
  fi
fi

step "Config"
mkdir -p "$CFG_DIR"
if [ ! -f "$CFG" ]; then
  cp "$HERE/lib/config.default.sh" "$CFG"
  [ -f "$HOME/.config/agent-harness/config.sh" ] && echo "(an older agent-harness config exists; copy any custom values over by hand)"
  echo "Created $CFG"
else
  echo "Keeping existing $CFG"
fi
if [ -n "$MODEL_NAME" ]; then sed -i "s|^MODEL=.*|MODEL=\"$MODEL_NAME\"|" "$CFG"; echo "Model: $MODEL_NAME"; fi
if [ -n "$WIN_LAUNCHER" ]; then
  sed -i '/# >>> windows llm >>>/,/# <<< windows llm <<</d' "$CFG"
  cat >> "$CFG" <<EOF
# >>> windows llm >>>
WIN_LLM_LAUNCHER='$WIN_LAUNCHER'
LLM_START_CMD="powershell.exe -NoProfile -Command \"Start-Process -FilePath '\$WIN_LLM_LAUNCHER'\""
LLM_STOP_CMD=''
# <<< windows llm <<<
EOF
  echo "Model server launcher: $WIN_LAUNCHER (Windows)"
fi
# shellcheck source=/dev/null
source "$CFG"
mkdir -p "$CLAUDE_CFG_DIR"

step "inklingling command"
find "$HERE" -type f \( -name '*.sh' -o -path '*/bin/*' -o -name '*.md' -o -name '*.json' \) -exec sed -i 's/\r$//' {} +
chmod +x "$HERE/bin/inklingling" "$HERE"/lib/*.sh "$HERE/install.sh"
mkdir -p "$HOME/.local/bin"
ln -sf "$HERE/bin/inklingling" "$HOME/.local/bin/inklingling"
sudo ln -sf "$HERE/bin/inklingling" /usr/local/bin/inklingling
grep -q '.local/bin' "$HOME/.bashrc" || echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"

step "claude-local (interactive Claude Code on the local model)"
if grep -q '# >>> claude-local >>>' "$HOME/.bashrc" || grep -qE '^\s*claude-local\s*\(\)' "$HOME/.bashrc"; then
  echo "Already defined in ~/.bashrc, keeping yours"
else
  cat >> "$HOME/.bashrc" <<'EOF'
# >>> claude-local >>>
claude-local() {
  source "$HOME/.config/inklingling/config.sh"
  local m="$MODEL"; [ -n "$m" ] || m=$(curl -s -m 5 "$BASE_URL/v1/models" | jq -r '.data[0].id // empty')
  CLAUDE_CONFIG_DIR="$CLAUDE_CFG_DIR" ANTHROPIC_BASE_URL="$BASE_URL" ANTHROPIC_AUTH_TOKEN="$AUTH_TOKEN" \
  ANTHROPIC_MODEL="$m" ANTHROPIC_SMALL_FAST_MODEL="$m" CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
  claude --permission-mode acceptEdits "$@"
}
# <<< claude-local <<<
EOF
  echo "Added to ~/.bashrc"
fi

step "Project"
if [ -d "$PROJECT/.harness" ]; then
  echo "Project exists: $PROJECT"
  echo "$PROJECT" > "$CFG_DIR/current"
else
  if [ -d "$PROJECT" ] && [ -n "$(ls -A "$PROJECT" 2>/dev/null)" ]; then
    "$HERE/bin/inklingling" adopt "$PROJECT"
  else
    "$HERE/bin/inklingling" new "$PROJECT"
  fi
fi

step "Done"
if [ $WANT_POLY -eq 1 ] && ! curl -s -m 3 "${BASE_URL}/v1/models" >/dev/null; then
  echo "Model server isn't running yet; 'inklingling start' launches it (first start takes a few minutes)."
fi
cat <<EOF
Commands (any terminal):
  1. write your spec in $PROJECT/AGENTS.md (a template until you do; start refuses to run on it)
  inklingling doctor     check everything
  inklingling start      start (model server + loop + live view)
  inklingling help       everything else
EOF
[ $WANT_DOCKER -eq 1 ] && ! docker ps >/dev/null 2>&1 && echo "Note: log out and back in (or run 'newgrp docker') so docker works without sudo."
exit 0
