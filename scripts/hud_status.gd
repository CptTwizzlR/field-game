extends PanelContainer
## Statuspanelen nere till vänster (Pace 24 steg 5): kaptenens Dumpling i den färg spelaren
## valt, skrovmätare (persika), skeppsdelarnas skick som små etiketter (matcha = hel,
## guld = skadad, persika = borta) och farten stort i km/h.

const CrewScript := preload("res://scripts/dumpling_crew.gd")
## Delarna i etiketterna: namn, delar som ingår, och ord för skadad/borta (rätt böjning).
const GROUPS := [
	["Mast", ["mast_lower", "mast_upper", "sail"], "skadad", "borta"],
	["Hjul", ["wheel_left", "wheel_right"], "skadat", "borta"],
	["Roder", ["rudder"], "skadat", "borta"],
	["Kanoner", ["cannons_left", "cannons_right"], "skadade", "borta"],
]

var _captain: Control
var _hp_label: Label
var _hp_bar: ProgressBar
var _tags: Array[Label] = []
var _speed: Label
var _ground: Label
var _fit: Control   ## Pil vid underlaget: grön upp = delen passar bra, röd ned = passar dåligt
var _timer := 0.0


func _ready() -> void:
	var S := UiTheme.S
	add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.RADIUS_BIG, UiTheme.PANEL_ALPHA, 0))
	var st: StyleBoxFlat = get_theme_stylebox("panel")
	st.content_margin_left = 22 * S
	st.content_margin_right = 22 * S
	st.content_margin_top = 20 * S
	st.content_margin_bottom = 20 * S
	st.shadow_offset = Vector2(0, 8 * S)
	custom_minimum_size = Vector2(380 * S, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(14 * S))
	add_child(box)
	# Kaptenen och skrovet
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", int(14 * S))
	box.add_child(top)
	_captain = Control.new()
	_captain.custom_minimum_size = Vector2(62, 54) * S
	_captain.draw.connect(_draw_captain)
	top.add_child(_captain)
	var hull := VBoxContainer.new()
	hull.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hull.add_theme_constant_override("separation", int(6 * S))
	top.add_child(hull)
	var hull_row := HBoxContainer.new()
	hull.add_child(hull_row)
	hull_row.add_child(UiTheme.label("Skrov", "bold", 15, UiTheme.PEACH))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hull_row.add_child(spacer)
	_hp_label = UiTheme.label("", "title", 20)
	hull_row.add_child(_hp_label)
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(0, 16 * S)
	_hp_bar.add_theme_stylebox_override("background", UiTheme.badge_style(Color(UiTheme.DOUGH, 0.14), 10 * S))
	_hp_bar.add_theme_stylebox_override("fill", UiTheme.badge_style(UiTheme.PEACH, 10 * S))
	hull.add_child(_hp_bar)
	# Skeppsdelarnas skick
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", int(8 * S))
	box.add_child(tags)
	for g in GROUPS:
		var tag := UiTheme.label("", "bold", 13)  # texten och färgen sätts i _set_tag
		var tst := UiTheme.badge_style(Color(UiTheme.MATCHA, 0.2), 14 * S)
		tst.content_margin_left = 12 * S
		tst.content_margin_right = 12 * S
		tst.content_margin_top = 4 * S
		tst.content_margin_bottom = 4 * S
		tag.add_theme_stylebox_override("normal", tst)
		tags.add_child(tag)
		_tags.append(tag)
	# Farten
	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", int(8 * S))
	box.add_child(speed_row)
	_speed = UiTheme.label("0", "number", 36)
	speed_row.add_child(_speed)
	var unit := UiTheme.label("km/h", "bold", 15, UiTheme.TEXT2)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_row.add_child(unit)
	_ground = UiTheme.label("", "text", 13, UiTheme.MUTED)
	_ground.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_row.add_child(_ground)
	_fit = FitArrow.new()
	_fit.custom_minimum_size = Vector2(16, 16) * S
	_fit.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_row.add_child(_fit)
	Game.health_changed.connect(_on_health_changed)
	Game.captain_changed.connect(_captain.queue_redraw)
	_on_health_changed(Game.hp, Game.max_hp())


