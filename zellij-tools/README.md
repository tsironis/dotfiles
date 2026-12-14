# zellij-tools

Small floating-popup utilities bound in `zellij/config.kdl` (`normal` mode after `Ctrl+g`):

- **`b` — `zellij-pr`**: floating `fzf` PR/MR picker for the current git repo (auto-detects GitHub `gh` vs GitLab `glab`) with live preview; `Enter` checks out, `Ctrl+o` opens in browser, `Ctrl+d` views diff.
- **`n` — `zellij-scratchpad`**: floating `nvim` on `Scratchpad.md` in the Obsidian `brain` vault (falls back to `~/Scratchpad.md`, overridable via `$ZELLIJ_SCRATCHPAD`).
- **`?` — `zellij-palette`**: floating `fzf` command palette combining all custom `Ctrl+g` launchers with `tools-registry/tools-registry.yaml`.
- **`j` — `zellij-jump`**: floating `fzf` tab jumper that pins `❗` blocked and `⏳` working agent tabs at the top.
- **`i` — `zellij-insert-file`**: floating `fzf` file picker (with `bat` preview and `Tab` multi-select) that types the chosen relative path(s) into the underlying pane.
- **`h` — `zellij-ssh`**: floating `fzf` SSH / Tailscale host picker (`Enter`: ssh + remote zellij, `Ctrl+s`: plain ssh).
- **`k` — `zellij-park`**: Park & Resume queue for coding agents backed by `~/parking/parked-agents.md`.

All scripts are symlinked into `~/.local/bin/` by `home/darwin.nix`.
