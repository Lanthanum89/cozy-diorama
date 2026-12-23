extends SceneTree
## Places, erases, undoes, clears, saves and loads an island, and checks that a damaged
## save or a deleted drawing never takes the rest of the island with it.
## Run: flatpak run org.godotengine.Godot --headless --path . -s tests/diorama_test.gd
## On a fresh clone, run "godot --headless --import" once first.
## Uses its own files in user://test/, never your real island or drawings.

const FOLDER := "user://test/"
const SAVE := FOLDER + "diorama.json"
const DRAWINGS := FOLDER + "drawings.json"
const STARTER_OBJECTS := 25  # objects on the island a new player starts with

var failures := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	run()


func run() -> void:
	await _check_click()
	await _check_layers()
	await _check_clear()
	await _check_save_and_load()
	_check_to_32()
	await _check_bad_saves()
	await _check_delete_drawing()
	await _check_drag_is_one_step()
	await _check_touch_then_mouse()
	await _check_saving_is_safe()
	await _check_bad_drawings()
	await _check_clear_asks_twice()
	await _check_drawing_undo()
	await _check_sound_toggle()
	_check_item_keys()
	await _check_drawing_behaviours()
	await _check_wandering()
	_check_tune_mapping()
	_check_instrument_waves()
	await _check_music_toggle()
	await _check_drawing_instrument()
	await _check_zoom()
	await _check_drawing_names()
	await _check_drawing_panel_looks()
	await _check_remove_button()
	await _check_fences_join()
	await _check_brushes()
	await _check_look()
	await _check_playhead_timing()
	await _check_credits()
	print("FAILURES: %d" % failures)
	quit(1 if failures else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", what)


func frames(n: int) -> void:
	for i in n:
		await process_frame


## A fresh game, reading and writing only the test files.
func open_game(fresh := true) -> Node3D:
	if fresh:
		for path: String in [SAVE, DRAWINGS]:
			DirAccess.remove_absolute(path)
	var game: Node3D = load("res://main.tscn").instantiate()
	game.save_path = SAVE
	game.drawings_path = DRAWINGS
	root.add_child(game)
	await frames(2)
	return game


func close_game(game: Node3D) -> void:
	game.queue_free()
	await frames(2)


func write(path: String, text: String) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


## Everything on the island as sorted text, so two islands can be compared.
func island(game: Node3D) -> String:
	var lines: Array = []
	for layer: String in game.placed:
		for cell: Vector2i in game.placed[layer]:
			var entry: Dictionary = game.placed[layer][cell]
			lines.append("%s %d,%d %s %d" % [layer, cell.x, cell.y, entry.id, entry.rot])
	lines.sort()
	return "\n".join(lines)


## A real left click on a cell places the selected item there.
func _check_click() -> void:
	var game := await open_game()
	var start: int = game.placed.object.size()
	check(start == STARTER_OBJECTS, "a new island has the starter scene, got %d objects" % start)
	var cell := Vector2i(4, 2)
	var screen: Vector2 = game.camera.unproject_position(game.cell_position(cell))
	check(game.cell_at(screen) == cell, "a screen point maps back to its cell")
	game.select("tree")
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = root.get_final_transform() * screen
	down.global_position = down.position
	root.push_input(down)
	var up: InputEventMouseButton = down.duplicate()
	up.pressed = false
	root.push_input(up)
	await frames(3)
	check(game.placed.object.get(cell, {}).get("id") == "tree", "a left click places a tree")
	await close_game(game)


## Place, erase and undo on both layers, with an object standing on a path.
func _check_layers() -> void:
	var game := await open_game()
	game.clear_all()
	game.history.clear()
	var c := Vector2i(1, 1)
	game.select("path")
	game.place(c)
	game.select("cat")
	game.place(c)
	check(game.placed.ground.get(c, {}).get("id") == "path", "the path is on the ground layer")
	check(game.placed.object.get(c, {}).get("id") == "cat", "the cat is on the object layer")
	check(is_equal_approx(game.nodes.object[c].position.y, 0.035), "the cat stands on top of the path")
	game.place(c)
	check(game.history.size() == 2, "placing the same thing twice adds no undo step")
	game.erase(c)
	check(not game.placed.object.has(c) and game.placed.ground.has(c), "erase takes the cat, not the path")
	game.erase(c)
	check(game.placed.ground.is_empty(), "a second erase takes the path")
	game.undo()
	check(game.placed.ground.has(c) and not game.placed.object.has(c), "undo brings the path back alone")
	game.undo()
	check(game.placed.object.get(c, {}).get("id") == "cat", "a second undo brings the cat back")
	game.undo()
	game.undo()
	check(island(game) == "", "undoing every step leaves the island empty")
	await close_game(game)


func _check_clear() -> void:
	var game := await open_game()
	var before := island(game)
	game.clear_all()
	check(game.placed.object.is_empty() and game.placed.ground.is_empty(), "clear empties both layers")
	game.undo()
	check(island(game) == before, "undo after clear brings back everything")
	await close_game(game)


func _check_save_and_load() -> void:
	var game := await open_game()
	game.select("lamp")
	game.rotate_item()
	game.place(Vector2i(8, 8))
	game.select("water")
	game.place(Vector2i(0, 0))
	game.erase(Vector2i(2, 2))  # the cottage
	game.set_time(2)
	game.save_game()
	var want := island(game)
	await close_game(game)
	game = await open_game(false)
	check(island(game) == want, "a saved island loads back the same")
	check(game.time_index == 2, "a saved island loads back at night")
	await close_game(game)


## An earlier version drew on 16 x 16. Each old pixel becomes a 2 x 2 block.
func _check_to_32() -> void:
	var game: Node3D = load("res://main.tscn").instantiate()
	var small: Array = []
	for y in 16:
		for x in 16:
			small.append("%d,%d" % [x, y])
	var big: Array = game._to_32(small)
	var right := big.size() == 1024
	for y in 32:
		for x in 32:
			right = right and big[y * 32 + x] == "%d,%d" % [x / 2, y / 2]
	check(right, "a 16 x 16 drawing doubles to the right 32 x 32 one")
	var full: Array = []
	full.resize(1024)
	full.fill("ff6f91")
	check(game._to_32(full) == full, "a 32 x 32 drawing is left as it is")
	game.free()


## Damaged saves must not stop the game or lose the parts that can still be read.
func _check_bad_saves() -> void:
	write(SAVE, "{\"items\": [{\"id\": \"tree\", ")
	var game := await open_game(false)
	check(game.placed.object.size() == STARTER_OBJECTS, "a save that is not JSON still starts the game")
	await close_game(game)

	write(SAVE, JSON.stringify({"time": 1, "items": "lots"}))
	game = await open_game(false)
	check(game.placed.object.size() == STARTER_OBJECTS, "a save whose items are not a list still starts the game")
	await close_game(game)

	write(SAVE, JSON.stringify({"time": 1, "items": [
		{"id": "tree", "x": 1, "y": 1, "rot": 0},
		"a string",
		42,
		{"id": "unicorn", "x": 3, "y": 3, "rot": 0},
		{"id": "tree", "x": 20, "y": 0, "rot": 0},
		{"id": "tree", "x": -1, "y": 4, "rot": 0},
		{"id": "path", "x": 2, "y": 2, "rot": 1},
	]}))
	game = await open_game(false)
	check(island(game) == "ground 2,2 path 1\nobject 1,1 tree 0",
		"a save with bad items keeps the good ones, got:\n" + island(game))
	check(game.time_index == 1, "a save with bad items keeps its time of day")
	await close_game(game)

	write(SAVE, JSON.stringify({"time": null, "items": [{"id": "cat", "x": "3", "y": null, "rot": "left"}, {"id": "cat", "x": 4.0, "y": 4.0, "rot": 9}]}))
	game = await open_game(false)
	check(island(game) == "object 4,4 cat 1", "numbers that aren't numbers are skipped, got:\n" + island(game))
	await close_game(game)


func _check_delete_drawing() -> void:
	var game := await open_game()
	var pixels: Array = []
	pixels.resize(1024)
	pixels.fill("")
	pixels[500] = "ff6f91"
	game.save_drawing("", pixels)
	var id: String = game.selected
	check(id.begins_with("custom_"), "saving a drawing selects it")
	game.place(Vector2i(0, 0))
	game.place(Vector2i(8, 0))
	game.select("tree")
	game.place(Vector2i(8, 1))
	game.delete_drawing(id)
	check(not island(game).contains(id), "deleting a drawing removes every placed copy")
	check(game.placed.object.get(Vector2i(8, 1), {}).get("id") == "tree", "deleting a drawing keeps everything else")
	check(game.history.is_empty(), "deleting a drawing clears the undo history")
	check(not FileAccess.get_file_as_string(DRAWINGS).contains(id), "the deleted drawing is gone from the drawings file")
	check(not FileAccess.get_file_as_string(SAVE).contains(id), "the deleted drawing is gone from the save file")
	await close_game(game)


func mouse(game: Node3D, cell: Vector2i, pressed: Variant) -> void:
	var e: InputEventMouse
	if pressed == null:
		e = InputEventMouseMotion.new()
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
	e.position = root.get_final_transform() * game.camera.unproject_position(game.cell_position(cell))
	e.global_position = e.position
	root.push_input(e)
	await frames(1)


func key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)  # through Input, so is_key_pressed sees it
	await frames(1)


