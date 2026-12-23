extends Node3D
## Cozy Diorama: pick a decoration, click the island, make something cute.

const Items = preload("res://scripts/items.gd")
const Hud = preload("res://scripts/hud.gd")
const Sparkles = preload("res://scripts/sparkles.gd")
const Music = preload("res://scripts/music.gd")
const Pixelate = preload("res://shaders/pixelate.gdshader")
const Outline = preload("res://shaders/outline.gdshader")
const Palette = preload("res://shaders/palette.png")
const PaletteLut = preload("res://shaders/palette_lut.png")

const GRID := 9
const HALF := 4

# Energies are low because the Compatibility renderer adds the sun on top of the other
# lights brighter than Forward+ would. "ambient" reaches everything and stands for light
# off the ground, "above" is the sky lighting the tops of things, and "rim" catches the
# far edges, always from behind as you look.
const TIMES := [
	{"name": "Day", "top": Color("c9b3ff"), "bottom": Color("ffd1ea"), "glow": 0.3, "night": false,
		"sun": Color("fff0f4"), "sun_energy": 0.13, "sun_height": 52.0,
		"ambient": Color("ffdcf2"), "ambient_energy": 0.27, "above": Color("e4dcff"), "above_energy": 0.14,
		"rim": Color("ffffff"), "rim_energy": 0.1},
	{"name": "Sunset", "top": Color("7d5fc4"), "bottom": Color("ff9ec4"), "glow": 0.9, "night": false,
		"sun": Color("ffb088"), "sun_energy": 0.2, "sun_height": 32.0,
		"ambient": Color("e8bcec"), "ambient_energy": 0.24, "above": Color("b8a8ff"), "above_energy": 0.12,
		"rim": Color("ffa050"), "rim_energy": 0.3},
	{"name": "Night", "top": Color("140f38"), "bottom": Color("5a2f7e"), "glow": 2.0, "night": true,
		"sun": Color("b8b4ff"), "sun_energy": 0.04, "sun_height": 58.0,
		"ambient": Color("a890e0"), "ambient_energy": 0.2, "above": Color("8c90e8"), "above_energy": 0.09,
		"rim": Color("80b0ff"), "rim_energy": 0.16},
]

const NEXT_DOOR: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

# The view is about this many art pixels high, whatever the screen. They stay the same
# size when zooming, so a close-up shows more detail rather than bigger squares.
const ART_HEIGHT := 530.0

const MAX_DRAWINGS := 20
# Zoom is the orthographic camera size: smaller is closer.
const ZOOM_MIN := 3.0
const ZOOM_MAX := 18.0
const ZOOM_DEFAULT := 13.5
const ZOOM_STEP := 1.12  # each wheel notch or key press, so steps feel the same close in and far out
const V_OFFSET := -1.3  # at the default zoom; leaves room for the toolbar
const REMOVE_HINT := "Tap things to remove them. Press Remove again to stop"
const SAVE_VERSION := 1
var save_path := "user://diorama.json"
var drawings_path := "user://drawings.json"
var _damaged_drawings := ""  # a copy of a drawings file that couldn't be read

# layer name -> { Vector2i cell -> {"id": String, "rot": int} }
var placed := {"ground": {}, "object": {}}
var nodes := {"ground": {}, "object": {}}
var history: Array = []  # each entry is a list of changes that undo together
var stroking := false  # a drag is going on, so its changes undo as one step
var stroke: Array = []  # the history entry the current drag is filling
var sound_on := true
var music_on := false
var music: Node3D
var wanderers := {}  # home tile -> where a wandering thing is now, and its stroll

var selected := "tree"
var erasing := false
var rot := 0
var time_index := 0

var hud: CanvasLayer
var camera: Camera3D
var pivot: Node3D
var sun: DirectionalLight3D
var above: DirectionalLight3D
var rim: DirectionalLight3D
var environment: Environment
var sky: Gradient
var world: Node3D
var cursor: MeshInstance3D
var ghost: Node3D
var fireflies: Node3D
var pop: AudioStreamPlayer

var yaw := PI / 4.0
var zoom := ZOOM_DEFAULT
var focus := Vector3.ZERO  # where the view is centred on the ground, once zoomed in
var middle_down := false
var hover := Vector2i.ZERO
var hovering := false
var painting := false
var right_down := false
var right_drag := 0.0
var clock := 0.0
var touch := false  # true once a finger has been used
var fingers := {}  # finger index -> screen position
var tap_cell := Vector2i(-1, -1)  # a tap waiting for the finger to lift
var drag_cell := Vector2i(-1, -1)  # the last cell a drag used, so it acts once per cell
var swiping := false  # a finger dragging the sky to turn the view
var use_keys := false  # the arrow keys are steering the cursor
var key_cell := Vector2i(HALF, HALF)


