extends ColorRect
## Draw your own decoration: paint 32 x 32 pixels, save, then place it.

signal saved(id: String, pixels: Array, behaviours: Dictionary, name: String)
signal deleted(id: String)

const Items = preload("res://scripts/items.gd")

const SIZE := 32
const NAME_MAX := 16  # fits under a shelf thumbnail
const CELL := 22  # as big as fits the 800 high screen, so a finger can hit a pixel
const BRUSHES := {"Fine": 1, "Medium": 3, "Wide": 5}  # button label -> pixels across
const PAPER := Color("eadcf6")  # plain, so the shape stands out as it takes form
const PAPER_CHECK := Color("dfcbf0")
const CHIP := Color("e9dcff")  # behaviour and instrument choices: soft lilac
const CHIP_ON := Color("bfa2ff")
const SAVE := Color("ff6f91")  # the main button: filled pink
const SAVE_EDGE := Color("a0285a")
const INK := Color("4b2a66")
const COLOURS := ["3d2352", "fffdf8", "ff6f91", "ffa6d5", "f56cb4", "bfa2ff",
	"8fd8ff", "9be3d0", "6cc4c0", "ffe083", "ffb468", "ffdfcc", "d99ab8", "8a5a6e"]

var editing := ""  # id of the drawing being changed, or empty for a new one
var pixels: Array = []  # SIZE * SIZE hex colours, "" where empty
var colour: String = COLOURS[0]
var brush := 3  # pixels across, for the paints and the rubber
var brush_buttons := {}  # pixels across -> its button
var checks_button: Button
var canvas: Control
var delete_button: Button
var save_button: Button
var heading: Label
var name_box: LineEdit
var name_for_new := func() -> String: return "Art"  # set by the HUD to the next "Art N"
var last := Vector2i(-1, -1)
var cursor := Vector2i(16, 16)
var keys := false  # show the keyboard cursor
var paint_buttons: Array[Button] = []
var undo_steps: Array = []  # the canvas before each stroke, newest last
var behaviour_buttons := {}  # "hops" and so on -> its toggle button
var sound_buttons := {}  # "chime" and so on -> its button, one of them pressed


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.2, 0.08, 0.3, 0.6)  # also stops clicks reaching the island
	visible = false

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	centre.add_child(panel)
	# The canvas on the left, everything that changes it within reach on the right.
	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 18)
	panel.add_child(middle)

	canvas = Control.new()
	canvas.custom_minimum_size = Vector2(SIZE, SIZE) * CELL
	canvas.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	canvas.draw.connect(_draw_canvas)
	canvas.gui_input.connect(_canvas_input)
	middle.add_child(canvas)

	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 470
	column.add_theme_constant_override("separation", 14)
	middle.add_child(column)

	heading = Label.new()
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)

	var naming := _row(column)
	_row_label(naming, "Name:")
	name_box = LineEdit.new()
	name_box.max_length = NAME_MAX
	name_box.custom_minimum_size.x = 260
	name_box.select_all_on_focus = true
	name_box.text_submitted.connect(func(_text: String) -> void: name_box.release_focus())
	naming.add_child(name_box)

	var paints := GridContainer.new()
	paints.columns = 7
	paints.add_theme_constant_override("h_separation", 8)
	paints.add_theme_constant_override("v_separation", 8)
	paints.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(paints)

	var tools := _row(column)
	var group := ButtonGroup.new()
	for hex: String in COLOURS + [""]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(54, 54)
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		if hex.is_empty():
			b.text = "Rubber"
			_make_chip(b)
			tools.add_child(b)
		else:
			for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
				var box := StyleBoxFlat.new()
				box.bg_color = Color(hex)
				box.anti_aliasing = false
				box.set_border_width_all(6 if state.ends_with("pressed") else 2)
				box.border_color = Color("fffdf8") if state.ends_with("pressed") else Color("7a4a9e")
				if state.ends_with("pressed") and hex == "fffdf8":
					box.border_color = Color("f56cb4")
				b.add_theme_stylebox_override(state, box)
			paints.add_child(b)
		b.button_pressed = hex == colour
		b.pressed.connect(func() -> void: colour = hex)
		paint_buttons.append(b)
	var undo_button := _button(tools, "Undo", undo)
	undo_button.custom_minimum_size = Vector2(90, 54)
	checks_button = _button(tools, "Checks", func() -> void: canvas.queue_redraw())
	checks_button.custom_minimum_size.y = 54
	checks_button.toggle_mode = true
	_make_chip(checks_button)

	var sizes := _row(column)
	_row_label(sizes, "Size:")
	var size_group := ButtonGroup.new()
	for size_name: String in BRUSHES:
		var wide: int = BRUSHES[size_name]
		var choice := _button(sizes, size_name, func() -> void: _set_brush(wide))
		choice.custom_minimum_size = Vector2(90, 54)
		choice.toggle_mode = true
		choice.button_group = size_group
		_make_chip(choice)
		brush_buttons[wide] = choice
	_set_brush(brush)

	var lively := _row(column)
	_row_label(lively, "It can:")
	for what: String in Items.BEHAVIOURS:
		var toggle := _button(lively, Items.BEHAVIOURS[what], func() -> void: pass)
		toggle.toggle_mode = true
		_make_chip(toggle)
		behaviour_buttons[what] = toggle

	var tune := _row(column)
	_row_label(tune, "Music:")
	var sound_group := ButtonGroup.new()
	for kind: String in Items.SOUNDS:
		var choice := _button(tune, Items.SOUNDS[kind], func() -> void: pass)
		choice.toggle_mode = true
		choice.button_group = sound_group
		_make_chip(choice)
		sound_buttons[kind] = choice

	var gap := Control.new()  # sets the actions apart from the choices
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)

	var row := _row(column)
	save_button = _button(row, "Save", _save)
	save_button.custom_minimum_size = Vector2(120, 54)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		save_button.add_theme_stylebox_override(state, _box(SAVE.lightened(0.15) if state == "hover" else SAVE, SAVE_EDGE, 3, 3))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		save_button.add_theme_color_override(state, Color.WHITE)
	_button(row, "New", func() -> void: open("", [], {}))
	_button(row, "Wipe", func() -> void:
		_snapshot()
		_fill([])
		_drop_if_unchanged())
	delete_button = _button(row, "Delete", _delete)
	_button(row, "Close", func() -> void: visible = false)


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 7)
	parent.add_child(row)
	return row


