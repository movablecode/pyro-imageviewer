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

print("=== pyro-imageviewer v0.1.0 tests ===")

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

print(string.format("=== Result: %d passed, %d failed ===", passed, failed))
if failed > 0 then os.exit(1) end
