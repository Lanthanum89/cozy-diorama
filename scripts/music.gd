extends Node3D
## The island plays a tune. A playhead sweeps the columns in a loop, and each thing
## it reaches sounds: its row sets the note and its kind sets the instrument (the
## "sound" key in Items.LIST). Every sound is made here in code.

const Items = preload("res://scripts/items.gd")

# Tune by ear here.
# One note per row, lowest row first, in semitones above the instrument's own note.
# A major pentatonic scale, so nothing placed anywhere can clash.
const SCALE := [0, 2, 4, 7, 9, 12, 14, 16, 19]
const STEP := 0.45  # seconds per column by day and at sunset
const NIGHT_STEP := 0.6  # slower at night
const NIGHT_QUIETER := -4.0  # dB
const INSTRUMENTS := {
	"bass": {"hz": 65.41, "db": -6.0},  # C2, two octaves down
	"chime": {"hz": 523.25, "db": -15.0},  # C5
	"drum": {"hz": 130.81, "db": -9.0},  # C3, a soft pitched drum
	"pad": {"hz": 261.63, "db": -17.0},  # C4, only at night
}
const RATE := 22050
const VOICES := 16

var game: Node3D
var playing := false
var heard := not OS.has_feature("web")  # browsers stay silent until the first tap
var column := -1
var wait := 0.0
var highlight: MeshInstance3D
var waves := {}
var players: Array[AudioStreamPlayer] = []
var next_player := 0


func _ready() -> void:
	for kind: String in INSTRUMENTS:
		waves[kind] = make_wave(kind)
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		players.append(player)
	highlight = Items.box(self, Vector3(0.98, 0.02, game.GRID - 0.02), Vector3(0, 0.06, 0), Color.WHITE)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 0.92, 0.97, 0.3)
	highlight.material_override = m
	highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	highlight.visible = false


func play(on: bool) -> void:
	playing = on
	column = -1
	wait = 0.0
	highlight.visible = false


func _process(delta: float) -> void:
	if not playing or not heard:
		return
	wait -= delta
	if wait > 0.0:
		return
	var night: bool = game.TIMES[game.time_index].night
	# Carrying the remainder over keeps the beat steady at any frame rate. After a long
	# pause, such as a hidden browser tab, start afresh rather than rattle off what was missed.
	var step := NIGHT_STEP if night else STEP
	wait = wait + step if wait > -step else step
	column = (column + 1) % game.GRID
	highlight.visible = true
	highlight.position.x = column - game.HALF
	var found := notes(game.placed.object, game.wanderers, column, night)
	for note: Dictionary in found:
		_sound(note.instrument, note.row, night, found.size())
		_bounce(game.nodes.object.get(note.home))


## What sounds in one column: [{"home", "instrument", "row"}], skipping silent things
## and, by day, the night pads. A wanderer sounds where it is standing.
static func notes(objects: Dictionary, wanderers: Dictionary, at_column: int, night: bool) -> Array:
	var found: Array = []
	for home: Vector2i in objects:
		var cell: Vector2i = wanderers[home].at if wanderers.has(home) else home
		if cell.x != at_column:
			continue
		var kind := Items.instrument(objects[home].id)
		if kind == "none" or (kind == "pad" and not night):
			continue
		found.append({"home": home, "instrument": kind, "row": cell.y})
	return found


## How much to speed up an instrument's own note for a row. The last row (where the
## starter fences stand) is lowest, the first row (by the arcade) highest.
static func pitch(row: int) -> float:
	return pow(2.0, SCALE[SCALE.size() - 1 - row] / 12.0)


func _sound(kind: String, row: int, night: bool, together: int) -> void:
	var player := players[next_player]
	next_player = (next_player + 1) % players.size()
	player.stream = waves[kind]
	player.pitch_scale = pitch(row)
	player.volume_db = INSTRUMENTS[kind].db + (NIGHT_QUIETER if night else 0.0) - (4.0 if together > 3 else 0.0)
	player.play()


## A small squash and stretch as a thing sounds. It scales, so it doesn't fight hopping.
func _bounce(node: Node3D) -> void:
	if node == null or not node.scale.is_equal_approx(Vector3.ONE):
		return
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3(0.94, 1.1, 0.94), 0.08)
	tween.tween_property(node, "scale", Vector3.ONE, 0.18)


## One note of an instrument at its own pitch, as 16-bit sound.
static func make_wave(kind: String) -> AudioStreamWAV:
	var hz: float = INSTRUMENTS[kind].hz
	var length: float = {"bass": 1.0, "chime": 1.4, "drum": 0.3, "pad": 2.6}[kind]
	var count := int(RATE * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var noise := RandomNumberGenerator.new()
	noise.seed = 3
	for i in count:
		var t := float(i) / RATE
		var s := 0.0
		match kind:
			"bass":
				s = (sin(TAU * hz * t) + 0.25 * sin(TAU * 2.0 * hz * t)) * minf(1.0, t / 0.02) * exp(-t * 3.0) * 0.6
			"chime":
				s = (sin(TAU * hz * t) + 0.35 * sin(TAU * 2.76 * hz * t) * exp(-t * 6.0)) * minf(1.0, t / 0.004) * exp(-t * 3.5) * 0.45
			"drum":
				phase += TAU * hz * (1.0 + 1.5 * exp(-t * 40.0)) / RATE
				s = (sin(phase) * exp(-t * 14.0) + noise.randf_range(-1.0, 1.0) * exp(-t * 60.0) * 0.2) * 0.7
			"pad":
				var swell := smoothstep(0.0, 0.5, t) * smoothstep(length, length - 0.8, t)
				s = (sin(TAU * hz * t) + sin(TAU * hz * 1.004 * t) + 0.5 * sin(TAU * 2.0 * hz * 0.998 * t)) / 2.5 * swell * 0.5
		data.encode_s16(i * 2, clampi(int(s * 32767.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
