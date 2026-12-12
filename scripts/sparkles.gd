extends Control
## Twinkling pixel stars and floating hearts in the sky behind the island.

const STAR := ["..#..", "..#..", "#####", "..#..", "..#.."]
const HEART := [".#.#.", "#####", "#####", ".###.", "..#.."]

var spots: Array = []
var clock := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for i in 46:
		spots.append({
			"at": Vector2(random.randf(), random.randf()),
			"art": HEART if i % 5 == 0 else STAR,
			"size": random.randi_range(2, 4),
			"phase": random.randf() * TAU,
		})


func _process(delta: float) -> void:
	clock += delta
	queue_redraw()


func _draw() -> void:
	for spot: Dictionary in spots:
		var pixel: float = spot.size
		var alpha := 0.35 + 0.55 * absf(sin(clock * 1.2 + float(spot.phase)))
		var heart: bool = spot.art == HEART
		var colour := Color(1.0, 0.6, 0.82, alpha) if heart else Color(1, 1, 1, alpha)
		var origin: Vector2 = (spot.at as Vector2) * size
		if heart:
			origin.y += sin(clock + float(spot.phase)) * 8.0
		for y in 5:
			for x in 5:
				if spot.art[y][x] == "#":
					draw_rect(Rect2(origin + Vector2(x, y) * pixel, Vector2(pixel, pixel)), colour)
