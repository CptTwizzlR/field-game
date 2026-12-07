extends Control
## Minikarta (Pace 8): visar närmaste omgivningen runt spelaren med norr uppåt.
## - spelaren som en pil i mitten (pekar åt skeppets håll)
## - hamnen som ett hus – utanför kartan visas den som en pil vid kanten
## - fiender som prickar i sin faction-färg när de är nära
## Kartbilden kommer från world_map.gd.
## Pace 24 steg 7: rund karta med tjock mörk ram och etiketten "M – stor karta".

const VIEW_RADIUS := 160.0   ## Hur många meter åt varje håll minikartan visar
const ENEMY_COLOR := Color(0.95, 0.3, 0.25)  ## Fiender utan faction (Factions kommer i Pace 7)
const HARBOR_COLOR := Color(1.0, 0.85, 0.35)

var map: Node        ## world_map.gd
var player: Node3D
var harbor := Vector2.ZERO
var island_center := Vector2.ZERO  ## Hamnön: en guldring runt ön (Pace 20 steg 4)
var island_radius := 0.0
var _wanted_shown := 0.0  ## Eftersökt-ringen följer Game.wanted mjukt (Pace 21 steg 4)
var goal: Node = null  ## Mål-rutan (hud_goal.gd): målet visas som en guldmarkör (Pace 21 steg 1)


const MAP_SIZE := 230.0 * UiTheme.S    ## Kartans diameter (mockupen)
const BORDER := 8.0 * UiTheme.S        ## Tjock mörk ram
const RING_SPACE := 14.0 * UiTheme.S   ## Plats runt kartan för eftersökt-ringen (Pace 21)
const SEGMENTS := 64

var _label: PanelContainer  ## "M – stor karta" över kartans nederkant


func _ready() -> void:
	var full := MAP_SIZE + RING_SPACE * 2.0
	custom_minimum_size = Vector2(full, full)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = PanelContainer.new()
	_label.add_theme_stylebox_override("panel", UiTheme.panel_style(999, 0.95, 10 * UiTheme.S))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	fill_label()
	resized.connect(_place_label)


## Etiketten visar rätt knapp för tangentbord eller handkontroll.
func fill_label() -> void:
	for child in _label.get_children():
		child.queue_free()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * UiTheme.S))
	row.add_child(ButtonGlyph.make("pill", "Create") if Game.using_gamepad else ButtonGlyph.make("key", "M"))
	row.add_child(UiTheme.label("stor karta", "bold", 16, UiTheme.TEXT2))
	_label.add_child(row)
	_place_label.call_deferred()


func _place_label() -> void:
	_label.reset_size()
	# Etiketten sitter som en bricka över kartans nederkant
	_label.position = Vector2((size.x - _label.size.x) / 2.0,
			size.y / 2.0 + MAP_SIZE / 2.0 - _label.size.y / 2.0)


func _process(delta: float) -> void:
	_wanted_shown = move_toward(_wanted_shown, Game.wanted, delta * 0.8)
	queue_redraw()


func _radius() -> float:
	return MAP_SIZE / 2.0 - BORDER


