extends ColorRect
## Who made the game, and the licence notices that have to go out with every copy of it.
## The notices come from Godot itself, so they always match the version it was built with.

const TITLE := "Cozy Diorama"
const MAKER := "Made by Lanthanum89, with Godot"

var words: RichTextLabel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.2, 0.08, 0.3, 0.6)  # also stops clicks reaching the island
	visible = false

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	for line: String in [TITLE, MAKER]:
		var label := Label.new()
		label.text = line
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)

	words = RichTextLabel.new()
	words.custom_minimum_size = Vector2(900, 540)
	# The pixel font has capitals only, which is no way to read a licence.
	words.add_theme_font_override("normal_font", ThemeDB.fallback_font)
	words.add_theme_color_override("default_color", Color("4b2a66"))
	words.gui_input.connect(_drag)
	column.add_child(words)

	var close := Button.new()
	close.text = "Close"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(120, 54)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func() -> void: visible = false)
	column.add_child(close)


func open() -> void:
	if words.text.is_empty():
		words.text = notices()
	words.scroll_to_line(0)
	visible = true


## Godot's own licence, then everything built into it.
static func notices() -> String:
	var text := "This game uses Godot Engine, available under the following license:\n\n"
	text += Engine.get_license_text() + "\n\nGodot includes these parts:\n\n"
	for part: Dictionary in Engine.get_copyright_info():
		text += str(part.name) + "\n"
		for piece: Dictionary in part.parts:
			for holder: String in piece.copyright:
				text += "    (c) " + holder + "\n"
			text += "    License: " + str(piece.license) + "\n"
		text += "\n"
	var licences := Engine.get_license_info()
	for licence: String in licences:
		text += "----------\n" + licence + "\n\n" + str(licences[licence]) + "\n\n"
	return text


## Scrolls with a finger, or by dragging with the mouse.
func _drag(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		words.get_v_scroll_bar().value -= event.relative.y


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.pressed and event.keycode == KEY_ESCAPE:
		visible = false
		get_viewport().set_input_as_handled()
