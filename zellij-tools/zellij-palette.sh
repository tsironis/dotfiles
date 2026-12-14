#!/usr/bin/env bash
# Floating command palette for Zellij: combines custom `Ctrl+g` launchers
# with managed tools from tools-registry/tools-registry.yaml.
set -uo pipefail

SOURCE="${BASH_SOURCE[0]}"
while [[ -L "$SOURCE" ]]; do
  DIR="$(cd -P "$(dirname "$SOURCE")" && pwd)"
  SOURCE="$(readlink "$SOURCE")"
  [[ "$SOURCE" != /* ]] && SOURCE="$DIR/$SOURCE"
done
HERE="$(cd -P "$(dirname "$SOURCE")" && pwd)"
REPO_ROOT="$(cd -P "$HERE/.." && pwd)"
REGISTRY_YAML="$REPO_ROOT/tools-registry/tools-registry.yaml"

# Format: <display>\t<kind>\t<payload>
list_entries() {
  cat <<'EOF'
[guide]     zellij-workflow     — Open the full Zellij cheatsheet & workflow guide	guide	docs/zellij-workflow.md
[Ctrl+g f]  zellij-sessionizer  — pick project (Enter: tab, Ctrl+a: agent)	exec_popup	zellij-sessionizer /Users/dimitristsironis/code /Users/dimitristsironis/geant
[Ctrl+g a]  zellij-agent        — pick coding agent + project -> new tab	exec_popup	zellij-agent /Users/dimitristsironis/code /Users/dimitristsironis/geant
[Ctrl+g c]  claude              — Claude Code in current dir (new tab)	new_tab	claude
[Ctrl+g g]  lazygit             — Git TUI in current dir (new tab)	new_tab	lazygit
[Ctrl+g e]  nvim                — Neovim in current dir (new tab)	new_tab	nvim
[Ctrl+g d]  lazydocker          — Docker TUI (new tab)	new_tab	lazydocker
[Ctrl+g v]  tuicr               — Code review TUI for current git diff (new tab)	new_tab	tuicr
[Ctrl+g b]  zellij-pr           — PR/MR picker for current repo (checkout / open / diff)	exec_popup	zellij-pr
[Ctrl+g n]  zellij-scratchpad   — Floating scratchpad note in Obsidian brain vault	exec_popup	zellij-scratchpad
[Ctrl+g j]  zellij-jump         — Fuzzy tab jumper (❗ blocked & ⏳ working pinned first)	exec_popup	zellij-jump
[Ctrl+g i]  zellij-insert-file  — Pick file path(s) and type them into the focused pane	exec_popup	zellij-insert-file
[Ctrl+g h]  zellij-ssh          — SSH / Tailscale host picker -> remote zellij tab	exec_popup	zellij-ssh
[Ctrl+g k]  zellij-park         — Park current agent or resume a parked agent task	exec_popup	zellij-park
EOF

  if [[ -f "$REGISTRY_YAML" ]] && command -v yq >/dev/null 2>&1; then
    yq -r '.tools[] | "[tool]      " + .name + "  — " + .description + "\ttool\t" + .name' "$REGISTRY_YAML" 2>/dev/null
  fi
}

choice="$(
  list_entries |
    fzf \
      --delimiter=$'\t' \
      --with-nth=1 \
      --prompt="palette ❯ " \
      --header="Enter: run selected action / inspect tool · Esc: cancel" \
      --height=100% \
      --layout=reverse \
      --border=none
)" || exit 0

[[ -n "$choice" ]] || exit 0

rest="${choice#*$'\t'}"
kind="${rest%%$'\t'*}"
payload="${rest#*$'\t'}"

case "$kind" in
guide)
  guide_path="$REPO_ROOT/$payload"
  if command -v bat >/dev/null 2>&1; then
    bat --style=plain --paging=always "$guide_path"
  else
    less -R "$guide_path"
  fi
  ;;
exec_popup)
  read -r -a argv <<<"$payload"
  exec "${argv[@]}"
  ;;
new_tab)
  if [[ -n "${ZELLIJ:-}" ]]; then
    zellij action new-tab --cwd "$(pwd)" --name "$payload" --close-on-exit -- "$payload" >/dev/null
  else
    exec "$payload"
  fi
  ;;
tool)
  # Show usage/help for CLI tools in a pager inside this popup so it's immediately readable.
  if command -v "$payload" >/dev/null 2>&1; then
    {
      echo "=== $payload --help ==="
      echo
      "$payload" --help 2>&1 || true
    } | less -R
  else
    echo "zellij-palette: '$payload' not found on PATH." >&2
    read -rn1 -p "Press any key to close..."
  fi
  ;;
esac
