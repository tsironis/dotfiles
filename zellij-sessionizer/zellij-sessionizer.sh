#!/usr/bin/env bash
# Resolve the full symlink chain (invoked as ~/.local/bin/zellij-sessionizer -> a Nix
# store path -> the real file in this repo via mkOutOfStoreSymlink), same technique
# as render-pdf.sh — needed to find sibling scripts and greeting-layout.kdl.
set -uo pipefail

SOURCE="${BASH_SOURCE[0]}"
while [[ -L "$SOURCE" ]]; do
  DIR="$(cd -P "$(dirname "$SOURCE")" && pwd)"
  SOURCE="$(readlink "$SOURCE")"
  [[ "$SOURCE" != /* ]] && SOURCE="$DIR/$SOURCE"
done
HERE="$(cd -P "$(dirname "$SOURCE")" && pwd)"
LIST_PROJECTS="$HERE/list-projects.sh"
ZELLIJ_AGENT="$HERE/../zellij-agent/zellij-agent.sh"

paths=("$@")
if [[ ${#paths[@]} -eq 0 ]]; then
  echo "No paths were specified, usage: zellij-sessionizer path1 path2 ..." >&2
  exit 0
fi

# Pick a project (zoxide-frecency first, then fd/find).
# Enter opens a shell tab/session; Ctrl+a hands off directly to zellij-agent.
selection="$(
  "$LIST_PROJECTS" "${paths[@]}" |
    fzf \
      --delimiter=$'\t' \
      --with-nth=1 \
      --expect=ctrl-a \
      --prompt="project ❯ " \
      --header="Enter: shell tab · Ctrl+a: launch agent · Esc: cancel" \
      --height=100% \
      --layout=reverse \
      --border=none
)" || exit 0

key="$(printf '%s\n' "$selection" | sed -n '1p')"
line="$(printf '%s\n' "$selection" | sed -n '2p')"
[[ -n "$line" ]] || exit 0

selected_path="${line#*$'\t'}"
[[ -n "$selected_path" ]] || exit 0

# Bump zoxide frecency so both zellij-sessionizer and zellij-agent rank it higher.
command -v zoxide >/dev/null 2>&1 && zoxide add "$selected_path" 2>/dev/null || true

# Ctrl+a handoff: pick an agent for this project right inside the same floating popup.
if [[ "$key" == "ctrl-a" ]]; then
  exec "$ZELLIJ_AGENT" --project "$selected_path"
fi

# Get the name of the selected directory, replacing "." with "_"
session_name="$(basename "$selected_path" | tr . _)"

# Outside zellij: create a new session or attach to an existing one.
if [[ -z "${ZELLIJ:-}" ]]; then
  cd "$selected_path" || exit 1

  existing="$(zellij list-sessions -s --no-formatting 2>/dev/null || true)"

  if printf '%s\n' "$existing" | grep -qxF "$session_name"; then
    # Session already exists: plain attach, no greeting.
    zellij attach "$session_name"
  else
    # Brand-new session: launch directly with the greeting layout. Plain `--layout`
    # does NOT reliably create a new session when combined with `--session` (verified
    # empirically: it instead tried to attach and errored "session not found") —
    # `--new-session-with-layout` is the flag that actually guarantees a new session.
    zellij --session "$session_name" --new-session-with-layout "$HERE/greeting-layout.kdl"
  fi
  exit 0
fi

# Inside zellij: open a new tab directly in the project directory (no write-chars flicker).
if ! zellij action new-tab \
  --cwd "$selected_path" \
  --name "$session_name" \
  --close-on-exit \
  -- "$HERE/greet.sh" >/dev/null; then
  echo "zellij-sessionizer: failed to open tab for ${selected_path}" >&2
  read -rn1 -p "Press any key to close..."
  exit 1
fi