## Kaptenen: en rund Dumpling i den valda färgen, med två ögon (som i mockupen).
func _draw_captain() -> void:
	var look: Dictionary = CrewScript.captain_look(Game.captain)
	var dough: Color = look.dough
	var r := Rect2(Vector2.ZERO, _captain.size)
	var body := StyleBoxFlat.new()
	body.bg_color = dough
	body.corner_radius_top_left = int(r.size.x * 0.5)
	body.corner_radius_top_right = int(r.size.x * 0.5)
	body.corner_radius_bottom_left = int(r.size.y * 0.42)
	body.corner_radius_bottom_right = int(r.size.y * 0.42)
	body.border_width_bottom = int(6 * UiTheme.S)  # mörkare undersida
	body.border_color = dough.darkened(0.12)
	body.anti_aliasing = true
	_captain.draw_style_box(body, r)
	var eye := Color("#3A2A20")
	for x in [-0.12, 0.12]:
		_captain.draw_set_transform(r.get_center() + Vector2(r.size.x * x, -2 * UiTheme.S), 0.0, Vector2(0.8, 1.0))
		_captain.draw_circle(Vector2.ZERO, 4.5 * UiTheme.S, eye)
	_captain.draw_set_transform(Vector2.ZERO)


func _on_health_changed(hp: float, max_hp: float) -> void:
	var old := _hp_bar.value
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_hp_label.text = "%d / %d" % [ceili(hp), int(max_hp)]
	if hp < old:
		UiTheme.bounce(_hp_label, 0.12)


func _process(delta: float) -> void:
	var ship := get_tree().get_first_node_in_group("player")
	if ship == null:
		return
	_speed.text = str(roundi(ship.linear_velocity.length() * 3.6))
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25
	var on_land: bool = ship.ground_factor > 0.0
	_ground.text = "· " + (ship._surface.get("name", "") if on_land else ship._water.get("name", "Vatten"))
	# Passar delarna underlaget? Däcken på land, segel och skrov på vatten (Pace 10 steg 3–4)
	var fit := Game.part_fit("tires", ship.surface) if on_land else Game.parts_fit(["sail", "hull"], ship.water_type)
	var score := Game.fit_score(fit)
	_fit.set_fit(1 if score >= Balance.SHIP_PART_FIT_GOOD else (-1 if score <= Balance.SHIP_PART_FIT_BAD else 0))
	for i in GROUPS.size():
		_set_tag(_tags[i], GROUPS[i], ship.parts)


## En etikett efter den sämsta delen i gruppen: hel, skadad eller borta.
func _set_tag(tag: Label, group: Array, parts: ShipParts) -> void:
	var worst := "ok"
	for id in group[1]:
		var s := parts.state(id)
		if s == "gone" or (s == "damaged" and worst == "ok"):
			worst = s
	var color: Color = {"ok": UiTheme.MATCHA, "damaged": UiTheme.GOLD, "gone": UiTheme.PEACH}[worst]
	var text: String = group[0] + ("" if worst == "ok" else " " + (group[2] if worst == "damaged" else group[3]))
	if tag.text != text:
		tag.text = text
		tag.add_theme_color_override("font_color", color)
		(tag.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = Color(color, 0.2)
		if worst != "ok":
			UiTheme.bounce(tag)


## En liten pil vid underlaget (Pace 10 steg 3): grön uppåt när delen passar underlaget bra,
## röd nedåt när den passar dåligt, inget när den är lagom.
class FitArrow extends Control:
	var fit := 0

	func set_fit(f: int) -> void:
		if f != fit:
			fit = f
			queue_redraw()
			if f != 0:
				pivot_offset = size / 2.0
				UiTheme.bounce(self, 0.2)

	func _draw() -> void:
		if fit == 0:
			return
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		var col := UiTheme.MATCHA if fit > 0 else UiTheme.PEACH
		draw_circle(c, r, col)
		var d := -1.0 if fit > 0 else 1.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, d * r * 0.6), c + Vector2(-r * 0.55, -d * r * 0.3),
				c + Vector2(r * 0.55, -d * r * 0.3)]), UiTheme.PANEL)
