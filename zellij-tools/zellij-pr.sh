#!/usr/bin/env bash
# Floating fzf PR/MR picker for GitHub (gh) and GitLab (glab) in the current git repo.
#   Enter  -> checkout the selected PR/MR
#   Ctrl+o -> open in browser
#   Ctrl+d -> view full diff in bat/less
#   Esc    -> cancel
set -uo pipefail

pause_and_exit() {
  echo "$1" >&2
  read -rn1 -p "Press any key to close..."
  exit 1
}

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  pause_and_exit "zellij-pr: not inside a git repository."
fi

remote_url="$(git remote get-url origin 2>/dev/null || true)"
provider=""
if [[ "$remote_url" == *gitlab* ]]; then
  provider="gitlab"
elif [[ "$remote_url" == *github* ]]; then
  provider="github"
elif command -v gh >/dev/null 2>&1; then
  provider="github"
elif command -v glab >/dev/null 2>&1; then
  provider="gitlab"
else
  pause_and_exit "zellij-pr: neither gh nor glab is available."
fi

if [[ "$provider" == "github" ]]; then
  command -v gh >/dev/null 2>&1 || pause_and_exit "zellij-pr: gh CLI not found."
  list_prs() {
    gh pr list --limit 50 --json number,title,author,headRefName \
      --template '{{range .}}#{{.number}}{{"\t"}}{{.title}}  ({{.author.login}} · {{.headRefName}}){{"\n"}}{{end}}' 2>/dev/null
  }
  preview_cmd='CLICOLOR_FORCE=1 gh pr view {1} | sed "s/^#//" >/dev/null 2>&1; num={1}; CLICOLOR_FORCE=1 gh pr view "${num#\#}"'
  label="GitHub PRs"
else
  command -v glab >/dev/null 2>&1 || pause_and_exit "zellij-pr: glab CLI not found."
  list_prs() {
    glab mr list --per-page 50 2>/dev/null |
      awk '/^![0-9]+/ { id=$1; $1=""; sub(/^[ \t]+/, ""); printf "%s\t%s\n", id, $0 }'
  }
  preview_cmd='num={1}; CLICOLOR_FORCE=1 glab mr view "${num#!}"'
  label="GitLab MRs"
fi

items="$(list_prs)"
if [[ -z "$items" ]]; then
  pause_and_exit "zellij-pr: no open ${label} found (or CLI not authenticated)."
fi

selection="$(
  printf '%s\n' "$items" |
    fzf \
      --delimiter=$'\t' \
      --with-nth=1,2 \
      --expect=ctrl-o,ctrl-d \
      --prompt="${label} ❯ " \
      --header="Enter: checkout · Ctrl+o: open in browser · Ctrl+d: diff · Esc: cancel" \
      --preview="$preview_cmd" \
      --preview-window="right:55%:wrap" \
      --height=100% \
      --layout=reverse \
      --border=none
)" || exit 0

key="$(printf '%s\n' "$selection" | sed -n '1p')"
line="$(printf '%s\n' "$selection" | sed -n '2p')"
[[ -n "$line" ]] || exit 0

raw_id="${line%%$'\t'*}"
num="${raw_id#\#}"
num="${num#!}"

if [[ "$provider" == "github" ]]; then
  case "$key" in
  ctrl-o)
    gh pr view --web "$num"
    ;;
  ctrl-d)
    if command -v bat >/dev/null 2>&1; then
      gh pr diff "$num" | bat --language=diff --paging=always
    else
      gh pr diff "$num" | less -R
    fi
    ;;
  *)
    gh pr checkout "$num" || pause_and_exit "zellij-pr: failed to checkout PR #${num}."
    ;;
  esac
else
  case "$key" in
  ctrl-o)
    glab mr view --web "$num"
    ;;
  ctrl-d)
    if command -v bat >/dev/null 2>&1; then
      glab mr diff "$num" | bat --language=diff --paging=always
    else
      glab mr diff "$num" | less -R
    fi
    ;;
  *)
    glab mr checkout "$num" || pause_and_exit "zellij-pr: failed to checkout MR !${num}."
    ;;
  esac
fi
