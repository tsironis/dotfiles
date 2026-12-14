local icons = require("icons")
local colors = require("colors")
local settings = require("settings")

-- Outdated Homebrew packages widget: shows count of outdated formulae + casks
-- via `brew outdated --json=v2` (no `brew update` so it stays fast/offline-safe).
-- Hidden when 0. Clicking a row upgrades that package (or all) in a new Zellij tab.
local MAX_ROWS = 10

-- Note: SbarLua sets SIGCHLD to SIG_IGN, which breaks Homebrew's Ruby
-- SystemCommand (waitpid gets nil -> `undefined method 'exitstatus' for nil`).
-- Reset SIGCHLD to SIG_DFL in Python before invoking `brew`.
local FETCH = [[python3 -c '
import json, os, signal, subprocess, sys

signal.signal(signal.SIGCHLD, signal.SIG_DFL)
env = os.environ.copy()
env["HOMEBREW_NO_AUTO_UPDATE"] = "1"
try:
    res = subprocess.run(
        ["/opt/homebrew/bin/brew", "outdated", "--json=v2"],
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    data = json.loads(res.stdout)
except Exception:
    print("TOTAL=0")
    sys.exit(0)

items = []
for f in data.get("formulae") or []:
    old = (f.get("installed_versions") or [""])[-1]
    new = f.get("current_version") or ""
    items.append(("formula", f["name"], old, new))
for c in data.get("casks") or []:
    old = (c.get("installed_versions") or [""])[-1].split(",")[0]
    new = (c.get("current_version") or "").split(",")[0]
    items.append(("cask", c["name"], old, new))

print(f"TOTAL={len(items)}")
for kind, name, old, new in items[:10]:
    print(f"{kind}\t{name}\t{old}\t{new}")
']]

sbar.add("event", "brew_outdated_update")

local brew = sbar.add("item", "widgets.brew_outdated", {
  position = "right",
  drawing = false,
  updates = true,
  update_freq = 1800,
  icon = {
    string = icons.package,
    color = colors.orange,
    font = { family = settings.font.text, style = settings.font.style_map["Regular"], size = 15.0 },
  },
  label = {
    font = { family = settings.font.numbers },
    color = colors.orange,
  },
  popup = { align = "center" },
})

local function zellij_upgrade_cmd(pkg)
  local target = pkg and (" " .. pkg) or ""
  local tab_name = pkg and ("brew · " .. pkg) or "brew upgrade"
  return [=[bash -c '
    export PATH="$HOME/.local/bin:/opt/homebrew/bin:/run/current-system/sw/bin:$PATH"
    live_session="$(zellij list-sessions --no-formatting 2>/dev/null | awk "!/EXITED/ { if (\$0 ~ /\(current\)/) { print \$1; found=1; exit } if (!first) first=\$1 } END { if (!found && first) print first }")"
    if [[ -n "$live_session" ]]; then
      ZELLIJ=0 ZELLIJ_SESSION_NAME="$live_session" zellij action new-tab --name "]=] .. tab_name .. [=[" -- bash -lc "brew upgrade]=] .. target .. [=[; /opt/homebrew/bin/sketchybar --trigger brew_outdated_update; echo; read -rn1 -p \"Done. Press any key to close...\"" >/dev/null 2>&1 || true
    fi
    open -a Ghostty >/dev/null 2>&1 || true
    /opt/homebrew/bin/sketchybar --set widgets.brew_outdated popup.drawing=off
  ']=]
end

-- Header action row: upgrade all
local upgrade_all_row = sbar.add("item", "widgets.brew_outdated.upgrade_all", {
  position = "popup." .. brew.name,
  drawing = false,
  icon = {
    string = icons.package,
    color = colors.orange,
    font = { family = settings.font.text, style = settings.font.style_map["Regular"], size = 13.0 },
    padding_left = 10,
    padding_right = 8,
    width = 24,
    align = "left",
  },
  label = {
    string = "Upgrade all in Zellij…",
    color = colors.orange,
    align = "left",
    padding_right = 12,
    width = 330,
  },
  click_script = zellij_upgrade_cmd(nil),
})

-- Preallocated popup rows for individual packages
local rows = {}
for i = 1, MAX_ROWS do
  rows[i] = sbar.add("item", "widgets.brew_outdated.row." .. i, {
    position = "popup." .. brew.name,
    drawing = false,
    icon = {
      string = icons.package,
      color = colors.grey,
      font = { family = settings.font.text, style = settings.font.style_map["Regular"], size = 13.0 },
      padding_left = 10,
      padding_right = 8,
      width = 24,
      align = "left",
    },
    label = {
      string = "",
      align = "left",
      padding_right = 12,
      width = 330,
      max_chars = 58,
    },
  })
end

local more_row = sbar.add("item", "widgets.brew_outdated.more", {
  position = "popup." .. brew.name,
  drawing = false,
  icon = { drawing = false },
  label = {
    string = "",
    color = colors.grey,
    align = "left",
    padding_left = 34,
    padding_right = 12,
    width = 330,
  },
})

local function refresh()
  sbar.exec(FETCH, function(out)
    local total = 0
    local items = {}
    for line in (out or ""):gmatch("[^\r\n]+") do
      local n = line:match("^TOTAL=(%d+)$")
      if n then
        total = tonumber(n)
      else
        local kind, name, old, new = line:match("^(.-)\t(.-)\t(.-)\t(.*)$")
        if kind then
          items[#items + 1] = { kind = kind, name = name, old = old, new = new }
        end
      end
    end

    if total == 0 then
      brew:set({ drawing = false, popup = { drawing = false } })
      upgrade_all_row:set({ drawing = false })
      more_row:set({ drawing = false })
      for i = 1, MAX_ROWS do rows[i]:set({ drawing = false }) end
      return
    end

    brew:set({ drawing = true, label = { string = tostring(total) } })
    upgrade_all_row:set({ drawing = true, label = { string = "Upgrade all (" .. total .. ") in Zellij…" } })

    for i = 1, MAX_ROWS do
      local it = items[i]
      if it then
        local color = (it.kind == "cask") and colors.blue or colors.grey
        local label = it.name .. "  " .. it.old .. " → " .. it.new
        rows[i]:set({
          drawing = true,
          icon = { color = color },
          label = { string = label },
          click_script = zellij_upgrade_cmd(it.name),
        })
      else
        rows[i]:set({ drawing = false })
      end
    end

    if total > MAX_ROWS then
      more_row:set({ drawing = true, label = { string = "+" .. (total - MAX_ROWS) .. " more…" } })
    else
      more_row:set({ drawing = false })
    end
  end)
end

local function hide_popup()
  brew:set({ popup = { drawing = false } })
end

brew:subscribe({ "routine", "system_woke", "brew_outdated_update" }, refresh)

brew:subscribe("mouse.clicked", function()
  local drawing = brew:query().popup.drawing
  brew:set({ popup = { drawing = "toggle" } })
  if drawing == "off" then refresh() end
end)

brew:subscribe("mouse.exited.global", hide_popup)

sbar.add("bracket", "widgets.brew_outdated.bracket", { brew.name }, {
  background = { color = colors.bg1 },
})

sbar.add("item", "widgets.brew_outdated.padding", {
  position = "right",
  width = settings.group_paddings,
})

refresh()
