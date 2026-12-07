extends PanelContainer
## Mål-rutan uppe till vänster (Pace 24 steg 3): ikon i en rund bricka, ordet "Mål", en kort
## text och avståndet dit. Förberedd för mål-systemet i Pace 21 (set_goal); tills dess visar
## den närmaste skatten, eller hamnön när man har last att lämna in.

signal goal_changed  ## Ett nytt mål visas (HUD:en tonar då fram panelerna)

var _badge: PanelContainer
var _icon: TextureRect
var _text: Label
var _distance: Label
var _timer := 0.0
var _goal_name := ""
var _fixed := false            # true när något annat (Pace 21) har satt målet
var _target := Vector2.INF     # målets plats (x, z), eller INF om inget avstånd ska visas
var harbor := Vector2.ZERO     ## Hamnens plats (för "lämna in lasten")


func _ready() -> void:
	position = Vector2(32, 28) * UiTheme.S
	add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.RADIUS, UiTheme.PANEL_ALPHA, 10 * UiTheme.S))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(14 * UiTheme.S))
	add_child(row)
	_badge = UiTheme.icon_badge("treasure", UiTheme.GOLD, 48.0)
	row.add_child(_badge)
	_icon = _badge.get_child(0)
	var col := VBoxContainer.new()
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


## Sätter ett mål (mål-systemet i Pace 21): ikon (se UiTheme.ICONS), färg, text och plats.
## target = Vector2.INF betyder inget avstånd.
func set_goal(icon: String, color: Color, text: String, target: Vector2 = Vector2.INF) -> void:
	_fixed = true
	_show(icon, color, text, target)


func clear_goal() -> void:
	_fixed = false
	_update()


func _show(icon: String, color: Color, text: String, target: Vector2) -> void:
	if _goal_name != icon + text:
		_goal_name = icon + text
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


## Tills mål-systemet finns: lämna in lasten om man har något, annars närmaste skatten.
func _update() -> void:
	var ship := get_tree().get_first_node_in_group("player") as Node3D
	if ship == null:
		return
	var here := Vector2(ship.global_position.x, ship.global_position.z)
	if not _fixed:
		if Game.onboard_total() > 0:
			_show("harbor", UiTheme.MATCHA, "Lämna in lasten", harbor)
		else:
			var best := Vector2.INF
			for site in get_tree().get_nodes_in_group("treasure_site"):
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
	_distance.text = "%d m %s" % [roundi(to.length()), _direction(to)]


## Väderstreck på svenska (norr = -Z, som kompassen).
static func _direction(to: Vector2) -> String:
	var deg := fposmod(rad_to_deg(atan2(to.x, -to.y)), 360.0)
	var names := ["norrut", "åt nordost", "österut", "åt sydost", "söderut", "åt sydväst", "västerut", "åt nordväst"]
	return names[int(round(deg / 45.0)) % 8]
