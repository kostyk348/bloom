<!-- rig:header -->
<p align="center"><img src="docs/banner.svg" alt="bloom — Immediate-mode 2D toolkit in Blood: SDF software rasterizer -> PNG" width="100%"></p>

<p align="center"><img src="docs/badge-lang.svg" alt="Language: Blood"> <img src="docs/badge-license.svg" alt="License: MIT"></p>
<!-- /rig:header -->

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

<p><a href="#s01">01 / Build & run</a> · <a href="#s02">02 / Primitives</a> · <a href="#s03">03 / Demo</a> · <a href="#s04">04 / Text (v0.2.0)</a> · <a href="#s05">05 / Widgets & layout (v0.3.0)</a> · <a href="#s06">06 / Clipping, text input and scroll (v0.4.0)</a> · <a href="#s07">07 / Research: file-manager parity audit (2026-12-31)</a> · <a href="#s08">08 / Real filesystem slice (v0.5.0)</a> · <a href="#s09">09 / Interactive state machine (v0.6.0)</a> · <a href="#s10">10 / Terminal host: bfm (v0.7.0)</a> · <a href="#s11">11 / File operations: trash, undo, mkdir, rename (v0.8.0)</a> · <a href="#s12">12 / Copy / move with destination prompt (v0.9.0)</a> · <a href="#s13">13 / Package split: bloom (lib) + bloom.apps (v0.11.0)</a> · <a href="#s14">14 / Preview, multi-select, conflicts (v0.12.0)</a></p>

<a name="s01"></a>
![01 / BLOOM — Build & run](docs/sec-01.svg)

```sh
export BLOOD_CACHE_DIR=/tmp/blood-cache   # cache must live outside the checkout
blood pkg lock
blood check
blood build bloom.apps.main -o target/bloom
./target/bloom        # → demo.png (900×560)
```

<a name="s02"></a>
![02 / BLOOM — Primitives](docs/sec-02.svg)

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

<a name="s03"></a>
![03 / BLOOM — Demo](docs/sec-03.svg)

`demo.blood` builds a RIG-style dashboard (header plate, three stat cards, 24-dot gauge ring,
sparkline panel, toggles, slider, hazard stripe) → `demo.png`.

**Boundaries (honest):** v0.1 has no text rendering (bars stand in for labels), no window/GPU backend
(only the software rasterizer + PNG), no input/events yet, no widgets layer yet — those are the next
slices (`text` with a bitmap font, `window` via `pkg/ui` host, widgets + layout, then the RAD model
compiler and the file-manager flagship).

<a name="s04"></a>
![04 / BLOOM — Text (v0.2.0)](docs/sec-04.svg)

TrueType text: `textfont/` vendors Blood's `pkg/text/font` parser (sfnt/glyf/cmap/hmtx), `text.blood`
flattens outlines to polylines, rasterizes each glyph with 4x4 supersampled non-zero winding into an
8-bit coverage `Mask`, and adds it to the Scene as a mask shape (kind 9).

```blood
let fb: Vec<u8> = std.bytes.Bytes.into_vec(std.sys.Fs.read_regular_bounded("/usr/share/fonts/TTF/DejaVuSans.ttf".clone(), 8u64 * 1024u64 * 1024u64)?)
let adv: f32 = bloom.draw_text(mut s, fb.clone(), 72.0f32, 80.0f32, 34.0f32, "BLOOM".clone(), bone)
```

UTF-8 input is decoded to codepoints (2- and 3-byte sequences). Demo now renders real text:
title, subtitle, CPU/MEM/NET labels, `LOAD · LAST 24H`, gauge `73%`, footer.

**Boundaries:** ASCII + Latin/Greek/Cyrillic BMP only (no 4-byte emoji), no kerning, no word wrap,
no hinting — coverage is geometric (4x4 supersample), text is slow-ish (~2 s for 86 glyphs in the demo).

<a name="s05"></a>
![05 / BLOOM — Widgets & layout (v0.3.0)](docs/sec-05.svg)

`widgets.blood` — immediate-mode widgets driven by one `Ui` state (`mx/my/down/clicked/wheel`,
`hot/active/focus` ids, font bytes):

