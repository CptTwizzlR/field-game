extends Control
## Stora kartan (Pace 8): hela världen, öppnas med M / Create (DualSense) och stängs
## med samma knapp eller ◯ / Esc. Spelet pausas medan kartan är öppen.
## Visar biomerna i sina färger med en förklaring (Pace 9 steg 22), vägar,
## platsnamn, hamnen, spelaren och fiender som är nära.

const ENEMY_NEAR := 250.0
const ENEMY_COLOR := Color(0.95, 0.3, 0.25)
const HARBOR_COLOR := Color(1.0, 0.85, 0.35)

var map: Node        ## world_map.gd
var player: Node3D
var harbor := Vector2.ZERO
var island_center := Vector2.ZERO  ## Hamnön: en guldring runt ön (Pace 20 steg 4)
var island_radius := 0.0
var places: Array = []
var world: Node

var _map_rect := Rect2()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	get_tree().paused = true
	queue_redraw()


func close() -> void:
	visible = false
	get_tree().paused = false


## Main questens fyrar (Pace 25): de fyra områdena som tunna streckade gränser från
## hamnön, och varje fyr som ett litet torn – tända lyser i guld med ett pulserande sken,
## släckta är grå och låsta har ett lås. Uppe i hörnet räknas tända fyrar: "N / 16".
func _draw_lighthouses() -> void:
	var lh = get_tree().get_first_node_in_group("lighthouses")
	if lh == null:
		return
	var c := _to_map(island_center)
	var n := Balance.AREA_ORDER.size()
	for i in n:
		var a: float = lh.area_angle(Balance.AREA_ORDER[i]) + PI / n  # gränsen mellan två områden
		var dir := Vector2.from_angle(a)
		var from := island_center + dir * (island_radius + 20.0)
		var to := island_center + dir * 2000.0
		var p1 := _to_map(from)
		var p2 := _clip(p1, _to_map(to))
		draw_dashed_line(p1, p2, Color(1, 1, 1, 0.28), 2.0, 10.0)
	for item in lh.all():
		var p := _to_map(item.pos)
		var faction: FactionData = GameData.faction(item.data.area)
		if item.lit:
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 400.0)
			draw_circle(p, 16.0 + 4.0 * pulse, Color(UiTheme.GOLD, 0.12 + 0.12 * pulse))
			draw_circle(p, 11.0, Color(UiTheme.GOLD, 0.3))
			_draw_tower(p, UiTheme.GOLD, faction.sail_color)
		elif item.open:
			_draw_tower(p, Color(0.66, 0.66, 0.68), faction.sail_color.darkened(0.3))
		else:
			_draw_tower(p, Color(0.45, 0.45, 0.48), Color(0.3, 0.3, 0.32))
			# Ett litet lås: låst område
			draw_rect(Rect2(p + Vector2(5, -2), Vector2(8, 6)), Color(0.3, 0.3, 0.32))
			draw_arc(p + Vector2(9, -2), 2.6, PI, TAU, 8, Color(0.3, 0.3, 0.32), 1.6, true)
	_draw_lit_counter()


