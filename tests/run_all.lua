-- tests/run_all.lua — Headless luajit unit tests for pyro-imageviewer

local function script_dir()
  local info = debug and debug.getinfo and debug.getinfo(1, "S")
  local src = info and info.source or ""
  if src:sub(1, 1) == "@" then src = src:sub(2) end
  return src:match("^(.*)[/\\][^/\\]+$") or "."
end

local ROOT = script_dir() .. "/.."
package.path = ROOT .. "/?.lua;" .. ROOT .. "/?/init.lua;" .. package.path

local passed, failed = 0, 0
local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
    print("  [PASS] " .. name)
  else
    failed = failed + 1
    print("  [FAIL] " .. name .. ": " .. tostring(err))
  end
end

local function assert_eq(a, b, msg)
  if a ~= b then error((msg or "assert_eq") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local layout = require("modules.layout")
local viewer = require("modules.viewer")

print("=== pyro-imageviewer v0.1.2 tests ===")

test("layout: supported filetypes & path helpers", function()
  assert_eq(layout.is_supported("a/b/cat.png"), true)
  assert_eq(layout.is_supported("a/b/HERO.WEBP"), true)
  assert_eq(layout.is_supported("a/b/doc.txt"), false)
  assert_eq(layout.basename("/tmp/foo/bar.png"), "bar.png")
  assert_eq(layout.dirname("/tmp/foo/bar.png"), "/tmp/foo")
end)

test("layout: fit, max_fit, actual & step zoom", function()
  -- Large image shrinks to fit
  local z_fit = layout.compute_fit_zoom(2000, 1000, 1000, 800, false)
  assert_eq(z_fit, 0.5)
  -- Small image stays 100% under fit, upscales under max_fit
  assert_eq(layout.compute_fit_zoom(200, 100, 800, 600, false), 1.0)
  assert_eq(layout.compute_fit_zoom(200, 100, 800, 600, true), 4.0)
  assert(layout.step_zoom(1.0, 1) > 1.2)
  assert(layout.step_zoom(1.0, -1) < 0.85)
  assert_eq(layout.clamp_zoom(999), layout.MAX_ZOOM)
  assert_eq(layout.clamp_zoom(0.001), layout.MIN_ZOOM)
end)

test("layout: draw rect centering, pan & sibling index wrapping", function()
  local st = viewer.new_state("/tmp/a.png", { "/tmp/a.png", "/tmp/b.webp", "/tmp/c.png" }, 1)
  st.img_w, st.img_h = 400, 200
  local r = layout.compute_draw_rect(st, 800, 600)
  assert_eq(r.x, 200)
  assert_eq(r.y, 200)
  assert_eq(r.w, 400)
  assert_eq(r.h, 200)

  assert_eq(layout.cycle_index(1, 3, -1), 3)
  assert_eq(layout.cycle_index(3, 3, 1), 1)
end)

test("layout: key decoding & viewer apply_action state transitions", function()
  assert_eq(layout.parse_key_action("\x1b[5~"), "prev")
  assert_eq(layout.parse_key_action("\x1b[6~"), "next")
  assert_eq(layout.parse_key_action("0"), "zoom_actual")
  assert_eq(layout.parse_key_action("9"), "zoom_max_fit")
  assert_eq(layout.parse_key_action("+"), "zoom_in")
  assert_eq(layout.parse_key_action("-"), "zoom_out")
  assert_eq(layout.parse_key_action("i"), "toggle_info")

  local st = viewer.new_state("/tmp/a.png", { "/tmp/a.png", "/tmp/b.png" }, 1)
  st.img_w, st.img_h, st.vp_w, st.vp_h = 200, 100, 800, 600
  assert_eq(viewer.apply_action(st, "zoom_max_fit"), "redraw")
  assert_eq(st.mode, "max_fit")
  assert_eq(viewer.apply_action(st, "zoom_in"), "redraw")
  assert_eq(st.mode, "custom")
  assert_eq(viewer.apply_action(st, "toggle_info"), "redraw")
  assert_eq(st.show_info, true)
  local lines = layout.format_info_lines(st, 800, 600)
  assert(#lines >= 4)
end)

test("layout: structured on_key Ctrl+0/9/-/+/= decoding", function()
  assert_eq(layout.parse_term_key_action("0", { ctrl = true }), "zoom_actual")
  assert_eq(layout.parse_term_key_action("9", { ctrl = true }), "zoom_max_fit")
  assert_eq(layout.parse_term_key_action("-", { ctrl = true }), "zoom_out")
  assert_eq(layout.parse_term_key_action("+", { ctrl = true }), "zoom_in")
  assert_eq(layout.parse_term_key_action("=", { ctrl = true }), "zoom_in")
  assert_eq(layout.parse_term_key_action("PageUp", {}), "prev")
  assert_eq(layout.parse_term_key_action("PageDown", {}), "next")
  assert_eq(layout.parse_term_key_action("i", {}), "toggle_info")
end)

test("viewer: fill_rect backdrop, cached free_image on_close, no io.popen, vp=0 fallback", function()
  local f = assert(io.open(ROOT .. "/modules/viewer.lua", "r"))
  local src = f:read("*a")
  f:close()
  assert(not src:find("io.popen", 1, true), "viewer.lua must not call io.popen")
  assert(src:find("px.fill_rect", 1, true), "viewer.lua must use px.fill_rect for backdrop")

  local calls = { fill_rect = 0, free = 0, on_key = 0 }
  local saved_pyro = _G.pyro
  local closed_cb = nil
  local px_tbl = {
    size = function() return 0, 0 end, -- verify 0 falls back to 800x600
    clear = function() end,
    fill_rect = function() calls.fill_rect = calls.fill_rect + 1 end,
    load_image = function() return 7, 100, 50 end,
    free_image = function(h) if h == 7 then calls.free = calls.free + 1 end end,
    image = function() return true end,
  }
  _G.pyro = {
    tui = {
      open = function(opts)
        closed_cb = opts.on_close
        return 42
      end,
    },
    term = {
      px = function() return px_tbl end,
      clear = function() end,
      write = function() end,
      on_mouse = function() end,
      on_key = function() calls.on_key = calls.on_key + 1 end,
    },
  }
  local st = viewer.open("/tmp/test.png")
  assert_eq(calls.fill_rect, 1, "backdrop must use fill_rect")
  assert_eq(calls.on_key, 1, "structured pyro.term.on_key should be registered")
  assert_eq(st.vp_w, 800, "vp_w=0 must fall back to 800")
  assert_eq(st.vp_h, 600, "vp_h=0 must fall back to 600")
  -- Simulate px(id) returning nil on close: cached free_image must still fire!
  _G.pyro.term.px = function() return nil end
  closed_cb(42)
  assert_eq(calls.free, 1, "cached free_image must release handle on close")
  _G.pyro = saved_pyro
end)

test("init: on_filetype handles both (ext, path) and (path) signatures", function()
  local saved_pyro = _G.pyro
  local handlers = {}
  local opened = {}
  _G.pyro = {
    on = function(ev, fn) handlers[ev] = fn end,
    command = function() end,
  }
  package.loaded["init"] = nil
  local iv = require("init")
  local orig_open = iv.viewer.open
  iv.viewer.open = function(p) opened[#opened + 1] = p end

  local cb = handlers["on_filetype"]
  assert(type(cb) == "function", "on_filetype handler must be registered")
  cb("png", "/tmp/shot.png")
  cb("webp", "/tmp/sprite.webp")
  cb("/tmp/legacy.png")
  cb("png", "/tmp/not_image.txt")
  assert_eq(#opened, 3)
  assert_eq(opened[1], "/tmp/shot.png")
  assert_eq(opened[2], "/tmp/sprite.webp")
  assert_eq(opened[3], "/tmp/legacy.png")

  iv.viewer.open = orig_open
  _G.pyro = saved_pyro
end)

test("init: imageviewer:open without args opens popup prompt (Enter opens, Esc cancels)", function()
  local saved_pyro = _G.pyro
  local cmds = {}
  local opened = {}
  local closed = 0
  local on_key_cb = nil
  local popup_opts = nil
  _G.pyro = {
    on = function() end,
    command = function(id, fn) cmds[id] = fn end,
    tui = {
      open = function(opts)
        popup_opts = opts
        on_key_cb = opts.on_key
        return 1
      end,
      close = function() closed = closed + 1 end,
      clear = function() end,
      box = function() end,
      print = function() end,
    },
  }
  package.loaded["init"] = nil
  local iv = require("init")
  local orig_open = iv.viewer.open
  iv.viewer.open = function(p) opened[#opened + 1] = p end

  assert(type(cmds["imageviewer:open"]) == "function", "imageviewer:open must be registered")

  -- 1. No-arg invocation opens popup and submits typed path on Enter
  cmds["imageviewer:open"]()
  assert(popup_opts and popup_opts.kind == "popup", "must open popup TUI when path missing")
  for i = 1, #"/tmp/a.png" do
    local ch = ("/tmp/a.png"):sub(i, i)
    on_key_cb({ key = ch, text = ch, pressed = true })
  end
  on_key_cb({ key = "x", text = "x", pressed = true })
  on_key_cb({ key = "Backspace", pressed = true })
  on_key_cb({ key = "Enter", pressed = true })
  assert_eq(closed, 1)
  assert_eq(#opened, 1)
  assert_eq(opened[1], "/tmp/a.png")

  -- 2. Esc closes without opening
  cmds["imageviewer:open"]()
  on_key_cb({ key = "a", text = "a", pressed = true })
  on_key_cb({ key = "Escape", pressed = true })
  assert_eq(closed, 2)
  assert_eq(#opened, 1)

  -- 3. Direct path arg bypasses popup
  cmds["imageviewer:open"]("/tmp/direct.webp")
  assert_eq(#opened, 2)
  assert_eq(opened[2], "/tmp/direct.webp")

  iv.viewer.open = orig_open
  _G.pyro = saved_pyro
end)

print(string.format("=== Result: %d passed, %d failed ===", passed, failed))
if failed > 0 then os.exit(1) end