func _ready() -> void:
	_build_sky()
	_build_camera()
	_build_island()
	_build_extras()
	_build_pixel_filter()
	load_drawings()  # before the island, which may use them
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	if not _damaged_drawings.is_empty():
		hud.toast("Couldn't read your drawings. A copy is kept as " + _damaged_drawings)
	if not load_game():
		_build_starter_scene()
	set_time(time_index)
	select(selected)


# ---------------------------------------------------------------- scenery

func _build_sky() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	sky = Gradient.new()
	var texture := GradientTexture2D.new()
	texture.gradient = sky
	texture.fill_to = Vector2(0, 1)
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	var sparkles := Sparkles.new()
	sparkles.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(sparkles)

	environment = Environment.new()
	environment.background_mode = Environment.BG_CANVAS
	environment.background_canvas_max_layer = -1
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# No glow: with a 2D sky behind it, the Compatibility renderer turns the island black.
	var world_env := WorldEnvironment.new()
	world_env.environment = environment
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees.y = 20.0
	sun.shadow_enabled = true
	# One shadow map, reaching just past the island (the camera is 24 away), so it is sharp.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.0
	sun.shadow_blur = 1.5
	add_child(sun)

	above = DirectionalLight3D.new()
	above.rotation_degrees.x = -90.0
	add_child(above)


## Drawn over the 3D view but under the menus.
func _build_pixel_filter() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var screen := ColorRect.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = Pixelate
	material.set_shader_parameter("palette", Palette)
	material.set_shader_parameter("palette_lut", PaletteLut)
	screen.material = material
	layer.add_child(screen)

	var outlines := MeshInstance3D.new()
	outlines.mesh = QuadMesh.new()
	outlines.extra_cull_margin = 1000.0  # it always fills the view, wherever it is
	var outline_material := ShaderMaterial.new()
	outline_material.shader = Outline
	outline_material.render_priority = -100  # under the see-through preview and playhead
	outlines.material_override = outline_material
	camera.add_child(outlines)
	outlines.position.z = -1.0

	# Keep the art pixels the same apparent size on a laptop and a tablet.
	var resize := func() -> void:
		for m: ShaderMaterial in [material, outline_material]:
			m.set_shader_parameter("block", maxf(1.0, roundf(get_window().size.y / ART_HEIGHT)))
	get_window().size_changed.connect(resize)
	resize.call()


func _build_camera() -> void:
	pivot = Node3D.new()
	add_child(pivot)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = zoom
	# Close round the island. The usual far limit of 4000 leaves the sun's shadow map too
	# coarse to show any shadows.
	camera.near = 8.0
	camera.far = 44.0
	# Looking down at roughly 35 degrees; the small y offset leaves room for the toolbar.
	camera.position = Vector3(0, 14, 20)
	camera.rotation = Vector3(-atan2(14.0, 20.0), 0, 0)
	camera.v_offset = V_OFFSET
	pivot.add_child(camera)
	rim = DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-12, 180, 0)  # low, so it hardly touches the ground
	pivot.add_child(rim)
	pivot.rotation.y = yaw


func _build_island() -> void:
	var island := Node3D.new()
	add_child(island)
	Items.box(island, Vector3(GRID + 0.4, 0.4, GRID + 0.4), Vector3(0, -0.2, 0), Color("d9b3f0"))
	Items.box(island, Vector3(GRID + 0.2, 0.55, GRID + 0.2), Vector3(0, -0.67, 0), Color("9b72c9"))
	Items.box(island, Vector3(GRID - 0.6, 0.45, GRID - 0.6), Vector3(0, -1.15, 0), Color("7d57ad"))
	Items.box(island, Vector3(GRID - 2.6, 0.4, GRID - 2.6), Vector3(0, -1.55, 0), Color("614091"))
	var tile_mesh := PlaneMesh.new()
	tile_mesh.size = Vector2.ONE
	for x in GRID:
		for z in GRID:
			# A tile for every cell, because only 8 lamps can light any one object.
			var shade := Color("e6c5f6") if (x + z) % 2 == 0 else Color("d9b3f0")
			var tile := Items.box(island, Vector3.ONE, Vector3(x - HALF, 0.005, z - HALF), shade)
			tile.mesh = tile_mesh
	world = Node3D.new()
	add_child(world)


func _build_extras() -> void:
	cursor = Items.box(self, Vector3(0.98, 0.02, 0.98), Vector3.ZERO, Color.WHITE)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = -1  # under the preview of the item, not over it
	cursor.material_override = m
	cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cursor.visible = false

	fireflies = Node3D.new()
	add_child(fireflies)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("fff6a8")
	for i in 22:
		var fly := Items.ball(fireflies, 0.035, Vector3.ZERO, Color.WHITE)
		fly.material_override = glow
		fly.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fly.set_meta("home", Vector3(randf_range(-5, 5), randf_range(0.5, 2.2), randf_range(-5, 5)))

	music = Music.new()
	music.game = self
	add_child(music)

	pop = AudioStreamPlayer.new()
	pop.stream = _make_pop()
	pop.volume_db = -10.0
	add_child(pop)


