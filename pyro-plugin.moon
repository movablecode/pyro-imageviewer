{
  name: "imageviewer"
  version: "0.1.1"
  description: "Lightweight PNG/WebP image viewer in a Workarea TUI tab (px.image bilinear zoom/pan)"
  author: "movablecode"
  min_pyro: "0.9.22"
  entry: "init.lua"
  vm: "main"
  standalone: true

  activation: {
    on_filetype: { "png", "webp" }
    on_command: { "imageviewer:open" }
  }

  commands: {
    { id: "imageviewer:open", desc: "Image Viewer: Open" }
  }

  permissions: {
    fs: true
  }
}
