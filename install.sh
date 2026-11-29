#!/usr/bin/env bash
# inklingling installer for Linux (Ubuntu/Debian, incl. WSL).
# usage: ./install.sh [--project DIR] [--no-polystrata] [--no-docker] [--win-llm-launcher 'C:\path\to\start.cmd']
# Re-running it updates an existing install and keeps your config and current project.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
CFG_DIR="$HOME/.config/inklingling"; CFG="$CFG_DIR/config.sh"
PROJECT=""; WANT_POLY=1; WANT_DOCKER=1; WIN_LAUNCHER=""
[ -f "$CFG" ] && WANT_POLY=0   # re-install/update: don't touch the model server setup
while [ $# -gt 0 ]; do
  case "$1" in
    --project) PROJECT="$2"; shift 2;;
    --no-polystrata) WANT_POLY=0; shift;;
    --polystrata) WANT_POLY=1; shift;;
    --no-docker) WANT_DOCKER=0; shift;;
    --win-llm-launcher) WIN_LAUNCHER="$2"; WANT_POLY=0; shift 2;;
    *) echo "unknown option $1"; exit 1;;
  esac
done
step() { echo; echo -e "\e[1;36m==> $*\e[0m"; }
[ "$(id -u)" -ne 0 ] || { echo "Run as your normal user, not root (Claude Code refuses to skip permissions as root)."; exit 1; }
if [ -z "$PROJECT" ]; then PROJECT="$(cat "$CFG_DIR/current" 2>/dev/null || echo "$HOME/ali-game")"; fi

step "System packages"
sudo apt-get update -qq
sudo apt-get install -y -qq git jq tmux curl ca-certificates imagemagick python3 procps openssl >/dev/null

step "Node.js 22+"
if ! command -v node >/dev/null || [ "$(node -p 'process.versions.node.split(".")[0]')" -lt 20 ]; then
  curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash - >/dev/null
  sudo apt-get install -y -qq nodejs >/dev/null
fi
node -v

step "Claude Code"
export PATH="$HOME/.local/bin:$PATH"
command -v claude >/dev/null || curl -fsSL https://claude.ai/install.sh | bash
claude --version || true

step "Headless Chromium libraries (screenshots)"
sudo npx -y playwright@latest install-deps chromium >/dev/null 2>&1 || echo "playwright install-deps failed; screenshots may not work"

if [ $WANT_DOCKER -eq 1 ]; then
  step "Docker + SearXNG (search engine for the agent)"
  if ! command -v docker >/dev/null; then
    sudo apt-get install -y -qq docker.io >/dev/null
    sudo usermod -aG docker "$USER"
    sudo systemctl enable --now docker 2>/dev/null || sudo service docker start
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
  $DOCKER run -d --name searxng --restart unless-stopped -p 127.0.0.1:8888:8080 -v "$HOME/searxng:/etc/searxng" searxng/searxng >/dev/null
  echo "SearXNG on 127.0.0.1:8888"
fi

if [ $WANT_POLY -eq 1 ]; then
  step "PolyStrata (local model server)"
  [ -d "$HOME/PolyStrata" ] || git clone -q https://github.com/VecSzn/PolyStrata "$HOME/PolyStrata"
  echo "PolyStrata in ~/PolyStrata"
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
  echo "Set up the model once (picks a model for your GPU and downloads it):"
  echo "  cd ~/PolyStrata && ./setup.sh            # or: ./setup.sh --setup --gguf-dir /path/to/gguf"
fi
cat <<EOF
Commands (any terminal):
  inklingling doctor     check everything
  inklingling start      start (model server + loop + live view)
  inklingling help       everything else
EOF
[ $WANT_DOCKER -eq 1 ] && ! docker ps >/dev/null 2>&1 && echo "Note: log out and back in (or run 'newgrp docker') so docker works without sudo."
exit 0
