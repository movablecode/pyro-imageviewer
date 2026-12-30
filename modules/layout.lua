-- modules/layout.lua — Pure math/key/path helpers for pyro-imageviewer (no Pyro dependency).

local M = {}

M.MIN_ZOOM = 0.05
M.MAX_ZOOM = 16.0
M.ZOOM_STEP = 1.25
M.PAN_STEP_PX = 48

function M.ext_lower(path)
  if type(path) ~= "string" then return "" end
  local ext = path:match("%.([^./\\]+)$")
  return ext and ext:lower() or ""
end

function M.is_supported(path)
  local ext = M.ext_lower(path)
  return ext == "png" or ext == "webp"
end

function M.basename(path)
  if type(path) ~= "string" or path == "" then return "Image" end
  return path:match("[^/\\]+$") or path
end

function M.dirname(path)
  if type(path) ~= "string" or path == "" then return "." end
  local dir = path:match("^(.*)[/\\][^/\\]+$")
  if not dir or dir == "" then return "." end
  return dir
end

function M.clamp_zoom(z)
  if type(z) ~= "number" or z ~= z then return 1.0 end
  if z < M.MIN_ZOOM then return M.MIN_ZOOM end
  if z > M.MAX_ZOOM then return M.MAX_ZOOM end
  return z
end

--- Compute zoom ratio fitting (img_w, img_h) inside (vp_w, vp_h).
--- If `allow_upscale` is false (default "fit"), ratio is capped at 1.0.
--- If `allow_upscale` is true ("max_fit" / Ctrl+9), fills whichever axis hits first.
function M.compute_fit_zoom(img_w, img_h, vp_w, vp_h, allow_upscale)
  if not img_w or not img_h or img_w <= 0 or img_h <= 0 then return 1.0 end
  if not vp_w or not vp_h or vp_w <= 0 or vp_h <= 0 then return 1.0 end
  local z = math.min(vp_w / img_w, vp_h / img_h)
  if not allow_upscale and z > 1.0 then
    z = 1.0
  end
  return M.clamp_zoom(z)
end

function M.step_zoom(current, dir)
  local z = M.clamp_zoom(current or 1.0)
  if dir > 0 then
    return M.clamp_zoom(z * M.ZOOM_STEP)
  elseif dir < 0 then
    return M.clamp_zoom(z / M.ZOOM_STEP)
  end
  return z
end

--- Resolve active draw rectangle `{ x, y, w, h, zoom }` centered in viewport + pan offset.
function M.compute_draw_rect(state, vp_w, vp_h)
  local iw = (state.img_w and state.img_w > 0) and state.img_w or vp_w
  local ih = (state.img_h and state.img_h > 0) and state.img_h or vp_h
  local mode = state.mode or "fit"
  local z
  if mode == "fit" then
    z = M.compute_fit_zoom(iw, ih, vp_w, vp_h, false)
  elseif mode == "max_fit" then
    z = M.compute_fit_zoom(iw, ih, vp_w, vp_h, true)
  elseif mode == "actual" then
    z = 1.0
  else
    z = M.clamp_zoom(state.zoom or 1.0)
  end
  local dw = iw * z
  local dh = ih * z
  local px = state.pan_x or 0
  local py = state.pan_y or 0
  local x = (vp_w - dw) * 0.5 + px
  local y = (vp_h - dh) * 0.5 + py
  return { x = x, y = y, w = dw, h = dh, zoom = z }
end

function M.cycle_index(idx, count, delta)
  if not count or count <= 0 then return 1 end
  local zero = ((idx - 1) + delta) % count
  return zero + 1
end

function M.format_bytes(n)
  if type(n) ~= "number" or n < 0 then return "?" end
  if n < 1024 then return string.format("%d B", n) end
  if n < 1024 * 1024 then return string.format("%.1f KB", n / 1024) end
  return string.format("%.2f MB", n / (1024 * 1024))
end

