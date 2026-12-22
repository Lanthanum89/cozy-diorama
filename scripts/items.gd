extends RefCounted
## Every decoration is built from simple shapes, so the game needs no art files.
## To add your own: add a line to LIST, then a matching branch in build().

# "ground" items are flat tiles; "object" items can sit on top of them.
# Optional keys, left out when the default is right:
#   "hops": true          it breathes and hops now and then
#   "floats": true        it bobs in the air above its tile
#   "glows": true         its colours light up at sunset and night, like the windows
#   "wanders": true       it strolls to a free tile next door and back
#   "paints": true        dragging lays a trail of it (ground tiles always do)
#   "sound": "chime"      its instrument in the island's tune: "bass", "chime", "drum",
#                         "pad" (night only) or "none" (ground tiles are "none")
#   "thumb_y": 0.32       how high the shelf picture looks (0.0 for ground tiles)
#   "thumb_size": 1.05    how much the shelf picture shows (1.55 for ground tiles)
const LIST := [
	{"id": "tree", "name": "Tree", "layer": "object", "sound": "bass", "thumb_y": 0.62, "thumb_size": 1.55},
	{"id": "blossom", "name": "Blossom", "layer": "object", "sound": "bass", "thumb_y": 0.62, "thumb_size": 1.55},
	{"id": "pine", "name": "Pine", "layer": "object", "sound": "bass", "thumb_y": 0.62, "thumb_size": 1.55},
	{"id": "bush", "name": "Bush", "layer": "object", "sound": "bass"},
	{"id": "flowers", "name": "Flowers", "layer": "object"},
	{"id": "mushroom", "name": "Mushroom", "layer": "object"},
	{"id": "rock", "name": "Rocks", "layer": "object", "sound": "drum"},
	{"id": "house", "name": "Cottage", "layer": "object", "sound": "pad", "thumb_y": 0.62, "thumb_size": 1.55},
	{"id": "fence", "name": "Fence", "layer": "object", "paints": true, "sound": "none"},
	{"id": "bench", "name": "Bench", "layer": "object", "sound": "none"},
	{"id": "lamp", "name": "Lamp", "layer": "object", "sound": "pad", "thumb_y": 0.62, "thumb_size": 1.55},
	{"id": "cat", "name": "Kitty", "layer": "object", "hops": true, "sound": "drum"},
	{"id": "bunny", "name": "Bunny", "layer": "object", "hops": true, "sound": "drum"},
	{"id": "duck", "name": "Ducky", "layer": "object", "hops": true, "sound": "drum"},
	{"id": "girl", "name": "Gamer", "layer": "object", "hops": true, "sound": "drum", "thumb_y": 0.47},
	{"id": "computer", "name": "PC", "layer": "object", "sound": "pad", "thumb_y": 0.47},
	{"id": "arcade", "name": "Arcade", "layer": "object", "sound": "pad", "thumb_y": 0.62, "thumb_size": 1.55},
	{"id": "boba", "name": "Boba", "layer": "object", "thumb_y": 0.47},
	{"id": "path", "name": "Path", "layer": "ground"},
	{"id": "water", "name": "Pond", "layer": "ground"},
]

# What a drawing can do, ticked in the drawing panel: key -> button label.
const BEHAVIOURS := {"hops": "Hops", "floats": "Floats", "glows": "Glows", "wanders": "Wanders"}
# Instruments for the island's tune: key -> button label. Music.INSTRUMENTS makes them.
const SOUNDS := {"bass": "Bass", "chime": "Chime", "drum": "Drum", "pad": "Pad", "none": "None"}

const LEAF := Color("9be3d0")
const LEAF_DARK := Color("6cc4c0")
const PINK := Color("ffa6d5")
const PINK_DARK := Color("f56cb4")
const CREAM := Color("fff0f7")
const WOOD := Color("d99ab8")
const WOOD_DARK := Color("a8679a")
const RED := Color("ff8a8a")
const YELLOW := Color("ffe083")
const LILAC := Color("bfa2ff")
const STONE := Color("c4bbe6")
const WATER := Color("8fd8ff")
const INK := Color("3d2352")
const WHITE := Color("fffdf8")
const ORANGE := Color("ffb468")
const SKIN := Color("ffdfcc")

static var custom: Array = []  # your drawings: {"id", "name", "layer", "pixels"}
static var _materials := {}
static var _glow: StandardMaterial3D
static var _glowing := {}  # colour -> a material in that colour that glows like _glow


