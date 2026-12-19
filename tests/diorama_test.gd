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