func toolbar_button(game: Node3D, text: String) -> Button:
	for b: Button in game.hud.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null


func _check_drag_is_one_step() -> void:
	var game := await open_game()
	game.clear_all()
	game.history.clear()
	game.select("path")
	await mouse(game, Vector2i(0, 6), true)
	for x in range(1, 9):
		await mouse(game, Vector2i(x, 6), null)
	await mouse(game, Vector2i(8, 6), false)
	check(game.placed.ground.size() == 9 and game.history.size() == 1, "a nine tile drag is one undo step, got %d" % game.history.size())
	await mouse(game, Vector2i(4, 2), true)
	await mouse(game, Vector2i(4, 2), false)
	check(game.history.size() == 2, "a click after a drag is its own step")
	game.undo()
	game.undo()
	check(game.placed.ground.is_empty(), "two undos take away the click and the whole drag")

	game.select("fence")
	game.key_cell = Vector2i(0, 0)
	game.use_keys = true
	await key(KEY_SPACE, true)
	for i in 3:
		await key(KEY_RIGHT, true)
		await key(KEY_RIGHT, false)
	await key(KEY_SPACE, false)
	check(game.placed.object.size() == 4 and game.history.size() == 1, "a Space-held fence of four is one undo step, got %d objects in %d steps" % [game.placed.object.size(), game.history.size()])
	game.erase(Vector2i(0, 0))
	check(game.history.size() == 2, "an erase after letting go of Space is its own step")
	await close_game(game)


