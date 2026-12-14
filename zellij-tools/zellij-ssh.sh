#!/usr/bin/env bash
# Floating SSH / Tailscale remote session launcher for Zellij (Ctrl+g -> h).
#   Enter  -> open new tab with `ssh -t <host>` attaching/creating remote zellij (falls back to shell)
#   Ctrl+s -> open new tab with plain `ssh <host>`
set -uo pipefail

declare -A seen=()

emit() {
  local label="$1" target="$2"
  [[ -n "${seen[$target]:-}" ]] && return 0
  seen["$target"]=1
  printf '%s\t%s\n' "$label" "$target"
}

list_hosts() {
  # 1. Hosts from ~/.ssh/config (ignoring wildcard patterns)
  if [[ -r "$HOME/.ssh/config" ]]; then
    while IFS= read -r host; do
      [[ -n "$host" ]] || continue
      emit "[ssh]        ${host}" "$host"
    done < <(
      awk '
        tolower($1) == "host" {
          for (i = 2; i <= NF; i++) {
            if ($i !~ /[*?!]/) print $i
          }
        }
      ' "$HOME/.ssh/config"
    )
  fi

  # 2. Online Tailscale peers (if tailscale is running)
  if command -v tailscale >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    while IFS=$'\t' read -r name ip online; do
      [[ -n "$name" ]] || continue
      if [[ "$online" == "true" ]]; then
        emit "[tailscale]  ${name}  (${ip})" "$name"
      fi
    done < <(
      tailscale status --json 2>/dev/null | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for peer in (data.get("Peer") or {}).values():
    dns = (peer.get("DNSName") or "").rstrip(".")
    name = dns.split(".")[0] if dns else (peer.get("HostName") or "")
    ips = peer.get("TailscaleIPs") or [""]
    online = "true" if peer.get("Online") else "false"
    if name:
        print(f"{name}\t{ips[0]}\t{online}")
' 2>/dev/null
    )
  fi
}

hosts="$(list_hosts)"
if [[ -z "$hosts" ]]; then
  echo "zellij-ssh: no SSH config hosts or online Tailscale peers found." >&2
  read -rn1 -p "Press any key to close..."
  exit 1
fi

selection="$(
  printf '%s\n' "$hosts" |
    fzf \
      --delimiter=$'\t' \
      --with-nth=1 \
      --expect=ctrl-s \
      --prompt="ssh ❯ " \
      --header="Enter: ssh + remote zellij · Ctrl+s: plain ssh · Esc: cancel" \
      --height=100% \
      --layout=reverse \
      --border=none
)" || exit 0

key="$(printf '%s\n' "$selection" | sed -n '1p')"
line="$(printf '%s\n' "$selection" | sed -n '2p')"
[[ -n "$line" ]] || exit 0

host="${line#*$'\t'}"
[[ -n "$host" ]] || exit 0

if [[ "$key" == "ctrl-s" ]]; then
  cmd=(ssh "$host")
else
  cmd=(ssh -t "$host" 'command -v zellij >/dev/null 2>&1 && exec zellij attach -c || exec "${SHELL:-/bin/sh}" -l')
fi

if [[ -n "${ZELLIJ:-}" ]]; then
  if ! zellij action new-tab \
    --name "ssh · ${host}" \
    --close-on-exit \
    -- "${cmd[@]}" >/dev/null; then
    echo "zellij-ssh: failed to open tab for ${host}" >&2
    read -rn1 -p "Press any key to close..."
    exit 1
  fi
  exit 0
fi

exec "${cmd[@]}"