## A choice rather than an action: a soft lilac chip, darker when picked.
func _make_chip(b: Button) -> void:
	b.add_theme_stylebox_override("normal", _box(CHIP, CHIP_ON, 2, 0))
	b.add_theme_stylebox_override("hover", _box(CHIP.lightened(0.4), CHIP_ON, 2, 0))
	b.add_theme_stylebox_override("pressed", _box(CHIP_ON, INK, 2, 0))
	b.add_theme_stylebox_override("hover_pressed", _box(CHIP_ON, INK, 2, 0))


func _row_label(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	parent.add_child(label)


func _box(bg: Color, edge: Color, border: int, shadow: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.anti_aliasing = false
	box.set_content_margin_all(8)
	box.border_color = edge
	box.set_border_width_all(border)
	box.shadow_color = Color(INK, 0.55)
	box.shadow_size = 1 if shadow > 0 else 0
	box.shadow_offset = Vector2(shadow, shadow)
	return box


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


## behaviours: the drawing's entry, or anything else holding "hops": true and so on.
func open(id: String, drawing: Array, behaviours: Dictionary) -> void:
	editing = id
	heading.text = "Edit your item" if id else "Draw a new item"
	name_box.text = str(behaviours.get("name", "")) if id else name_for_new.call()
	name_box.release_focus()
	delete_button.visible = not id.is_empty()
	delete_button.text = "Delete"
	undo_steps.clear()
	for what: String in behaviour_buttons:
		behaviour_buttons[what].button_pressed = Items.ticked(behaviours, what)
	var kind: Variant = behaviours.get("sound")
	sound_buttons[kind if Items.SOUNDS.has(kind) else "chime"].button_pressed = true
	_fill(drawing)
	visible = true


func _fill(drawing: Array) -> void:
	pixels = drawing.duplicate()
	if pixels.size() != SIZE * SIZE:
		pixels.resize(SIZE * SIZE)
		pixels.fill("")
	canvas.queue_redraw()


func _draw_canvas() -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE) * CELL), PAPER)
	for y in SIZE:
		for x in SIZE:
			var hex: String = pixels[y * SIZE + x]
			if not hex.is_empty():
				canvas.draw_rect(Rect2(x * CELL, y * CELL, CELL, CELL), Color(hex))
			elif checks_button.button_pressed and (x + y) % 2 == 0:
				canvas.draw_rect(Rect2(x * CELL, y * CELL, CELL, CELL), PAPER_CHECK)
	if keys:
		var corner := cursor - Vector2i.ONE * (brush / 2)
		canvas.draw_rect(Rect2(Vector2(corner) * CELL, Vector2.ONE * brush * CELL), Color("3d2352"), false, 3.0)


