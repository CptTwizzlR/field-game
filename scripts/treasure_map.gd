extends Control
## En ritad skattkarta (Pace 22 steg 4): terrängen runt ett område på gammalt papper,
## med en röd streckad ring och ett kryss där skatten ungefär ligger, och en liten grön
## pil mot hamnön vid kanten. Norr är uppåt, som på minikartan.
## Höjderna läses en gång från världen (via noden i gruppen "quests").

const GRID := 30   ## Rutor åt varje håll som terrängen ritas med

var center := Vector2.ZERO   ## Kartans mitt (x, z) – ungefär där skatten ligger
var radius := Balance.QUEST_FIND_FUZZ  ## Den röda ringens radie i meter
var harbor := Vector2.INF    ## Hamnen (x, z): en pil vid kanten pekar dit
var _heights := PackedFloat32Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var quests := get_tree().get_first_node_in_group("quests")
	if quests and quests.main:
		harbor = quests.main.HARBOR_POS
		var span := Balance.QUEST_MAP_RADIUS
		_heights.resize(GRID * GRID)
		for j in GRID:
			for i in GRID:
				var p := center + Vector2((i + 0.5) / GRID * 2.0 - 1.0, (j + 0.5) / GRID * 2.0 - 1.0) * span
				_heights[j * GRID + i] = quests.main.height_at(p.x, p.y)
	resized.connect(queue_redraw)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("E9D5A8")
	paper.set_corner_radius_all(int(minf(size.x, size.y) * 0.08))
	paper.border_color = Color("B08D57")
	paper.set_border_width_all(maxi(2, int(3 * UiTheme.S)))
	draw_style_box(paper, rect)
	var inner := rect.grow(-6.0 * UiTheme.S)
	# Terrängen: vatten blågrått, strand ljus, land grönbrunt (som en gammal karta)
	if _heights.size() == GRID * GRID:
		var cell := inner.size / GRID
		for j in GRID:
			for i in GRID:
				var h := _heights[j * GRID + i]
				var c: Color
				if h < 0.0:
					c = Color("A9BFC4")
				elif h < 1.0:
					c = Color("E2C98F")
				else:
					c = Color("C9B57C").lerp(Color("8E9455"), clampf((h - 1.0) / 5.0, 0.0, 1.0))
				draw_rect(Rect2(inner.position + Vector2(i, j) * cell, cell + Vector2.ONE * 0.6), c)
	# Ringen och krysset
	var px := inner.size.x / (Balance.QUEST_MAP_RADIUS * 2.0)
	var mid := inner.get_center()
	var red := Color("B5402F")
	var rr := radius * px
	for k in 20:  # streckad ring
		var a := TAU * k / 20.0
		draw_arc(mid, rr, a, a + TAU / 40.0, 4, red, 2.5 * UiTheme.S, true)
	var x := rr * 0.35
	draw_line(mid + Vector2(-x, -x), mid + Vector2(x, x), red, 4.0 * UiTheme.S, true)
	draw_line(mid + Vector2(-x, x), mid + Vector2(x, -x), red, 4.0 * UiTheme.S, true)
	# Hamnön åt det här hållet: en grön rund bricka med en pil vid kartans kant
	if harbor != Vector2.INF and harbor.distance_to(center) > 1.0:
		var dir := (harbor - center).normalized()
		var l := 8.0 * UiTheme.S
		var at := mid + dir * (minf(inner.size.x, inner.size.y) / 2.0 - l * 1.4)
		var side := Vector2(-dir.y, dir.x)
		draw_circle(at, l * 1.25, UiTheme.PANEL)
		draw_circle(at, l * 1.05, UiTheme.MATCHA)
		draw_colored_polygon(PackedVector2Array([at + dir * l * 0.75, at - dir * l * 0.5 + side * l * 0.6,
				at - dir * l * 0.5 - side * l * 0.6]), UiTheme.PANEL)
	# Tunn mörk kant innanför papperet
	var edge := StyleBoxFlat.new()
	edge.draw_center = false
	edge.border_color = Color("8A6A3A", 0.5)
	edge.set_border_width_all(maxi(1, int(2 * UiTheme.S)))
	draw_style_box(edge, inner)
