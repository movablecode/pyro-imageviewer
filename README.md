# pyro-imageviewer

Lightweight lazy PNG/WebP image viewer plugin for Pyro (`min_pyro >= 0.9.21`).
Opens inside a Workarea TUI tab using the `pyro.term.px(id)` pixel layer (`px.image` bilinear scaling).

## Install
Place in `plugins/local/imageviewer` (or install via Pyro plugin package manager).

## Activation & Commands
- Auto-activates on `.png` / `.webp` files (`activation.on_filetype`).
- Command Palette: `Image Viewer: Open` (`imageviewer:open`).

## Shortcuts (when tab is focused)
| Key | Action |
| --- | --- |
| `Ctrl+0` / `0` | Actual size (100%) |
| `Ctrl+9` / `9` | Max fit (upscale to fill viewport) |
| `f` | Fit to viewport (capped at 100%) |
| `Ctrl++` / `Ctrl+=` / `+` / `=` | Zoom in (×1.25) |
| `Ctrl+-` / `-` | Zoom out (÷1.25) |
| `Mouse drag` / Arrow keys | Pan |
| `Mouse wheel` | Zoom in/out |
| `PageUp` / `PageDown` | Previous / next PNG or WebP in same folder |
| `i` | Toggle info overlay (path, resolution, file size, zoom%, index) |
| `q` | Close viewer tab |

## Tests
```sh
luajit tests/run_all.lua
```
