extends Control
## Minikarta (Pace 8): visar närmaste omgivningen runt spelaren med norr uppåt.
## - spelaren som en pil i mitten (pekar åt skeppets håll)
## - hamnen som ett hus – utanför kartan visas den som en pil vid kanten
## - fiender som prickar i sin faction-färg när de är nära
## Kartbilden kommer från world_map.gd.

const VIEW_RADIUS := 160.0   ## Hur många meter åt varje håll minikartan visar
const ENEMY_COLOR := Color(0.95, 0.3, 0.25)  ## Fiender utan faction (Factions kommer i Pace 7)
const HARBOR_COLOR := Color(1.0, 0.85, 0.35)

var map: Node        ## world_map.gd
var player: Node3D
var harbor := Vector2.ZERO
var island_center := Vector2.ZERO  ## Hamnön: en guldring runt ön (Pace 20 steg 4)
var island_radius := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(190, 190)
	clip_contents = true


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.1, 0.16, 0.2))
	if map == null or player == null:
		return
	var center := Vector2(player.global_position.x, player.global_position.z)
	var px_per_m: float = float(map.SIZE) / WorldScale.WORLD_SIZE
	var src_half := VIEW_RADIUS * px_per_m
	var src_center: Vector2 = map.world_to_uv(center) * map.SIZE
	draw_texture_rect_region(map.texture, Rect2(Vector2.ZERO, s),
			Rect2(src_center - Vector2.ONE * src_half, Vector2.ONE * src_half * 2.0))

	# Fiender nära
	for enemy in get_tree().get_nodes_in_group("enemy"):
		var p := _to_screen(Vector2(enemy.global_position.x, enemy.global_position.z), center)
		if Rect2(Vector2.ZERO, s).has_point(p):
			var c: Color = enemy.get_meta("faction_color", ENEMY_COLOR)
			draw_circle(p, 4.0, Color.BLACK)
			draw_circle(p, 3.0, c)

	# Hamnön: guldring runt ön, så att den syns tydligt
	if island_radius > 0.0:
		var ic := _to_screen(island_center, center)
		var ir := island_radius * s.x / (VIEW_RADIUS * 2.0)
		draw_arc(ic, ir, 0.0, TAU, 40, Color(0, 0, 0, 0.6), 4.0, true)
		draw_arc(ic, ir, 0.0, TAU, 40, HARBOR_COLOR, 2.0, true)

	# Hamnen (eller en pil mot den vid kanten)
	var hp := _to_screen(harbor, center)
	var inner := Rect2(Vector2.ONE * 10.0, s - Vector2.ONE * 20.0)
	if inner.has_point(hp):
		_draw_house(hp, HARBOR_COLOR)
	else:
		var dir := (hp - s / 2.0).normalized()
		var edge := s / 2.0 + dir * (minf(s.x, s.y) / 2.0 - 12.0)
		_draw_arrow(edge, dir, HARBOR_COLOR, 9.0)

	# Spelaren: pil åt skeppets håll
	var fwd := -player.global_basis.z
	_draw_arrow(s / 2.0, Vector2(fwd.x, fwd.z).normalized(), Color.WHITE, 9.0)

	# Ram och "N"
	draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.5), false, 2.0)
	var font := get_theme_default_font()
	draw_string(font, Vector2(7.0, 18.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.8))


func _to_screen(p: Vector2, center: Vector2) -> Vector2:
	return size / 2.0 + (p - center) / VIEW_RADIUS * (size / 2.0)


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