| widget | returns |
|---|---|
| `ui_hit(ui,x,y,w,h)` | bool |
| `button(ui, s, id, x,y,w,h, label, size)` | clicked |
| `ghost_button(...)` | clicked |
| `toggle(ui, s, id, x,y,w,h, value)` | new bool |
| `slider(ui, s, id, x,y,w, value)` | new 0..1 (drag while down) |
| `checkbox(ui, s, id, x,y, label, value, size)` | new bool |
| `list_row(ui, s, id, x,y,w,h, label, sub, selected, size)` | clicked |
| `panel(s, fbytes, x,y,w,h, title, size)` | content y |
| `scrollbar(s, x,y,h, total, view, offset)` | — |

Helpers: `text_width(fbytes, size, txt)`, `draw_text_top(s, fbytes, x, y, size, txt, c)`.

Performance: glyph masks are cached in `s.masks` by `(codepoint, size)` and reused across
positions; the renderer culls shapes by bbox (7× faster on the demo, 0.39 s for 900×560).
`rect` (kind 0) is a hard-edged fill; `rrect`/`circle`/`rstroke` are SDF-antialiased.

`ui_demo.blood` renders `widgets.png` — a file-manager-like screen (PLACES sidebar, FILES list with
selection + hover, scrollbar, buttons, toggle, checkbox, slider). `blood test` covers hit-testing,
button click, toggle, slider drag, checkbox, list_row, scrollbar and the rasterizer (9 tests).

**Boundaries:** no keyboard focus traversal, no text input field, no drag-and-drop, no scrolling
clipping (content must fit the panel), single font per Ui, no HiDPI scaling.

<a name="s06"></a>
![06 / BLOOM — Clipping, text input and scroll (v0.4.0)](docs/sec-06.svg)

- **Per-shape scissor**: `push_clip(s, x, y, w, h)` / `pop_clip(s)`; each shape records the clip rect at
  push time (`Shape.cx0..cy1`) and the renderer skips pixels outside it — lists scroll inside panels
  without bleeding over borders.
- **`text_input(ui, s, id, x, y, w, h, value, mut caret, size) -> InputRes{text, caret, submit}`**:
  focus on click, typing (`ui_type(ui, byte)`), Backspace/Delete, Left/Right/Home/End, Enter submits and
  releases focus, Tab hands focus to the next field (`tab_armed`/`tab_after`), horizontal scroll of long
  text with a clipped caret.
- **`wheel_scroll(ui, offset, content_h, view_h) -> offset`** — wheel scrolling clamped to content.
- **`ui_end_frame(ui)`** clears per-frame edges (clicked, wheel, typed, key flags).
- `ui_at(fbytes, mx, my, down, clicked)` — test/headless constructor.

`widgets.png` now shows a focused search field (`screenshot` + caret), a clipped 12-row file list scrolled
by 40 px with a scrollbar, and the same controls row. `blood test` — 13 tests (adds clip, typing,
backspace, caret moves, Enter submit, Tab focus, wheel clamp).

**Boundaries:** no text selection/clipboard, no multi-line fields, caret moves by byte (UTF-8 editing is
byte-wise), no IME, Tab order is by ascending widget id.

<a name="s07"></a>
![07 / BLOOM — Research: file-manager parity audit (2026-12-31)](docs/sec-07.svg)

Three subagent audits, 2 011 lines total, in `docs/research/`:

- `fm-terminal.md` (479 lines) — yazi, ranger, lf, nnn, vifm, mc, broot, xplr, superfile, fclm, walk, fzf/fd:
  feature table, UX tricks (preview, search, bulk rename, selection, bookmarks, tabs, tree, archives,
  remote, permissions, undo, trash), key models, memory on 100k files (ranger 550 MB … nnn 11 MB),
  performance techniques (chunked loading, async tasks, discardable previews, lazy sizes, image cache).
- `fm-gui.md` (597 lines) — Dolphin, Thunar, Nautilus, Nemo, Caja, PCManFM-Qt, Total Commander,
  Double Commander, Far, fman, Directory Opus, Finder, Explorer, Krusader: ~30 axes, 19 themes,
  key conventions/collisions, 14 UX principles, P0/P1/P2. Dolphin = reference conflict dialog
  (date→size→hash) + undo; TC = max operations without undo; Krusader = sync + KRename + hashes.