## A tiny rising "bloop", generated in code so no sound file is needed.
func _make_pop() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.11)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var t := float(i) / count
		phase += TAU * lerpf(320.0, 760.0, t) / rate
		data.encode_s16(i * 2, int(sin(phase) * sin(PI * t) * 12000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav


func _play_pop(pitch: float) -> void:
	pop.pitch_scale = pitch * randf_range(0.92, 1.08)
	pop.play()


# ---------------------------------------------------------------- building

func cell_position(cell: Vector2i) -> Vector3:
	return Vector3(cell.x - HALF, 0, cell.y - HALF)


func in_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < GRID and cell.y >= 0 and cell.y < GRID


## Sets (or, with an empty entry, clears) one cell and updates what is on screen.
func _set_cell(layer: String, cell: Vector2i, entry: Dictionary, animate := true) -> void:
	var fence_changed: bool = "fence" in [entry.get("id"), placed[layer].get(cell, {}).get("id")]
	if layer == "object":
		wanderers.erase(cell)
	if nodes[layer].has(cell):
		var old: Node3D = nodes[layer][cell]
		old.queue_free()
		nodes[layer].erase(cell)
	placed[layer].erase(cell)
	if not entry.is_empty():
		placed[layer][cell] = entry
		var node := Items.build(entry.id)
		node.position = cell_position(cell)
		node.rotation.y = int(entry.rot) * PI / 2.0
		world.add_child(node)
		nodes[layer][cell] = node
		if animate:
			node.scale = Vector3.ONE * 0.05
			node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.45) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_apply_night_lights()
	if fence_changed:
		_join_fence(cell)
		for step in NEXT_DOOR:
			_join_fence(cell + step)
	_lift_objects(cell)


## Reshapes the fence on a cell to meet the fences next door. The shape always comes
## from the neighbours, so it isn't saved. A fence on its own keeps its rotation.
func _join_fence(cell: Vector2i) -> void:
	if placed.object.get(cell, {}).get("id") != "fence":
		return
	var arms := fence_arms(cell)
	var node: Node3D = nodes.object[cell]
	node.rotation.y = 0.0
	if arms.is_empty():
		node.rotation.y = int(placed.object[cell].rot) * PI / 2.0
		arms = [Vector2i.LEFT, Vector2i.RIGHT]
	for part in node.get_children():
		part.free()  # keep the node itself, so a pop-in that is still playing carries on
	Items.build_fence(node, arms)


## Which sides of a cell have a fence next door.
func fence_arms(cell: Vector2i) -> Array[Vector2i]:
	return NEXT_DOOR.filter(func(step: Vector2i) -> bool:
		return placed.object.get(cell + step, {}).get("id") == "fence")


## Hopping, floating and wandering. Only the node moves: what is saved, and what
## undo knows about, is always the tile it was placed on.
func _move_lively(home: Vector2i, id: String) -> void:
	var node: Node3D = nodes.object[home]
	var at := home
	if Items.does(id, "wanders"):
		var walk: Dictionary = wanderers.get(home, {"at": home, "from": cell_position(home), "start": 0.0, "next": clock + randf_range(2.0, 5.0)})
		wanderers[home] = walk
		if walk.at != home and placed.object.has(walk.at):
			_walk_to(walk, home, node)  # something was put down where it stood
		elif clock >= walk.next:
			var choices := wander_choices(home)
			_walk_to(walk, home if walk.at != home or choices.is_empty() else choices.pick_random(), node)
		at = walk.at
		var t := smoothstep(0.0, 1.0, (clock - walk.start) / 0.8)
		var to := cell_position(at)
		node.position.x = lerpf(walk.from.x, to.x, t)
		node.position.z = lerpf(walk.from.z, to.z, t)
	var y := 0.035 if placed.ground.has(at) else 0.0
	if Items.does(id, "hops"):
		y += maxf(0.0, sin(clock * 2.2 + home.x * 1.7 + home.y * 2.9) - 0.85) * 0.9
	if Items.does(id, "floats"):
		y += 0.3 + sin(clock * 1.6 + home.x + home.y * 2.0) * 0.08
	node.position.y = y


func _walk_to(walk: Dictionary, cell: Vector2i, node: Node3D) -> void:
	walk.from = node.position
	walk.at = cell
	walk.start = clock
	walk.next = clock + randf_range(3.0, 7.0)


## The tiles next door a wanderer could step onto: on the island, with no object on
## them, and with no other wanderer standing there.
func wander_choices(home: Vector2i) -> Array[Vector2i]:
	var taken: Array = wanderers.values().map(func(w: Dictionary) -> Vector2i: return w.at)
	var free: Array[Vector2i] = []
	for step in NEXT_DOOR:
		var cell := home + step
		if in_grid(cell) and not placed.object.has(cell) and not cell in taken:
			free.append(cell)
	return free


## Objects stand on top of path and pond tiles instead of sinking into them.
func _lift_objects(cell: Vector2i) -> void:
	if nodes.object.has(cell):
		var node: Node3D = nodes.object[cell]
		node.position.y = 0.035 if placed.ground.has(cell) else 0.0


func place(cell: Vector2i) -> void:
	if not in_grid(cell):
		return
	var layer: String = Items.info(selected).layer
	var entry := {"id": selected, "rot": rot}
	var before: Dictionary = placed[layer].get(cell, {})
	if before == entry:
		return
	_remember([layer, cell, before])
	_set_cell(layer, cell, entry)
	_play_pop(1.0)
	save_game()


## Removes the object on a cell, or the ground tile if there is no object.
func erase(cell: Vector2i) -> void:
	for layer: String in ["object", "ground"]:
		if placed[layer].has(cell):
			_remember([layer, cell, placed[layer][cell]])
			_set_cell(layer, cell, {})
			_play_pop(0.6)
			save_game()
			return


## Adds a change to the undo history. Changes made during one drag share a step.
func _remember(change: Array) -> void:
	if stroking and not history.is_empty() and is_same(history.back(), stroke):
		stroke.append(change)
	else:
		stroke = [change]
		history.append(stroke)


func _start_stroke() -> void:
	stroking = true
	stroke = []


func undo() -> void:
	if history.is_empty():
		hud.toast("Nothing to undo")
		return
	var changes: Array = history.pop_back()
	for change: Array in changes:
		_set_cell(change[0], change[1], change[2])
	_play_pop(0.75)
	save_game()


func clear_all() -> void:
	var changes: Array = []
	for layer: String in placed:
		for cell: Vector2i in placed[layer].keys():
			changes.append([layer, cell, placed[layer][cell]])
			_set_cell(layer, cell, {})
	if changes.is_empty():
		return
	history.append(changes)
	_play_pop(0.5)
	save_game()
	hud.toast("Fresh island! Press Undo to bring it back")


func _build_starter_scene() -> void:
	var starter := [
		["house", 2, 2, 0], ["blossom", 0, 1, 0], ["tree", 4, 0, 0], ["pine", 0, 4, 0],
		["pine", 1, 0, 0], ["path", 2, 3, 0], ["path", 2, 4, 0], ["path", 3, 4, 0],
		["path", 4, 4, 0], ["path", 4, 5, 0], ["path", 4, 6, 0], ["path", 4, 7, 0],
		["path", 4, 8, 0], ["water", 6, 2, 0], ["water", 7, 2, 0], ["water", 6, 3, 0],
		["water", 7, 3, 0], ["water", 7, 4, 0], ["duck", 7, 3, 3], ["rock", 8, 2, 0],
		["cat", 3, 3, 0], ["bunny", 6, 6, 3], ["flowers", 7, 6, 0], ["flowers", 1, 3, 1],
		["mushroom", 1, 6, 0], ["bush", 3, 1, 0], ["bench", 3, 6, 1], ["lamp", 5, 5, 0],
		["fence", 1, 8, 0], ["fence", 2, 8, 0], ["fence", 6, 8, 0], ["fence", 7, 8, 0],
		["blossom", 8, 7, 0], ["tree", 0, 7, 0], ["girl", 2, 5, 0], ["computer", 1, 5, 0],
		["arcade", 6, 0, 0], ["boba", 5, 6, 0],
	]
	for s: Array in starter:
		_set_cell(Items.info(s[0]).layer, Vector2i(s[1], s[2]), {"id": s[0], "rot": s[3]}, false)


# ---------------------------------------------------------------- saving

func save_game() -> void:
	var list: Array = []
	for layer: String in placed:
		for cell: Vector2i in placed[layer]:
			var entry: Dictionary = placed[layer][cell]
			list.append({"id": entry.id, "x": cell.x, "y": cell.y, "rot": entry.rot})
	var text := JSON.stringify({"v": SAVE_VERSION, "time": time_index, "sound": sound_on, "music": music_on, "items": list})
	if not _write_safely(save_path, text):
		hud.toast("Couldn't save your island")


## Writes a new file beside the old one, then swaps it in, so a write that is cut
## short never leaves a broken file behind.
func _write_safely(path: String, text: String) -> bool:
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(text)
	file.close()
	return written and DirAccess.rename_absolute(temporary, path) == OK


## Keeps a copy of a file that can't be read, before it gets written over.
func _keep_damaged(path: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var copy := "%s_damaged_%s.%s" % [path.get_basename(), stamp, path.get_extension()]
	DirAccess.copy_absolute(path, copy)
	return copy.get_file()


## A whole number from a save file, or the default if it isn't one.
func _number(value: Variant, default: int) -> int:
	return int(value) if value is float or value is int else default


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not data is Dictionary or not data.get("items") is Array:
		hud.toast("Couldn't read your island. A copy is kept as " + _keep_damaged(save_path))
		return false
	time_index = clampi(_number(data.get("time"), 0), 0, TIMES.size() - 1)
	set_sound(data.get("sound") != false)
	set_music(Items.ticked(data, "music"))
	for item: Variant in data["items"]:
		if not item is Dictionary:
			continue
		var info := Items.info(str(item.get("id", "")))
		var cell := Vector2i(_number(item.get("x"), -1), _number(item.get("y"), -1))
		if not info.is_empty() and in_grid(cell):
			_set_cell(info.layer, cell, {"id": info.id, "rot": posmod(_number(item.get("rot"), 0), 4)}, false)
	return true


# ---------------------------------------------------------------- your drawings

func load_drawings() -> void:
	Items.custom = []
	if not FileAccess.file_exists(drawings_path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(drawings_path))
	if not data is Array:
		_damaged_drawings = _keep_damaged(drawings_path)
		return
	for d: Variant in data:
		if d is Dictionary and str(d.get("id", "")).begins_with("custom_") and _good_pixels(d.get("pixels")):
			var drawing := {"id": d.id, "name": str(d.get("name", "Art")), "layer": "object", "pixels": _to_32(d.pixels)}
			for what: String in Items.BEHAVIOURS:
				if Items.ticked(d, what):
					drawing[what] = true
			if Items.SOUNDS.has(d.get("sound")):
				drawing.sound = d.sound
			Items.custom.append(drawing)


## 16 x 16 (from an earlier version) or 32 x 32 colours, each one blank or a hex colour.
func _good_pixels(pixels: Variant) -> bool:
	if not pixels is Array or not pixels.size() in [256, 1024]:
		return false
	return pixels.all(func(hex: Variant) -> bool: return hex is String and (hex == "" or Color.html_is_valid(hex)))


## Doubles a 16 x 16 drawing from an earlier version to 32 x 32.
func _to_32(pixels: Array) -> Array:
	if pixels.size() != 256:
		return pixels
	var big: Array = []
	for i in 1024:
		big.append(pixels[(i / 64) * 16 + (i % 32) / 2])
	return big


func _store_drawings() -> void:
	if not _write_safely(drawings_path, JSON.stringify(Items.custom)):
		hud.toast("Couldn't save your drawing")


func open_drawing() -> void:
	painting = false
	var current := Items.info(selected)
	if current.has("pixels") and not erasing:
		hud.draw_panel.open(selected, current.pixels, current)
	elif Items.custom.size() >= MAX_DRAWINGS:
		hud.toast("Your art shelf is full (20). Delete one to draw a new one")
	else:
		hud.draw_panel.open("", [], {})


## behaviours: which of Items.BEHAVIOURS are ticked, such as {"floats": true}, and
## the drawing's instrument, such as {"sound": "drum"}.
## The first free "Art N", for a new drawing.
func next_art_name() -> String:
	var number := 1
	while Items.custom.any(func(d: Dictionary) -> bool: return d.name == "Art %d" % number):
		number += 1
	return "Art %d" % number


## name: what the player typed, already trimmed. Empty keeps the old name,
## or picks "Art N" for a new drawing. Duplicate names are fine: drawings go by id.
func save_drawing(id: String, pixels: Array, behaviours := {}, name := "") -> void:
	if id.is_empty():
		if Items.custom.size() >= MAX_DRAWINGS:
			# Reopen the panel with the drawing still on it, rather than losing it.
			hud.draw_panel.refuse("Art shelf full (20). Delete one first")
			return
		id = "custom_%d_%d" % [int(Time.get_unix_time_from_system()), Items.custom.size() + 1]
		while Items.info(id).has("pixels"):
			id += "_"
		Items.custom.append({"id": id, "name": next_art_name(), "layer": "object", "pixels": pixels})
	var drawing := Items.info(id)  # the same dictionary that is in the list
	if not name.is_empty():
		drawing.name = name
	drawing.pixels = pixels
	for what: String in Items.BEHAVIOURS:
		if Items.ticked(behaviours, what):
			drawing[what] = true
		else:
			drawing.erase(what)  # only ticked ones are stored, so old drawings look the same
	if Items.SOUNDS.has(behaviours.get("sound")) and behaviours.sound != "chime":
		drawing.sound = behaviours.sound
	else:
		drawing.erase("sound")  # chime, like a drawing from before there was music
	for cell: Vector2i in placed.object.keys():
		if placed.object[cell].id == id:
			_set_cell("object", cell, placed.object[cell], false)
	_store_drawings()
	hud.show_drawings(true)
	select(id)
	_play_pop(1.3)


func delete_drawing(id: String) -> void:
	for cell: Vector2i in placed.object.keys():
		if placed.object[cell].id == id:
			_set_cell("object", cell, {})
	history.clear()  # old steps could point at the deleted drawing
	Items.custom = Items.custom.filter(func(d: Dictionary) -> bool: return d.id != id)
	_store_drawings()
	save_game()
	hud.show_drawings(true)
	select("tree")


func take_photo() -> void:
	hud.visible = false
	cursor.visible = false
	if ghost:
		ghost.visible = false
	var playhead_shown: bool = music.highlight.visible
	music.highlight.visible = false
	set_process(false)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	hud.visible = true
	music.highlight.visible = playhead_shown
	set_process(true)

	var file_name := "diorama_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
	if OS.has_feature("web"):
		# Files the game saves are hidden inside the browser, so hand this one over.
		JavaScriptBridge.download_buffer(image.save_png_to_buffer(), file_name, "image/png")
		_play_pop(1.5)
		hud.toast("Snap! Check your downloads")
		return

	var folder := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	var path := folder.path_join(file_name)
	if folder.is_empty() or image.save_png(path) != OK:
		path = ProjectSettings.globalize_path("user://" + file_name)
		if image.save_png(path) != OK:
			hud.toast("Couldn't save the photo")
			return
	_play_pop(1.5)
	hud.toast("Snap! Saved to " + path)


# ---------------------------------------------------------------- controls

func select(id: String) -> void:
	selected = id
	erasing = false
	_rebuild_ghost()
	hud.refresh()


func toggle_eraser() -> void:
	erasing = not erasing
	_rebuild_ghost()
	hud.refresh()
	if erasing:
		hud.toast(REMOVE_HINT)


func rotate_item() -> void:
	rot = (rot + 1) % 4
	_rebuild_ghost()


func turn_view(direction: int) -> void:
	yaw += direction * PI / 4.0


func set_time(index: int) -> void:
	time_index = index % TIMES.size()
	var t: Dictionary = TIMES[time_index]
	sky.set_color(0, t.top)
	sky.set_color(1, t.bottom)
	sun.light_color = t.sun
	sun.light_energy = t.sun_energy
	sun.rotation_degrees.x = -t.sun_height
	above.light_color = t.above
	above.light_energy = t.above_energy
	rim.light_color = t.rim
	rim.light_energy = t.rim_energy
	environment.ambient_light_color = t.ambient
	environment.ambient_light_energy = t.ambient_energy
	Items.set_glow(t.glow)
	fireflies.visible = t.night
	_apply_night_lights()
	hud.refresh()


func set_sound(on: bool) -> void:
	sound_on = on
	AudioServer.set_bus_mute(0, not on)
	hud.refresh()


func set_music(on: bool) -> void:
	music_on = on
	music.play(on)
	hud.refresh()


func toggle_music() -> void:
	set_music(not music_on)
	save_game()


func toggle_sound() -> void:
	set_sound(not sound_on)
	save_game()


func next_time() -> void:
	set_time(time_index + 1)
	save_game()


func _apply_night_lights() -> void:
	var night: bool = TIMES[time_index].night
	for light: Node3D in get_tree().get_nodes_in_group("night_light"):
		light.visible = night


func _rebuild_ghost() -> void:
	if ghost:
		ghost.queue_free()
		ghost = null
	if erasing:
		return
	ghost = Items.build(selected)
	ghost.rotation.y = rot * PI / 2.0
	ghost.visible = false
	add_child(ghost)
	for child in ghost.find_children("*", "", true, false):
		if child is MeshInstance3D:
			var m: StandardMaterial3D = child.material_override.duplicate()
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = 0.8
			child.material_override = m
		elif child is CPUParticles3D:
			child.visible = false
		elif child is Light3D:
			child.remove_from_group("night_light")
			child.visible = false


## Which grid cell is under this screen position?
func cell_at(screen: Vector2) -> Vector2i:
	var hit: Variant = ground_at(screen)
	if hit == null:
		return Vector2i(-1, -1)
	return Vector2i(roundi(hit.x) + HALF, roundi(hit.z) + HALF)


## The point on the ground under this screen position, or null.
func ground_at(screen: Vector2) -> Variant:
	return Plane(Vector3.UP, 0.0).intersects_ray(
		camera.project_ray_origin(screen), camera.project_ray_normal(screen))


## Zooms to new_zoom, keeping the ground under the screen point where it is.
## Without a point it zooms about the middle of the view.
func zoom_to(new_zoom: float, screen: Variant = null) -> void:
	new_zoom = clampf(new_zoom, ZOOM_MIN, ZOOM_MAX)
	if screen is Vector2 and camera.size > 0.0:
		# With the camera's offset scaled to its size, the picture grows and
		# shrinks about the point straight ahead of the camera.
		var ahead: Variant = Plane(Vector3.UP, 0.0).intersects_ray(
			camera.global_position, -camera.global_basis.z)
		var under: Variant = ground_at(screen)
		if ahead != null and under != null:
			focus = pivot.position + (under - ahead) * (1.0 - new_zoom / camera.size)
	zoom = new_zoom
	_keep_focus_on_island()


## Moves the view so the ground under from ends up under to.
func pan(from: Vector2, to: Vector2) -> void:
	var a: Variant = ground_at(from)
	var b: Variant = ground_at(to)
	if a != null and b != null:
		focus += a - b
		_keep_focus_on_island()


## At the default zoom or further out the island stays centred. Closer in,
## the view can move further, until it reaches the island's edge.
func _keep_focus_on_island() -> void:
	var reach := HALF * clampf((ZOOM_DEFAULT - zoom) / (ZOOM_DEFAULT - ZOOM_MIN), 0.0, 1.0)
	focus = Vector3(clampf(focus.x, -reach, reach), 0.0, clampf(focus.z, -reach, reach))


## Tracks fingers so two of them can pinch to zoom.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		music.heard = true  # a browser lets sound play once the player has touched the page
	if hud.covered():
		fingers.clear()
		return
	if event is InputEventScreenTouch:
		touch = true
		if event.pressed:
			fingers[event.index] = event.position
			if fingers.size() > 1:
				painting = false
				swiping = false
				tap_cell = Vector2i(-1, -1)
		else:
			fingers.erase(event.index)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		touch = false  # a real mouse is back, so show the preview again
	elif event is InputEventScreenDrag and fingers.has(event.index):
		var before := _finger_line()
		var mid_before := _finger_middle()
		fingers[event.index] = event.position
		var after := _finger_line()
		if before.length() > 1.0 and after.length() > 1.0:
			# Pinch towards the middle of the fingers, and slide two fingers to move.
			var mid_after := _finger_middle()
			zoom_to(zoom * before.length() / after.length(), mid_after)
			pan(mid_before, mid_after)
			yaw += before.angle_to(after)  # twist two fingers to turn


## Halfway between the two fingers.
func _finger_middle() -> Vector2:
	var points: Array = fingers.values()
	return ((points[0] as Vector2) + (points[-1] as Vector2)) / 2.0


## The line from one finger to the other, or zero without exactly two.
func _finger_line() -> Vector2:
	if fingers.size() != 2:
		return Vector2.ZERO
	var points: Array = fingers.values()
	return (points[1] as Vector2) - (points[0] as Vector2)


func _unhandled_input(event: InputEvent) -> void:
	if hud.covered():
		return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				painting = event.pressed
				if event.pressed:
					_start_stroke()
				drag_cell = Vector2i(-1, -1)
				if event.device == InputEvent.DEVICE_ID_EMULATION:
					# A finger places on lift, so a pinch never drops an item.
					if event.pressed:
						tap_cell = cell_at(event.position)
						swiping = not in_grid(tap_cell)
					else:
						swiping = false
						_use_tool(tap_cell)
						tap_cell = Vector2i(-1, -1)
				elif event.pressed:
					drag_cell = cell_at(event.position)
					_use_tool(drag_cell)
				if not event.pressed:
					stroking = false
			MOUSE_BUTTON_RIGHT:
				if event.pressed:
					right_down = true
					right_drag = 0.0
				else:
					# A click removes; a drag only turns the view.
					if right_down and right_drag < 6.0:
						erase(cell_at(event.position))
					right_down = false
			MOUSE_BUTTON_MIDDLE:
				middle_down = event.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					zoom_to(zoom / ZOOM_STEP, event.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					zoom_to(zoom * ZOOM_STEP, event.position)
	elif event is InputEventMouseMotion:
		use_keys = false
		if middle_down:
			pan(event.position - event.relative, event.position)  # middle-drag moves the view
		elif right_down:
			right_drag += event.relative.length()
			if right_drag >= 6.0:
				yaw -= event.relative.x * 0.008
		elif swiping:
			yaw -= event.relative.x * 0.008
		elif painting:
			# Drag to paint paths, ponds and fences, or to erase a trail.
			var cell := cell_at(event.position)
			if erasing or Items.paints(selected):
				if in_grid(tap_cell) and cell != tap_cell:
					_use_tool(tap_cell)
					drag_cell = tap_cell
					tap_cell = Vector2i(-1, -1)
				# Only act on entering a new cell, or the eraser would take the
				# object and then the path under it while the pointer wobbles.
				if not in_grid(tap_cell) and cell != drag_cell:
					_use_tool(cell)
					drag_cell = cell
	elif event is InputEventKey and event.pressed:
		_key(event)
	elif event is InputEventKey and event.keycode == KEY_SPACE:
		stroking = false  # Space let go: the trail it painted is one undo step


func _key(event: InputEventKey) -> void:
	# These keep working while held down.
	match event.keycode:
		KEY_LEFT: _move_cursor(Vector3.LEFT)
		KEY_RIGHT: _move_cursor(Vector3.RIGHT)
		KEY_UP: _move_cursor(Vector3.FORWARD)
		KEY_DOWN: _move_cursor(Vector3.BACK)
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: zoom_to(zoom / ZOOM_STEP, _key_point())
		KEY_MINUS, KEY_KP_SUBTRACT: zoom_to(zoom * ZOOM_STEP, _key_point())
	if event.echo:
		return
	match event.keycode:
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			_start_keys()
			if event.keycode == KEY_SPACE:
				_start_stroke()
			_use_tool(key_cell)
		KEY_DELETE, KEY_BACKSPACE:
			_start_keys()
			erase(key_cell)
		KEY_COMMA: _cycle_item(-1)
		KEY_PERIOD: _cycle_item(1)
		KEY_0, KEY_KP_0:
			zoom = ZOOM_DEFAULT
			focus = Vector3.ZERO
			yaw = PI / 4.0
		KEY_R: rotate_item()
		KEY_Q: turn_view(-1)
		KEY_E: turn_view(1)
		KEY_X: toggle_eraser()
		KEY_T: next_time()
		KEY_P: take_photo()
		KEY_Z: undo()
		KEY_D: open_drawing()
		KEY_M: hud.show_drawings(not hud.art_grid.visible)
		KEY_H: hud.toggle_help()


## Keys zoom towards the keyboard cursor while it's in use, otherwise the middle.
func _key_point() -> Variant:
	if not use_keys:
		return null
	return camera.unproject_position(Vector3(key_cell.x - HALF, 0.0, key_cell.y - HALF))


func _start_keys() -> void:
	if not use_keys:
		use_keys = true
		if in_grid(hover):
			key_cell = hover


## Arrows follow the screen, whichever way the island is turned.
func _move_cursor(direction: Vector3) -> void:
	_start_keys()
	var world_direction := direction.rotated(Vector3.UP, yaw - 0.1)
	var step := Vector2i(signi(roundi(world_direction.x)), 0)
	if absf(world_direction.z) > absf(world_direction.x):
		step = Vector2i(0, signi(roundi(world_direction.z)))
	var before := key_cell
	key_cell = (key_cell + step).clamp(Vector2i.ZERO, Vector2i(GRID - 1, GRID - 1))
	# Holding Space paints a trail, like dragging the mouse. Pushing against
	# the edge stays on the same cell, so don't use the tool on it again.
	if key_cell != before and Input.is_key_pressed(KEY_SPACE) and (erasing or Items.paints(selected)):
		_use_tool(key_cell)


## Steps through whichever items the shelf is showing.
func _cycle_item(step: int) -> void:
	var page: Array = Items.custom if hud.art_grid.visible else Items.LIST
	if page.is_empty():
		return
	var ids := page.map(func(item: Dictionary) -> String: return item.id)
	var index := ids.find(selected)
	select(ids[0] if index < 0 else ids[posmod(index + step, ids.size())])


func _use_tool(cell: Vector2i) -> void:
	if not in_grid(cell):
		return
	if erasing:
		erase(cell)
	else:
		place(cell)


func _process(delta: float) -> void:
	clock += delta
	pivot.rotation.y = lerp_angle(pivot.rotation.y, yaw, minf(1.0, delta * 10.0))
	camera.size = lerpf(camera.size, zoom, minf(1.0, delta * 10.0))
	camera.v_offset = V_OFFSET * camera.size / ZOOM_DEFAULT  # so close-ups stay centred
	pivot.position = pivot.position.lerp(focus, minf(1.0, delta * 10.0))

	hover = cell_at(get_viewport().get_mouse_position())
	hovering = in_grid(hover) and get_viewport().gui_get_hovered_control() == null
	# With no mouse pointer, only preview while a finger is down.
	if touch and not painting:
		hovering = false
	if use_keys:
		hover = key_cell
		hovering = true
	cursor.visible = hovering
	if hovering:
		cursor.position = cell_position(hover) + Vector3(0, 0.05, 0)
		var m: StandardMaterial3D = cursor.material_override
		m.albedo_color = Color(1, 0.45, 0.5, 0.65) if erasing else Color(1, 1, 1, 0.5)
	if ghost:
		ghost.visible = hovering
		ghost.position = cell_position(hover) + Vector3(0, 0.1 + sin(clock * 4.0) * 0.04, 0)

	# Animals breathe and hop now and then.
	for cell: Vector2i in placed.object:
		var id: String = placed.object[cell].id
		if Items.does(id, "hops") or Items.does(id, "floats") or Items.does(id, "wanders"):
			_move_lively(cell, id)

	if fireflies.visible:
		var i := 0
		for fly: Node3D in fireflies.get_children():
			var home: Vector3 = fly.get_meta("home")
			fly.position = home + Vector3(sin(clock * 0.7 + i), sin(clock * 1.3 + i * 2.0) * 0.4, cos(clock * 0.6 + i)) * 0.5
			i += 1