func _check_touch_then_mouse() -> void:
	var game := await open_game()
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	root.push_input(tap)
	var lift: InputEventScreenTouch = tap.duplicate()
	lift.pressed = false
	root.push_input(lift)
	var copied := InputEventMouseMotion.new()
	copied.device = InputEvent.DEVICE_ID_EMULATION
	root.push_input(copied)
	await frames(1)
	check(game.touch, "a finger turns the mouse preview off")
	root.push_input(InputEventMouseMotion.new())
	await frames(1)
	check(not game.touch, "moving a real mouse turns the preview back on")
	await close_game(game)


func _check_saving_is_safe() -> void:
	var game := await open_game()
	game.select("tree")
	game.place(Vector2i(4, 4))
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	check(data is Dictionary and data.get("v") == 1.0, "the save file has version 1")
	check(not FileAccess.file_exists(SAVE + ".tmp"), "no temporary file is left behind")
	game.save_path = FOLDER + "no_such_folder/diorama.json"
	game.place(Vector2i(4, 5))
	check(game.hud.message.text == "Couldn't save your island", "a save that fails says so")
	await close_game(game)

	for old: String in DirAccess.get_files_at(FOLDER):
		if old.contains("_damaged_"):
			DirAccess.remove_absolute(FOLDER + old)
	write(SAVE, "{\"items\": [{\"id\": \"tree\", ")
	game = await open_game(false)
	var copies := Array(DirAccess.get_files_at(FOLDER)).filter(func(f: String) -> bool: return f.begins_with("diorama_damaged_"))
	check(copies.size() == 1, "a save that can't be read is copied before anything is placed")
	if copies.size() == 1:
		check(FileAccess.get_file_as_string(FOLDER + copies[0]) == "{\"items\": [{\"id\": \"tree\", ", "the copy holds the old file as it was")
		check(game.hud.message.text.contains(copies[0]), "a message names the copy")
	await close_game(game)


func _check_bad_drawings() -> void:
	var good: Array = []
	good.resize(1024)
	good.fill("")
	good[0] = "ff6f91"
	var small: Array = good.slice(0, 256)
	var short: Array = good.slice(0, 1000)
	var number: Array = good.duplicate()
	number[3] = 7
	var nonsense: Array = good.duplicate()
	nonsense[3] = "not a colour"
	write(DRAWINGS, JSON.stringify([
		{"id": "custom_1", "name": "Good", "pixels": good},
		{"id": "custom_2", "name": "Old", "pixels": small},
		{"id": "custom_3", "pixels": short},
		{"id": "custom_4", "pixels": number},
		{"id": "custom_5", "pixels": nonsense},
		{"id": "tree", "pixels": good},
		"a string",
		{"id": "custom_6", "pixels": "lots"},
	]))
	DirAccess.remove_absolute(SAVE)
	var game := await open_game(false)
	var ids: Array = items_script().custom.map(func(d: Dictionary) -> String: return d.id)
	check(ids == ["custom_1", "custom_2"], "bad drawings are skipped and good ones kept, got %s" % [ids])
	await close_game(game)

	write(DRAWINGS, "[{\"id\": ")
	game = await open_game(false)
	var copies := Array(DirAccess.get_files_at(FOLDER)).filter(func(f: String) -> bool: return f.begins_with("drawings_damaged_"))
	check(not copies.is_empty(), "a drawings file that can't be read is copied")
	for f: String in copies:
		DirAccess.remove_absolute(FOLDER + f)
	await close_game(game)


func items_script() -> GDScript:
	return load("res://scripts/items.gd")


func _check_clear_asks_twice() -> void:
	var game := await open_game()
	var clear := toolbar_button(game, "Clear")
	clear.pressed.emit()
	check(game.placed.object.size() == STARTER_OBJECTS, "one press of Clear empties nothing")
	check(clear.text == "Sure?", "Clear asks again")
	clear.pressed.emit()
	check(game.placed.object.is_empty(), "a second press of Clear empties the island")
	check(clear.text == "Clear", "Clear goes back to its name")
	await close_game(game)