function M.format_info_lines(state, vp_w, vp_h)
  local rect = M.compute_draw_rect(state, vp_w or 800, vp_h or 600)
  local total = state.files and #state.files or 0
  local idx = state.idx or 0
  local lines = {
    string.format("File : %s", tostring(state.path or "(none)")),
    string.format("Size : %dx%d px  |  %s", state.img_w or 0, state.img_h or 0, M.format_bytes(state.file_size)),
    string.format("Zoom : %d%% (%s)", math.floor(rect.zoom * 100 + 0.5), tostring(state.mode or "fit")),
    string.format("Index: %d / %d", total > 0 and idx or 0, total),
  }
  if state.err then
    lines[#lines + 1] = "Error: " .. tostring(state.err)
  end
  return lines
end

--- Decode structured key event from `pyro.term.on_key(id, function(key, mods) ...)`.
function M.parse_term_key_action(key, mods)
  if type(key) ~= "string" or key == "" then return nil end
  local ctrl = (type(mods) == "table") and not not mods.ctrl or false
  local k = key:lower()
  if ctrl then
    if k == "0" then return "zoom_actual" end
    if k == "9" then return "zoom_max_fit" end
    if k == "-" or k == "_" then return "zoom_out" end
    if k == "+" or k == "=" then return "zoom_in" end
  end
  if k == "pageup" or k == "page_up" then return "prev" end
  if k == "pagedown" or k == "page_down" then return "next" end
  if k == "arrowup" or k == "up" then return "pan_up" end
  if k == "arrowdown" or k == "down" then return "pan_down" end
  if k == "arrowleft" or k == "left" then return "pan_left" end
  if k == "arrowright" or k == "right" then return "pan_right" end
  if not ctrl then
    if k == "0" then return "zoom_actual" end
    if k == "9" then return "zoom_max_fit" end
    if k == "-" then return "zoom_out" end
    if k == "+" or k == "=" then return "zoom_in" end
    if k == "f" then return "zoom_fit" end
    if k == "i" then return "toggle_info" end
    if k == "q" then return "close" end
  end
  return nil
end

--- Decode raw terminal byte sequences into viewer action names.
function M.parse_key_action(bytes)
  if type(bytes) ~= "string" or bytes == "" then return nil end
  -- CSI sequences (PageUp/PageDown/Arrows/Ctrl+0/9/-/+/=)
  if bytes == "\x1b[5~" then return "prev" end
  if bytes == "\x1b[6~" then return "next" end
  if bytes == "\x1b[A" then return "pan_up" end
  if bytes == "\x1b[B" then return "pan_down" end
  if bytes == "\x1b[C" then return "pan_right" end
  if bytes == "\x1b[D" then return "pan_left" end
  -- kitty/xterm modifyOtherKeys Ctrl+<key>
  if bytes:match("^\x1b%[48;5u$") or bytes == "\x1b[27;5;48~" or bytes == "\x00" then return "zoom_actual" end
  if bytes:match("^\x1b%[57;5u$") or bytes == "\x1b[27;5;57~" then return "zoom_max_fit" end
  if bytes:match("^\x1b%[45;5u$") or bytes == "\x1b[27;5;45~" or bytes == "\x1f" then return "zoom_out" end
  if bytes:match("^\x1b%[43;5u$") or bytes:match("^\x1b%[61;5u$") or bytes == "\x1b[27;5;43~" or bytes == "\x1b[27;5;61~" then return "zoom_in" end
  -- Plain convenience keys (no modifier collision in viewer tab)
  if bytes == "0" then return "zoom_actual" end
  if bytes == "9" then return "zoom_max_fit" end
  if bytes == "-" then return "zoom_out" end
  if bytes == "+" or bytes == "=" then return "zoom_in" end
  if bytes == "f" or bytes == "F" then return "zoom_fit" end
  if bytes == "i" or bytes == "I" then return "toggle_info" end
  if bytes == "q" or bytes == "Q" then return "close" end
  return nil
end

return M
