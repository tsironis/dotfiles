local icons = require("icons")
local colors = require("colors")
local settings = require("settings")

-- Parked coding agents widget: count of unchecked items in
-- `~/parking/parked-agents.md` (created via Zellij `Ctrl+g -> k`), listed in
-- a popup. Hidden when there are none. Clicking a row resumes that agent in
-- the active Zellij session and focuses Ghostty.
local MAX_ROWS = 8

local FETCH = [[python3 -c '
import os, re, sys

path = os.environ.get("ZELLIJ_PARK_FILE") or os.path.expanduser("~/parking/parked-agents.md")

items = []
if os.path.exists(path):
    with open(path, "r", encoding="utf-8") as f:
        for raw in f:
            line = raw.rstrip("\n")
            if not line.startswith("- [ ] "):
                continue
            m = re.search(r"<!--\s*park\|(.+?)\s*-->", line)
            if not m:
                continue
            meta = dict(p.split("=", 1) for p in m.group(1).split("|") if "=" in p)
            visible = re.sub(r"\s*<!--\s*park\|.+?-->", "", line[6:]).replace("**", "").replace("`", "")
            # Trim trailing " · agent · YYYY-MM-DD" since icon + popup already imply it
            visible = re.sub(r"\s*·\s*(claude|agy)\s*·\s*\d{4}-\d{2}-\d{2}\s*$", "", visible).strip()
            if len(visible) > 50:
                visible = visible[:49].rstrip() + "…"
            items.append((
                meta.get("agent", "claude"),
                meta.get("session", ""),
                meta.get("cwd", ""),
                visible,
            ))

print(f"TOTAL={len(items)}")
for agent, session, cwd, label in items[:8]:
    print(f"{agent}\t{session}\t{cwd}\t{label}")
' 2>/dev/null]]

sbar.add("event", "parked_agents_update")

local parked = sbar.add("item", "widgets.parked_agents", {
  position = "right",
  drawing = false,
  updates = true,
  update_freq = 30,
  icon = {
    string = icons.agent,
    color = colors.magenta,
    -- keep the Nerd Font family so the glyph renders
    font = { family = settings.font.text, style = settings.font.style_map["Regular"], size = 15.0 },
  },
  label = {
    font = { family = settings.font.numbers },
    color = colors.magenta,
  },
  popup = { align = "center" },
})

-- Preallocated popup rows (filled/hidden each refresh).
local rows = {}
for i = 1, MAX_ROWS do
  rows[i] = sbar.add("item", "widgets.parked_agents.row." .. i, {
    position = "popup." .. parked.name,
    drawing = false,
    icon = {
      string = icons.terminal,
      color = colors.magenta,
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
      width = 340,
      max_chars = 60,
    },
  })
end

local function sq(s)
  return "'" .. (s or ""):gsub("'", "'\\''") .. "'"
end

local function refresh()
  sbar.exec(FETCH, function(out)
    local total = 0
    local items = {}
    for line in (out or ""):gmatch("[^\r\n]+") do
      local n = line:match("^TOTAL=(%d+)$")
      if n then
        total = tonumber(n)
      else
        local agent, session, cwd, label = line:match("^(.-)\t(.-)\t(.-)\t(.*)$")
        if agent then
          items[#items + 1] = { agent = agent, session = session, cwd = cwd, label = label }
        end
      end
    end

    if total == 0 then
      parked:set({ drawing = false, popup = { drawing = false } })
      for i = 1, MAX_ROWS do rows[i]:set({ drawing = false }) end
      return
    end

    parked:set({ drawing = true, label = { string = tostring(total) } })
    for i = 1, MAX_ROWS do
      local it = items[i]
      if it then
        local color = (it.agent == "agy") and colors.blue or colors.magenta
        local cmd = "/Users/dimitristsironis/.local/bin/zellij-park --resume-item "
          .. sq(it.agent) .. " " .. sq(it.session) .. " " .. sq(it.cwd)
          .. " && /opt/homebrew/bin/sketchybar --set widgets.parked_agents popup.drawing=off"
        rows[i]:set({
          drawing = true,
          icon = { string = icons.agent, color = color },
          label = { string = it.label },
          click_script = cmd,
        })
      else
        rows[i]:set({ drawing = false })
      end
    end
  end)
end

local function hide_popup()
  parked:set({ popup = { drawing = false } })
end

parked:subscribe({ "routine", "system_woke", "parked_agents_update" }, refresh)

parked:subscribe("mouse.clicked", function()
  local drawing = parked:query().popup.drawing
  parked:set({ popup = { drawing = "toggle" } })
  if drawing == "off" then refresh() end
end)

parked:subscribe("mouse.exited.global", hide_popup)

-- Background + spacing to match the other widgets.
sbar.add("bracket", "widgets.parked_agents.bracket", { parked.name }, {
  background = { color = colors.bg1 },
})

sbar.add("item", "widgets.parked_agents.padding", {
  position = "right",
  width = settings.group_paddings,
})

refresh()
