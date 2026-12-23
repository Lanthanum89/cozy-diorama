extends CanvasLayer
## The toolbar on top, the decoration shelf at the bottom, and little messages.

const Items = preload("res://scripts/items.gd")
const DrawPanel = preload("res://scripts/draw_panel.gd")
const Credits = preload("res://scripts/credits.gd")

const PANEL := Color("fff0fa")
const ACCENT := Color("ff9fd2")
const TEXT := Color("4b2a66")
const EDGE := Color("7a4a9e")
const REMOVE_RED := Color("e8506a")
const PIXEL_FONT = preload("res://fonts/pixel.fnt")

var game: Node3D

var item_buttons := {}
var time_button: Button
var eraser_button: Button
var sound_button: Button
var music_button: Button
var clear_button: Button
var clear_timer: SceneTreeTimer
var message: Label
var message_box: PanelContainer
var message_tween: Tween
var draw_panel: ColorRect
var credits: ColorRect
var shelf: PanelContainer
var grid: GridContainer
var art_grid: GridContainer
var art_button: Button
var help: PanelContainer


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer = 2
	add_child(root)
	_build_toolbar(root)
	_build_shelf(root)
	_build_message(root)
	_build_help(root)
	draw_panel = DrawPanel.new()
	root.add_child(draw_panel)
	draw_panel.saved.connect(game.save_drawing)
	draw_panel.name_for_new = game.next_art_name
	draw_panel.deleted.connect(game.delete_drawing)
	credits = Credits.new()
	root.add_child(credits)


func _build_help(root: Control) -> void:
	help = PanelContainer.new()
	help.visible = false
	root.add_child(help)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	help.add_child(column)
	var label := Label.new()
	label.text = "\n".join([
		"Arrows   move the cursor",
		"Space    place (hold to paint)",
		"Delete   remove",
		", .      previous / next item",
		"+ -      zoom",
		"Q E      turn view",
		"0        reset view",
		"R        rotate item",
		"X        remove things",
		"Z        undo",
		"T        time of day",
		"D        draw",
		"M        my art",
		"P        photo",
		"H        close this list",
	])
	column.add_child(label)
	_button(column, "Credits", func() -> void: credits.open(), "Who made this, and the licences")
	help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	help.grow_vertical = Control.GROW_DIRECTION_BOTH


## Clear asks once more before it empties the island, then forgets after a few seconds.
func ask_clear() -> void:
	if clear_button.text == "Clear":
		clear_button.text = "Sure?"
		var timer := get_tree().create_timer(3.0)
		clear_timer = timer
		timer.timeout.connect(func() -> void:
			if clear_timer == timer:
				clear_button.text = "Clear")
	else:
		clear_button.text = "Clear"
		clear_timer = null
		game.clear_all()


func toggle_help() -> void:
	help.visible = not help.visible


## Is a full-screen panel open, so that the island should ignore touches and keys?
func covered() -> bool:
	return (draw_panel != null and draw_panel.visible) or (credits != null and credits.visible)


## Square corners, a chunky border and a hard shadow, like an old desktop.
func _style(color: Color, border := EDGE, shadow := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.anti_aliasing = false
	s.set_content_margin_all(8)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.border_color = border
	s.set_border_width_all(3)
	s.shadow_color = Color(EDGE, 0.55)
	s.shadow_size = 1 if shadow > 0 else 0
	s.shadow_offset = Vector2(shadow, shadow)
	return s


func _make_theme() -> Theme:
	var theme := Theme.new()
	var font: Font = PIXEL_FONT
	theme.default_font = font
	theme.default_font_size = 16
	theme.set_stylebox("normal", "Button", _style(Color.WHITE))
	theme.set_stylebox("hover", "Button", _style(Color("ffe0f2")))
	theme.set_stylebox("pressed", "Button", _style(ACCENT, TEXT, 0))
	theme.set_stylebox("hover_pressed", "Button", _style(ACCENT, TEXT, 0))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		theme.set_color(state, "Button", TEXT)
	theme.set_color("font_color", "Label", TEXT)
	theme.set_stylebox("panel", "PanelContainer", _style(Color(PANEL, 0.95), EDGE, 6))
	theme.set_stylebox("panel", "TooltipPanel", _style(PANEL))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	return theme


func _button(parent: Control, text: String, action: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _build_toolbar(root: Control) -> void:
	var panel := PanelContainer.new()
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 14)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)  # 13 buttons only just fit in 1280
	panel.add_child(row)
	var title := Label.new()
	title.text = "\u2665 cozy.exe \u2665"
	title.add_theme_color_override("font_color", Color("e0458f"))
	row.add_child(title)
	_button(row, "< Turn", func() -> void: game.turn_view(-1), "Turn the view (Q)")
	_button(row, "Turn >", func() -> void: game.turn_view(1), "Turn the view (E)")
	_button(row, "Rotate", func() -> void: game.rotate_item(), "Rotate before placing (R)")
	eraser_button = _button(row, "Remove", func() -> void: game.toggle_eraser(), "Remove things (X, or right-click)")
	eraser_button.toggle_mode = true
	# Red while on, since a tablet has no red cursor to show the mode.
	eraser_button.add_theme_stylebox_override("pressed", _style(REMOVE_RED, TEXT, 0))
	eraser_button.add_theme_stylebox_override("hover_pressed", _style(REMOVE_RED, TEXT, 0))
	eraser_button.add_theme_color_override("font_pressed_color", Color.WHITE)
	eraser_button.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	_button(row, "Undo", func() -> void: game.undo(), "Undo (Z)")
	time_button = _button(row, "Day", func() -> void: game.next_time(), "Change time of day (T)")
	time_button.custom_minimum_size.x = 90
	_button(row, "Photo", func() -> void: game.take_photo(), "Save a picture (P)")
	clear_button = _button(row, "Clear", ask_clear, "Empty the island (press twice)")
	_button(row, "Draw", func() -> void: game.open_drawing(), "Draw your own item, or edit the selected one")
	art_button = _button(row, "My art", func() -> void: show_drawings(art_button.button_pressed), "Show your drawings")
	art_button.toggle_mode = true
	music_button = _button(row, "Music", func() -> void: game.toggle_music(), "The island plays a tune")
	music_button.toggle_mode = true
	sound_button = _button(row, "Sound", func() -> void: game.toggle_sound(), "Sound on or off")
	sound_button.toggle_mode = true
	_button(row, "Keys", toggle_help, "Keyboard controls and credits (H)")


