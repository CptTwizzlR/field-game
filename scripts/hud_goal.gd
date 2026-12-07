extends PanelContainer
## Mål-rutan uppe till vänster (Pace 24 steg 3): ikon i en rund bricka, ordet "Mål", en kort
## text och avståndet dit. Mål-systemet (Pace 21 steg 1): ett valt mål i Game.goal visas
## först; annars närmaste skatt, eller hamnön när lastrummet är fullt. Kompassen och
## minikartan visar samma mål (läser `_target`).

signal goal_changed  ## Ett nytt mål visas (HUD:en tonar då fram panelerna)

var _badge: PanelContainer
var _icon: TextureRect
var _text: Label
var _distance: Label
var _timer := 0.0
var _goal_name := ""
var _target := Vector2.INF     # målets plats (x, z), eller INF om inget avstånd ska visas
var harbor := Vector2.ZERO     ## Hamnens plats (för "lämna in lasten")
var icon_name := "treasure"    ## Målets ikon och färg (kompassen och minikartan använder samma)
var color := UiTheme.GOLD
const TreasureMapScript := preload("res://scripts/treasure_map.gd")
var _map: Control = null       # skattkartan under texten (Hitta-uppdrag, Pace 22 steg 4)
var _col: VBoxContainer


func _ready() -> void:
	position = Vector2(32, 28) * UiTheme.S
	add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.RADIUS, UiTheme.PANEL_ALPHA, 10 * UiTheme.S))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(14 * UiTheme.S))
	add_child(row)
	_badge = UiTheme.icon_badge("treasure", UiTheme.GOLD, 48.0)
	_badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN  # stannar rund även med skattkartan
	row.add_child(_badge)
	_icon = _badge.get_child(0)
	var col := VBoxContainer.new()
	_col = col
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	col.add_child(UiTheme.label("Mål", "bold", 13, UiTheme.GOLD))
	_text = UiTheme.label("", "title", 22)
	col.add_child(_text)
	_distance = UiTheme.label("", "bold", 14, UiTheme.TEXT2)
	col.add_child(_distance)
	var pad := Control.new()  # lite luft till höger, som i mockupen
	pad.custom_minimum_size = Vector2(10 * UiTheme.S, 0)
	row.add_child(pad)
	_update()
	Game.goal_changed.connect(_update)


func _show(icon: String, color: Color, text: String, target: Vector2) -> void:
	if _goal_name != icon + text:
		_goal_name = icon + text
		icon_name = icon
		self.color = color
		_icon.texture = UiTheme.icon(icon)
		_icon.modulate = color.darkened(0.78)
		(_badge.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = color
		_text.text = text
		UiTheme.bounce(_badge)
		goal_changed.emit()
	_target = target


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.3
		_update()


## Valt mål först; annars hem med full last, annars närmaste skatt.
func _update() -> void:
	var ship := get_tree().get_first_node_in_group("player") as Node3D
	if ship == null:
		return
	var here := Vector2(ship.global_position.x, ship.global_position.z)
	if not Game.goal.is_empty():
		_show(Game.goal.icon, Game.goal.color, Game.goal.text, Game.goal_target())
		_show_map(Game.goal.get("map", false), _target, Game.goal.get("radius", 0.0))
	else:
		_show_map(false, Vector2.ZERO, 0.0)
		if Game.cargo_space_left() <= 0:
			_show("harbor", UiTheme.MATCHA, "Lämna in lasten", harbor)
		else:
			var best := Vector2.INF
			for site in get_tree().get_nodes_in_group("treasure_site"):
				if site._taken:
					continue
				var p := Vector2(site.global_position.x, site.global_position.z)
				if best == Vector2.INF or p.distance_to(here) < best.distance_to(here):
					best = p
			_show("treasure", UiTheme.GOLD, "Hitta en skatt", best)
	if _target == Vector2.INF:
		_distance.text = ""
		_distance.visible = false
		return
	_distance.visible = true
	var to := _target - here
	var about := "ca " if Game.goal.get("radius", 0.0) > 0.0 else ""
	_distance.text = "%s%d m %s" % [about, roundi(to.length()), _direction(to)]


## Skattkartan under målets text: visas för mål som har en karta (Hitta-uppdrag).
func _show_map(on: bool, at: Vector2, radius: float) -> void:
	if not on:
		if _map:
			_map.queue_free()
			_map = null
		return
	if _map and _map.center == at:
		return
	if _map:
		_map.queue_free()
	_map = TreasureMapScript.new()
	_map.center = at
	_map.radius = radius
	_map.custom_minimum_size = Vector2(190, 140) * UiTheme.S
	_col.add_child(_map)
	UiTheme.bounce(_map)


## Väderstreck på svenska (norr = -Z, som kompassen).
static func _direction(to: Vector2) -> String:
	var deg := fposmod(rad_to_deg(atan2(to.x, -to.y)), 360.0)
	var names := ["norrut", "åt nordost", "österut", "åt sydost", "söderut", "åt sydväst", "västerut", "åt nordväst"]
	return names[int(round(deg / 45.0)) % 8]
