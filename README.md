# Cozy Diorama

A tiny, relaxing pixel-art diorama maker with an anime geek-girl look. No goals, no timers: decorate your floating island.

Made with Godot 4.7. All the art and the sound are generated in code.

## Play

Open Godot, choose **Import**, pick `project.godot` in this folder, then press **F5**.

## Android tablet

Tap to place, drag to paint, pinch to zoom. Use the Eraser and Turn buttons in place of right-click and Q / E.

To rebuild the APK (needs Godot's Android export templates, Java 17 and the Android SDK):

```bash
flatpak run org.godotengine.Godot --headless --path . --export-debug Android build/cozy-diorama.apk
```

## Controls

| Action | Mouse / key |
| --- | --- |
| Place the selected item | Left click (drag to paint paths, ponds and fences) |
| Remove something | Right click, or the Eraser (X) |
| Rotate the item | R |
| Turn the view | Q / E, or right-drag |
| Zoom | Scroll wheel |
| Day, sunset, night | T |
| Undo | Z |
| Save a photo to your Pictures folder | P |

Your island saves automatically.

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

## Files

- `scripts/items.gd`: what each decoration looks like
- `scripts/main.gd`: the island, placing, saving, camera, time of day
- `scripts/hud.gd`: buttons and menus
- `scripts/sparkles.gd`: stars and hearts in the sky
- `shaders/pixelate.gdshader`: the pixel-art look (change `block` and `ink`)
- `tools/make_font.py`: draws the pixel font in `fonts/`