func _check_drawing_undo() -> void:
	var game := await open_game()
	var panel: Control = game.hud.draw_panel
	panel.open("", [], {})
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(30, 30)
	var release: InputEventMouseButton = press.duplicate()
	release.pressed = false
	panel._canvas_input(press)
	panel._canvas_input(release)
	var painted: Array = panel.pixels.duplicate()
	check(painted.any(func(h: String) -> bool: return h != ""), "a click paints on the canvas")
	panel._canvas_input(press)
	panel._canvas_input(release)
	check(panel.undo_steps.size() == 1, "painting the same pixel again adds no undo step")
	toolbar_button(game, "Wipe").pressed.emit()
	check(panel.pixels.all(func(h: String) -> bool: return h == ""), "Wipe clears the canvas")
	panel.undo()
	check(panel.pixels == painted, "undo brings back what Wipe cleared")
	panel.undo()
	check(panel.pixels.all(func(h: String) -> bool: return h == ""), "a second undo takes away the first stroke")
	panel.visible = false
	await close_game(game)


func _check_sound_toggle() -> void:
	var game := await open_game()
	check(game.sound_on and not AudioServer.is_bus_mute(0), "sound starts on")
	toolbar_button(game, "Sound").pressed.emit()
	check(AudioServer.is_bus_mute(0), "the Sound button mutes")
	await close_game(game)
	game = await open_game(false)
	check(not game.sound_on and AudioServer.is_bus_mute(0), "sound stays off after a reload")
	game.toggle_sound()
	await close_game(game)


## What hops and what paints by dragging is set on the LIST entries.
func _check_item_keys() -> void:
	var items := items_script()
	var hopping: Array = []
	var painting: Array = []
	for item: Dictionary in items.LIST:
		if items.does(item.id, "hops"):
			hopping.append(item.id)
		if items.paints(item.id):
			painting.append(item.id)
	check(hopping == ["cat", "bunny", "duck", "girl"], "the animals and the gamer hop, got %s" % [hopping])
	check(painting == ["fence", "path", "water"], "fences, paths and ponds paint by dragging, got %s" % [painting])
	check(not items.does("no_such_item", "hops") and not items.paints("no_such_item"), "an unknown id neither hops nor paints")


func blank_drawing() -> Array:
	var pixels: Array = []
	pixels.resize(1024)
	pixels.fill("")
	pixels[500] = "fffdf8"
	return pixels


## Ticked behaviours are kept with the drawing, and old drawings stay as they were.
func _check_drawing_behaviours() -> void:
	write(DRAWINGS, JSON.stringify([
		{"id": "custom_1", "name": "Old", "pixels": blank_drawing()},
		{"id": "custom_2", "name": "Ghost", "pixels": blank_drawing(), "floats": true, "glows": true, "hops": "yes"},
	]))
	DirAccess.remove_absolute(SAVE)
	var game := await open_game(false)
	var items := items_script()
	var old: Dictionary = items.info("custom_1")
	check(not old.has("hops") and not old.has("floats") and not old.has("glows") and not old.has("wanders"), "an old drawing gets no behaviours")
	var ghost: Dictionary = items.info("custom_2")
	check(items.ticked(ghost, "floats") and items.ticked(ghost, "glows") and not ghost.has("hops"), "a drawing keeps its ticked behaviours, and only true ones")

	var panel: Control = game.hud.draw_panel
	game.select("custom_2")
	game.open_drawing()
	check(panel.behaviour_buttons.floats.button_pressed and panel.behaviour_buttons.glows.button_pressed, "editing a drawing shows its ticks")
	check(not panel.behaviour_buttons.hops.button_pressed, "a behaviour it doesn't have is not ticked")
	panel.behaviour_buttons.glows.button_pressed = false
	panel.behaviour_buttons.wanders.button_pressed = true
	panel._save()
	ghost = items.info("custom_2")
	check(items.ticked(ghost, "wanders") and not ghost.has("glows"), "changing the ticks changes the drawing")
	var stored: Array = JSON.parse_string(FileAccess.get_file_as_string(DRAWINGS))
	check(not stored[0].has("wanders") and items.ticked(stored[1], "wanders") and not stored[1].has("glows"), "the ticks are saved in the drawings file")

	panel.open("", [], {})
	check(panel.behaviour_buttons.values().all(func(b: Button) -> bool: return not b.button_pressed), "a new drawing starts with nothing ticked")
	panel.visible = false

	game.save_drawing("custom_1", blank_drawing(), {"glows": true})
	game.clear_all()
	game.select("custom_1")
	game.place(Vector2i(4, 4))
	var node: Node3D = game.nodes.object[Vector2i(4, 4)]
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	var lit: StandardMaterial3D = meshes[0].material_override
	check(lit.emission_enabled, "a glowing drawing has a glowing colour")
	check(node.find_children("*", "Light3D", true, false).is_empty(), "a glowing drawing adds no light")
	game.set_time(2)
	check(is_equal_approx(lit.emission_energy_multiplier, 2.0), "it glows brightest at night, like the windows")
	game.set_time(0)
	check(is_equal_approx(lit.emission_energy_multiplier, 0.3), "and gently by day")

	game.save_drawing("custom_1", blank_drawing(), {"floats": true})
	await frames(2)
	node = game.nodes.object[Vector2i(4, 4)]
	check(node.position.y > 0.15, "a floating drawing is up in the air")
	await close_game(game)


