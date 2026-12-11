extends Control
## Kaptenens Dumpling i statuspanelen (Pace 28): ritas i den färg spelaren valt och lever –
## andas, blinkar ibland, gungar lite och tittar åt sidan då och då. Inte så mycket att det
## stör. Ritas helt i _draw (inga bilder).
##
## Känslor (steg 2): minerna neutral, orolig, rädd, ledsen, arg och jätteglad. Varje min är
## ett mål för ansiktets delar (ögon, ögonbryn, mun, svettdroppe, tår) och ansiktet glider
## mjukt dit. Den viktigaste känslan vinner: glad före skadad (rädd, arg, ledsen) före orolig
## före neutral. Korta känslor sätts med feel(), varaktiga med set_lasting().
##
## Vad kaptenen känner (steg 3): orolig när en fiende är nära eller jagar, rädd en kort stund
## när skeppet blir träffat, ledsen när skrovet är lågt och arg en kort stund när man träffar
## en fiende som nyss skadade en.
##
## Jätteglad (steg 4): när man plockar upp, gräver upp eller fiskar upp en skatt och när man
## lämnar in i hamnen – stora ögon, öppen mun och ett litet hopp – sedan tillbaka till rätt känsla.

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

# --- Känslor (Pace 28 steg 2) ---
const MOOD_BLEND := 7.0          ## Hur fort ansiktet glider till en ny min (per sekund)
## Viktigast först: den första känslan som är på vinner.
const MOOD_ORDER := ["happy", "scared", "angry", "sad", "worried", "neutral"]
## Ansiktets delar per min:
##   eye = ögonens höjd/bredd, brow = ögonbrynens lutning (+ arg, − orolig), brow_a = hur
##   mycket ögonbrynen syns, curve = munnens böj (+ leende, − ledsen), mouth_w = munnens
##   bredd, open = öppen mun, sweat/tear = svettdroppe/tår, shake = darrar, bounce = glans i ögonen
const MOODS := {
	"neutral": {"eye": Vector2(1.0, 1.0), "brow": 0.0, "brow_a": 0.0, "curve": 1.0, "mouth_w": 1.0, "open": 0.0, "sweat": 0.0, "tear": 0.0, "shake": 0.0, "bounce": 0.0},
	"worried": {"eye": Vector2(1.0, 1.08), "brow": -0.8, "brow_a": 1.0, "curve": -0.25, "mouth_w": 0.75, "open": 0.0, "sweat": 1.0, "tear": 0.0, "shake": 0.0, "bounce": 0.0},
	"scared": {"eye": Vector2(1.15, 1.35), "brow": -1.0, "brow_a": 1.0, "curve": -0.3, "mouth_w": 0.7, "open": 0.8, "sweat": 1.0, "tear": 0.0, "shake": 1.0, "bounce": 0.0},
	"sad": {"eye": Vector2(0.95, 0.85), "brow": -0.9, "brow_a": 1.0, "curve": -1.0, "mouth_w": 0.85, "open": 0.0, "sweat": 0.0, "tear": 1.0, "shake": 0.0, "bounce": 0.0},
	"angry": {"eye": Vector2(1.0, 0.75), "brow": 1.0, "brow_a": 1.0, "curve": -0.6, "mouth_w": 0.9, "open": 0.0, "sweat": 0.0, "tear": 0.0, "shake": 0.3, "bounce": 0.0},
	"happy": {"eye": Vector2(1.2, 1.3), "brow": -0.3, "brow_a": 0.0, "curve": 0.35, "mouth_w": 1.35, "open": 1.0, "sweat": 0.0, "tear": 0.0, "shake": 0.0, "bounce": 1.0},
}

# --- Vad kaptenen känner (Pace 28 steg 3) ---
const WORRY_DISTANCE := 20.0     ## Orolig när en fiende är så här nära (m) – eller jagar
const SCARED_TIME := 1.2         ## Sekunder kaptenen är rädd efter en träff
const SAD_HP := 0.35             ## Ledsen när skrovet har mindre än så här kvar (andel)
const ANGRY_TIME := 1.5          ## Sekunder kaptenen är arg
const ANGRY_MEMORY := 6.0        ## Arg bara om fienden skadade en för högst så här länge sedan (s)
const WATCH_EVERY := 0.25        ## Hur ofta kaptenen ser sig om efter fiender (s)

# --- Jätteglad (Pace 28 steg 4) ---
const HAPPY_TIME := 1.8          ## Sekunder kaptenen är jätteglad
const HOP_TIME := 0.45           ## Hur länge hoppet varar (s)
const HOP_HEIGHT := 9.0          ## Hur högt den hoppar (bildpunkter, skalas med UiTheme.S)

