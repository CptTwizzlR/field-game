extends Control
## Kaptenens Dumpling i statuspanelen (Pace 28): ritas i den färg spelaren valt och lever –
## andas, blinkar ibland, gungar lite och tittar åt sidan då och då. Inte så mycket att det
## stör. Ritas helt i _draw (inga bilder).

const CrewScript := preload("res://scripts/dumpling_crew.gd")

# --- Liv i neutralt läge (Pace 28 steg 1) ---
const BREATH_SPEED := 2.2        ## Andningens takt (rad/s) – samma som på däck
const BREATH_AMOUNT := 0.035     ## Hur mycket den pulserar (andel)
const SWAY_SPEED := 0.9          ## Gungningens takt (rad/s)
const SWAY_ANGLE := 0.045        ## Hur mycket den gungar (rad)
const BLINK_EVERY := Vector2(2.5, 5.5)   ## Sekunder mellan blinkningar (slump inom spannet)
const BLINK_TIME := 0.14         ## Hur länge ögonen är stängda
const LOOK_EVERY := Vector2(4.0, 9.0)    ## Sekunder mellan att den tittar åt sidan
const LOOK_TIME := Vector2(0.8, 1.6)     ## Hur länge den tittar åt sidan
const LOOK_SHIFT := 0.07         ## Hur långt ögonen flyttar sig (andel av bredden)

const EYE := Color("#3A2A20")
const MOUTH := Color("#7A3328")
const CHEEK := Color(0.98, 0.62, 0.6, 0.7)

var _time := 0.0
var _rng := RandomNumberGenerator.new()   # bara utseende – påverkar inte spelet
var _blink_in := 3.0      # sekunder tills nästa blinkning
var _blink := 0.0         # > 0 medan ögonen är stängda
var _look_in := 6.0       # sekunder tills den tittar åt sidan
var _look_left := 0.0     # > 0 medan den tittar åt sidan
var _look_dir := 0.0      # -1 vänster, 1 höger, 0 rakt fram
var _look := 0.0          # ögonens nuvarande sidled (glider mot _look_dir)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_blink_in = _rng.randf_range(BLINK_EVERY.x, BLINK_EVERY.y)
	_look_in = _rng.randf_range(LOOK_EVERY.x, LOOK_EVERY.y)
	Game.captain_changed.connect(queue_redraw)


func _process(delta: float) -> void:
	_time += delta
	# Blinka ibland
	_blink_in -= delta
	if _blink > 0.0:
		_blink -= delta
	elif _blink_in <= 0.0:
		_blink = BLINK_TIME
		_blink_in = _rng.randf_range(BLINK_EVERY.x, BLINK_EVERY.y)
	# Titta åt sidan ibland
	if _look_left > 0.0:
		_look_left -= delta
		if _look_left <= 0.0:
			_look_dir = 0.0
	else:
		_look_in -= delta
		if _look_in <= 0.0:
			_look_dir = -1.0 if _rng.randf() < 0.5 else 1.0
			_look_left = _rng.randf_range(LOOK_TIME.x, LOOK_TIME.y)
			_look_in = _rng.randf_range(LOOK_EVERY.x, LOOK_EVERY.y)
	_look = lerpf(_look, _look_dir, 1.0 - exp(-10.0 * delta))
	queue_redraw()


## Blinkar nu (används också av testerna).
func blink() -> void:
	_blink = BLINK_TIME


func is_blinking() -> bool:
	return _blink > 0.0


func _draw() -> void:
	var S := UiTheme.S
	var dough: Color = CrewScript.captain_look(Game.captain).dough
	var w := size.x
	var h := size.y
	# Andas (svag pulsering) och gungar lite kring botten
	var breath := sin(_time * BREATH_SPEED) * BREATH_AMOUNT
	var sway := sin(_time * SWAY_SPEED) * SWAY_ANGLE
	var foot := Vector2(w / 2.0, h)
	draw_set_transform(foot, sway, Vector2(1.0 + breath * 0.6, 1.0 - breath))
	var r := Rect2(Vector2(-w / 2.0, -h), Vector2(w, h))
	# Kroppen: en rund Dumpling med mörkare undersida och en liten knut på toppen
	var body := StyleBoxFlat.new()
	body.bg_color = dough
	body.corner_radius_top_left = int(w * 0.5)
	body.corner_radius_top_right = int(w * 0.5)
	body.corner_radius_bottom_left = int(h * 0.42)
	body.corner_radius_bottom_right = int(h * 0.42)
	body.border_width_bottom = int(6 * S)
	body.border_color = dough.darkened(0.12)
	body.anti_aliasing = true
	draw_style_box(body, r)
	draw_circle(Vector2(0, -h + 2 * S), 5 * S, dough.darkened(0.1))
	var c := r.get_center() + Vector2(0, 2 * S)
	# Kinder
	for x in [-0.27, 0.27]:
		_ellipse(c + Vector2(w * x, 7 * S), Vector2(6, 3.5) * S, CHEEK)
	# Ögon: ovala prickar med en liten glans; blunkar = ett streck
	var look := w * LOOK_SHIFT * _look
	for x in [-0.13, 0.13]:
		var e := c + Vector2(w * x + look, -3 * S)
		if _blink > 0.0:
			draw_line(e + Vector2(-4, 0) * S, e + Vector2(4, 0) * S, EYE, 2.2 * S, true)
		else:
			_ellipse(e, Vector2(3.8, 5.0) * S, EYE)
			draw_circle(e + Vector2(-1.2, -1.8) * S, 1.3 * S, Color.WHITE)
	# Munnen: ett litet snällt leende
	var pts := PackedVector2Array()
	for i in 9:
		var t := -1.0 + 2.0 * i / 8.0
		pts.append(c + Vector2(t * 5.5 * S + look * 0.5, 6 * S + (1.0 - t * t) * 3.0 * S))
	draw_polyline(pts, MOUTH, 2.0 * S, true)
	draw_set_transform(Vector2.ZERO)


func _ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	draw_colored_polygon(pts, color)