## Wandering moves only the picture, never what is saved or undone.
func _check_wandering() -> void:
	write(DRAWINGS, JSON.stringify([{"id": "custom_1", "name": "Walker", "pixels": blank_drawing(), "wanders": true}]))
	DirAccess.remove_absolute(SAVE)
	var game := await open_game(false)
	game.clear_all()
	game.history.clear()
	game.select("custom_1")
	game.place(Vector2i(0, 0))
	game.select("rock")
	game.place(Vector2i(1, 0))
	check(game.wander_choices(Vector2i(0, 0)) == [Vector2i(0, 1)], "a wanderer in a corner by a rock can only go one way")
	game.select("custom_1")
	game.place(Vector2i(0, 2))
	await frames(1)
	game.wanderers[Vector2i(0, 2)].at = Vector2i(0, 1)  # the second wanderer is standing there
	check(game.wander_choices(Vector2i(0, 0)).is_empty(), "two wanderers never share a tile")
	game.erase(Vector2i(0, 2))

	var steps: int = game.history.size()
	var walk: Dictionary = game.wanderers[Vector2i(0, 0)]
	walk.next = game.clock
	await frames(60)
	check(walk.at == Vector2i(0, 1), "a wanderer steps onto the free tile next door")
	check(game.placed.object.get(Vector2i(0, 0), {}).get("id") == "custom_1" and not game.placed.object.has(Vector2i(0, 1)), "the island still has it on its own tile")
	check(game.history.size() == steps, "wandering adds no undo steps")
	game.save_game()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	var where: Array = saved.items.filter(func(i: Dictionary) -> bool: return i.id == "custom_1").map(func(i: Dictionary) -> Vector2i: return Vector2i(i.x, i.y))
	check(where == [Vector2i(0, 0)], "the save has it on the tile it was placed on")

	game.select("bench")
	game.place(Vector2i(0, 1))
	await frames(1)
	check(walk.at == Vector2i(0, 0), "putting something where it stands sends it home")
	await close_game(game)


## Which things sound in a column, on which instrument and row.
func _check_tune_mapping() -> void:
	var items := items_script()
	var music: GDScript = load("res://scripts/music.gd")
	var by_sound := {}
	for item: Dictionary in items.LIST:
		var kind: String = items.instrument(item.id)
		by_sound[kind] = by_sound.get(kind, []) + [item.id]
	check(by_sound.get("bass") == ["tree", "blossom", "pine", "bush"], "trees and bushes are bass, got %s" % [by_sound.get("bass")])
	check(by_sound.get("chime") == ["flowers", "mushroom", "boba"], "flowers, mushrooms and boba chime, got %s" % [by_sound.get("chime")])
	check(by_sound.get("drum") == ["rock", "cat", "bunny", "duck", "girl"], "rocks and animals drum, got %s" % [by_sound.get("drum")])
	check(by_sound.get("pad") == ["house", "lamp", "computer", "arcade"], "lights and screens are pads, got %s" % [by_sound.get("pad")])
	check(by_sound.get("none") == ["fence", "bench", "path", "water"], "fences, benches and ground are silent, got %s" % [by_sound.get("none")])

	var objects := {
		Vector2i(3, 8): {"id": "tree"}, Vector2i(3, 0): {"id": "lamp"}, Vector2i(3, 4): {"id": "fence"},
		Vector2i(3, 5): {"id": "cat"}, Vector2i(4, 1): {"id": "flowers"},
	}
	var wanderers := {Vector2i(3, 5): {"at": Vector2i(4, 5)}}
	var day: Array = music.notes(objects, wanderers, 3, false).map(func(n: Dictionary) -> String: return "%s %d" % [n.instrument, n.row])
	check(day == ["bass 8"], "by day column 3 plays only the tree, got %s" % [day])
	var night: Array = music.notes(objects, wanderers, 3, true).map(func(n: Dictionary) -> String: return "%s %d" % [n.instrument, n.row])
	night.sort()
	check(night == ["bass 8", "pad 0"], "at night the lamp joins in, got %s" % [night])
	var next: Array = music.notes(objects, wanderers, 4, false).map(func(n: Dictionary) -> String: return "%s %d" % [n.instrument, n.row])
	next.sort()
	check(next == ["chime 1", "drum 5"], "a wanderer sounds where it stands, got %s" % [next])

	check(is_equal_approx(music.pitch(8), 1.0), "the last row plays the instrument's own note")
	check(is_equal_approx(music.pitch(0), pow(2.0, 19.0 / 12.0)), "the first row is a twelfth higher")
	var rising := true
	for row in range(8, 0, -1):
		rising = rising and music.pitch(row - 1) > music.pitch(row)
	check(rising, "each row nearer the first is higher")


