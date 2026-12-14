#!/usr/bin/env bash
# Floating fzf file picker that inserts the chosen relative path(s) directly
# into the underlying Zellij pane (Ctrl+g -> i), similar to Rex's pane.insert_file.
# Supports multi-select with Tab.
set -uo pipefail

if [[ -z "${ZELLIJ:-}" ]]; then
  echo "zellij-insert-file: must be run inside a Zellij session." >&2
  exit 1
fi

list_files() {
  if command -v rg >/dev/null 2>&1; then
    rg --files --hidden --glob '!.git' 2>/dev/null
  elif command -v fd >/dev/null 2>&1; then
    fd --type f --hidden --exclude .git 2>/dev/null
  else
    find . -type f -not -path '*/.git/*' | sed 's|^\./||'
  fi
}

preview_cmd='bat --color=always --style=numbers --line-range=:120 {} 2>/dev/null || head -n 120 {}'

selected="$(
  list_files |
    fzf \
      --multi \
      --prompt="insert path ❯ " \
      --header="Enter: insert into pane · Tab: multi-select · Esc: cancel" \
      --preview="$preview_cmd" \
      --preview-window="right:55%" \
      --height=100% \
      --layout=reverse \
      --border=none
)" || exit 0

[[ -n "$selected" ]] || exit 0

# Join multi-selected paths with spaces (shell-quoting any path containing spaces).
out=""
while IFS= read -r path; do
  [[ -n "$path" ]] || continue
  if [[ "$path" == *[[:space:]]* ]]; then
    path="'${path//\'/\'\\\'\'}'"
  fi
  out="${out:+${out} }${path}"
done <<<"$selected"

[[ -n "$out" ]] || exit 0

# Exit this floating popup first (close_on_exit true returns focus to the
# underlying pane), then type the path(s) into that pane.
nohup bash -c 'sleep 0.08 && zellij action write-chars "$1"' _ "$out" >/dev/null 2>&1 &
exit 0
