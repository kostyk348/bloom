# bloom

**Immediate-mode 2D toolkit in Blood** — shapes → scene → analytic anti-aliased rasterizer → PNG.
Zero dependencies beyond Blood std (`std`, `pkg/image`), headless-first: a frame is proved by a PNG,
no window or GPU needed.

```blood
let s: Scene = scene(900u64, 560u64)
rrect(mut s, 40.0f32, 32.0f32, 820.0f32, 74.0f32, 14.0f32, col(18u8, 22u8, 28u8))
rstroke(mut s, 40.0f32, 32.0f32, 820.0f32, 74.0f32, 14.0f32, 2.0f32, cola(255u8, 138u8, 31u8, 120u8))
glow(mut s, 690.0f32, 250.0f32, 320.0f32, cola(255u8, 138u8, 31u8, 70u8))
line(mut s, 62.0f32, 420.0f32, 98.0f32, 404.0f32, 3.0f32, col(255u8, 138u8, 31u8))
save_png(mut s, col(10u8, 12u8, 15u8), "demo.png")
```

## Build & run

```sh
export BLOOD_CACHE_DIR=/tmp/blood-cache   # cache must live outside the checkout
blood pkg lock
blood check
blood build -o target/bloom
./target/bloom        # → demo.png (900×560)
```

## Primitives

| call | what |
|---|---|
| `rect` / `rrect` | filled rectangle / rounded rectangle |
| `rstroke` | rounded-rect outline of thickness `t` |
| `circle` | filled circle |
| `glow` | radial glow, alpha falls off quadratically to zero |
| `line` | thick anti-aliased segment (SDF capsule) |
| `vgrad` / `hgrad` | vertical / horizontal gradient rect |
| `hazard` | diagonal hazard stripes (RIG strip) |
| `render` | RGBA8 bytes (row-major) |
| `save_png` | PNG via `pkg/image` → `std.sys.Fs.write_atomic` |

Rasterizer: per pixel, per shape — signed-distance coverage `clamp(0.5 - d)` → 1px analytic AA;
alpha compositing in f32 (`blend`). `f32.sqrt` is a local Newton iteration so the renderer has no
external math dependency.

## Demo

`demo.blood` builds a RIG-style dashboard (header plate, three stat cards, 24-dot gauge ring,
sparkline panel, toggles, slider, hazard stripe) → `demo.png`.

**Boundaries (honest):** v0.1 has no text rendering (bars stand in for labels), no window/GPU backend
(only the software rasterizer + PNG), no input/events yet, no widgets layer yet — those are the next
slices (`text` with a bitmap font, `window` via `pkg/ui` host, widgets + layout, then the RAD model
compiler and the file-manager flagship).