- `fm-architecture.md` (935 lines) — the design for `bloom` FM on real Blood APIs: byte `Name`,
  `FileEntry`/`DirListing` with `order: Vec<u32>` + generation, `VPath` (local/archive/remote),
  UI thread does no I/O, chunked `readdir` + `statx` on the visible page, three-level cancel,
  plan→conflicts→execute→verify→commit with `renameat2`/`copy_file_range_all`/journal rollback,
  freedesktop Trash 1.0 (`$XDG_STATE_HOME/bloom` JSONL journal = undo/redo), archives as VFS
  (zip/tar/tar.zst), preview (magic + LRU + disk cache), search (memchr/glob/regex chunks),
  rename templates, duplicate funnel (size → partial xxh64 → full xxh64 → byte compare),
  vi modes + themes, FakeFs/FakeClock/golden PNG tests, P0/P1/P2 + 15 risks.

<a name="s08"></a>
![08 / BLOOM — Real filesystem slice (v0.5.0)](docs/sec-08.svg)

`fm.blood` — first vertical slice of the File Manager on real data:

- `list_dir(path) -> Vec<Entry>` via `std.sys.Fs.list` + `lstat` per entry (`name`, `is_dir`, `is_link`,
  `hidden`, `size`), `sort_entries` (dirs first, then name), `fmt_size` ("dir" / "512 B" / "5 KB" / "1.2 MB"),
  `contains_ci` (ASCII case-insensitive filter), `base_name`.
- `build_fm(fbytes, path, selected, offset, filter) -> Scene` — 900×560 frame: title with the directory
  basename, `find:` field showing the filter, `N of M items`, panel with the real listing (clipped,
  scrollable, selected row), scrollbar, status lines.
- `fm.png` in this repo is that frame rendered from the bloom repository itself (19 entries).

Bug found by this slice: `pop_clip` restored the four clip floats in reverse order, so after the first
`text_input` the scene clip became `(0,0,height,width)` and every later panel was cut at x = 560 —
that is why the earlier widget frame looked like the panel ended two thirds across. Fixed and covered
by a regression test (`pop_clip restores the previous scissor`).

`blood test` — 16 tests (adds pop_clip regression, fmt_size/contains_ci/sort_entries, base_name).

**Boundaries:** read-only listing (no navigation, no copy/move/delete, no preview pane yet), one
directory per frame, no keyboard loop — a window event loop over `pkg/ui` is the next slice.

<a name="s09"></a>
![09 / BLOOM — Interactive state machine (v0.6.0)](docs/sec-09.svg)

`fm_state.blood` — the FM logic the window host will drive, fully headless-testable:

- `FmState { dir, all, shown, sel, offset, filter, filtering, show_hidden, sort_size, status }`
- `fm_open(path)`, `fm_refresh(st)`, `fm_selected(st)`, `parent_of(path)`
- `fm_key(st, k) -> bool` — keys as i64 codes (`K_UP/K_DOWN/K_LEFT/K_RIGHT` = 1000..1003, Enter 13,
  Backspace 127, Esc 27, else ASCII):
  `↑/↓` move · `Enter`/`→` open dir (or show file info) · `Backspace`/`←` parent ·
  `/` start filter (type to narrow, Enter keeps, Esc clears) · `h` hidden · `s` sort by size ·
  `r` refresh · `g`/`G` top/bottom.
- `fm_frame(st, fbytes) -> Scene` — 900×560 frame from the state (title, filter field, counter,
  clipped list with selection, scrollbar, two status lines).
- `fm_session(dir, fbytes)` — scripted smoke session: `↓↓`, `/bl`, `Esc /docs Enter Enter` →
  writes `fm-nav.png`, `fm-filter.png`, `fm-open.png`.

Scripted session verified on the real repository: `9 of 20 items` after `/bl` (only `*.blood`), and
`opened docs` → listing `research/ demo.png fm.png widgets.png`.