static func info(id: String) -> Dictionary:
	for item: Dictionary in LIST:
		if item.id == id:
			return item
	for item: Dictionary in custom:
		if item.id == id:
			return item
	return {}


## Does dragging lay a trail of this item, like a path or a fence?
static func paints(id: String) -> bool:
	var item := info(id)
	return item.get("layer") == "ground" or item.get("paints", false)


## Does this item have one of the optional true-or-false keys, such as "hops"?
static func does(id: String, what: String) -> bool:
	return ticked(info(id), what)


## Which instrument plays this item in the tune. Chime unless it says otherwise,
## and ground tiles are silent.
static func instrument(id: String) -> String:
	var item := info(id)
	var chosen: Variant = item.get("sound")
	if chosen is String and SOUNDS.has(chosen):
		return chosen
	return "none" if item.is_empty() or item.get("layer") == "ground" else "chime"


## True only for a real true, so "hops": "yes" in a hand-edited file means no.
static func ticked(entry: Dictionary, what: String) -> bool:
	var value: Variant = entry.get(what)
	return value is bool and value


static func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		_materials[color] = m
	return _materials[color]


## Shared by windows and lamps so they can all light up at night.
static func glow_material() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.albedo_color = Color("ffeaa6")
		_glow.emission_enabled = true
		_glow.emission = Color("ffcf6b")
		_glow.emission_energy_multiplier = 0.1
	return _glow


## Sets how brightly every glowing thing shines, for the time of day.
static func set_glow(energy: float) -> void:
	glow_material().emission_energy_multiplier = energy
	for m: StandardMaterial3D in _glowing.values():
		m.emission_energy_multiplier = energy


static func _glowing_material(color: Color) -> StandardMaterial3D:
	if not _glowing.has(color):
		var m: StandardMaterial3D = material(color).duplicate()
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow_material().emission_energy_multiplier
		_glowing[color] = m
	return _glowing[color]


## Swaps every plain colour in a model for a glowing one.
static func _make_glow(model: Node3D) -> void:
	for part: Node in model.find_children("*", "MeshInstance3D", true, false):
		var m: Material = (part as MeshInstance3D).material_override
		if m in _materials.values():
			(part as MeshInstance3D).material_override = _glowing_material((m as StandardMaterial3D).albedo_color)


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material(color)
	node.position = pos
	parent.add_child(node)
	return node


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, pos, color)


