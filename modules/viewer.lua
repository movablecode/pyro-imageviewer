-- modules/viewer.lua — Data-driven Workarea TUI image viewer session.

local layout = require("modules.layout")

local M = {}

local function file_size_bytes(path)
  if not path then return nil end
  local f = io.open(path, "rb")
  if not f then return nil end
  local sz = f:seek("end")
  f:close()
  return sz
end

local function list_sibling_images(path)
  local dir = layout.dirname(path)
  local files = {}
  -- Use pyro.fs.list_dir only (no shell spawning: Windows- and injection-safe).
  if pyro and pyro.fs and type(pyro.fs.list_dir) == "function" then
    local ok, entries = pcall(pyro.fs.list_dir, dir)
    if ok and type(entries) == "table" then
      for _, name in ipairs(entries) do
        if type(name) == "string" and layout.is_supported(name) then
          local sep = dir:sub(-1) == "/" and "" or "/"
          files[#files + 1] = dir .. sep .. name
        end
      end
    end
  end
  table.sort(files)
  local idx = 1
  local found = false
  for i, fp in ipairs(files) do
    if fp == path then
      idx = i
      found = true
      break
    end
  end
  if not found and path then
    table.insert(files, 1, path)
    idx = 1
  end
  return files, idx
end

function M.new_state(path, files, idx)
  if not files then
    files, idx = { path }, 1
  end
  return {
    files = files,
    idx = idx or 1,
    path = path,
    zoom = 1.0,
    mode = "fit", -- "fit" | "max_fit" | "actual" | "custom"
    pan_x = 0,
    pan_y = 0,
    img_w = 0,
    img_h = 0,
    file_size = nil,
    show_info = false,
    err = nil,
    handle = nil,
    term_id = nil,
    vp_w = 0,
    vp_h = 0,
    dragging = false,
    drag_last_x = 0,
    drag_last_y = 0,
  }
end

function M.apply_action(state, action, vp_w, vp_h)
  local rect = layout.compute_draw_rect(state, vp_w or state.vp_w, vp_h or state.vp_h)
  if action == "zoom_fit" then
    state.mode = "fit"
    state.pan_x, state.pan_y = 0, 0
    return "redraw"
  elseif action == "zoom_max_fit" then
    state.mode = "max_fit"
    state.pan_x, state.pan_y = 0, 0
    return "redraw"
  elseif action == "zoom_actual" then
    state.mode = "actual"
    state.zoom = 1.0
    state.pan_x, state.pan_y = 0, 0
    return "redraw"
  elseif action == "zoom_in" then
    state.mode = "custom"
    state.zoom = layout.step_zoom(rect.zoom, 1)
    return "redraw"
  elseif action == "zoom_out" then
    state.mode = "custom"
    state.zoom = layout.step_zoom(rect.zoom, -1)
    return "redraw"
  elseif action == "pan_left" then
    state.pan_x = state.pan_x + layout.PAN_STEP_PX
    return "redraw"
  elseif action == "pan_right" then
    state.pan_x = state.pan_x - layout.PAN_STEP_PX
    return "redraw"
  elseif action == "pan_up" then
    state.pan_y = state.pan_y + layout.PAN_STEP_PX
    return "redraw"
  elseif action == "pan_down" then
    state.pan_y = state.pan_y - layout.PAN_STEP_PX
    return "redraw"
  elseif action == "toggle_info" then
    state.show_info = not state.show_info
    return "redraw"
  elseif action == "prev" then
    return "prev"
  elseif action == "next" then
    return "next"
  elseif action == "close" then
    return "close"
  end
  return nil
end

function M.open(path)
  local files, idx = list_sibling_images(path)
  local state = M.new_state(path, files, idx)

  local cached_free_image = nil

  local function get_px()
    if not state.term_id or not (pyro and pyro.term and pyro.term.px) then
      return nil
    end
    local ok, px = pcall(pyro.term.px, state.term_id)
    if ok and px then
      if type(px.free_image) == "function" then
        cached_free_image = px.free_image
      end
      return px
    end
    return nil
  end

  local function free_handle()
    if not state.handle then return end
    local fn = cached_free_image
    if not fn then
      local px = get_px()
      fn = px and px.free_image or nil
    end
    if type(fn) == "function" then
      pcall(fn, state.handle)
    end
    state.handle = nil
  end

  local function load_current()
    free_handle()
    state.err = nil
    state.img_w = 0
    state.img_h = 0
    state.pan_x = 0
    state.pan_y = 0
    state.mode = "fit"
    state.file_size = file_size_bytes(state.path)
    if not state.path or state.path == "" then
      state.err = "No image path specified."
      return
    end
    local px = get_px()
    if not px then return end
    if type(px.load_image) == "function" then
      local ok, h, w, hgt = pcall(px.load_image, state.path)
      if ok and h then
        state.handle = h
        state.img_w = w or 0
        state.img_h = hgt or 0
      elseif ok and not h then
        state.err = tostring(w or "failed to decode image")
      else
        state.err = tostring(h)
      end
    end
  end

  local function redraw()
    local px = get_px()
    if not px then return end
    local vp_w, vp_h = px.size()
    state.vp_w = (type(vp_w) == "number" and vp_w > 0) and vp_w or 800
    state.vp_h = (type(vp_h) == "number" and vp_h > 0) and vp_h or 600
    px.clear()
    if type(px.fill_rect) == "function" then
      px.fill_rect(0, 0, state.vp_w, state.vp_h, "#181a20")
    end
    if state.term_id and pyro and pyro.term and pyro.term.clear then
      pcall(pyro.term.clear, state.term_id)
    end
    if state.err then
      if state.term_id and pyro and pyro.term and pyro.term.write then
        pcall(pyro.term.write, state.term_id, "\x1b[1;31mImageViewer Error:\x1b[0m " .. tostring(state.err) .. "\r\n")
        pcall(pyro.term.write, state.term_id, "Path: " .. tostring(state.path) .. "\r\n")
      end
      return
    end
    local src = state.handle or state.path
    if src and type(px.image) == "function" then
      local rect = layout.compute_draw_rect(state, state.vp_w, state.vp_h)
      local ok, res, emsg = pcall(px.image, src, rect.x, rect.y, rect.w, rect.h)
      if not ok or res == false then
        state.err = tostring(ok and emsg or res)
        if state.term_id and pyro and pyro.term and pyro.term.write then
          pcall(pyro.term.write, state.term_id, "\x1b[1;31mImageViewer Error:\x1b[0m " .. state.err .. "\r\n")
        end
        return
      end
    end
    if state.show_info and state.term_id and pyro and pyro.term and pyro.term.write then
      local lines = layout.format_info_lines(state, state.vp_w, state.vp_h)
      pcall(pyro.term.write, state.term_id, "\x1b[H\x1b[48;5;234m\x1b[37m" .. table.concat(lines, "\x1b[0m\r\n\x1b[48;5;234m\x1b[37m") .. "\x1b[0m")
    end
  end

  local function switch_by(delta)
    if not state.files or #state.files == 0 then return end
    state.idx = layout.cycle_index(state.idx, #state.files, delta)
    state.path = state.files[state.idx]
    load_current()
    redraw()
  end

  local function dispatch_action(act)
    if not act then return end
    local res = M.apply_action(state, act, state.vp_w, state.vp_h)
    if res == "redraw" then
      redraw()
    elseif res == "prev" then
      switch_by(-1)
    elseif res == "next" then
      switch_by(1)
    elseif res == "close" then
      free_handle()
      if pyro.term and pyro.term.close and state.term_id then
        pcall(pyro.term.close, state.term_id)
      end
    end
  end

  local title = layout.basename(path)
  local tid = pyro.tui.open({
    kind = "workarea",
    title = title,
    keep_alive = false,
    confirm_close = false,
    on_input = function(_id, bytes)
      dispatch_action(layout.parse_key_action(bytes))
    end,
    on_resize = function(_id, _cols, _rows)
      redraw()
    end,
    on_close = function(_id)
      free_handle()
      state.term_id = nil
    end,
  })
  state.term_id = tid

  -- Structured key hook for Ctrl+0/-/+/=/9 (added in Pyro core Workarea TUI).
  if tid and pyro.term and type(pyro.term.on_key) == "function" then
    pcall(pyro.term.on_key, tid, function(key, mods)
      dispatch_action(layout.parse_term_key_action(key, mods))
    end)
  end

  if tid and pyro.term and type(pyro.term.on_mouse) == "function" then
    pcall(pyro.term.on_mouse, tid, function(ev)
      if not ev then return end
      local x = ev.px_x or ((ev.col or 1) - 1) * 8.4
      local y = ev.px_y or ((ev.row or 1) - 1) * 20
      if ev.kind == "press" then
        state.dragging = true
        state.drag_last_x, state.drag_last_y = x, y
      elseif ev.kind == "drag" and state.dragging then
        state.pan_x = state.pan_x + (x - state.drag_last_x)
        state.pan_y = state.pan_y + (y - state.drag_last_y)
        state.drag_last_x, state.drag_last_y = x, y
        redraw()
      elseif ev.kind == "release" then
        state.dragging = false
      elseif ev.kind == "wheel" then
        local dy = ev.delta_y or 0
        if dy ~= 0 then
          local res = M.apply_action(state, dy > 0 and "zoom_in" or "zoom_out", state.vp_w, state.vp_h)
          if res == "redraw" then redraw() end
        end
      end
    end)
  end

  load_current()
  redraw()
  return state
end

return M
