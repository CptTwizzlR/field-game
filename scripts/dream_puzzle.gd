extends Control
## Drömpusslet i loggboken (Pace 25 steg 7): en stor bild ur Drömmarens dröm, delad i
## Balance.DREAM_SHARD_COUNT bitar. Varje drömskärva man hittar fyller i en bit (i en
## seedad ordning); resten är dimma. Platshållarbild tills en riktig finns: en natt under
## havet där Drömmaren – ett stort, runt, mjukt djur – sover bland stjärnor och bubblor.

const COLS := 4
const ROWS := 3

var picture: Texture2D = null   ## Riktig bild när den finns (annars ritas platshållaren)
var _order: Array = []          # bitarnas ordning (index), seedad
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := SeededRandom.make("dream_puzzle")
	for i in COLS * ROWS:
		_order.append(i)
	SeededRandom.shuffle(_order, rng)


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_time += delta
		queue_redraw()


## Bitar som är ifyllda (index i rutnätet).
func revealed() -> Array:
	return _order.slice(0, clampi(Game.dream_shards, 0, _order.size()))


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.1, 0.11, 0.22)
	frame.set_corner_radius_all(int(14 * UiTheme.S))
	frame.border_color = Color(UiTheme.DIM, 0.6)
	frame.set_border_width_all(int(3 * UiTheme.S))
	draw_style_box(frame, rect)
	var inner := rect.grow(-8.0 * UiTheme.S)
	var shown := revealed()
	var cell := inner.size / Vector2(COLS, ROWS)
	# Hela bilden ritas, och dimma läggs över bitarna som inte är hittade
	if picture:
		draw_texture_rect(picture, inner, false)
	else:
		_draw_dream(inner)
	for i in COLS * ROWS:
		var r := Rect2(inner.position + Vector2(i % COLS, i / COLS) * cell, cell)
		if not shown.has(i):
			draw_rect(r.grow(-1.0), Color(0.42, 0.42, 0.55))
			# Mjuk, långsamt böljande dimma på biten
			for k in 3:
				var c := r.get_center() + Vector2(sin(_time * 0.5 + i + k * 2.0), cos(_time * 0.4 + i * 1.3 + k)) * cell * 0.1
				draw_circle(c, minf(cell.x, cell.y) * 0.3, Color(0.62, 0.62, 0.75, 0.35))
	# Tunna linjer mellan bitarna
	for x in range(1, COLS):
		var px := inner.position.x + cell.x * x
		draw_line(Vector2(px, inner.position.y), Vector2(px, inner.end.y), Color(0, 0, 0, 0.35), 2.0)
	for y in range(1, ROWS):
		var py := inner.position.y + cell.y * y
		draw_line(Vector2(inner.position.x, py), Vector2(inner.end.x, py), Color(0, 0, 0, 0.35), 2.0)


## Platshållarbilden: natthimmel som blir hav, stjärnor, en måne och Drömmaren som sover.
func _draw_dream(r: Rect2) -> void:
	var top := Color(0.14, 0.16, 0.36)
	var deep := Color(0.1, 0.24, 0.38)
	for k in 12:  # mjuk övergång uppifrån och ned
		var y := r.position.y + r.size.y * k / 12.0
		draw_rect(Rect2(r.position.x, y, r.size.x, r.size.y / 12.0 + 1.0), top.lerp(deep, k / 11.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 26:
		var p := r.position + Vector2(rng.randf(), rng.randf() * 0.45) * r.size
		draw_circle(p, rng.randf_range(1.0, 2.4) * UiTheme.S, Color(1, 0.95, 0.8, 0.8))
	draw_circle(r.position + r.size * Vector2(0.83, 0.18), r.size.y * 0.09, UiTheme.GOLD)
	# Drömmaren: en stor rund kropp, en liten fena och ett slutet, nöjt öga
	var body := r.position + r.size * Vector2(0.45, 0.66)
	var w := r.size.x * 0.3
	var h := r.size.y * 0.22
	var pts := PackedVector2Array()
	for k in 32:
		var a := TAU * k / 32.0
		pts.append(body + Vector2(cos(a) * w, sin(a) * h))
	draw_colored_polygon(pts, Color(0.72, 0.66, 0.9))
	draw_colored_polygon(PackedVector2Array([body + Vector2(w * 0.9, 0), body + Vector2(w * 1.35, -h * 0.6),
			body + Vector2(w * 1.3, h * 0.5)]), Color(0.66, 0.6, 0.86))
	draw_arc(body + Vector2(-w * 0.55, -h * 0.15), h * 0.18, 0.2, PI - 0.2, 10, Color(0.2, 0.15, 0.3), 3.0 * UiTheme.S, true)
	draw_circle(body + Vector2(-w * 0.7, h * 0.2), h * 0.1, Color(0.98, 0.7, 0.75, 0.8))
	for k in 4:  # bubblor som stiger
		var b := body + Vector2(-w * 0.9 - k * 6.0, -h * (1.1 + k * 0.6)) + Vector2(sin(_time + k) * 4.0, 0)
		draw_arc(b, (3.0 + k * 1.5) * UiTheme.S, 0.0, TAU, 12, Color(0.85, 0.92, 1.0, 0.8), 1.6, true)
	# Sjögräs i botten
	for k in 6:
		var x := r.position.x + r.size.x * (0.08 + k * 0.17)
		draw_line(Vector2(x, r.end.y), Vector2(x + sin(_time * 0.8 + k) * 6.0, r.end.y - r.size.y * 0.16), Color(0.3, 0.6, 0.45), 4.0 * UiTheme.S, true)