## Räknaren uppe till vänster på kartan: en fyr och "tända / alla".
func _draw_lit_counter() -> void:
	var lit := Game.lighthouses_lit.size()
	var total := GameData.lighthouses().size()
	var text := "%d / %d" % [lit, total]
	var font := UiTheme.font("title")
	var fs := int(22 * UiTheme.S)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h := 44.0 * UiTheme.S
	var box := Rect2(_map_rect.position + Vector2(14, 14) * UiTheme.S, Vector2(h + w + 22.0 * UiTheme.S, h))
	draw_style_box(UiTheme.badge_style(UiTheme.PANEL, h / 2.0), box)
	var ic := h * 0.62
	draw_circle(box.position + Vector2(h / 2.0, h / 2.0), h * 0.42, UiTheme.GOLD if lit > 0 else UiTheme.MUTED)
	draw_texture_rect(UiTheme.icon("lighthouse"), Rect2(box.position + Vector2((h - ic) / 2.0, (h - ic) / 2.0), Vector2(ic, ic)), false, UiTheme.PANEL)
	draw_string(font, box.position + Vector2(h + 6.0 * UiTheme.S, h / 2.0 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.DOUGH)


## Ett litet fyrtorn: smalt torn med ett band i områdets färg och en lykta.
func _draw_tower(p: Vector2, col: Color, band: Color) -> void:
	var outline := Color(0, 0, 0, 0.7)
	var body := PackedVector2Array([p + Vector2(-4, 6), p + Vector2(4, 6), p + Vector2(2.5, -6), p + Vector2(-2.5, -6)])
	draw_colored_polygon(body, col)
	draw_line(p + Vector2(-3.4, 1), p + Vector2(3.4, 1), band, 2.5)
	draw_circle(p + Vector2(0, -8), 3.0, col)
	draw_polyline(body + PackedVector2Array([body[0]]), outline, 1.2, true)


## Klipper en linje så att den slutar vid kartans kant.
func _clip(a: Vector2, b: Vector2) -> Vector2:
	var r := _map_rect
	var t := 1.0
	var d := b - a
	if d.x != 0.0:
		t = minf(t, ((r.end.x if d.x > 0 else r.position.x) - a.x) / d.x)
	if d.y != 0.0:
		t = minf(t, ((r.end.y if d.y > 0 else r.position.y) - a.y) / d.y)
	return a + d * clampf(t, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("map") or event.is_action_pressed("ui_cancel") \
			or event.is_action_pressed("back") or event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()  # kartbilden kan fortfarande ritas klart i bakgrunden


func _draw() -> void:
	var vs := size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(UiTheme.PANEL.darkened(0.6), 0.8))
	if map == null:
		return
	var side := minf(vs.x - 360.0, vs.y - 90.0)
	_map_rect = Rect2(Vector2((vs.x - side - 270.0) / 2.0, (vs.y - side) / 2.0), Vector2(side, side))
	# Tjock mörk ram med rundade hörn runt kartan (Pace 24 steg 9)
	var frame := UiTheme.panel_style(UiTheme.RADIUS, 1.0)
	draw_style_box(frame, _map_rect.grow(10.0 * UiTheme.S))
	draw_texture_rect(map.texture, _map_rect, false)
	draw_rect(_map_rect, Color(1, 1, 1, 0.25), false, 2.0)
	var font := UiTheme.font("bold")

	_draw_lighthouses()

	# Platsnamn
	for place in places:
		var p := _to_map(place.pos)
		draw_circle(p, 3.5, Color(0.95, 0.9, 0.8))
		draw_string_outline(font, p + Vector2(6, 4), place.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color.BLACK)
		draw_string(font, p + Vector2(6, 4), place.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.95, 0.9, 0.8))

	# Fiender nära spelaren
	if player:
		var pp := Vector2(player.global_position.x, player.global_position.z)
		for enemy in get_tree().get_nodes_in_group("enemy"):
			var ep := Vector2(enemy.global_position.x, enemy.global_position.z)
			if enemy.is_in_group("quest_enemy"):
				# Jaga-uppdragets pirat syns alltid, med en ring i uppdragets färg
				var qc: Color = enemy.get_meta("quest_color", UiTheme.PEACH)
				draw_circle(_to_map(ep), 9.0, UiTheme.PANEL)
				draw_circle(_to_map(ep), 7.0, qc)
				draw_arc(_to_map(ep), 13.0, 0.0, TAU, 24, qc, 2.0, true)
			elif ep.distance_to(pp) < ENEMY_NEAR:
				var c: Color = enemy.get_meta("faction_color", ENEMY_COLOR)
				draw_circle(_to_map(ep), 4.0, Color.BLACK)
				draw_circle(_to_map(ep), 3.0, c)

	# Hamnön med hamnen: guldring runt ön, husikon och namnet
	if island_radius > 0.0:
		var ic := _to_map(island_center)
		var ir: float = maxf(_to_map(island_center + Vector2(island_radius, 0)).x - ic.x, 9.0)
		draw_arc(ic, ir, 0.0, TAU, 40, Color(0, 0, 0, 0.6), 4.0, true)
		draw_arc(ic, ir, 0.0, TAU, 40, HARBOR_COLOR, 2.0, true)
	var hp := _to_map(harbor)
	draw_rect(Rect2(hp - Vector2(6, 3), Vector2(12, 9)), HARBOR_COLOR)
	draw_colored_polygon(PackedVector2Array([hp + Vector2(-8, -3), hp + Vector2(8, -3), hp + Vector2(0, -11)]), HARBOR_COLOR)
	draw_string_outline(font, hp + Vector2(14, 6), "Hamnön", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color.BLACK)
	draw_string(font, hp + Vector2(14, 6), "Hamnön", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiTheme.MATCHA)

	# Spelaren
	if player:
		var p := _to_map(Vector2(player.global_position.x, player.global_position.z))
		var f := -player.global_basis.z
		var dir := Vector2(f.x, f.z).normalized()
		var sd := Vector2(-dir.y, dir.x)
		var pts := PackedVector2Array([p + dir * 11, p - dir * 7 + sd * 7, p - dir * 3, p - dir * 7 - sd * 7])
		draw_colored_polygon(pts, Color.WHITE)
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color.BLACK, 1.5, true)

	_draw_legend(font, vs)