const EYE := Color("#3A2A20")
const MOUTH := Color("#7A3328")
const MOUTH_INSIDE := Color("#5A2420")
const CHEEK := Color(0.98, 0.62, 0.6, 0.7)
const WATER := Color(0.55, 0.8, 1.0)   ## Svettdroppe och tår

var _time := 0.0
var _rng := RandomNumberGenerator.new()   # bara utseende – påverkar inte spelet
var _blink_in := 3.0      # sekunder tills nästa blinkning
var _blink := 0.0         # > 0 medan ögonen är stängda
var _look_in := 6.0       # sekunder tills den tittar åt sidan
var _look_left := 0.0     # > 0 medan den tittar åt sidan
var _look_dir := 0.0      # -1 vänster, 1 höger, 0 rakt fram
var _look := 0.0          # ögonens nuvarande sidled (glider mot _look_dir)

var _timers := {}         # korta känslor: min -> sekunder kvar
var _lasting := {}        # varaktiga känslor: min -> på/av
var _mood := "neutral"    # minen som vinner just nu
var _face: Dictionary = MOODS.neutral.duplicate()   # ansiktets nuvarande delar (glider mot minen)
var _watch := 0.0         # sekunder tills kaptenen ser sig om efter fiender igen
var _last_hp := -1.0
var _enemy_near := false  # vad kaptenen såg senast (skrivs bara när det ändras)
var _treasure := 0        # skatter ombord senast (fler = en ny skatt)
var _hop := 0.0           # > 0 medan kaptenen hoppar


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_blink_in = _rng.randf_range(BLINK_EVERY.x, BLINK_EVERY.y)
	_look_in = _rng.randf_range(LOOK_EVERY.x, LOOK_EVERY.y)
	Game.captain_changed.connect(queue_redraw)
	Game.player_hit.connect(func() -> void: feel("scared", SCARED_TIME))
	Game.health_changed.connect(_on_health_changed)
	Game.enemy_hit.connect(_on_enemy_hit)
	Game.inventory_changed.connect(_on_inventory_changed)
	Game.deposited.connect(func(_summary: String) -> void: cheer())
	_on_health_changed(Game.hp, Game.max_hp())
	_treasure = int(Game.onboard.get("treasure", 0))


## Jätteglad en stund, med ett litet hopp.
func cheer() -> void:
	feel("happy", HAPPY_TIME)
	_hop = HOP_TIME


## En ny skatt ombord (upplockad, uppgrävd eller uppfiskad) gör kaptenen jätteglad.
func _on_inventory_changed() -> void:
	var now := int(Game.onboard.get("treasure", 0))
	if now > _treasure and _time > 1.0:  # inte när ett sparat spel laddas vid start
		cheer()
	_treasure = now


## Rädd när skrovet tar skada, ledsen så länge det är lågt.
func _on_health_changed(hp: float, max_hp: float) -> void:
	if _last_hp >= 0.0 and hp < _last_hp - 0.001:
		feel("scared", SCARED_TIME)
	_last_hp = hp
	set_lasting("sad", max_hp > 0.0 and hp / max_hp < SAD_HP)


## Arg när man träffar en fiende som nyss skadade en.
func _on_enemy_hit(enemy: Node3D) -> void:
	if not "hurt_player_msec" in enemy:
		return
	if (Time.get_ticks_msec() - enemy.hurt_player_msec) / 1000.0 < ANGRY_MEMORY:
		feel("angry", ANGRY_TIME)


## Orolig när en fiende är nära eller jagar (men inte i hamnen eller på en ö).
func _watch_enemies() -> void:
	var worried := false
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player and not Game.is_player_safe():
		for e: Node3D in get_tree().get_nodes_in_group("enemy"):
			if e.get("_sinking"):
				continue
			var chasing: bool = "state" in e and e.state == e.State.CHASE
			if chasing or e.global_position.distance_to(player.global_position) < WORRY_DISTANCE:
				worried = true
				break
	if worried != _enemy_near:
		_enemy_near = worried
		set_lasting("worried", worried)


## En kort känsla i `seconds` sekunder (t.ex. rädd när skeppet blir träffat).
func feel(mood: String, seconds: float) -> void:
	_timers[mood] = maxf(_timers.get(mood, 0.0), seconds)
	_update_mood()


## En känsla som håller i sig så länge den är på (t.ex. ledsen när skrovet är lågt).
func set_lasting(mood: String, on: bool) -> void:
	_lasting[mood] = on
	_update_mood()


## Minen som visas just nu.
func mood() -> String:
	return _mood


func _update_mood() -> void:
	for m in MOOD_ORDER:
		if _timers.get(m, 0.0) > 0.0 or _lasting.get(m, false):
			_mood = m
			return
	_mood = "neutral"


