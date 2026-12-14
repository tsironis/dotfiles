#!/usr/bin/env bash
# Two-step fzf launcher for coding agents inside Zellij:
#   1. Pick an agent (claude / agy, fresh or --continue)
#   2. Pick a project directory (zoxide-sorted across the given roots, with cwd first):
#      - Enter  -> launch in the project directory
#      - Ctrl+w -> create/attach a git worktree for isolated parallel agent work
#
# Opens a 2-column tab layout:
#   Left  (58%): agent (claude wrapped with agent-status-wrap, or agy)
#   Right (42%): lazygit (top 55%) + shell (bottom 45%) in git repos, or shell otherwise
#
# Extra flags for integration with zellij-sessionizer & zellij-park:
#   --project <dir>              skip Step 2 (project picker)
#   --resume <agent> <session>   skip Step 1 and resume a specific session ID
set -uo pipefail

SOURCE="${BASH_SOURCE[0]}"
while [[ -L "$SOURCE" ]]; do
  DIR="$(cd -P "$(dirname "$SOURCE")" && pwd)"
  SOURCE="$(readlink "$SOURCE")"
  [[ "$SOURCE" != /* ]] && SOURCE="$DIR/$SOURCE"
done
HERE="$(cd -P "$(dirname "$SOURCE")" && pwd)"
LIST_PROJECTS="$HERE/../zellij-sessionizer/list-projects.sh"

preset_project=""
resume_agent=""
resume_session=""
paths=()
while [[ $# -gt 0 ]]; do
  case "$1" in
  --project)
    preset_project="${2:-}"
    shift 2
    ;;
  --resume)
    resume_agent="${2:-}"
    resume_session="${3:-}"
    shift 3
    ;;
  *)
    paths+=("$1")
    shift
    ;;
  esac
done

if [[ ${#paths[@]} -eq 0 ]]; then
  paths=("$HOME/code" "$HOME/geant")
fi

# KDL double-quoted string escaper
kdl_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '%s' "$s"
}

open_agent_tab() {
  local tab_name="$1" cwd="$2"
  shift 2
  local cmd="$1"
  shift
  local args=("$@")

  local esc_name esc_cwd esc_cmd args_line="" a
  esc_name="$(kdl_escape "$tab_name")"
  esc_cwd="$(kdl_escape "$cwd")"
  esc_cmd="$(kdl_escape "$cmd")"

  if [[ ${#args[@]} -gt 0 ]]; then
    args_line="args"
    for a in "${args[@]}"; do
      args_line+=" \"$(kdl_escape "$a")\""
    done
  fi

  local right_col
  if git -C "$cwd" rev-parse --is-inside-work-tree >/dev/null 2>&1 && command -v lazygit >/dev/null 2>&1; then
    right_col='pane size="42%" split_direction="horizontal" {
                pane size="55%" command="lazygit"
                pane size="45%"
            }'
  else
    right_col='pane size="42%"'
  fi

  local layout_kdl
  layout_kdl="layout {
    tab name=\"${esc_name}\" cwd=\"${esc_cwd}\" {
        pane size=1 borderless=true {
            plugin location=\"zellij:tab-bar\"
        }
        pane split_direction=\"vertical\" {
            pane size=\"58%\" focus=true command=\"${esc_cmd}\" close_on_exit=true {
                ${args_line}
            }
            ${right_col}
        }
        pane size=2 borderless=true {
            plugin location=\"zellij:status-bar\"
        }
    }
}"

  zellij action new-tab --layout-string "$layout_kdl" >/dev/null
}

# Step 1: pick agent (unless --resume was passed)
if [[ -n "$resume_agent" ]]; then
  agent_bin="$resume_agent"
  if [[ -n "$resume_session" ]]; then
    agent_cmd="${resume_agent} --resume ${resume_session}"
  else
    agent_cmd="${resume_agent} --continue"
  fi
else
  agents=()
  if command -v claude >/dev/null 2>&1; then
    agents+=(
      "claude	Claude Code (new session)"
      "claude --continue	Claude Code (continue last)"
    )
  fi
  if command -v agy >/dev/null 2>&1; then
    agents+=(
      "agy	Antigravity CLI (new session)"
      "agy --continue	Antigravity CLI (continue last)"
    )
  fi

  if [[ ${#agents[@]} -eq 0 ]]; then
    echo "zellij-agent: no supported agents found on PATH (claude, agy)" >&2
    exit 1
  fi

  if [[ -n "$preset_project" ]]; then
    step1_header="Choose agent for ${preset_project/#"$HOME"/\~} (Esc to cancel)"
  else
    step1_header="Step 1/2 — choose agent (Esc to cancel)"
  fi

  agent_choice="$(
    printf '%s\n' "${agents[@]}" |
      fzf \
        --delimiter=$'\t' \
        --with-nth=1,2 \
        --prompt="agent ❯ " \
        --header="$step1_header" \
        --height=100% \
        --layout=reverse \
        --border=none
  )" || exit 0

  [[ -n "$agent_choice" ]] || exit 0
  agent_cmd="${agent_choice%%$'\t'*}"
  agent_bin="${agent_cmd%% *}"
fi

# Step 2: pick project directory (unless handed off via --project)
worktree_mode=0
if [[ -n "$preset_project" ]]; then
  selected_path="$preset_project"
else
  project_selection="$(
    "$LIST_PROJECTS" --include-cwd "${paths[@]}" |
      fzf \
        --delimiter=$'\t' \
        --with-nth=1 \
        --expect=ctrl-w \
        --prompt="project ❯ " \
        --header="Step 2/2 — Enter: open here · Ctrl+w: new git worktree · Esc: cancel" \
        --height=100% \
        --layout=reverse \
        --border=none
  )" || exit 0

  project_key="$(printf '%s\n' "$project_selection" | sed -n '1p')"
  project_choice="$(printf '%s\n' "$project_selection" | sed -n '2p')"
  [[ -n "$project_choice" ]] || exit 0
  selected_path="${project_choice#*$'\t'}"
  [[ "$project_key" == "ctrl-w" ]] && worktree_mode=1
fi

# Bump zoxide frecency for the base project so both launchers rank it higher.
command -v zoxide >/dev/null 2>&1 && zoxide add "$selected_path" 2>/dev/null || true

tab_project_label="$(basename "$selected_path")"

# Optional git worktree creation (Ctrl+w): isolate parallel agent work on its own branch.
if [[ "$worktree_mode" -eq 1 ]]; then
  repo_root="$(git -C "$selected_path" rev-parse --show-toplevel 2>/dev/null || true)"
  if [[ -z "$repo_root" ]]; then
    echo "zellij-agent: ${selected_path} is not a git repository." >&2
    read -rn1 -p "Press any key to close..."
    exit 1
  fi
  printf '\nWorktree branch name for %s (empty to cancel): ' "$(basename "$repo_root")"
  IFS= read -r branch
  [[ -n "$branch" ]] || exit 0

  safe_branch="${branch//\//-}"
  wt_dir="$(dirname "$repo_root")/$(basename "$repo_root")-${safe_branch}"

  if [[ ! -d "$wt_dir" ]]; then
    if git -C "$repo_root" show-ref --verify --quiet "refs/heads/${branch}"; then
      git -C "$repo_root" worktree add "$wt_dir" "$branch" || {
        read -rn1 -p "Press any key to close..."
        exit 1
      }
    else
      git -C "$repo_root" worktree add -b "$branch" "$wt_dir" || {
        read -rn1 -p "Press any key to close..."
        exit 1
      }
    fi
  fi

  selected_path="$wt_dir"
  tab_project_label="$(basename "$repo_root"):${branch}"
fi

# Split agent_cmd into argv safely (only simple flags like `--continue` or `--resume <id>`).
read -r -a argv <<<"$agent_cmd"

# Wrap Claude Code with agent-status-wrap inside Zellij for live ⏳/❗ tab icons + notifications.
if [[ -n "${ZELLIJ:-}" && "$agent_bin" == "claude" && "${ZELLIJ_AGENT_NO_WRAP:-0}" != "1" ]] && command -v agent-status-wrap >/dev/null 2>&1; then
  argv=(agent-status-wrap "${argv[@]}")
fi

if [[ -n "${ZELLIJ:-}" ]]; then
  if ! open_agent_tab "${agent_bin} · ${tab_project_label}" "$selected_path" "${argv[@]}"; then
    echo "zellij-agent: failed to open tab for ${agent_cmd} in ${selected_path}" >&2
    read -rn1 -p "Press any key to close..."
    exit 1
  fi
  exit 0
fi

cd "$selected_path" || exit 1
exec "${argv[@]}"
