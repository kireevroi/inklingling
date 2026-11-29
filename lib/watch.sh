#!/usr/bin/env bash
# Live view of an agent loop: thinking, replies, tool calls, results, loop events.
# usage: watch.sh <project-dir>
cd "$1" || exit 1
mkdir -p logs; touch logs/all.jsonl
tail -n 200 -F logs/all.jsonl | jq -Rr --unbuffered '
  (fromjson? // {"type":"raw","line":.}) |
  if .type=="raw" then (if (.line|length)>0 then "\u001b[1;31m[raw] \(.line)\u001b[0m" else empty end)
  elif .type=="loop" then "\n\u001b[1;33m\(.msg)\u001b[0m"
  elif .type=="assistant" then
    .message.content[]? |
    if .type=="thinking" then "\u001b[2;36m[think] \(.thinking)\u001b[0m"
    elif .type=="text" then "\u001b[1;37m[say] \(.text)\u001b[0m"
    elif .type=="tool_use" then "\u001b[32m[tool] \(.name) \(.input|tostring|.[0:300])\u001b[0m"
    else empty end
  elif .type=="user" then
    .message.content[]? | select(type=="object" and .type=="tool_result") |
    "\u001b[2m[result] \((.content|tostring)[0:300])\u001b[0m"
  elif .type=="result" then "\u001b[1;35m[done] \(.subtype) turns=\(.num_turns)\u001b[0m"
  else empty end'