func _process(delta: float) -> void:
	_time += delta
	_hop = maxf(_hop - delta, 0.0)
	_watch -= delta
	if _watch <= 0.0:
		_watch = WATCH_EVERY
		_watch_enemies()
	for m in _timers:
		_timers[m] = maxf(_timers[m] - delta, 0.0)
	_update_mood()
	# Ansiktet glider mjukt mot minen
	var goal: Dictionary = MOODS[_mood]
	var k := 1.0 - exp(-MOOD_BLEND * delta)
	for key in _face:
		_face[key] = lerp(_face[key], goal[key], k)
	# Blinka ibland
	_blink_in -= delta
	if _blink > 0.0:
		_blink -= delta
	elif _blink_in <= 0.0:
		_blink = BLINK_TIME
		_blink_in = _rng.randf_range(BLINK_EVERY.x, BLINK_EVERY.y)
	# Titta åt sidan ibland (bara när inget särskilt händer)
	if _look_left > 0.0:
		_look_left -= delta
		if _look_left <= 0.0 or _mood != "neutral":
			_look_dir = 0.0
			_look_left = 0.0
	elif _mood == "neutral":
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
	var f := _face
	var dough: Color = CrewScript.captain_look(Game.captain).dough
	var w := size.x
	var h := size.y
	# Andas (svag pulsering), gungar lite kring botten, darrar när den är rädd och hoppar
	# när den blir jätteglad
	var breath := sin(_time * BREATH_SPEED) * BREATH_AMOUNT
	var sway := sin(_time * SWAY_SPEED) * SWAY_ANGLE
	var shake: float = sin(_time * 47.0) * 1.2 * S * f.shake
	var hop: float = -sin(PI * (1.0 - _hop / HOP_TIME)) * HOP_HEIGHT * S if _hop > 0.0 else 0.0
	var foot := Vector2(w / 2.0 + shake, h + hop)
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
	# Ögon: ovala prickar med en liten glans; blunkar = ett streck. Ögonbryn ovanför.
	var look := w * LOOK_SHIFT * _look
	var eye: Vector2 = f.eye
	for side in [-1.0, 1.0]:
		var e := c + Vector2(w * 0.13 * side + look, -3 * S)
		if _blink > 0.0:
			draw_line(e + Vector2(-4, 0) * S, e + Vector2(4, 0) * S, EYE, 2.2 * S, true)
		else:
			_ellipse(e, Vector2(3.8 * eye.x, 5.0 * eye.y) * S, EYE)
			var shine: float = 1.3 + 0.6 * f.bounce   # gladare = mer glans
			draw_circle(e + Vector2(-1.2 * eye.x, -1.8 * eye.y) * S, shine * S, Color.WHITE)
		if f.brow_a > 0.02:
			# Inre änden ned = arg, upp = orolig/ledsen
			var outer := e + Vector2(5.0 * side, -8.0 * eye.y) * S
			var inner := e + Vector2(-2.5 * side, -8.0 * eye.y + 3.0 * f.brow) * S
			draw_line(inner, outer, Color(EYE, f.brow_a), 2.0 * S, true)
	# Munnen: böjd linje (+ leende, − ledsen), öppen = fylld
	var mw: float = 5.5 * S * f.mouth_w
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	for i in 9:
		var t := -1.0 + 2.0 * i / 8.0
		var p := c + Vector2(t * mw + look * 0.5, 7 * S + f.curve * (1.0 - t * t) * 3.0 * S - f.curve * 1.5 * S)
		top.append(p)
		bottom.append(p + Vector2(0, (1.0 - t * t) * 5.0 * S * f.open))
	if f.open > 0.05:
		var poly := top.duplicate()
		bottom.reverse()
		poly.append_array(bottom)
		draw_colored_polygon(poly, MOUTH_INSIDE)
	draw_polyline(top, MOUTH, 2.0 * S, true)
	# Svettdroppe (orolig, rädd) och tår (ledsen)
	if f.sweat > 0.02:
		_drop(c + Vector2(w * 0.36, -h * 0.32), 3.2 * S, Color(WATER, f.sweat))
	if f.tear > 0.02:
		var fall := fmod(_time * 0.7, 1.0) * 6.0 * S
		_drop(c + Vector2(-w * 0.13 + look, 5 * S + fall), 2.6 * S, Color(WATER, f.tear * (1.0 - fall / (7.0 * S))))
	draw_set_transform(Vector2.ZERO)


func _ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	draw_colored_polygon(pts, color)


## En droppe: rund nertill och spetsig upptill.
func _drop(center: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := PI * i / 15.0   # nedre halvcirkeln
		pts.append(center + Vector2(cos(a) * radius, sin(a) * radius))
	pts.append(center + Vector2(0, -radius * 2.2))
	draw_colored_polygon(pts, color)
