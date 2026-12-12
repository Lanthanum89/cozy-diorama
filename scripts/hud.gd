extends CanvasLayer
## The toolbar on top, the decoration shelf at the bottom, and little messages.

const Items = preload("res://scripts/items.gd")

const PANEL := Color("fff0fa")
const ACCENT := Color("ff9fd2")
const TEXT := Color("4b2a66")
const EDGE := Color("7a4a9e")
const PIXEL_FONT = preload("res://fonts/pixel.fnt")

var game: Node3D

var item_buttons := {}
var time_button: Button
var eraser_button: Button
var message: Label
var message_box: PanelContainer
var message_tween: Tween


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


## Square corners, a chunky border and a hard shadow, like an old desktop.
func _style(color: Color, border := EDGE, shadow := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.anti_aliasing = false
	s.set_content_margin_all(8)
	s.content_margin_left = 10
	s.content_margin_right = 10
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
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var title := Label.new()
	title.text = "\u2665 cozy.exe \u2665"
	title.add_theme_color_override("font_color", Color("e0458f"))
	row.add_child(title)
	_button(row, "< Turn", func() -> void: game.turn_view(-1), "Turn the view (Q)")
	_button(row, "Turn >", func() -> void: game.turn_view(1), "Turn the view (E)")
	_button(row, "Rotate", func() -> void: game.rotate_item(), "Rotate before placing (R)")
	eraser_button = _button(row, "Eraser", func() -> void: game.toggle_eraser(), "Remove things (X, or right-click)")
	eraser_button.toggle_mode = true
	_button(row, "Undo", func() -> void: game.undo(), "Undo (Z)")
	time_button = _button(row, "Day", func() -> void: game.next_time(), "Change time of day (T)")
	time_button.custom_minimum_size.x = 90
	_button(row, "Photo", func() -> void: game.take_photo(), "Save a picture (P)")
	_button(row, "Clear", func() -> void: game.clear_all(), "Empty the island (you can undo)")


func _build_shelf(root: Control) -> void:
	var panel := PanelContainer.new()
	root.add_child(panel)
	var grid := GridContainer.new()
	grid.columns = 10
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	panel.add_child(grid)
	for item: Dictionary in Items.LIST:
		var id: String = item.id
		var b := _button(grid, item.name, func() -> void: game.select(id), item.name)
		b.toggle_mode = true
		b.icon = _thumbnail(id)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.custom_minimum_size = Vector2(100, 92)
		item_buttons[id] = b
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 14)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Renders a small 3D picture of an item for its button.
func _thumbnail(id: String) -> Texture2D:
	var view := SubViewport.new()
	view.size = Vector2i(66, 66)  # small on purpose: pixel icons
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)

	var model := Items.build(id)
	model.rotation.y = 0.5
	view.add_child(model)
	for light in model.find_children("*", "OmniLight3D", true, false):
		light.remove_from_group("night_light")

	var flat: bool = Items.info(id).layer == "ground"
	var tall := id in ["tree", "blossom", "pine", "lamp", "house", "arcade"]
	var target := Vector3(0, 0.62 if tall else (0.0 if flat else (0.47 if id in ["girl", "computer", "boba"] else 0.32)), 0)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.55 if tall or flat else 1.05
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
	time_button.text = game.TIMES[game.time_index].name
