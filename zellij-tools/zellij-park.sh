#!/usr/bin/env bash
# Park & Resume queue for coding agents in Zellij (Ctrl+g -> k).
# Stores parked items as a Markdown checklist in ~/parking/parked-agents.md:
#   - Park current tab/dir -> auto-captures cwd, git branch, agent, and latest session ID
#   - Resume parked item   -> opens a 2-column agent tab (`--resume <id>`) via zellij-agent
#   - Ctrl+x               -> mark parked item done (`- [x]`)
#   - Ctrl+e               -> edit ~/parking/parked-agents.md in nvim
set -uo pipefail

SOURCE="${BASH_SOURCE[0]}"
while [[ -L "$SOURCE" ]]; do
  DIR="$(cd -P "$(dirname "$SOURCE")" && pwd)"
  SOURCE="$(readlink "$SOURCE")"
  [[ "$SOURCE" != /* ]] && SOURCE="$DIR/$SOURCE"
done
HERE="$(cd -P "$(dirname "$SOURCE")" && pwd)"
ZELLIJ_AGENT="$HERE/../zellij-agent/zellij-agent.sh"

# SketchyBar click-handler entrypoint: resume a parked item in the active Zellij
# session (if running) and bring Ghostty to the front.
if [[ "${1:-}" == "--resume-item" ]]; then
  export PATH="$HOME/.local/bin:/opt/homebrew/bin:/run/current-system/sw/bin:$PATH"
  agent="${2:-claude}"
  session_id="${3:-}"
  cwd="${4:-$HOME}"
  live_session="$(
    zellij list-sessions --no-formatting 2>/dev/null |
      awk '!/EXITED/ { if ($0 ~ /\(current\)/) { print $1; found=1; exit } if (!first) first=$1 } END { if (!found && first) print first }'
  )"
  if [[ -n "$live_session" && -d "$cwd" ]]; then
    ZELLIJ=0 ZELLIJ_SESSION_NAME="$live_session" \
      "$ZELLIJ_AGENT" --resume "$agent" "$session_id" --project "$cwd" >/dev/null 2>&1 || true
  fi
  open -a Ghostty >/dev/null 2>&1 || true
  exit 0
fi

notify_sketchybar() {
  if [[ -x /opt/homebrew/bin/sketchybar ]]; then
    /opt/homebrew/bin/sketchybar --trigger parked_agents_update >/dev/null 2>&1 || true
  fi
}

PARK_FILE="${ZELLIJ_PARK_FILE:-$HOME/parking/parked-agents.md}"

ensure_park_file() {
  mkdir -p "$(dirname "$PARK_FILE")"
  if [[ ! -f "$PARK_FILE" ]]; then
    cat >"$PARK_FILE" <<'EOF'
# Parked Agents

Tasks parked from Zellij (`Ctrl+g` -> `k`). Resume anytime with `Ctrl+g` -> `k`.

EOF
  fi
}

detect_claude_session() {
  local cwd="$1"
  local encoded="${cwd//[\/.]/-}"
  local dir="$HOME/.claude/projects/${encoded}"
  [[ -d "$dir" ]] || return 0
  local latest
  latest="$(ls -t "$dir"/*.jsonl 2>/dev/null | head -n 1 || true)"
  [[ -n "$latest" ]] && basename "$latest" .jsonl
}

detect_agy_session() {
  local dir="$HOME/.gemini/antigravity-cli/brain"
  [[ -d "$dir" ]] || return 0
  local latest
  latest="$(ls -dt "$dir"/* 2>/dev/null | head -n 1 || true)"
  [[ -n "$latest" && -d "$latest" ]] && basename "$latest"
}

park_current() {
  local cwd branch project tab_name default_agent="claude" agent session_id note today entry
  cwd="$(pwd)"
  project="$(basename "$cwd")"
  branch="$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"

  if [[ -n "${ZELLIJ:-}" ]]; then
    tab_name="$(zellij action current-tab-info 2>/dev/null | sed -n 's/^name: *//p' | head -n 1 || true)"
    case "$tab_name" in
    *agy*) default_agent="agy" ;;
    *claude*) default_agent="claude" ;;
    esac
  fi

  clear
  echo "Park agent task"
  echo "───────────────"
  echo "  Project : ${cwd/#"$HOME"/\~}${branch:+ ($branch)}"
  echo

  printf 'Agent [claude/agy] (default: %s): ' "$default_agent"
  IFS= read -r agent
  agent="${agent:-$default_agent}"
  case "$agent" in
  claude | agy) ;;
  *) agent="$default_agent" ;;
  esac

  if [[ "$agent" == "claude" ]]; then
    session_id="$(detect_claude_session "$cwd")"
  else
    session_id="$(detect_agy_session)"
  fi

  if [[ -n "$session_id" ]]; then
    echo "  Session : ${session_id} (auto-detected)"
  else
    echo "  Session : (none detected — will resume with --continue)"
  fi
  echo

  printf 'Reminder / next step (empty to cancel): '
  IFS= read -r note
  [[ -n "$note" ]] || return 0

  today="$(date +%Y-%m-%d)"
  local branch_part=""
  [[ -n "$branch" ]] && branch_part=" (\`${branch}\`)"
  entry="- [ ] **${project}**${branch_part} — ${note} · \`${agent}\` · ${today} <!-- park|agent=${agent}|session=${session_id}|cwd=${cwd} -->"

  # Insert newest parked item right below the header (before the first `- [` line, or at EOF).
  python3 - "$PARK_FILE" "$entry" <<'PY'