func _draw() -> void:
	var mid := size / 2.0
	var r := _radius()
	# Skugga och tjock mörk ram
	draw_circle(mid + Vector2(0, UiTheme.SHADOW), MAP_SIZE / 2.0, Color(0, 0, 0, 0.3))
	_draw_wanted_ring(mid)
	draw_circle(mid, MAP_SIZE / 2.0, UiTheme.PANEL)
	draw_circle(mid, r, Color(0.1, 0.16, 0.2))
	if map == null or player == null:
		return
	var center := Vector2(player.global_position.x, player.global_position.z)
	var px_per_m: float = float(map.SIZE) / WorldScale.WORLD_SIZE
	var src_half := VIEW_RADIUS * px_per_m
	var src_center: Vector2 = map.world_to_uv(center) * map.SIZE
	# Kartbilden som en rund solfjäder av trianglar – texturkoordinaterna följer cirkeln
	var uv_mid := src_center / float(map.SIZE)
	var uv_r := src_half / float(map.SIZE)
	var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	for i in SEGMENTS:
		var d1 := Vector2.from_angle(TAU * i / SEGMENTS)
		var d2 := Vector2.from_angle(TAU * (i + 1) / SEGMENTS)
		draw_primitive(PackedVector2Array([mid, mid + d1 * r, mid + d2 * r]), white,
				PackedVector2Array([uv_mid, uv_mid + d1 * uv_r, uv_mid + d2 * uv_r]), map.texture)

	# Fiender nära. De som jagar en är röda och lite större; jägare utanför kartan
	# syns som röda prickar vid kanten (fler ju mer eftersökt man är).
	for enemy in get_tree().get_nodes_in_group("enemy"):
		var p := _to_screen(Vector2(enemy.global_position.x, enemy.global_position.z), center)
		var chasing: bool = enemy.state == enemy.State.CHASE
		if enemy.is_in_group("quest_enemy"):
			# Jaga-uppdragets pirat (Pace 22 steg 5): alltid synlig, i uppdragets färg
			var qc: Color = enemy.get_meta("quest_color", UiTheme.PEACH)
			var qp := p if p.distance_to(mid) < r - 8.0 else mid + (p - mid).normalized() * (r - 8.0)
			draw_circle(qp, 7.0, UiTheme.PANEL)
			draw_circle(qp, 5.0, qc)
			continue
		if p.distance_to(mid) < r - 4.0:
			var c: Color = UiTheme.DANGER if chasing else enemy.get_meta("faction_color", ENEMY_COLOR)
			var dot := 4.0 if chasing else 3.0
			draw_circle(p, dot + 1.0, Color.BLACK)
			draw_circle(p, dot, c)
		elif chasing or enemy.is_in_group("hunter"):
			var edge := mid + (p - mid).normalized() * (r - 6.0)
			draw_circle(edge, 4.0, Color.BLACK)
			draw_circle(edge, 3.0, UiTheme.DANGER)

	# Hamnön: guldring runt ön, så att den syns tydligt
	if island_radius > 0.0:
		var ic := _to_screen(island_center, center)
		var ir := island_radius * r / VIEW_RADIUS
		# Bara de bitar av ringen som ligger innanför den runda kartan
		for i in 48:
			var p1 := ic + Vector2.from_angle(TAU * i / 48.0) * ir
			var p2 := ic + Vector2.from_angle(TAU * (i + 1) / 48.0) * ir
			if p1.distance_to(mid) < r - 2.0 and p2.distance_to(mid) < r - 2.0:
				draw_line(p1, p2, Color(0, 0, 0, 0.6), 4.0, true)
				draw_line(p1, p2, HARBOR_COLOR, 2.0, true)

	# Hamnen (eller en pil mot den vid kanten)
	var hp := _to_screen(harbor, center)
	if hp.distance_to(mid) < r - 10.0:
		_draw_house(hp, HARBOR_COLOR)
	else:
		var dir := (hp - mid).normalized()
		var edge := mid + dir * (r - 12.0)
		_draw_arrow(edge, dir, HARBOR_COLOR, 9.0)

	# Målet: en rund bricka i målets färg, eller en pil vid kanten om det är långt bort
	if goal != null and goal._target != Vector2.INF and goal._target.distance_to(harbor) > 1.0:
		var gp := _to_screen(goal._target, center)
		var area: float = Game.goal.get("radius", 0.0) * r / VIEW_RADIUS
		if area > 0.0 and gp.distance_to(mid) < r - area:
			# Ungefärligt mål (skattkarta): en streckad ring i målets färg
			for k in 16:
				var a := TAU * k / 16.0
				draw_arc(gp, area, a, a + TAU / 32.0, 4, Color.BLACK, 4.0, true)
				draw_arc(gp, area, a, a + TAU / 32.0, 4, goal.color, 2.0, true)
		if gp.distance_to(mid) < r - 9.0:
			draw_circle(gp, 7.0, UiTheme.PANEL)
			draw_circle(gp, 5.0, goal.color)
		else:
			var gdir := (gp - mid).normalized()
			_draw_arrow(mid + gdir * (r - 12.0), gdir, goal.color, 9.0)

	# Spelaren: pil åt skeppets håll
	var fwd := -player.global_basis.z
	_draw_arrow(mid, Vector2(fwd.x, fwd.z).normalized(), Color.WHITE, 9.0)

	# Tunn ljus kant innanför ramen och ett "N" överst
	draw_arc(mid, r, 0.0, TAU, SEGMENTS, Color(1, 1, 1, 0.25), 2.0, true)
	var font := UiTheme.font("number")
	var fs := int(18 * UiTheme.S * 1.1)
	draw_string(font, mid + Vector2(-fs * 0.3, -r + fs + 2.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.GOLD)


## Eftersökt-ringen runt kartan: fylls medsols från toppen och går från guld till rött.
## Vid högt tryck pulserar den lite.
func _draw_wanted_ring(mid: Vector2) -> void:
	var ring_r := MAP_SIZE / 2.0 + RING_SPACE * 0.5
	var w := RING_SPACE * 0.6
	draw_arc(mid, ring_r, 0.0, TAU, SEGMENTS, Color(UiTheme.PANEL, 0.55), w, true)
	if _wanted_shown <= 0.01:
		return
	var c := UiTheme.GOLD.lerp(UiTheme.DANGER, smoothstep(0.2, 0.9, _wanted_shown))
	if _wanted_shown > 0.6:
		c = c.lightened(0.15 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 180.0)))
	draw_arc(mid, ring_r, -PI / 2.0, -PI / 2.0 + TAU * _wanted_shown, SEGMENTS, c, w, true)


func _to_screen(p: Vector2, center: Vector2) -> Vector2:
	return size / 2.0 + (p - center) / VIEW_RADIUS * _radius()


func _draw_arrow(at: Vector2, dir: Vector2, color: Color, length: float) -> void:
	var side := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([at + dir * length, at - dir * length * 0.6 + side * length * 0.6,
			at - dir * length * 0.3, at - dir * length * 0.6 - side * length * 0.6])
	draw_colored_polygon(pts, color)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color.BLACK, 1.5, true)


func _draw_house(at: Vector2, color: Color) -> void:
	var r := Rect2(at - Vector2(5, 3), Vector2(10, 8))
	draw_rect(r, color)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-7, -3), at + Vector2(7, -3), at + Vector2(0, -10)]), color)
	draw_rect(r, Color.BLACK, false, 1.0)
