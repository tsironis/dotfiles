---
name: zellij
description: Control the active Zellij terminal multiplexer (open tabs/panes, run dev servers or watchers in sibling panes, inspect live pane output, and send input) when running inside a Zellij session ($ZELLIJ is set).
---

# Controlling Zellij from a Coding Agent

When `$ZELLIJ` is set in the environment, you can drive the user's terminal directly with `zellij action` instead of backgrounding interactive servers or losing live output.

## Useful Commands

### Open a new tab or pane
- **New tab with a command** (preferred for long-running servers, watchers, or isolated tasks):
  ```bash
  zellij action new-tab --cwd /path/to/dir --name "dev-server" --close-on-exit -- npm run dev
  ```
- **New split pane** (only when focus is on a tiled pane, not floating):
  ```bash
  zellij action new-pane --direction right --cwd /path/to/dir --name "logs" -- tail -f app.log
  ```
- **Floating pane** (for quick interactive tools):
  ```bash
  zellij action new-pane --floating --close-on-exit -- htop
  ```

### Inspect tabs & screen output
- **List open tabs:**
  ```bash
  zellij action query-tab-names
  ```
- **Switch to a tab by name:**
  ```bash
  zellij action go-to-tab-name "dev-server"
  ```
- **Capture the focused pane's visible screen (or full scrollback with `--full`):**
  ```bash
  zellij action dump-screen /tmp/zellij-screen.txt
  zellij action dump-screen --full /tmp/zellij-scrollback.txt
  ```

### Send input to the focused pane
- **Type characters:** `zellij action write-chars "echo hello"`
- **Send Enter (LF = 10) or Ctrl+C (ETX = 3):** `zellij action write 10` / `zellij action write 3`

### Rename current tab or pane
- `zellij action rename-tab "name"` / `zellij action rename-pane "name"`

## Guidelines
- Check `[[ -n "${ZELLIJ:-}" ]]` before calling `zellij action`.
- Prefer `--close-on-exit` on one-shot commands so finished panes don't linger.
- Never close or send `Ctrl+c` to a pane you didn't start unless the user explicitly asks.
