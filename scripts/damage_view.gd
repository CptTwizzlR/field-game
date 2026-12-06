extends Control
## Skadeöversikt i HUD:en (Pace 17 steg 8): en liten bild av spelarens skepp ovanifrån där
## varje del visar sitt skick – grön = hel, orange = skadad, grå = borta.
## Fören pekar uppåt i bilden.

const OK := Color(0.45, 0.82, 0.42)
const DAMAGED := Color(1.0, 0.62, 0.2)
const GONE := Color(0.3, 0.3, 0.3, 0.75)
const OUTLINE := Color(0, 0, 0, 0.7)

var ship: Node3D   ## Spelarens skepp (har .parts)
var _timer := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(62, 112)
	tooltip_text = "Skeppets delar: grön = hel, orange = skadad, grå = borta"


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.25
		queue_redraw()


func _color(part: String) -> Color:
	if ship == null or ship.parts == null:
		return OK
	match ship.parts.state(part):
		"gone":
			return GONE
		"damaged":
			return DAMAGED
	return OK


func _rect(r: Rect2, part: String) -> void:
	draw_rect(r, _color(part))
	draw_rect(r, OUTLINE, false, 1.0)


func _draw() -> void:
	var c := size / 2.0
	# Hjulen (två på varje sida)
	for z in [-30.0, 26.0]:
		_rect(Rect2(c + Vector2(-27, z), Vector2(7, 14)), "wheel_left")
		_rect(Rect2(c + Vector2(20, z), Vector2(7, 14)), "wheel_right")
	# Skrovet: fören (med spets) och aktern
	var bow := PackedVector2Array([c + Vector2(-18, -38), c + Vector2(18, -38), c + Vector2(0, -52)])
	draw_colored_polygon(bow, _color("hull_front"))
	draw_polyline(bow + PackedVector2Array([bow[0]]), OUTLINE, 1.0)
	_rect(Rect2(c + Vector2(-18, -38), Vector2(36, 38)), "hull_front")
	_rect(Rect2(c + Vector2(-18, 0), Vector2(36, 38)), "hull_back")
	# Kanonerna längs sidorna
	_rect(Rect2(c + Vector2(-22, -12), Vector2(5, 26)), "cannons_left")
	_rect(Rect2(c + Vector2(17, -12), Vector2(5, 26)), "cannons_right")
	# Roder bak
	_rect(Rect2(c + Vector2(-3, 38), Vector2(6, 10)), "rudder")
	# Seglet (tvärs över) och masten (nedre = ring, övre = prick)
	_rect(Rect2(c + Vector2(-16, -12), Vector2(32, 5)), "sail")
	draw_circle(c + Vector2(0, -9), 6.0, OUTLINE)
	draw_circle(c + Vector2(0, -9), 5.0, _color("mast_lower"))
	draw_circle(c + Vector2(0, -9), 2.5, _color("mast_upper"))