func _check_instrument_waves() -> void:
	var music: GDScript = load("res://scripts/music.gd")
	for kind: String in music.INSTRUMENTS:
		var wave: AudioStreamWAV = music.make_wave(kind)
		var loudest := 0
		for i in range(0, wave.data.size(), 2):
			loudest = maxi(loudest, absi(wave.data.decode_s16(i)))
		check(loudest > 3000 and loudest < 32767, "the %s is audible and doesn't clip, peak %d" % [kind, loudest])


func _check_music_toggle() -> void:
	var game := await open_game()
	check(not game.music_on and not game.music.highlight.visible, "music starts off")
	toolbar_button(game, "Music").pressed.emit()
	await frames(3)
	check(game.music_on and game.music.highlight.visible, "the Music button starts the tune and shows the playhead")
	var first: int = game.music.column
	game.music.wait = 0.0
	await frames(1)
	check(game.music.column == (first + 1) % 9, "the playhead moves on a column")
	check(game.music.players.all(func(p: AudioStreamPlayer) -> bool: return p.bus == "Master"), "the tune goes through the bus Sound mutes")
	await close_game(game)
	game = await open_game(false)
	check(game.music_on, "music stays on after a reload")
	game.toggle_music()
	check(not game.music.highlight.visible, "turning music off hides the playhead")
	await close_game(game)


func _check_drawing_instrument() -> void:
	var game := await open_game()
	game.save_drawing("", blank_drawing(), {"sound": "drum"})
	var id: String = game.selected
	var items := items_script()
	check(items.instrument(id) == "drum", "a drawing plays the instrument picked for it")
	game.open_drawing()
	check(game.hud.draw_panel.sound_buttons.drum.button_pressed, "editing it shows its instrument")
	game.hud.draw_panel.sound_buttons.chime.button_pressed = true
	game.hud.draw_panel._save()
	check(items.instrument(id) == "chime" and not items.info(id).has("sound"), "chime is the default, so it isn't stored")
	game.open_drawing()
	game.hud.draw_panel.visible = false
	check(game.hud.draw_panel.sound_buttons.chime.button_pressed, "a drawing with no instrument shows Chime")
	await close_game(game)


## Zoom goes closer than before, in even steps, towards the pointer, and never off the island.
func _check_zoom() -> void:
	var game := await open_game()
	var start: float = game.zoom
	game.zoom_to(start / game.ZOOM_STEP)
	check(is_equal_approx(game.zoom, start / game.ZOOM_STEP), "a zoom step is proportional")
	game.zoom_to(0.1)
	check(game.zoom == game.ZOOM_MIN and game.ZOOM_MIN <= 3.0, "zoom goes in to the closest limit, 3 or closer")
	game.zoom_to(100.0)
	check(game.zoom == game.ZOOM_MAX, "zoom stops at the furthest limit")
	check(game.focus == Vector3.ZERO, "zoomed out, the island stays centred")
	game.zoom = game.ZOOM_DEFAULT
	game.camera.size = game.ZOOM_DEFAULT
	await frames(2)
	# Zoom in towards the far right of the screen: the view should move right.
	var right := game.get_viewport().get_visible_rect().size * Vector2(0.9, 0.5)
	var before: Variant = game.ground_at(right)
	game.zoom_to(game.ZOOM_MIN, right)
	game.camera.size = game.zoom
	game.pivot.position = game.focus
	game.camera.v_offset = game.V_OFFSET * game.camera.size / game.ZOOM_DEFAULT
	var after: Variant = game.ground_at(right)
	check(game.focus != Vector3.ZERO, "zooming at the pointer moves the view towards it")
	check(before.distance_to(after) < 0.6, "the ground under the pointer stays put")
	var reach: float = game.HALF
	check(absf(game.focus.x) <= reach and absf(game.focus.z) <= reach, "the view stays over the island")
	game.pan(Vector2(1000, 400), Vector2(0, 400))
	check(absf(game.focus.x) <= reach and absf(game.focus.z) <= reach, "panning stops at the island's edge")
	key(KEY_0, true)
	await frames(1)
	key(KEY_0, false)
	check(game.focus == Vector3.ZERO and game.zoom == game.ZOOM_DEFAULT, "0 resets the zoom and the view")
	await close_game(game)


## Players name their drawings in the panel; the name survives a reload.
func _check_drawing_names() -> void:
	var game := await open_game()
	var panel: Control = game.hud.draw_panel
	game.open_drawing()
	check(panel.name_box.text == "Art 1", "a new drawing starts out as Art 1")
	panel._fill(blank_drawing())
	panel.name_box.text = "  Fluffy cloud  "
	panel._save()
	var id: String = game.selected
	var items := items_script()
	check(items.info(id).name == "Fluffy cloud", "the typed name is kept, without the spaces")
	check(toolbar_button(game, "Fluffy cloud") != null, "the shelf shows the name")
	game.open_drawing()
	check(panel.name_box.text == "Fluffy cloud", "editing a drawing shows its name")
	panel.name_box.text = "A really very long name indeed"
	panel._save()
	check(items.info(id).name.length() <= panel.NAME_MAX, "long names are cut to fit the shelf")
	game.open_drawing()
	panel.name_box.text = "   "
	panel._save()
	check(items.info(id).name == "A really very lo", "an empty box keeps the old name")
	game.open_drawing()
	panel.name_box.text = "Fluffy cloud"
	panel._save()
	game.open_drawing()  # the selected drawing, so pick New for a fresh one
	panel.open("", [], {})
	panel._fill(blank_drawing())
	panel.name_box.text = ""
	panel._save()
	check(items.info(game.selected).name == "Art 1", "a new drawing left unnamed gets Art N")
	await close_game(game)
	game = await open_game(false)
	check(items.info(id).name == "Fluffy cloud", "the name is still there after a reload")
	await close_game(game)


