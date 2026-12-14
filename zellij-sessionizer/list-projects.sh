#!/usr/bin/env bash
# Shared project directory lister for zellij-sessionizer and zellij-agent.
# Outputs tab-separated `<display>\t<abs_path>` lines ordered by:
#   1. Current directory (only when `--include-cwd` is passed)
#   2. Directories tracked by zoxide (most frequent/recent first), scoped to
#      depth 1–2 under the given root directories
#   3. Remaining depth 1–2 directories under the roots via fd/find (deduplicated)
set -uo pipefail

include_cwd=0
if [[ "${1:-}" == "--include-cwd" ]]; then
  include_cwd=1
  shift
fi

roots=()
for p in "$@"; do
  p="${p%/}"
  [[ -d "$p" ]] && roots+=("$p")
done

declare -A seen=()

emit() {
  local label="$1" dir="$2"
  dir="${dir%/}"
  [[ -n "${seen[$dir]:-}" ]] && return 0
  seen["$dir"]=1
  printf '%s\t%s\n' "$label" "$dir"
}

in_roots_depth_1_2() {
  local dir="$1" root rel
  for root in "${roots[@]}"; do
    if [[ "$dir" == "$root/"* ]]; then
      rel="${dir#"$root"/}"
      if [[ -n "$rel" && "$rel" != */*/* ]]; then
        return 0
      fi
    fi
  done
  return 1
}

if [[ "$include_cwd" -eq 1 ]]; then
  cwd="$(pwd)"
  emit ". (current: $(basename "$cwd"))" "$cwd"
fi

if [[ ${#roots[@]} -eq 0 ]]; then
  exit 0
fi

# 1. Zoxide frecency entries first (scoped to depth 1–2 under roots)
if command -v zoxide >/dev/null 2>&1; then
  while IFS= read -r dir; do
    dir="${dir%/}"
    [[ -d "$dir" ]] || continue
    if in_roots_depth_1_2 "$dir"; then
      emit "${dir/#"$HOME"/\~}" "$dir"
    fi
  done < <(zoxide query -l 2>/dev/null)
fi

# 2. Remaining directories under roots via fd (or find fallback)
if command -v fd >/dev/null 2>&1; then
  while IFS= read -r dir; do
    dir="${dir%/}"
    emit "${dir/#"$HOME"/\~}" "$dir"
  done < <(fd . "${roots[@]}" --min-depth 1 --max-depth 2 --type d)
else
  while IFS= read -r dir; do
    dir="${dir%/}"
    emit "${dir/#"$HOME"/\~}" "$dir"
  done < <(find "${roots[@]}" -mindepth 1 -maxdepth 2 -type d)
fi
