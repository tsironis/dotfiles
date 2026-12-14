# Zellij Workflow

Default mode is **locked**. Press `Ctrl+g` once, then hit a key.
Every launcher returns to locked mode automatically.

## Start Here (4 habits to build first)
  1. Start work with `Ctrl+g -> a` (opens agent | lazygit + shell)
  2. Switch tabs with `Ctrl+g -> j` (Enter = previous tab; ❗/⏳ on top)
  3. Park instead of hoarding tabs: `Ctrl+g -> k` (keeps live tabs <= 4)
  4. Forgot a key? `Ctrl+g -> ?` (opens this guide + all launchers)

## Projects & Agents
  f   Pick project (zoxide-ranked) -> Enter: shell tab, Ctrl+a: agent
  a   Pick agent + project -> 2-col tab (agent | lazygit + shell); Ctrl+w: worktree
  k   Park & Resume agents (~/parking/parked-agents.md; Ctrl+x: done)
  c   Claude Code in current dir (right split)
  j   Jump to tab (❗ blocked -> ⏳ working -> last used; Enter = prev tab)

## Coding & Git
  e   Neovim (right split)
  g   Lazygit (right split)
  v   tuicr diff reviewer (right split)
  b   PR / MR picker (Enter: checkout, Ctrl+o: browser, Ctrl+d: diff)
  d   Lazydocker (right split)

## Utilities
  i   Insert file path(s) into the active pane (Tab: multi-select)
  h   SSH / Tailscale host picker (Enter: remote zellij, Ctrl+s: plain ssh)
  n   Floating Scratchpad.md (Obsidian brain vault)
  ?   Command palette (all shortcuts + tools-registry + this guide)

## Agent Status Icons
  ⏳  Working     ❗  Waiting for approval (sends macOS notification)
  Notifications also fire when an agent finishes (⏳ -> idle).
  Disable with AGENT_STATUS_NOTIFY=0 or ZELLIJ_AGENT_NO_WRAP=1.

## Built-in Modes (Ctrl+g -> key)
  p   Pane   (h/j/k/l focus, r/d split, x close, f zoom, w/e float)
  t   Tab    (h/l switch, 1-9 jump, n new, x close, r rename, Tab last)
  s   Scroll (u/d page, f search, e edit scrollback in nvim)
  r   Resize (h/j/k/l grow, H/J/K/L shrink)
  m   Move   pane
  o   Session (d detach, w session manager)
