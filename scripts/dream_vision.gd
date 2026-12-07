extends Control
## Drömsyn (Pace 25 steg 6): när en fyr tänds visas en kort, tyst syn ur Drömmarens dröm –
## några bilder som tonar fram och glider sakta i en dimmig, blå ram. Ingen text.
## Bilderna kommer från fyrens data (dream_images); saknas de ritas platshållare efter
## dream_motifs (leksaksbåt, nalle, noter, snurra, måne, stjärna). Spelet står still under
## synen. Efter en kort stund kan man hoppa över den (✕/◯, Enter/Esc).

signal finished

const PICTURE_SECONDS := 1.8   ## Hur länge varje bild syns (med toning)
const SKIP_AFTER := 0.8        ## Så tidigt kan man hoppa över synen

var _pictures: Array = []      # [{"texture": Texture2D eller null, "motif": String}]
var _index := -1
var _time := 0.0
var _total := 0.0
var _fade := 0.0               # hela synens synlighet 0–1
var _pic_alpha := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func is_playing() -> bool:
	return visible


## Visar fyrens drömsyn.
func play(lh: LighthouseData) -> void:
	_pictures.clear()
	var n := maxi(lh.dream_images.size(), lh.dream_motifs.size())
	for i in n:
		_pictures.append({"texture": lh.dream_images[i] if i < lh.dream_images.size() else null,
				"motif": lh.dream_motifs[i] if i < lh.dream_motifs.size() else "star"})
	if _pictures.is_empty():
		_pictures.append({"texture": null, "motif": "star"})
	_rng.seed = hash(lh.id)  # samma dimma varje gång för samma fyr (bara utseende)
	_index = 0
	_time = 0.0
	_total = 0.0
	visible = true
	get_tree().paused = true
	var t := create_tween()
	t.tween_property(self, "_fade", 1.0, 0.6).from(0.0)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_total += delta
	if _time >= PICTURE_SECONDS:
		_time = 0.0
		_index += 1
		if _index >= _pictures.size():
			_end()
			return
	# Varje bild tonar in och ut
	_pic_alpha = smoothstep(0.0, 0.45, _time) * (1.0 - smoothstep(PICTURE_SECONDS - 0.45, PICTURE_SECONDS, _time))
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	get_viewport().set_input_as_handled()  # inget annat reagerar under synen
	if _total > SKIP_AFTER and (event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")
			or event.is_action_pressed("ui_cancel") or event.is_action_pressed("back")):
		_end()


func _end() -> void:
	if _index < 0:
		return
	_index = -1
	var t := create_tween()
	t.tween_property(self, "_fade", 0.0, 0.5)
	t.tween_callback(func() -> void:
		visible = false
		get_tree().paused = false
		finished.emit())


func _draw() -> void:
	var vs := size
	# Dimmig, mörkblå bakgrund med mjuka moln som driver
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.12, 0.13, 0.24, 0.92 * _fade))
	var rng := RandomNumberGenerator.new()
	rng.seed = _rng.seed
	for i in 14:
		var base := Vector2(rng.randf() * vs.x, rng.randf() * vs.y)
		var drift := Vector2(sin(_total * 0.3 + i) * 40.0, cos(_total * 0.2 + i * 1.7) * 20.0)
		draw_circle(base + drift, rng.randf_range(80, 220) * UiTheme.S, Color(0.75, 0.8, 0.95, 0.03 * _fade))
	if _index < 0 or _index >= _pictures.size():
		return
	# Bilden: rund ram som sakta växer (som att glida in i drömmen)
	var pic: Dictionary = _pictures[_index]
	var grow := 1.0 + 0.06 * (_time / PICTURE_SECONDS)
	var r := minf(vs.x, vs.y) * 0.3 * grow
	var mid := vs / 2.0
	var a := _pic_alpha * _fade
	draw_circle(mid, r + 10.0 * UiTheme.S, Color(0.85, 0.88, 1.0, 0.18 * a))
	draw_circle(mid, r, Color(0.3, 0.32, 0.5, 0.9 * a))
	if pic.texture:
		var tex: Texture2D = pic.texture
		draw_texture_rect(tex, Rect2(mid - Vector2.ONE * r * 0.75, Vector2.ONE * r * 1.5), false, Color(1, 1, 1, a))
	else:
		_draw_motif(pic.motif, mid, r * 0.62, a)