`blood test` — 17 tests (adds the whole key/navigation/filter/sort/open/parent flow against the repo).

**Boundaries:** no file operations yet (copy/move/delete/trash/undo), no preview pane, no clipboard,
no window — keys arrive from a host loop that is the next slice (`pkg/ui` `ui.app.run` + `v.canvas`
pumping bloom frames, or a terminal host).

<a name="s10"></a>
![10 / BLOOM — Terminal host: bfm (v0.7.0)](docs/sec-10.svg)

`bfm.blood` — a real interactive host for the FM state machine (raw TTY, ANSI frames):

```sh
./target/bloom fm /some/dir     # or: bfm /some/dir
```

- raw mode via `std.sys.Tty.raw_mode` + `winsize`, keys from fd 0 through `std.os.Libc.read`;
- ANSI arrows → `K_UP/K_DOWN/K_LEFT/K_RIGHT`, Esc handled with a one-key push-back (`pending`) so
  `Esc` clears the filter and the following key is not swallowed;
- full-screen redraw per key: header (`bloom fm  <dir>  [shown/total]  find:<filter>`), reverse-video
  selected row, right-aligned sizes, two footer lines (selection/sort/hidden + status/hints);
- `q` or Ctrl-C quits and restores the terminal.

`scripts/smoke_fm.sh` drives it through a pty (`↓`, `/bl`, `Esc`, `q`) and asserts the header shows
`find:bl`, rows contain `*.blood`, the status line and the hint are present → `SMOKE_FM OK`.
`blood test` — 18 tests (adds `tui_clip`/`tui_pad`).

**Boundaries:** this host is text-mode (the raster `fm_frame` is still used for PNG proof / the future
graphical window); no file operations yet, no preview pane, single selection, no mouse.

<a name="s11"></a>
![11 / BLOOM — File operations: trash, undo, mkdir, rename (v0.8.0)](docs/sec-11.svg)

`fm_ops.blood` — real operations driven from `bfm`:

| key | action |
|---|---|
| `d` | move the selected entry to the **freedesktop Trash 1.0** (`~/.local/share/Trash/files/<name>` + `info/<name>.trashinfo` with `Path=` and `DeletionDate=`), collision-safe names (`name.2`, `name.3` …) |
| `u` | undo the last trash: file returns to its original path, `.trashinfo` is removed, journal line dropped |
| `n` | prompt → create a directory in the current one |
| `R` | prompt → rename the selected entry |

Details: `trash_put` uses `rename` with a `copy_file` + `remove_tree` fallback for cross-device moves;
the journal is `~/.local/share/bloom/journal.tsv` (`trash<TAB>from<TAB>to<TAB>info`) and doubles as the
undo/redo source; `iso_date` formats UTC `DeletionDate` via the civil-from-days algorithm; prompts use a
separate `prompt_kind`/`prompt` state (Enter applies, Esc cancels) so filter typing is untouched.

Verified by `scripts/smoke_ops.sh` (pty session: `n box ⏎`, `↓↓ d`, `u`, `q`) → `SMOKE_OPS OK`:
`box/` created, `beta.txt` trashed and restored, status lines `created box/`, `trashed …`, `restored …`.
`blood test` — 19 tests (adds `iso_date` (1970 + 2023-11-14T22:13:20), `field`, `journal_lines`).

**Boundaries:** undo covers trash only (copy/move/rename undo is next); `copy_into` exists but has no key
binding (needs a second pane to pick a destination); no progress bars for large trees yet.

<a name="s12"></a>
![12 / BLOOM — Copy / move with destination prompt (v0.9.0)](docs/sec-12.svg)

`c` prompts `copy to dir`, `m` prompts `move to dir`; the typed destination goes through
`expand_path(text, current_dir, HOME)` (`~`, `~/x`, absolute, relative). `copy_into` picks a
collision-free name (`alpha.txt`, `alpha.txt.2`), `move_into` renames and falls back to copy+remove
across devices. Verified together with mkdir/rename/trash/undo by `scripts/smoke_ops.sh`
→ `SMOKE_OPS OK`; `blood test` — 20 tests (adds `expand_path`).

