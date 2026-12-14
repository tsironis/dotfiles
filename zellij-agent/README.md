# zellij-agent

Two-step `fzf` launcher for starting coding agents inside Zellij, mirroring the
`lazygit` (`g`), `nvim` (`e`), and `zellij-sessionizer` (`f`) workflow.

## Keybinds (`zellij/config.kdl`, `normal` mode after `Ctrl+g`)

- **`a`** — opens a centered floating selector (`close_on_exit true`) running `zellij-agent`:
  1. Choose an agent (`claude`, `claude --continue`, `agy`, `agy --continue`).
  2. Choose a project directory (current directory at the top, followed by `zoxide`-ranked projects and remaining depth 1–2 directories under `~/code` and `~/geant` via `zellij-sessionizer/list-projects.sh`).
  3. Bumps the project in `zoxide`, opens a new tab (`close_on_exit true`) named `<agent> · <project>` in that directory running the agent, and closes the floating selector. Pressing `Esc` at either step cancels and closes the popup.
- **`f` → `Ctrl+a`** — from `zellij-sessionizer`, pressing `Ctrl+a` on any highlighted project hands off to `zellij-agent --project <dir>` inside the same floating popup.
- **`c`** — opens `claude` directly in a right split (`close_on_exit true`) in the current directory.

Symlinked to `~/.local/bin/zellij-agent` by `home/darwin.nix`.
