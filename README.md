# Cozy Diorama

A tiny, relaxing pixel-art diorama maker with an anime geek-girl look. No goals, no timers: decorate your floating island.

Made with Godot 4.7. All the art and the sound are generated in code.

![The starter island by day](docs/screenshots/day.png)

| At night, with glowing drawings and the music playhead | Drawing your own item |
| --- | --- |
| ![The island at night with three glowing ghosts floating over it](docs/screenshots/night.png) | ![The drawing panel with a ghost being drawn](docs/screenshots/draw.png) |

## Play

Open Godot, choose **Import**, pick `project.godot` in this folder, then press **F5**.

## Android tablet

Tap to place, drag to paint, pinch to zoom towards your fingers, and slide two fingers to move the view once zoomed in. Swipe the sky or twist two fingers to turn. Use the Remove and Turn buttons in place of right-click and Q / E.

To rebuild the APK, use the Godot 4.7.2 editor, not a newer one: the editor and the export templates have to be the same version. It also needs the 4.7.2 Android export templates, Java 17, the Android SDK, and a release keystore set in the Android export preset.

```bash
~/Godot/4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --export-release Android build/cozy-diorama.apk
```

If the templates and editor settings were installed by the Godot Flatpak, point the editor at them first:

```bash
F=~/.var/app/org.godotengine.Godot
XDG_DATA_HOME=$F/data XDG_CONFIG_HOME=$F/config XDG_CACHE_HOME=$F/cache \
  ~/Godot/4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --export-release Android build/cozy-diorama.apk
```

## Web

To build for the browser, with the same Godot 4.7.2 editor and its Web export templates:

```bash
mkdir -p build/web
~/Godot/4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --export-release Web build/web/index.html
python3 -m http.server --directory build/web
```

Then open http://localhost:8000. It has to be served like this: opening `index.html` as a file won't work. Photos arrive as downloads.

## Controls

| Action | Mouse | Keyboard |
| --- | --- | --- |
| Move the cursor | Point | Arrows |
| Place (drag or hold to paint) | Left click | Space or Enter |
| Remove | Right click | Delete |
| Previous / next item | Shelf | , and . |
| Zoom (towards the pointer) | Scroll wheel | + and - |
| Move the view, once zoomed in | Middle-drag | |
| Turn the view | Right-drag | Q / E |
| Reset the view | | 0 |
| Rotate the item | | R |
| Remove | | X |
| Undo | | Z |
| Time of day | | T |
| Draw / My art | | D / M |
| Photo | | P |
| Show this list | | H |

While drawing: arrows move, Space paints, Delete rubs out, , and . change colour, B changes the brush size, Z undoes, Enter saves, Esc closes.

Fences join up with the fences next to them, so corners and crossings need no turning.

Your island saves automatically.

## Draw your own

Press **Draw**, paint on the 32 x 32 grid and press **Save**. **Fine**, **Medium** and **Wide** set the size of both the paints and the rubber, and **Checks** shows the pixel grid. Your drawing appears under **My art**. Select it and press **Draw** again to edit or delete it.

Before saving, tick what it does: **Hops**, **Floats**, **Glows** (at sunset and night) or **Wanders** (to a free tile next door and back). Tick as many as you like. A wandering drawing is always saved on the tile you put it on.

## The island plays a tune

Press **Music**. A playhead sweeps the island one column at a time, and everything it passes sounds: its row sets the note, and its kind sets the instrument. Trees and bushes are a soft bass, flowers, mushrooms and boba chime, animals and rocks drum, and lamps, screens and the cottage hold a pad at night. Fences, benches, paths and ponds are quiet. Move things around and the tune changes. It plays slower and softer at night.

Pick an instrument for each drawing in the drawing panel. **Sound** turns the music off too.

To retune it, change `SCALE`, `STEP` or `INSTRUMENTS` at the top of `scripts/music.gd`, or an item's `"sound"` in `LIST`.

## Add your own decoration

In `scripts/items.gd`:

1. Add a line to `LIST`, for example `{"id": "snowman", "name": "Snowman", "layer": "object"},`
2. Add a matching branch in `build()`:

```gdscript
"snowman":
	ball(n, 0.25, Vector3(0, 0.22, 0), WHITE)
	ball(n, 0.17, Vector3(0, 0.55, 0), WHITE)
	_eyes(n, 0.58, 0.16, 0.06)
```

It shows up on the shelf with its own picture. The shelf fits 10 items per row.

The line in `LIST` can also say how the item behaves. Leave a key out to get the usual:

- `"hops": true` makes it breathe and hop now and then, like the animals.
- `"paints": true` lets a drag lay a trail of it, like the fence. Paths and ponds always do.
- `"thumb_y"` and `"thumb_size"` frame its shelf picture. A tall item such as a tree uses `"thumb_y": 0.62, "thumb_size": 1.55`.

For example, a hopping snowman: `{"id": "snowman", "name": "Snowman", "layer": "object", "hops": true},`

## Test

```bash
~/Godot/4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path . -s tests/diorama_test.gd
```

It prints `FAILURES: 0` and exits with 0 when everything passes. It uses its own files in `user://test/`, never your island. GitHub runs it with the same Godot 4.7.2 on every pull request (`.github/workflows/test.yml`).

## Files

- `scripts/items.gd`: what each decoration looks like
- `scripts/main.gd`: the island, placing, saving, camera, time of day
- `scripts/hud.gd`: buttons and menus
- `scripts/credits.gd`: the credits and licence notices
- `scripts/sparkles.gd`: stars and hearts in the sky
- `scripts/music.gd`: the island's tune and its instruments
- `shaders/pixelate.gdshader`: the pixel-art look (change `outline`, `edge_at` and `ink`)
- `shaders/outline.gdshader`: the outlines round shapes (change `strength` and `step_at`)
- `tools/make_palette.py`: the 32 colours everything is drawn in. Change `COLOURS` and run it again
- `tools/make_font.py`: draws the pixel font in `fonts/`

## Licence

MIT, see `LICENSE`. Godot's notice is in `CREDITS.md`, and in the game under **Keys**, **Credits**.