## Save is the main button; the behaviour and instrument choices look like chips, not actions.
func _check_drawing_panel_looks() -> void:
	var game := await open_game()
	var panel: Control = game.hud.draw_panel
	var save: Button = panel.save_button
	check(save.text == "Save" and save.get_index() == 0, "Save comes first in its row")
	check(save.get_theme_stylebox("normal").bg_color == panel.SAVE, "Save is filled pink")
	var chip: Button = panel.sound_buttons.drum
	check(chip.get_theme_stylebox("normal").bg_color == panel.CHIP, "instruments look like chips")
	check(panel.behaviour_buttons.hops.get_theme_stylebox("normal").bg_color == panel.CHIP, "behaviours look like chips")
	var first: Node = panel.behaviour_buttons.hops.get_parent().get_child(0)
	check(first is Label and first.text == "It can:", "the behaviour row starts with a label")
	await close_game(game)


## On a tablet there is no red cursor, so the Remove button says what to do and turns red.
func _check_remove_button() -> void:
	var game := await open_game()
	var button := toolbar_button(game, "Remove")
	check(button != null, "the toolbar has a Remove button")
	button.pressed.emit()
	check(game.erasing and button.button_pressed, "pressing Remove turns removing on and holds the button down")
	check(game.hud.message.text == game.REMOVE_HINT, "turning Remove on explains how to use it")
	check(button.get_theme_stylebox("pressed").bg_color == game.hud.REMOVE_RED, "Remove turns red while on")
	game.hud.message.text = ""
	button.pressed.emit()
	check(not game.erasing and not button.button_pressed, "pressing Remove again stops")
	check(game.hud.message.text == "", "turning Remove off shows no message")
	await close_game(game)


## The sides of a fence's tile that its rails reach, read from the model itself.
func rails(game: Node3D, cell: Vector2i) -> Array:
	var node: Node3D = game.nodes.object[cell]
	var found: Array = []
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var edge: Vector3 = game.cell_position(cell) + Vector3(step.x * 0.49, 0.13, step.y * 0.49)
		for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			if part.get_aabb().has_point(part.global_transform.affine_inverse() * edge):
				found.append(step)
				break
	return found


## Fences take their shape from the fences next door.
func _check_fences_join() -> void:
	var game := await open_game()
	game.clear_all()
	game.history.clear()
	game.select("fence")
	var corner := Vector2i(2, 2)
	for cell: Vector2i in [corner, Vector2i(3, 2), Vector2i(4, 2), Vector2i(2, 3), Vector2i(2, 4)]:
		game.place(cell)
	game.select("cat")
	game.place(Vector2i(1, 2))
	await create_timer(0.6).timeout  # until the pieces have grown to full size
	check(rails(game, corner) == [Vector2i.RIGHT, Vector2i.DOWN], "a corner has rails both ways and none to the cat, got %s" % [rails(game, corner)])
	check(rails(game, Vector2i(3, 2)) == [Vector2i.LEFT, Vector2i.RIGHT], "a straight run goes straight through")
	check(rails(game, Vector2i(2, 3)) == [Vector2i.UP, Vector2i.DOWN], "a run the other way needs no turning")
	game.erase(Vector2i(3, 2))
	check(rails(game, corner) == [Vector2i.DOWN], "removing a fence leaves a clean end")
	check(rails(game, Vector2i(4, 2)) == [Vector2i.LEFT, Vector2i.RIGHT], "a fence left alone is a whole piece again")
	game.undo()
	check(rails(game, corner) == [Vector2i.RIGHT, Vector2i.DOWN], "undo joins them up again")
	game.select("rock")
	game.place(Vector2i(2, 3))
	check(rails(game, corner) == [Vector2i.RIGHT], "putting something else in its place unjoins the neighbour")
	game.select("fence")
	game.rotate_item()
	game.place(Vector2i(7, 7))
	await create_timer(0.6).timeout
	check(rails(game, Vector2i(7, 7)) == [Vector2i.UP, Vector2i.DOWN], "a single fence still follows Rotate")
	await close_game(game)
	game = await open_game(false)
	check(rails(game, corner) == [Vector2i.RIGHT], "fences join after a reload")
	await close_game(game)


