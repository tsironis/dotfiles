#!/usr/bin/env bash
# Fuzzy tab jumper + agent activity switcher for Zellij (Ctrl+g -> j).
# Ordering:
#   1. ❗ blocked tabs (MRU order)
#   2. ⏳ working tabs (MRU order)
#   3. Other tabs in MRU (most recently used) order — with the currently focused
#      tab placed at the bottom so `Ctrl+g -> j -> Enter` toggles to your last tab.
set -uo pipefail

if [[ -z "${ZELLIJ:-}" ]]; then
  echo "zellij-jump: must be run inside a Zellij session." >&2
  exit 1
fi

tabs_raw="$(zellij action query-tab-names 2>/dev/null || true)"
[[ -n "$tabs_raw" ]] || exit 0

session="${ZELLIJ_SESSION_NAME:-default}"
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/zellij"
mkdir -p "$cache_dir"
mru_file="$cache_dir/jump-mru-${session//\//_}.txt"

# Capture the currently focused tab so it's recorded in MRU and deprioritized
# in the list (making Enter jump to the previous tab, like Alt+Tab).
current_tab="$(zellij action current-tab-info 2>/dev/null | sed -n 's/^name: *//p' | head -n 1)"

# Strip leading status icons when matching MRU entries so a tab keeps its MRU
# rank even as its icon flips between "", "⏳ ", and "❗ ".
strip_icon() {
  local s="$1"
  s="${s#❗ }"
  s="${s#⏳ }"
  printf '%s' "$s"
}

record_mru() {
  local base="$1"
  [[ -n "$base" ]] || return 0
  local tmp="${mru_file}.tmp.$$"
  {
    printf '%s\n' "$base"
    if [[ -f "$mru_file" ]]; then
      grep -vxF "$base" "$mru_file" || true
    fi
  } | head -n 200 >"$tmp" && mv "$tmp" "$mru_file"
}

# Record current tab right now so next time we jump, we can bounce right back to it.
if [[ -n "$current_tab" ]]; then
  record_mru "$(strip_icon "$current_tab")"
fi

# Build lookup of live tabs (keyed by icon-stripped base name -> live display name).
declare -A live_by_base=()
declare -a live_order=()
while IFS= read -r line; do
  [[ -n "$line" ]] || continue
  base="$(strip_icon "$line")"
  live_by_base["$base"]="$line"
  live_order+=("$base")
done <<<"$tabs_raw"

# Build deduplicated MRU-ordered list of live base names (excluding current_tab for now).
current_base="$(strip_icon "${current_tab:-}")"
declare -A emitted=()
declare -a mru_live=()

if [[ -f "$mru_file" ]]; then
  while IFS= read -r base; do
    [[ -n "$base" ]] || continue
    [[ "$base" == "$current_base" ]] && continue
    if [[ -n "${live_by_base[$base]:-}" && -z "${emitted[$base]:-}" ]]; then
      emitted["$base"]=1
      mru_live+=("$base")
    fi
  done <"$mru_file"
fi

for base in "${live_order[@]}"; do
  [[ "$base" == "$current_base" ]] && continue
  if [[ -z "${emitted[$base]:-}" ]]; then
    emitted["$base"]=1
    mru_live+=("$base")
  fi
done

# Bucket into: ❗ blocked -> ⏳ working -> other (all preserving MRU order), then current tab last.
ordered_tabs() {
  local blocked=() working=() other=() base display
  for base in "${mru_live[@]}"; do
    display="${live_by_base[$base]}"
    if [[ "$display" == ❗* ]]; then
      blocked+=("$display")
    elif [[ "$display" == ⏳* ]]; then
      working+=("$display")
    else
      other+=("$display")
    fi
  done

  (( ${#blocked[@]} )) && printf '%s\n' "${blocked[@]}"
  (( ${#working[@]} )) && printf '%s\n' "${working[@]}"
  (( ${#other[@]} )) && printf '%s\n' "${other[@]}"
  if [[ -n "$current_base" && -n "${live_by_base[$current_base]:-}" ]]; then
    printf '%s\n' "${live_by_base[$current_base]}"
  fi
}

chosen="$(
  ordered_tabs |
    fzf \
      --prompt="tab ❯ " \
      --header="Jump to tab (❗ blocked → ⏳ working → last used · Esc to cancel)" \
      --height=100% \
      --layout=reverse \
      --border=none
)" || exit 0

[[ -n "$chosen" ]] || exit 0
record_mru "$(strip_icon "$chosen")"
zellij action go-to-tab-name "$chosen" >/dev/null 2>&1 || true