## Förklaring till höger: biomernas färger och symbolerna.
func _draw_legend(font: Font, _vs: Vector2) -> void:
	# Förklaringen ligger på en egen panel bredvid kartan
	var panel := Rect2(Vector2(_map_rect.end.x + 26.0, _map_rect.position.y - 10.0 * UiTheme.S),
			Vector2(230.0, _map_rect.size.y + 20.0 * UiTheme.S))
	draw_style_box(UiTheme.menu_panel(), panel)
	var x := panel.position.x + 22.0
	var y := panel.position.y + 18.0
	draw_string(UiTheme.font("title"), Vector2(x, y + 26), "Karta", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UiTheme.DOUGH)
	y += 54
	if world:
		for key in world.BIOME_KEYS:
			var b: Dictionary = world.BIOMES[key]
			_swatch(Vector2(x, y), b.land)
			draw_string(font, Vector2(x + 28, y + 15), b.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiTheme.TEXT2)
			y += 26
	var rows := [[map.ROAD, "Gammal väg"], [world.LAVA_COLOR if world else Color.ORANGE, "Lava"],
			[map.HEAVY, "Tjockt vatten"], [ENEMY_COLOR, "Fiende i närheten"], [HARBOR_COLOR, "Hamnön (säker zon)"]]
	y += 8
	for row in rows:
		_swatch(Vector2(x, y), row[0])
		draw_string(font, Vector2(x + 28, y + 15), row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiTheme.TEXT2)
		y += 26
	var hint := "Create / ◯ – stäng" if Game.using_gamepad else "M / Esc – stäng"
	hint = hint.replace("◯", "O")  # tecknet saknas i typsnittet
	draw_string(font, Vector2(x, panel.end.y - 20), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiTheme.MUTED)


## En liten rundad färgruta i förklaringen.
func _swatch(at: Vector2, color: Color) -> void:
	var st := UiTheme.badge_style(color, 6.0)
	st.border_color = Color(1, 1, 1, 0.3)
	st.set_border_width_all(1)
	draw_style_box(st, Rect2(at, Vector2(18, 18)))


func _to_map(p: Vector2) -> Vector2:
	return _map_rect.position + map.world_to_uv(p) * _map_rect.size
