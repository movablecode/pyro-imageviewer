-- pyro-imageviewer — Lightweight lazy PNG/WebP image viewer plugin for Pyro.

local function script_dir()
  local info = debug and debug.getinfo and debug.getinfo(1, "S")
  local src = info and info.source or ""
  if src:sub(1, 1) == "@" then src = src:sub(2) end
  return src:match("^(.*)[/\\][^/\\]+$") or "."
end

local SELF_DIR = script_dir()
local pkg_entry = SELF_DIR .. "/?.lua;" .. SELF_DIR .. "/?/init.lua;"
if not package.path:find(pkg_entry, 1, true) then
  package.path = pkg_entry .. package.path
end

local layout = require("modules.layout")
local viewer = require("modules.viewer")

local M = {
  VERSION = "0.1.2",
  layout = layout,
  viewer = viewer,
}

function M.open(path)
  return viewer.open(path)
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function prompt_open_path()
  if not (pyro and pyro.tui and type(pyro.tui.open) == "function") then
    if pyro and type(pyro.alert) == "function" then
      pyro.alert("Image Viewer", "Open a .png/.webp file (Ctrl+O) or pass a path to imageviewer:open.")
    end
    return nil
  end

  local cols, rows = 64, 10
  local buf = ""

  local function render()
    if type(pyro.tui.clear) == "function" then pyro.tui.clear(7, 1) end
    if type(pyro.tui.box) == "function" then
      pyro.tui.box(0, 0, cols, rows, " Image Viewer: Open ", 11, 1)
    end
    if type(pyro.tui.print) == "function" then
      pyro.tui.print(2, 2, "Enter PNG / WebP file path:", 14, 1)
      local max_vis = cols - 6
      local shown = buf
      if #shown > max_vis then
        shown = shown:sub(#shown - max_vis + 1)
      end
      local pad = string.rep(" ", math.max(0, max_vis - #shown - 1))
      pyro.tui.print(2, 4, shown .. "_" .. pad, 15, 0)
      pyro.tui.print(2, 7, "[Enter] Open   [Esc] Cancel", 7, 1)
    end
  end

  local function on_key(ev)
    if type(ev) ~= "table" then return end
    if ev.pressed == false then return end
    local key = ev.key or ""
    if key == "Escape" or key == "escape" then
      if type(pyro.tui.close) == "function" then pyro.tui.close() end
      return
    elseif key == "Enter" or key == "enter" or key == "Return" then
      local target = trim(buf)
      if type(pyro.tui.close) == "function" then pyro.tui.close() end
      if target ~= "" then
        local ext = target:match("%.([^%.]+)$")
        if ext and layout.is_supported(target) and type(pyro.emit) == "function" then
          -- Dispatch via on_filetype so Pyro scopes `_current_plugin` to imageviewer
          -- (Popup TUI on_key callbacks do not restore `_current_plugin` in v0.9.22).
          pyro.emit("on_filetype", ext:lower(), target)
        else
          viewer.open(target)
        end
      end
      return
    elseif key == "Backspace" or key == "backspace" then
      if #buf > 0 then
        buf = buf:sub(1, -2)
        render()
      end
      return
    end
    if not ev.ctrl and not ev.alt then
      local ch = nil
      if type(ev.text) == "string" and #ev.text > 0 and ev.text:byte(1) >= 32 then
        ch = ev.text
      elseif type(key) == "string" and #key == 1 and key:byte(1) >= 32 then
        ch = key
      end
      if ch then
        buf = buf .. ch
        render()
      end
    end
  end

  pyro.tui.open({
    kind = "popup",
    title = "Image Viewer: Open",
    cols = cols,
    rows = rows,
    on_key = on_key,
  })
  render()
  return on_key
end

M.prompt_open_path = prompt_open_path

if pyro and type(pyro.command) == "function" then
  pyro.command("imageviewer:open", function(path)
    if type(path) == "string" and path ~= "" then
      viewer.open(path)
    else
      prompt_open_path()
    end
  end, "Image Viewer: Open")
end

-- Core filetype activation hook (on_filetype = { "png", "webp" })
-- Core passes `(ext, path)` (2 args); fall back to 1-arg `(path)` for compatibility.
if pyro and type(pyro.on) == "function" then
  pyro.on("on_filetype", function(a, b)
    local path = (type(b) == "string" and b ~= "") and b or a
    if type(path) == "string" and layout.is_supported(path) then
      viewer.open(path)
    end
  end)
end

return M
