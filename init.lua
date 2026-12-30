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
  VERSION = "0.1.0",
  layout = layout,
  viewer = viewer,
}

function M.open(path)
  return viewer.open(path)
end

if pyro and type(pyro.command) == "function" then
  pyro.command("imageviewer:open", function(path)
    if type(path) == "string" and path ~= "" then
      viewer.open(path)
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
