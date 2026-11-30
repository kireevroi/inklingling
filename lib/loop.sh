#!/usr/bin/env bash
# inklingling loop. Started by `inklingling start` from a snapshot copy, so editing the harness never breaks a running loop.
# usage: loop.sh <project-dir>
set -u
P="$(cd "$1" && pwd)" || exit 1; cd "$P" || exit 1
CFG="${INKLINGLING_CONFIG:-$HOME/.config/inklingling/config.sh}"
# shellcheck source=/dev/null
source "$CFG"
H="$P/.harness"
mkdir -p "$H" logs
echo $$ > "$H/loop.pid"

export CLAUDE_CONFIG_DIR="$CLAUDE_CFG_DIR"
export ANTHROPIC_BASE_URL="$BASE_URL"
export ANTHROPIC_AUTH_TOKEN="$AUTH_TOKEN"
if [ -z "${MODEL:-}" ]; then
  MODEL=$(curl -s "$BASE_URL/v1/models" | jq -r '.data[0].id // empty')
fi
export ANTHROPIC_MODEL="$MODEL"
export ANTHROPIC_SMALL_FAST_MODEL="$MODEL"
export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
export MAX_THINKING_TOKENS="$THINKING_TOKENS"

# First open item in INBOX.md (bullet line plus its continuation lines), empty if none
inbox_item() {
  [ -f INBOX.md ] || return 0
  awk '/^## Open/{o=1;next} /^## /{o=0} !o{next}
       /^- \[ \]/{ if (got) exit; got=1; print; next }
       got && /^- /{exit}
       got{print}' INBOX.md | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'
}

ev() { printf '{"type":"loop","msg":%s}\n' "$(jq -Rn --arg m "$*" '$m')" >> logs/all.jsonl; }

git rev-parse -q --verify last-good >/dev/null || git tag -f last-good >/dev/null
i=$(cat "$H/iteration" 2>/dev/null || echo 0)
ev "loop started (model: $MODEL)"

while [ ! -f "$H/STOP" ]; do
  if [ -f "$H/PAUSE" ]; then
    ev "paused"
    while [ -f "$H/PAUSE" ] && [ ! -f "$H/STOP" ]; do sleep 5; done
    [ -f "$H/STOP" ] && break
    ev "resumed"
  fi

  i=$((i+1)); echo "$i" > "$H/iteration"
  if [ "${CRITIC_EVERY:-0}" -gt 0 ] && [ $((i % CRITIC_EVERY)) -eq 0 ]; then KIND=critic; else KIND=build; fi
  ITEM=""; [ "$KIND" = build ] && ITEM="$(inbox_item)"
  if [ -n "$ITEM" ] && [ -f "$H/prompts/inbox.md" ]; then
    KIND=inbox
    key=$(printf '%s' "$ITEM" | head -n1 | md5sum | cut -c1-12)
    if [ "$(cut -d' ' -f1 "$H/inbox-attempt" 2>/dev/null)" = "$key" ]; then n=$(( $(cut -d' ' -f2 "$H/inbox-attempt") + 1 )); else n=1; fi
    echo "$key $n" > "$H/inbox-attempt"
    PROMPT="$(cat "$H/prompts/inbox.md")"
    PROMPT="${PROMPT//\{\{ITEM\}\}/"$ITEM"}"
    PROMPT="${PROMPT//\{\{ATTEMPT\}\}/"$n"}"
  else
    PROMPT="$(cat "$H/prompts/$KIND.md")"
  fi
  if [ -f "$H/interrupted" ]; then
    PROMPT="NOTE: the previous iteration was interrupted (paused or stopped) before it finished. Check git status and git diff first: finish that work or discard it with git checkout, then continue.

$PROMPT"
    rm -f "$H/interrupted"
  fi
  ev "=== iteration $i ($KIND) $(date '+%F %T') ==="
  [ "$KIND" = inbox ] && ev "inbox: $(printf '%s' "$ITEM" | head -n1 | cut -c1-160)"

  timeout "$ITER_TIMEOUT" claude -p "$PROMPT" \
    --dangerously-skip-permissions --permission-mode bypassPermissions \
    --output-format stream-json --verbose \
    > >(tee -a logs/all.jsonl > "logs/iter-$i.jsonl") 2>&1 &
  echo $! > "$H/iter.pid"
  wait "$(cat "$H/iter.pid")"
  rc=$?
  rm -f "$H/iter.pid"

  # Paused or stopped mid-iteration: keep the work in the tree, don't gate it.
  if [ -f "$H/PAUSE" ] || [ -f "$H/STOP" ]; then
    touch "$H/interrupted"; ev "iteration $i interrupted (rc=$rc)"; continue
  fi

  git add -A && git commit -qm "auto: iteration $i ($KIND)" >/dev/null 2>&1 || true
  if timeout "$SMOKE_TIMEOUT" bash -c "$SMOKE_CMD" > logs/smoke.txt 2>&1; then
    git tag -f last-good >/dev/null
    rm -f logs/last-fail.txt
    ev "smoke PASSED, tagged last-good"
  elif [ -f "$H/PAUSE" ] || [ -f "$H/STOP" ]; then
    touch "$H/interrupted"; ev "smoke interrupted by pause/stop, not reverting"; continue
  else
    { echo "Iteration $i was reverted because the smoke gate failed. Output:"; tail -n 80 logs/smoke.txt; } > logs/last-fail.txt
    git reset -q --hard last-good
    git clean -qfd
    ev "smoke FAILED, reverted to last-good"
  fi
  sleep "$SLEEP_BETWEEN"
done
ev "loop stopped"
rm -f "$H/loop.pid"