func _build_shelf(root: Control) -> void:
	shelf = PanelContainer.new()
	root.add_child(shelf)
	var pages := VBoxContainer.new()
	shelf.add_child(pages)
	grid = _page(pages)
	art_grid = _page(pages)
	for item: Dictionary in Items.LIST:
		_item_button(grid, item)
	show_drawings(false)


func _page(parent: Control) -> GridContainer:
	var page := GridContainer.new()
	page.columns = 10
	page.add_theme_constant_override("h_separation", 8)
	page.add_theme_constant_override("v_separation", 8)
	parent.add_child(page)
	return page


func _item_button(parent: Control, item: Dictionary) -> void:
	var id: String = item.id
	var b := _button(parent, item.name, func() -> void: game.select(id), item.name)
	b.toggle_mode = true
	b.icon = _blank_icon()  # holds the space above the name
	var picture := TextureRect.new()
	picture.texture = _thumbnail(b, id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.offset_top = 8
	picture.offset_bottom = -28
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.custom_minimum_size = Vector2(100, 92)
	item_buttons[id] = b


## Swaps the shelf between the built-in items and your drawings.
func show_drawings(show: bool) -> void:
	for child in art_grid.get_children():
		for id: String in item_buttons.keys():
			if item_buttons[id] == child:
				item_buttons.erase(id)
		art_grid.remove_child(child)
		child.queue_free()
	if show:
		for item: Dictionary in Items.custom:
			_item_button(art_grid, item)
		if Items.custom.is_empty():
			var hint := Label.new()
			hint.text = "No drawings yet. Press Draw to make one!"
			art_grid.add_child(hint)
	art_grid.columns = maxi(1, mini(10, Items.custom.size()))
	grid.visible = not show
	art_grid.visible = show
	art_button.set_pressed_no_signal(show)
	shelf.reset_size()
	shelf.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 14)
	shelf.grow_horizontal = Control.GROW_DIRECTION_BOTH
	shelf.grow_vertical = Control.GROW_DIRECTION_BEGIN
	refresh()


func _blank_icon() -> Texture2D:
	return ImageTexture.create_from_image(Image.create_empty(128, 128, false, Image.FORMAT_RGBA8))


## Renders a small 3D picture of an item for its button.
func _thumbnail(owner_button: Button, id: String) -> Texture2D:
	var view := SubViewport.new()
	view.size = Vector2i(128, 128)
	view.msaa_3d = Viewport.MSAA_4X
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	owner_button.add_child(view)

	var model := Items.build(id)
	model.rotation.y = 0.0 if id.begins_with("custom_") else 0.5
	view.add_child(model)
	for light in model.find_children("*", "OmniLight3D", true, false):
		light.remove_from_group("night_light")

	# Drawings are all framed alike; built-in items can say how in LIST.
	var item := {"thumb_y": 0.48, "thumb_size": 1.15} if id.begins_with("custom_") else Items.info(id)
	var flat: bool = item.get("layer") == "ground"
	var target := Vector3(0, item.get("thumb_y", 0.0 if flat else 0.32), 0)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = item.get("thumb_size", 1.55 if flat else 1.05)
	view.add_child(camera)
	camera.look_at_from_position(target + Vector3(0, 2.2, 3), target)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 25, 0)
	light.light_energy = 0.85
	view.add_child(light)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f0dcff")
	env.ambient_light_energy = 0.55
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	view.add_child(world_env)
	return view.get_texture()


func _build_message(root: Control) -> void:
	message_box = PanelContainer.new()
	message_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(message_box)
	message = Label.new()
	message_box.add_child(message)
	message_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	message_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	message_box.offset_top = 84
	message_box.modulate.a = 0.0


func toast(text: String) -> void:
	message.text = text
	message_box.reset_size()
	message_box.offset_left = -message_box.get_combined_minimum_size().x / 2.0
	message_box.offset_right = -message_box.offset_left
	if message_tween:
		message_tween.kill()
	message_box.modulate.a = 1.0
	message_tween = create_tween()
	message_tween.tween_interval(3.0)
	message_tween.tween_property(message_box, "modulate:a", 0.0, 0.6)


## Highlights whatever is currently selected.
func refresh() -> void:
	for id: String in item_buttons:
		item_buttons[id].set_pressed_no_signal(id == game.selected and not game.erasing)
	eraser_button.set_pressed_no_signal(game.erasing)
	sound_button.set_pressed_no_signal(game.sound_on)
	music_button.set_pressed_no_signal(game.music_on)
	time_button.text = game.TIMES[game.time_index].name