Bug caught by that smoke: the prompt buffer doubled as the label, so `c` typed `"copy to dir: sub"` into
the path and every copy/move failed — labels now live in `status`, the buffer stays empty.

**Boundaries:** single selection, no overwrite dialog (a clash silently becomes `name.2`), no progress
for large trees, no directory copy (files only).

<a name="s13"></a>
![13 / BLOOM — Package split: bloom (lib) + bloom.apps (v0.11.0)](docs/sec-13.svg)

The repo is now a Blood **workspace** (`workspace.blood`): the root package `bloom` is a pure library
(core rasterizer, `text.blood`, `widgets.blood`, `textfont/`) that other packages can depend on via
`Dep { name: "bloom", source: .Git { url: ".../bloom.git", tag: "v0.11.0" }, allow_ffi: true }`, and
`apps/` is the separate package `bloom.apps` with the demo, the FM state machine, the `bfm` terminal host
and the tests (20 of them). A fetched package may only declare its own namespace and may not wire
`std.sys.Host` in its own `main`, which is exactly why the programs had to move out.

```sh
blood check                                   # workspace: lib + apps
blood build bloom.apps.main -o target/bloom   # demo + FM + bfm
blood test                                    # 20 tests
sh scripts/smoke_fm.sh . && sh scripts/smoke_ops.sh
```

<a name="s14"></a>
![14 / BLOOM — Preview, multi-select, conflicts (v0.12.0)](docs/sec-14.svg)

**v0.12.0 — FM safety slice**: preview, multi-select and safe operations (TFW tree `fm-0.12`, three
children in worktrees: `preview-module`, `selection-model`, `ops-safety`).

- **Preview** (`apps/fm_preview.blood`): `preview_kind` (text/binary/dir/missing) and
  `preview_lines(path, max_lines)` — text with byte/line limits and control-char sanitisation, hex
  dump for binary, directory summary for dirs, message for missing; never panics on non-UTF-8
  names; unit tests in `apps/tests_preview.blood`.
- **Multi-select & visual mode** (`apps/fm_state.blood`): `Space` marks (and moves down), `*` marks
  all, `U`/Esc clears, `V` visual range, `fm_marked(st)` / `fm_targets(st)` (marked or current);
  marks are dropped for entries that disappear after refresh/filter; the frame shows `marked:N`;
  tests in `apps/tests_multi.blood`.
- **Safe operations** (`apps/fm_ops.blood`): conflict policy `Collide { Ask, Skip, Overwrite,
  Rename }`, recursive directory copy/move (depth limit 24, 10 000 entries, symlinks are refused
  not followed), batch ops over targets, undo journal and rollback for rename/copy/move (backups
  under `~/.local/share/bloom/undo/`, `undo_last` unchanged for trash); tests in
  `apps/tests_ops2.blood`.
- **UI** (`apps/bfm.blood`, `apps/fm.blood`): preview panel toggled by `P`, marked rows and
  `marked:N` counter, batch `d`/`c`/`m` over targets, conflict dialog `o` overwrite · `s` skip ·
  `r` rename · `a` apply-to-all · Esc cancel; raster frame adds the preview strip and markers;
  `fm.png` / `fm-*.png` regenerated.
- **Verified**: `blood check`, `blood test` — **51 passed / 0 failed** (was 20; new files
  `tests_multi`, `tests_preview`, `tests_ops2` + integration block in `tests.blood`),
  `blood build bloom.apps.main -o target/bloom`, `SMOKE_FM OK`, `SMOKE_OPS OK` (copy conflict
  dialog s/o/r; the smoke pins the pty to 120×30 so it does not depend on the caller's terminal
  width).

**Boundaries:** `R` renames one target at a time (batch rename reports `rename: one item at a
time`); `u` undoes the last batch item (LIFO journal), not the whole batch; symlink copy/move is
not supported; overwrite backups live in `~/.local/share/bloom/undo/` until a successful undo; no
progress bar for very large trees yet.

<!-- rig:footer -->
<p align="center"><img src="docs/footer.svg" alt="bloom — RIG-LINK" width="100%"></p>
<!-- /rig:footer -->