## The paints and the rubber share a brush size, and the whole panel fits the screen.
func _check_brushes() -> void:
	var game := await open_game()
	var panel: Control = game.hud.draw_panel
	panel.open("", [], {})
	var dab := func(at: Vector2i, wide: int, hex: String) -> int:
		panel.brush_buttons[wide].pressed.emit()
		panel.colour = hex
		panel.last = Vector2i(-1, -1)
		panel._paint((Vector2(at) + Vector2(0.5, 0.5)) * panel.CELL)
		return panel.pixels.filter(func(h: String) -> bool: return h != "").size()
	check(panel.brush == 3 and panel.brush_buttons[3].button_pressed, "the brush starts out medium")
	check(dab.call(Vector2i(10, 10), 3, "ff6f91") == 9, "the medium brush paints 3 x 3")
	check(dab.call(Vector2i(10, 10), 1, "") == 8, "the fine rubber takes one pixel")
	check(dab.call(Vector2i(10, 10), 3, "") == 0, "the medium rubber takes 3 x 3")
	check(dab.call(Vector2i(20, 20), 5, "ff6f91") == 21, "the wide brush is 5 across with rounded corners")
	panel._fill([])
	check(dab.call(Vector2i(0, 31), 3, "ff6f91") == 4, "a brush over the edge paints only what is on the canvas")
	panel.open("", [], {})
	await key(KEY_B, true)
	await key(KEY_B, false)
	check(panel.brush == 5 and panel.brush_buttons[5].button_pressed and not panel.brush_buttons[3].button_pressed, "B moves on to the next size")
	await frames(2)
	game.save_drawing("", blank_drawing())
	game.open_drawing()
	panel.delete_button.text = "Sure?"
	panel.refuse("Art shelf full (20). Delete one first")
	await frames(3)
	var used: Vector2 = panel.find_children("*", "PanelContainer", true, false)[0].size
	check(used.x <= 1280.0 and used.y <= 800.0, "the panel fits a 1280 x 800 screen, got %s" % used)
	panel.visible = false
	await close_game(game)


## The parts of the pixel look and the lighting that can be checked without a screen.
func _check_look() -> void:
	check(ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility", "the web needs the Compatibility renderer")
	var game := await open_game()
	var filters: Array = game.find_children("*", "ColorRect", true, false).filter(func(r: ColorRect) -> bool: return r.material is ShaderMaterial)
	var pixelate: ShaderMaterial = filters[0].material
	var outline: ShaderMaterial = game.camera.get_child(0).material_override
	check(pixelate.get_shader_parameter("block") == outline.get_shader_parameter("block"), "outlines line up with the art pixels")
	var colours: Image = pixelate.get_shader_parameter("palette").get_image()
	var lut: Image = pixelate.get_shader_parameter("palette_lut").get_image()
	check(colours.get_width() <= 32 and lut.get_size() == Vector2i(1024, 32), "the palette and its lookup are the size the shader expects")
	var inside := true
	for y in 32:
		for x in 1024:
			var found := lut.get_pixel(x, y)
			inside = inside and found.r8 < colours.get_width() and found.g8 < colours.get_width()
	check(inside, "the lookup only points at colours in the palette")
	check(game.sun.shadow_enabled and game.camera.far < 100.0, "the camera's range is short enough for sharp shadows")
	for corner: Vector3 in [Vector3(-9, -2, -9), Vector3(9, 2, 9), Vector3(-9, 2, 9), Vector3(9, -2, -9)]:
		var deep: float = -(game.camera.global_transform.affine_inverse() * corner).z
		check(deep > game.camera.near and deep < game.camera.far, "the camera sees all of the island, even moved to its edge")
	await close_game(game)


## The playhead keeps time over many sweeps at an uneven frame rate, and a long pause
## doesn't make it rattle through the columns it missed.
func _check_playhead_timing() -> void:
	var game := await open_game()
	game.clear_all()
	game.set_time(0)
	game.set_music(true)
	var music: Node3D = game.music
	music.heard = true
	music.set_process(false)
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var now := 0.0
	var steps := 0
	var latest := 0.0
	var column: int = music.column
	while steps < 10 * 9:
		var delta := random.randf_range(0.008, 0.05)
		now += delta
		music._process(delta)
		if music.column != column:
			column = music.column
			latest = maxf(latest, now - steps * music.STEP)
			steps += 1
	check(latest < 0.11, "ten sweeps stay within two frames of the beat, worst %.3f s" % latest)
	music._process(20.0)
	var after: int = music.column
	for i in 5:
		music._process(0.016)
	check(music.column == after, "a long pause doesn't set off a burst of columns")
	await close_game(game)


## Every copy of the game has to carry the licence notices.
func _check_credits() -> void:
	var game := await open_game()
	toolbar_button(game, "Credits").pressed.emit()
	var credits: Control = game.hud.credits
	check(credits.visible, "Credits opens from the Keys list")
	var text: String = credits.words.get_parsed_text()
	check(text.contains("Juan Linietsky") and text.contains("FreeType"), "the credits have Godot's notice and the parts inside it")
	var before := island(game)
	await key(KEY_SPACE, true)
	await key(KEY_SPACE, false)
	check(island(game) == before, "keys leave the island alone while the credits are open")
	await key(KEY_ESCAPE, true)
	await key(KEY_ESCAPE, false)
	check(not credits.visible, "Escape closes the credits")
	await close_game(game)