## Arrows move, Space paints, Delete rubs out, comma and full stop change colour,
## B changes the brush size.
func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if not event.pressed:
		if event.keycode == KEY_SPACE:
			_drop_if_unchanged()  # the end of a Space stroke
		return
	var move := Vector2i.ZERO
	match event.keycode:
		KEY_LEFT: move = Vector2i.LEFT
		KEY_RIGHT: move = Vector2i.RIGHT
		KEY_UP: move = Vector2i.UP
		KEY_DOWN: move = Vector2i.DOWN
		KEY_SPACE: _key_dab(event, colour)
		KEY_DELETE, KEY_BACKSPACE: _key_dab(event, "")
		KEY_Z: undo()
		KEY_B: _next_brush()
		KEY_COMMA: _pick(-1)
		KEY_PERIOD: _pick(1)
		KEY_ENTER, KEY_KP_ENTER: _save()
		KEY_ESCAPE: visible = false
		_: return
	if move != Vector2i.ZERO:
		keys = true
		cursor = (cursor + move).clamp(Vector2i.ZERO, Vector2i(SIZE - 1, SIZE - 1))
		if Input.is_key_pressed(KEY_SPACE):
			_dab(colour)
		canvas.queue_redraw()
	get_viewport().set_input_as_handled()


## A fresh press is a new stroke. Holding Space and moving keeps adding to it.
func _key_dab(event: InputEvent, hex: String) -> void:
	if not event.echo:
		_snapshot()
	_dab(hex)
	if hex.is_empty():
		_drop_if_unchanged()


func _snapshot() -> void:
	undo_steps.append(pixels.duplicate())
	if undo_steps.size() > 50:
		undo_steps.pop_front()


## A click that changed nothing shouldn't cost a press of Undo.
func _drop_if_unchanged() -> void:
	if not undo_steps.is_empty() and undo_steps.back() == pixels:
		undo_steps.pop_back()


func undo() -> void:
	if undo_steps.is_empty():
		heading.text = "Nothing to undo"
		return
	pixels = undo_steps.pop_back()
	canvas.queue_redraw()


func _dab(hex: String) -> void:
	keys = true
	_stamp(cursor, hex)
	canvas.queue_redraw()


## Paints (or with "", rubs out) one brush-sized block, minus the corners when wide
## so that thick strokes come out rounded.
func _stamp(at: Vector2i, hex: String) -> void:
	var reach := brush / 2
	for y in range(maxi(0, at.y - reach), mini(SIZE, at.y + reach + 1)):
		for x in range(maxi(0, at.x - reach), mini(SIZE, at.x + reach + 1)):
			if reach < 2 or absi(x - at.x) + absi(y - at.y) < reach * 2:
				pixels[y * SIZE + x] = hex


func _set_brush(wide: int) -> void:
	brush = wide
	brush_buttons[wide].set_pressed_no_signal(true)
	canvas.queue_redraw()


func _next_brush() -> void:
	var all: Array = BRUSHES.values()
	brush_buttons[brush].set_pressed_no_signal(false)
	_set_brush(all[(all.find(brush) + 1) % all.size()])


func _pick(step: int) -> void:
	var all: Array = COLOURS + [""]
	var index := posmod(all.find(colour) + step, all.size())
	colour = all[index]
	paint_buttons[index].button_pressed = true


func _canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		name_box.release_focus()  # back to drawing, so the keys paint again
		last = Vector2i(-1, -1)
		if event.pressed:
			_snapshot()
			_paint(event.position)
		else:
			_drop_if_unchanged()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_paint(event.position)


## Paints a line from the previous point, so quick strokes have no gaps.
func _paint(at: Vector2) -> void:
	var cell := Vector2i((at / CELL).floor())
	var from := cell if last.x < 0 else last
	var steps := maxi(1, maxi(absi(cell.x - from.x), absi(cell.y - from.y)))
	for i in steps + 1:
		_stamp(Vector2i(Vector2(from).lerp(Vector2(cell), float(i) / steps).round()), colour)
	last = cell
	canvas.queue_redraw()


func _save() -> void:
	if pixels.all(func(hex: String) -> bool: return hex.is_empty()):
		heading.text = "Draw something first!"
		return
	visible = false
	var ticked := {}
	for what: String in behaviour_buttons:
		if behaviour_buttons[what].button_pressed:
			ticked[what] = true
	for kind: String in sound_buttons:
		if sound_buttons[kind].button_pressed:
			ticked.sound = kind
	saved.emit(editing, pixels.duplicate(), ticked, clean_name(name_box.text))


## Trimmed and cut to fit under the shelf thumbnail. Empty means "pick one for me".
static func clean_name(text: String) -> String:
	return text.strip_edges().left(NAME_MAX).strip_edges()


## The game couldn't keep the drawing: show the panel again, pixels intact.
func refuse(reason: String) -> void:
	heading.text = reason
	visible = true


func _delete() -> void:
	if delete_button.text == "Delete":
		delete_button.text = "Sure?"
		return
	visible = false
	deleted.emit(editing)