static func ball(parent: Node3D, radius: float, pos: Vector3, color: Color, squash := Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 20
	mesh.rings = 10
	var node := _add(parent, mesh, pos, color)
	node.scale = squash
	return node


static func tube(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3, color: Color, sides := 16) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return _add(parent, mesh, pos, color)


static func _eyes(parent: Node3D, y: float, z: float, spread: float) -> void:
	for side: float in [-1.0, 1.0]:
		# Tall anime eyes with a little white shine.
		ball(parent, 0.034, Vector3(side * spread, y, z), INK, Vector3(1, 1.35, 1))
		ball(parent, 0.012, Vector3(side * spread + 0.012, y + 0.018, z + 0.032), WHITE)
		ball(parent, 0.03, Vector3(side * (spread + 0.055), y - 0.05, z - 0.015), PINK_DARK, Vector3(1, 0.6, 0.5))


## Turns a drawing into a chunky little standee, one block per pixel.
static func _build_drawing(parent: Node3D, pixels: Array) -> void:
	const PIXEL := 0.03
	var lowest := 0
	for i in pixels.size():
		if pixels[i] != "":
			lowest = maxi(lowest, i / 32)
	var block := BoxMesh.new()
	block.size = Vector3(PIXEL, PIXEL, 0.14)
	var by_colour := {}
	for i in pixels.size():
		var hex: String = pixels[i]
		if hex == "":
			continue
		if not by_colour.has(hex):
			by_colour[hex] = SurfaceTool.new()
		var at := Vector3((i % 32 - 15.5) * PIXEL, (lowest - i / 32 + 0.5) * PIXEL, 0)
		(by_colour[hex] as SurfaceTool).append_from(block, 0, Transform3D(Basis(), at))
	for hex: String in by_colour:
		_add(parent, (by_colour[hex] as SurfaceTool).commit(), Vector3.ZERO, Color(hex))


static func build(id: String) -> Node3D:
	var n := Node3D.new()
	n.name = id
	if id.begins_with("custom_"):
		_build_drawing(n, info(id).get("pixels", []))
	else:
		_build_shape(n, id)
	if does(id, "glows"):
		_make_glow(n)
	return n


## Slow round puffs that grow, drift and shrink away. They are solid rather than
## see-through, so they get outlines and flat colours like everything else.
static func _smoke(parent: Node3D, pos: Vector3) -> void:
	var puffs := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.09
	mesh.height = 0.18
	mesh.radial_segments = 10
	mesh.rings = 5
	puffs.mesh = mesh
	puffs.material_override = material(WHITE)
	puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puffs.position = pos
	puffs.amount = 4
	puffs.lifetime = 3.6
	puffs.direction = Vector3(0.25, 1, 0)
	puffs.spread = 8.0
	puffs.gravity = Vector3(0.03, 0, 0)
	puffs.initial_velocity_min = 0.17
	puffs.initial_velocity_max = 0.22
	var size := Curve.new()
	size.add_point(Vector2(0.0, 0.3))
	size.add_point(Vector2(0.45, 1.0))
	size.add_point(Vector2(1.0, 0.0))
	puffs.scale_amount_curve = size
	parent.add_child(puffs)


## A post in the middle of the tile, with a post and half a rail out towards each
## direction in arms, so straight runs, corners and crossings all join up.
static func build_fence(n: Node3D, arms: Array) -> void:
	_fence_post(n, 0.0)
	for arm: Vector2i in arms:
		var side := Node3D.new()
		side.rotation.y = -Vector2(arm).angle()
		n.add_child(side)
		_fence_post(side, 0.36)
		for y: float in [0.13, 0.28]:
			box(side, Vector3(0.5, 0.06, 0.05), Vector3(0.25, y, 0), CREAM.darkened(0.08))


static func _fence_post(parent: Node3D, x: float) -> void:
	box(parent, Vector3(0.12, 0.38, 0.09), Vector3(x, 0.19, 0), CREAM)
	ball(parent, 0.065, Vector3(x, 0.39, 0), CREAM, Vector3(1, 1, 0.7))


static func _build_shape(n: Node3D, id: String) -> void:
	match id:
		"tree", "blossom":
			var main_color := LEAF if id == "tree" else PINK
			var shade := LEAF_DARK if id == "tree" else PINK_DARK
			tube(n, 0.08, 0.12, 0.55, Vector3(0, 0.27, 0), WOOD)
			ball(n, 0.38, Vector3(0, 0.82, 0), main_color)
			ball(n, 0.25, Vector3(-0.25, 0.65, 0.08), shade)
			ball(n, 0.23, Vector3(0.26, 0.7, -0.05), main_color)
			ball(n, 0.2, Vector3(0.05, 1.14, 0.02), main_color)
		"pine":
			tube(n, 0.08, 0.1, 0.3, Vector3(0, 0.15, 0), WOOD_DARK)
			tube(n, 0.0, 0.42, 0.5, Vector3(0, 0.48, 0), LEAF_DARK)
			tube(n, 0.0, 0.34, 0.45, Vector3(0, 0.75, 0), LEAF_DARK.lightened(0.08))
			tube(n, 0.0, 0.25, 0.4, Vector3(0, 1.02, 0), LEAF_DARK.lightened(0.16))
		"bush":
			ball(n, 0.25, Vector3(0, 0.18, 0), LEAF)
			ball(n, 0.19, Vector3(-0.22, 0.12, 0.08), LEAF_DARK)
			ball(n, 0.18, Vector3(0.22, 0.12, 0.04), LEAF_DARK)
			for p: Vector3 in [Vector3(-0.08, 0.37, 0.14), Vector3(0.15, 0.3, 0.17), Vector3(-0.27, 0.22, 0.2)]:
				ball(n, 0.04, p, RED)
		"flowers":
			var petals: Array[Color] = [PINK, YELLOW, LILAC, WHITE, RED]
			var spots: Array[Vector3] = [
				Vector3(-0.25, 0.24, -0.15), Vector3(0.18, 0.3, -0.24), Vector3(0.02, 0.2, 0.08),
				Vector3(-0.18, 0.17, 0.27), Vector3(0.27, 0.22, 0.2),
			]
			for i in spots.size():
				var p := spots[i]
				tube(n, 0.015, 0.015, p.y, Vector3(p.x, p.y / 2.0, p.z), LEAF_DARK, 6)
				for k in 5:
					var a := TAU * k / 5.0
					ball(n, 0.05, p + Vector3(cos(a) * 0.06, 0, sin(a) * 0.06), petals[i], Vector3(1, 0.5, 1))
				ball(n, 0.035, p + Vector3(0, 0.025, 0), ORANGE if petals[i] == YELLOW else YELLOW)
		"mushroom":
			for m: Array in [[Vector3(-0.08, 0, 0), 1.0], [Vector3(0.25, 0, 0.18), 0.55]]:
				var shroom := Node3D.new()
				shroom.position = m[0]
				shroom.scale = Vector3.ONE * float(m[1])
				n.add_child(shroom)
				tube(shroom, 0.1, 0.14, 0.35, Vector3(0, 0.17, 0), CREAM)
				ball(shroom, 0.28, Vector3(0, 0.38, 0), RED, Vector3(1, 0.7, 1))
				for p: Vector3 in [Vector3(0, 0.575, 0), Vector3(0.17, 0.5, 0.12), Vector3(-0.19, 0.49, 0.08), Vector3(0.02, 0.48, -0.2)]:
					ball(shroom, 0.05, p, WHITE, Vector3(1, 0.6, 1))
				_eyes(shroom, 0.22, 0.125, 0.045)
		"rock":
			ball(n, 0.27, Vector3(-0.07, 0.13, 0), STONE, Vector3(1.1, 0.75, 1))
			ball(n, 0.16, Vector3(0.24, 0.08, 0.12), STONE.darkened(0.1), Vector3(1, 0.75, 1))
			ball(n, 0.09, Vector3(0.08, 0.05, 0.3), STONE.lightened(0.15))
		"house":
			box(n, Vector3(0.75, 0.55, 0.65), Vector3(0, 0.275, 0), CREAM)
			var roof := PrismMesh.new()
			roof.size = Vector3(0.92, 0.45, 0.82)
			_add(n, roof, Vector3(0, 0.775, 0), PINK_DARK)
			box(n, Vector3(0.12, 0.3, 0.12), Vector3(0.22, 0.88, -0.15), WOOD_DARK)
			_smoke(n, Vector3(0.22, 1.05, -0.15))
			box(n, Vector3(0.18, 0.3, 0.03), Vector3(-0.14, 0.15, 0.33), WOOD)
			ball(n, 0.02, Vector3(-0.09, 0.15, 0.355), YELLOW)
			box(n, Vector3(0.2, 0.2, 0.02), Vector3(0.18, 0.31, 0.33), WOOD_DARK)
			box(n, Vector3(0.15, 0.15, 0.03), Vector3(0.18, 0.31, 0.335), WHITE).material_override = glow_material()
			box(n, Vector3(0.02, 0.2, 0.22), Vector3(0.38, 0.31, 0), WHITE).material_override = glow_material()
		"fence":
			build_fence(n, [Vector2i.LEFT, Vector2i.RIGHT])
		"bench":
			for x: float in [-0.3, 0.3]:
				box(n, Vector3(0.07, 0.22, 0.26), Vector3(x, 0.11, 0), WOOD_DARK)
				box(n, Vector3(0.06, 0.3, 0.05), Vector3(x, 0.36, -0.13), WOOD_DARK)
			box(n, Vector3(0.8, 0.07, 0.33), Vector3(0, 0.25, 0), WOOD)
			box(n, Vector3(0.8, 0.14, 0.05), Vector3(0, 0.45, -0.14), WOOD)
			ball(n, 0.1, Vector3(0.22, 0.34, -0.03), LILAC, Vector3(1, 0.65, 1))
		"lamp":
			tube(n, 0.1, 0.14, 0.08, Vector3(0, 0.04, 0), INK.lightened(0.2))
			tube(n, 0.03, 0.035, 0.85, Vector3(0, 0.47, 0), INK.lightened(0.2))
			ball(n, 0.15, Vector3(0, 0.98, 0), WHITE).material_override = glow_material()
			tube(n, 0.04, 0.17, 0.1, Vector3(0, 1.13, 0), INK.lightened(0.2))
			var light := OmniLight3D.new()
			light.position = Vector3(0, 0.95, 0.2)
			light.light_color = Color("ffb060")
			light.light_energy = 0.9
			light.omni_range = 3.0
			light.omni_attenuation = 1.2
			light.add_to_group("night_light")
			light.visible = false
			n.add_child(light)
		"cat":
			ball(n, 0.2, Vector3(0, 0.18, -0.05), ORANGE, Vector3(1, 0.95, 1.1))
			ball(n, 0.19, Vector3(0, 0.45, 0.06), ORANGE)
			for side: float in [-1.0, 1.0]:
				tube(n, 0.0, 0.075, 0.14, Vector3(side * 0.11, 0.63, 0.05), ORANGE, 8).rotation.z = -side * 0.3
				ball(n, 0.06, Vector3(side * 0.09, 0.05, 0.15), CREAM)
			ball(n, 0.085, Vector3(0, 0.4, 0.2), CREAM, Vector3(1.3, 0.8, 0.8))
			ball(n, 0.022, Vector3(0, 0.43, 0.275), PINK_DARK)
			_eyes(n, 0.49, 0.235, 0.075)
			for i in 5:
				ball(n, 0.055, Vector3(0.1 + sin(i * 0.5) * 0.14, 0.08 + i * 0.065, -0.27), ORANGE if i < 4 else CREAM)
		"bunny":
			ball(n, 0.2, Vector3(0, 0.19, -0.05), WHITE)
			ball(n, 0.18, Vector3(0, 0.44, 0.06), WHITE)
			for side: float in [-1.0, 1.0]:
				var ear := ball(n, 0.065, Vector3(side * 0.085, 0.7, 0.03), WHITE, Vector3(1, 2.5, 0.7))
				ear.rotation.z = -side * 0.2
				var inner := ball(n, 0.035, Vector3(side * 0.085, 0.7, 0.07), PINK, Vector3(1, 3.0, 0.5))
				inner.rotation.z = -side * 0.2
				ball(n, 0.065, Vector3(side * 0.1, 0.05, 0.12), WHITE, Vector3(1, 0.8, 1.5))
			ball(n, 0.022, Vector3(0, 0.42, 0.24), PINK_DARK)
			_eyes(n, 0.48, 0.22, 0.072)
			ball(n, 0.08, Vector3(0, 0.17, -0.26), CREAM)
		"duck":
			ball(n, 0.2, Vector3(0, 0.17, -0.04), YELLOW, Vector3(1, 0.8, 1.2))
			ball(n, 0.15, Vector3(0, 0.4, 0.1), YELLOW)
			ball(n, 0.065, Vector3(0, 0.37, 0.26), ORANGE, Vector3(1.2, 0.5, 1.2))
			for side: float in [-1.0, 1.0]:
				ball(n, 0.025, Vector3(side * 0.065, 0.45, 0.23), INK)
				ball(n, 0.1, Vector3(side * 0.18, 0.2, -0.06), YELLOW.darkened(0.08), Vector3(0.4, 0.7, 1.2))
			tube(n, 0.0, 0.08, 0.15, Vector3(0, 0.25, -0.27), YELLOW, 8).rotation.x = -0.9
		"girl":
			for side: float in [-1.0, 1.0]:
				tube(n, 0.04, 0.04, 0.2, Vector3(side * 0.07, 0.1, 0), SKIN, 8)
				ball(n, 0.055, Vector3(side * 0.07, 0.03, 0.03), PINK_DARK, Vector3(1, 0.6, 1.4))
				ball(n, 0.04, Vector3(side * 0.17, 0.34, 0.02), SKIN)
				ball(n, 0.1, Vector3(side * 0.31, 0.5, -0.04), LILAC, Vector3(0.8, 2.0, 0.8)).rotation.z = side * 0.25
				ball(n, 0.05, Vector3(side * 0.25, 0.7, -0.02), PINK_DARK)
				ball(n, 0.075, Vector3(side * 0.245, 0.62, 0.03), PINK, Vector3(0.6, 1.2, 1.2))
			tube(n, 0.08, 0.19, 0.24, Vector3(0, 0.31, 0), PINK)
			ball(n, 0.035, Vector3(0, 0.4, 0.11), WHITE)
			ball(n, 0.23, Vector3(0, 0.62, 0), SKIN)
			ball(n, 0.25, Vector3(0, 0.66, -0.05), LILAC)
			for x: float in [-0.13, 0.0, 0.13]:
				ball(n, 0.09, Vector3(x, 0.79, 0.13), LILAC, Vector3(1, 0.7, 0.9))
			box(n, Vector3(0.42, 0.04, 0.05), Vector3(0, 0.915, -0.02), PINK_DARK)
			for side: float in [-1.0, 1.0]:
				box(n, Vector3(0.04, 0.24, 0.05), Vector3(side * 0.225, 0.8, -0.01), PINK_DARK).rotation.z = side * 0.3
			_eyes(n, 0.62, 0.21, 0.08)
			box(n, Vector3(0.04, 0.015, 0.01), Vector3(0, 0.535, 0.215), PINK_DARK)
			for part: Node3D in n.get_children():
				part.position *= 1.25
				part.scale *= 1.25
		"computer":
			box(n, Vector3(0.8, 0.06, 0.45), Vector3(0, 0.36, 0), PINK)
			for x: float in [-0.35, 0.35]:
				box(n, Vector3(0.05, 0.34, 0.38), Vector3(x, 0.17, 0), WHITE)
			box(n, Vector3(0.46, 0.36, 0.22), Vector3(0, 0.6, -0.08), CREAM)
			box(n, Vector3(0.36, 0.26, 0.02), Vector3(0, 0.61, 0.035), INK)
			box(n, Vector3(0.32, 0.22, 0.02), Vector3(0, 0.61, 0.042), WHITE).material_override = glow_material()
			box(n, Vector3(0.36, 0.03, 0.13), Vector3(-0.04, 0.405, 0.13), LILAC)
			ball(n, 0.035, Vector3(0.25, 0.41, 0.14), PINK_DARK, Vector3(1, 0.7, 1.3))
			ball(n, 0.06, Vector3(0.31, 0.45, -0.08), YELLOW)
		"arcade":
			box(n, Vector3(0.52, 0.66, 0.44), Vector3(0, 0.33, 0), LILAC)
			box(n, Vector3(0.52, 0.42, 0.34), Vector3(0, 0.87, -0.05), LILAC)
			box(n, Vector3(0.4, 0.3, 0.02), Vector3(0, 0.86, 0.125), INK)
			box(n, Vector3(0.34, 0.24, 0.02), Vector3(0, 0.86, 0.132), WHITE).material_override = glow_material()
			box(n, Vector3(0.56, 0.15, 0.42), Vector3(0, 1.16, -0.02), PINK_DARK)
			box(n, Vector3(0.52, 0.06, 0.2), Vector3(0, 0.66, 0.22), PINK)
			tube(n, 0.012, 0.012, 0.09, Vector3(-0.12, 0.73, 0.24), INK, 6)
			ball(n, 0.04, Vector3(-0.12, 0.79, 0.24), RED)
			for x: float in [0.06, 0.16]:
				ball(n, 0.03, Vector3(x, 0.7, 0.26), YELLOW)
			for x: float in [-0.27, 0.27]:
				box(n, Vector3(0.02, 0.5, 0.1), Vector3(x, 0.45, 0), PINK)
		"boba":
			tube(n, 0.27, 0.2, 0.55, Vector3(0, 0.28, 0), Color("f0c3a8"))
			tube(n, 0.285, 0.285, 0.06, Vector3(0, 0.58, 0), PINK)
			ball(n, 0.24, Vector3(0, 0.59, 0), WHITE, Vector3(1, 0.45, 1))
			tube(n, 0.035, 0.035, 0.42, Vector3(0.08, 0.83, 0), PINK_DARK, 8).rotation.z = -0.25
			for x: float in [-0.13, -0.02, 0.09, 0.16]:
				ball(n, 0.042, Vector3(x, 0.09 + absf(x) * 0.3, 0.215), INK)
			_eyes(n, 0.34, 0.245, 0.08)
		"path":
			box(n, Vector3(1.0, 0.03, 1.0), Vector3(0, 0.015, 0), Color("fff1c9"))
			for p: Vector3 in [Vector3(-0.22, 0.03, -0.2), Vector3(0.2, 0.03, -0.05), Vector3(-0.08, 0.03, 0.24), Vector3(0.28, 0.03, 0.3)]:
				tube(n, 0.13, 0.15, 0.03, p, Color("ffbcd9"), 9)
		"water":
			box(n, Vector3(1.0, 0.04, 1.0), Vector3(0, 0.02, 0), WATER)
			box(n, Vector3(0.24, 0.01, 0.04), Vector3(-0.18, 0.045, -0.2), WHITE)
			box(n, Vector3(0.16, 0.01, 0.04), Vector3(0.2, 0.045, 0.18), WHITE)
