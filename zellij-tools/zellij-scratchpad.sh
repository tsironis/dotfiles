#!/usr/bin/env bash
# Opens a persistent markdown scratchpad in nvim (designed for Zellij's
# floating `Ctrl+g -> n` popup). Defaults to the Obsidian `brain` vault
# synced via iCloud, falling back to ~/Scratchpad.md on other machines.
set -uo pipefail

default_vault="$HOME/Library/Mobile Documents/iCloud~md~obsidian/Documents/brain"

if [[ -n "${ZELLIJ_SCRATCHPAD:-}" ]]; then
  file="$ZELLIJ_SCRATCHPAD"
elif [[ -d "$default_vault" ]]; then
  file="$default_vault/Scratchpad.md"
else
  file="$HOME/Scratchpad.md"
fi

mkdir -p "$(dirname "$file")"
if [[ ! -f "$file" ]]; then
  printf '# Scratchpad\n\n' >"$file"
fi

exec nvim "$file"
