# inklingling config. Copied to ~/.config/inklingling/config.sh on install; edit that copy.

# Local model server (PolyStrata, llama.cpp, anything Anthropic-compatible)
BASE_URL="http://127.0.0.1:8080"
MODEL=""                                   # empty = first model the server lists
AUTH_TOKEN="local"
CLAUDE_CFG_DIR="$HOME/.claude-local"       # Claude Code config dir used for the local model

# How `inklingling llm-start` / `start` launches the model server when it's down (empty = don't, just complain)
LLM_START_CMD='tmux new -d -s llm -c "$HOME/PolyStrata" "./setup.sh --no-browser"'
LLM_STOP_CMD='tmux kill-session -t llm'

# How to free VRAM. Empty = don't unload, just stop the agent.
UNLOAD_CMD="curl -s -m 10 -X POST $BASE_URL/unload -H 'content-type: application/json' -d '{}'"

# Loop behaviour
ITER_TIMEOUT="2h"                          # max length of one iteration
CRITIC_EVERY=5                             # every Nth iteration is a critic pass (0 = never)
THINKING_TOKENS=16000
SLEEP_BETWEEN=10
SMOKE_CMD='[ ! -f package.json ] || npm run smoke --if-present'   # gate: fail = revert
SMOKE_TIMEOUT="10m"

# Claude Code sandbox for the agent: "keep" = whatever CLAUDE_CFG_DIR says, "off" = disabled per project
SANDBOX="keep"

# Search engine for the agent
SEARXNG_PORT=8888

# Ports/processes the agent must never touch (written into HARNESS.md)
PROTECTED_PORTS="8080 8888"
