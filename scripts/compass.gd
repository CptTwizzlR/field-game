extends Control
## Kompass överst i mitten (Pace 8): visar vart kameran tittar (N, Ö, S, V) och en
## gul markör mot hamnen med avståndet. Är hamnen bakom en visas markören vid kanten
## med en pil åt det håll man ska svänga.

const SPAN := PI * 0.75   ## Hur stor vinkel kompassen visar åt varje håll
const HARBOR_COLOR := Color(1.0, 0.85, 0.35)
const LABELS := {0: "N", 45: "NÖ", 90: "Ö", 135: "SÖ", 180: "S", 225: "SV", 270: "V", 315: "NV"}

var player: Node3D
var harbor := Vector2.ZERO


func _ready() -> void:
	custom_minimum_size = Vector2(420, 52)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var w := size.x
	var mid := w / 2.0
	var bar := Rect2(0, 0, w, 26)
	draw_rect(bar, Color(0, 0, 0, 0.4))
	var f := -cam.global_basis.z
	var heading := atan2(f.x, -f.z)  # 0 = norr (-Z), positivt = österut (+X)
	var font := get_theme_default_font()

	# Streck och väderstreck
	for deg in range(0, 360, 15):
		var rel := wrapf(deg_to_rad(deg) - heading, -PI, PI)
		if absf(rel) > SPAN:
			continue
		var x := mid + rel / SPAN * mid
		var major := deg % 45 == 0
		draw_line(Vector2(x, 26), Vector2(x, 26 - (10 if major else 5)), Color(1, 1, 1, 0.7), 1.5)
		if major:
			var text: String = LABELS[deg]
			var color := Color(1.0, 0.45, 0.4) if deg == 0 else Color.WHITE
			draw_string(font, Vector2(x - 12, 14), text, HORIZONTAL_ALIGNMENT_CENTER, 24, 13, color)
	draw_line(Vector2(mid, 0), Vector2(mid, 26), Color(1, 1, 1, 0.9), 2.0)

	# Hamnen
	if player == null:
		return
	var p := Vector2(player.global_position.x, player.global_position.z)
	var to := harbor - p
	var dist := to.length()
	var bearing := atan2(to.x, -to.y)
	var rel := wrapf(bearing - heading, -PI, PI)
	var x := mid + clampf(rel / SPAN, -1.0, 1.0) * (mid - 10.0)
	var tip := Vector2(x, 28)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-7, 10), tip + Vector2(7, 10)]), HARBOR_COLOR)
	var label := "Hamnen %d m" % roundi(dist)
	if absf(rel) > SPAN:
		label = ("◀ " if rel < 0 else "") + label + (" ▶" if rel > 0 else "")
		label = label.replace("◀ ", "< ").replace(" ▶", " >")  # pilarna saknas i typsnittet
	draw_string_outline(font, Vector2(x - 60, 50), label, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, 4, Color.BLACK)
	draw_string(font, Vector2(x - 60, 50), label, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, HARBOR_COLOR)