## Platshållarbilder: enkla, mjuka former i pastell (bortglömda leksaker och sånger).
func _draw_motif(motif: String, c: Vector2, s: float, a: float) -> void:
	var cream := Color(1.0, 0.95, 0.85, a)
	var pink := Color(0.98, 0.74, 0.78, a)
	var blue := Color(0.6, 0.75, 1.0, a)
	var gold := Color(0.97, 0.8, 0.4, a)
	var brown := Color(0.78, 0.58, 0.42, a)
	var dark := Color(0.15, 0.12, 0.2, a)
	match motif:
		"boat":  # en liten leksaksbåt som gungar
			var tilt := sin(_total * 1.6) * 0.08
			var hull := PackedVector2Array([Vector2(-1.0, 0.15), Vector2(1.0, 0.15), Vector2(0.7, 0.5), Vector2(-0.7, 0.5)])
			var sail := PackedVector2Array([Vector2(0.05, -0.85), Vector2(0.05, 0.05), Vector2(0.75, 0.05)])
			draw_colored_polygon(_xf(hull, c, s, tilt), pink)
			draw_colored_polygon(_xf(sail, c, s, tilt), cream)
			draw_line(c + Vector2(0.0, -0.9).rotated(tilt) * s, c + Vector2(0.0, 0.15).rotated(tilt) * s, brown, 4.0 * UiTheme.S)
			for k in 3:  # vågor
				draw_arc(c + Vector2(-0.6 + k * 0.6, 0.72) * s, 0.25 * s, PI * 1.1, PI * 1.9, 10, blue, 3.0 * UiTheme.S, true)
		"bear":  # en nalle med ett öra som saknas lite
			draw_circle(c + Vector2(-0.55, -0.55) * s, 0.28 * s, brown)
			draw_circle(c + Vector2(0.55, -0.55) * s, 0.28 * s, brown)
			draw_circle(c, 0.75 * s, brown)
			draw_circle(c + Vector2(0, 0.25) * s, 0.32 * s, cream)
			draw_circle(c + Vector2(-0.27, -0.15) * s, 0.07 * s, dark)
			draw_circle(c + Vector2(0.27, -0.15) * s, 0.07 * s, dark)
			draw_circle(c + Vector2(0, 0.15) * s, 0.09 * s, dark)
		"notes":  # två noter som svävar (en vaggvisa)
			for k in 2:
				var o := Vector2(-0.35 + k * 0.7, sin(_total * 1.3 + k) * 0.12) * s
				draw_circle(c + o + Vector2(0, 0.35) * s, 0.2 * s, gold)
				draw_line(c + o + Vector2(0.18, 0.35) * s, c + o + Vector2(0.18, -0.55) * s, gold, 5.0 * UiTheme.S)
			draw_line(c + Vector2(-0.17, -0.55 + sin(_total * 1.3) * 0.12) * s, c + Vector2(0.53, -0.55 + sin(_total * 1.3 + 1) * 0.12) * s, gold, 7.0 * UiTheme.S)
		"top":  # en snurra som snurrar
			var w := cos(_total * 5.0)
			var body := PackedVector2Array([Vector2(0, -0.45), Vector2(0.7 * absf(w) + 0.15, 0.0), Vector2(0, 0.7), Vector2(-0.7 * absf(w) - 0.15, 0.0)])
			draw_colored_polygon(_xf(body, c, s, 0.0), pink if w > 0 else blue)
			draw_line(c + Vector2(0, -0.45) * s, c + Vector2(0, -0.8) * s, brown, 5.0 * UiTheme.S)
		"moon":  # en sovande måne
			draw_circle(c, 0.7 * s, gold)
			draw_circle(c + Vector2(0.3, -0.2) * s, 0.62 * s, Color(0.3, 0.32, 0.5, a))
			draw_arc(c + Vector2(-0.3, 0.0) * s, 0.12 * s, 0.2, PI - 0.2, 8, dark, 3.0 * UiTheme.S, true)
		_:  # en stjärna
			var pts := PackedVector2Array()
			for k in 10:
				var rr := 0.8 if k % 2 == 0 else 0.35
				pts.append(Vector2.from_angle(-PI / 2.0 + TAU * k / 10.0) * rr)
			draw_colored_polygon(_xf(pts, c, s, _total * 0.2), gold)


func _xf(pts: PackedVector2Array, c: Vector2, s: float, rot: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + p.rotated(rot) * s)
	return out
