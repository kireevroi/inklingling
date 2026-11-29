#!/usr/bin/env bash
# One-line installer / updater for Linux and WSL:
#   curl -fsSL https://raw.githubusercontent.com/kireevroi/inklingling/main/get.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/kireevroi/inklingling/main/get.sh | bash -s -- --project ~/my-game
set -euo pipefail
REPO="${INKLINGLING_REPO:-https://github.com/kireevroi/inklingling}"
APP="$HOME/.inklingling-app"
command -v git >/dev/null || { sudo apt-get update -qq && sudo apt-get install -y -qq git; }
if [ -d "$APP/.git" ]; then
  git -C "$APP" fetch -q origin && git -C "$APP" reset -q --hard origin/main
else
  rm -rf "$APP"
  git clone -q --depth 1 "$REPO" "$APP"
fi
if [ -r /dev/tty ]; then exec bash "$APP/install.sh" "$@" </dev/tty; else exec bash "$APP/install.sh" "$@"; fi