import sys
path, entry = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as f:
    lines = f.readlines()
idx = next((i for i, l in enumerate(lines) if l.lstrip().startswith("- [")), len(lines))
lines.insert(idx, entry + "\n")
with open(path, "w", encoding="utf-8") as f:
    f.writelines(lines)
PY

  echo
  echo "Parked to: ${PARK_FILE/#"$HOME"/\~}"
  notify_sketchybar

  if [[ -n "${ZELLIJ:-}" ]]; then
    printf 'Close this tab now? [y/N]: '
    IFS= read -r close_ans
    if [[ "$close_ans" == "y" || "$close_ans" == "Y" ]]; then
      nohup bash -c 'sleep 0.08 && zellij action close-tab' >/dev/null 2>&1 &
      exit 0
    fi
  fi
}

list_parked() {
  printf '+ Park current agent / directory\tPARK\t\n'
  python3 - "$PARK_FILE" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    for lineno, raw in enumerate(f, 1):
        line = raw.rstrip("\n")
        if not line.startswith("- [ ] "):
            continue
        m = re.search(r"<!--\s*park\|(.+?)\s*-->", line)
        if not m:
            continue
        visible = re.sub(r"\s*<!--\s*park\|.+?-->", "", line[6:]).replace("**", "").replace("`", "")
        print(f"{visible}\tITEM\t{lineno}|{m.group(1)}")
PY
}

mark_done() {
  local lineno="$1"
  python3 - "$PARK_FILE" "$lineno" <<'PY'
import sys
path, target = sys.argv[1], int(sys.argv[2])
with open(path, "r", encoding="utf-8") as f:
    lines = f.readlines()
if 1 <= target <= len(lines) and lines[target - 1].startswith("- [ ] "):
    lines[target - 1] = "- [x] " + lines[target - 1][6:]
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(lines)
PY
}

ensure_park_file

while true; do
  selection="$(
    list_parked |
      fzf \
        --delimiter=$'\t' \
        --with-nth=1 \
        --expect=ctrl-x,ctrl-e \
        --prompt="parked ❯ " \
        --header="Enter: park or resume · Ctrl+x: mark done · Ctrl+e: edit in nvim · Esc: cancel" \
        --height=100% \
        --layout=reverse \
        --border=none
  )" || exit 0

  key="$(printf '%s\n' "$selection" | sed -n '1p')"
  line="$(printf '%s\n' "$selection" | sed -n '2p')"

  if [[ "$key" == "ctrl-e" ]]; then
    nvim "$PARK_FILE"
    notify_sketchybar
    continue
  fi

  [[ -n "$line" ]] || exit 0
  rest="${line#*$'\t'}"
  kind="${rest%%$'\t'*}"
  payload="${rest#*$'\t'}"

  if [[ "$kind" == "PARK" ]]; then
    park_current
    exit 0
  fi

  lineno="${payload%%|*}"
  meta="${payload#*|}"

  if [[ "$key" == "ctrl-x" ]]; then
    mark_done "$lineno"
    notify_sketchybar
    continue
  fi

  # Parse agent=...|session=...|cwd=...
  agent="" session="" cwd=""
  IFS='|' read -r -a parts <<<"$meta"
  for part in "${parts[@]}"; do
    case "$part" in
    agent=*) agent="${part#agent=}" ;;
    session=*) session="${part#session=}" ;;
    cwd=*) cwd="${part#cwd=}" ;;
    esac
  done

  if [[ ! -d "$cwd" ]]; then
    echo "zellij-park: directory no longer exists: ${cwd}" >&2
    read -rn1 -p "Press any key to continue..."
    continue
  fi

  exec "$ZELLIJ_AGENT" --resume "${agent:-claude}" "$session" --project "$cwd"
done
