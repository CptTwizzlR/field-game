extends CanvasLayer
## HUD:
## - Styrningen visas i övre vänstra hörnet vid start och tonar sedan bort. Knappsymbolerna
##   byter automatiskt mellan tangentbord och PS-handkontroll efter vad man senast använde,
##   och rutan visas igen en stund när man byter.
## - Nere till vänster: en samlad, diskret statuspanel – skrov, fart, last, förråd,
##   material och kanoner. Den tonas ned när inget händer och fram vid ändringar.
## - Nere till höger: minikarta. Överst: kompass mot hamnen. M / Create: stor karta.
## - I hamnen: uppmaning att öppna hamnmenyn (✕ / F).
## - Vid en skatt: "Håll ✕ / F – gräv upp skatten" och en förloppsring.
## - Korta meddelanden mitt på skärmen (inlämning, köp, fullt lastrum …).
## - Pausmeny (Options / Esc / P) som går att styra med styrkors/spak och ✕/◯.

const HarborMenuScript := preload("res://scripts/harbor_menu.gd")
const MinimapScript := preload("res://scripts/minimap.gd")
const BigMapScript := preload("res://scripts/big_map.gd")
const CompassScript := preload("res://scripts/compass.gd")
const HudGoalScript := preload("res://scripts/hud_goal.gd")
var _goal: PanelContainer  ## Mål-rutan uppe till vänster (Pace 24 steg 3)

## Sätts av main.gd innan HUD:en läggs till.
var world_map: Node
var harbor_pos := Vector2.ZERO
var island_center := Vector2.ZERO  ## Hamnön (Pace 20) – ritas med en ring på kartorna
var island_radius := 0.0
var places: Array = []

@export var show_seconds := 8.0
@export var fade_seconds := 1.5

## Rader i styrningsrutan: [symboler, text]. Symbol = [sort, text] (se ButtonGlyph).
const KEYBOARD_ROWS := [
	[[["key", "W"], ["key", "S"]], "Gas / broms, back"],
	[[["key", "A"], ["key", "D"]], "Sväng"],
	[[["key", "Q"], ["key", "E"]], "Håll: sikta bredsida vänster / höger – släpp: skjut"],
	[[["key", "T"]], "Laga skeppet (planka/vrakdel)"],
	[[["key", "F"]], "Öppna hamnen (när du står i den)"],
	[[["key", "J"], ["key", "L"]], "Vrid kameran (eller höger musknapp)"],
	[[["key", "I"], ["key", "K"]], "Zooma – ut = högre och rakt uppifrån (eller mushjulet)"],
	[[["key", "U"], ["key", "O"]], "Tilta kameran (eller dra musen upp/ned)"],
	[[["key", "R"]], "Återställ skeppet"],
	[[["key", "M"]], "Karta"],
	[[["key", "Esc"]], "Paus"],
]
const GAMEPAD_ROWS := [
	[[["pill", "R1"], ["pill", "L1"]], "Gas / broms, back"],
	[[["stick", "L"]], "Sväng"],
	[[["pill", "L2"], ["pill", "R2"]], "Håll: sikta bredsida (tryck hårdare = längre) – släpp: skjut"],
	[[["square", ""]], "Laga skeppet (planka/vrakdel)"],
	[[["cross", ""]], "Öppna hamnen (när du står i den)"],
	[[["stick", "R"]], "Vrid (åt sidan) / tilta (upp/ned)"],
	[[["pill", "Styrkors"]], "Zooma (upp/ned) – ut = högre och rakt uppifrån"],
	[[["triangle", ""]], "Återställ skeppet"],
	[[["pill", "Create"]], "Karta"],
	[[["pill", "Options"]], "Paus"],
]
const GOAL_TEXT := "Samla skatter, sänk fiender och lämna in lasten i hamnen!"

var _controls_panel: PanelContainer
var _controls_box: VBoxContainer
var _controls_tween: Tween
var _minimap: Control
var _big_map: Control
var _compass: Control
var _hp_bar: ProgressBar
var _hp_label: Label
var _prompt: HBoxContainer
var _message: Label
var _message_tween: Tween
var _pause_root: Control
var _pause_hints: HBoxContainer
var _seed_label: Label  ## Världsfröet i pausmenyn (Pace 14 steg 5)
var _resume_button: Button
var _new_game_button: Button
var _new_game_armed := false  ## Första trycket på "Ny omgång" frågar, det andra startar
var _harbor_menu: Control
var _hunt_box: VBoxContainer
var _hunt_row: HBoxContainer
var _hunt_ring: Control
var _hunt_key := ""   # senaste text, så raden bara byggs om när den ändras


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # menyerna måste fungera när spelet är pausat
	_build_controls_panel()
	_goal = HudGoalScript.new()
	_goal.harbor = harbor_pos
	add_child(_goal)
	_build_status()
	_build_minimap()
	_build_compass()
	_build_prompt()
	_build_hunt()
	_build_message()
	_harbor_menu = Control.new()
	_harbor_menu.set_script(HarborMenuScript)
	add_child(_harbor_menu)
	_build_big_map()
	_build_pause_menu()
	Game.inventory_changed.connect(_on_inventory_changed)
	Game.health_changed.connect(_on_health_changed)
	Game.deposited.connect(func(summary: String) -> void: _show_message("Inlämnat: " + summary))
	Game.cargo_full.connect(func() -> void: _show_message("Lastrummet är fullt – åk hem och lämna in!"))
	Game.message.connect(_show_message)
	Game.harbor_changed.connect(func(_inside: bool) -> void: _update_prompt())
	Game.input_device_changed.connect(_on_input_device_changed)
	Game.hunt_changed.connect(_on_hunt_changed)
	_on_inventory_changed()
	_on_health_changed(Game.hp, Game.MAX_HP)
	_update_prompt()
	_show_controls(show_seconds)
	UiTheme.apply(self)  # typsnitt, färger och knappar från HUD-temat (Pace 24)


func _unhandled_input(event: InputEvent) -> void:
	if _harbor_menu.is_open() or _big_map.is_open():
		return  # menyn/kartan sköter sig själv
	if event.is_action_pressed("map") and not get_tree().paused:
		_prompt.visible = false
		_hunt_box.visible = false
		_big_map.open()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()
	elif get_tree().paused and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("back")):
		_set_paused(false)
		get_viewport().set_input_as_handled()
	elif not get_tree().paused and event.is_action_pressed("interact") and Game.player_in_harbor:
		_prompt.visible = false
		_harbor_menu.open()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_process_minimap()
	_process_status(delta)
	if not _harbor_menu.is_open() and not _pause_root.visible:
		_update_prompt()


func _reload_text(t: float) -> String:
	return "redo" if t <= 0.0 else "laddar %.1f s" % t


## Panelerna följer HUD-temat (Pace 24): mörk plommon, rundade hörn, mjuk skugga.
func _panel_style() -> StyleBoxFlat:
	return UiTheme.panel_style()


# --- Styrningsruta ------------------------------------------------------------

func _build_controls_panel() -> void:
	_controls_panel = PanelContainer.new()
	_controls_panel.position = Vector2(32, 118) * UiTheme.S  # under mål-rutan
	_controls_panel.add_theme_stylebox_override("panel", _panel_style())
	_controls_box = VBoxContainer.new()
	_controls_box.add_theme_constant_override("separation", 5)
	_controls_panel.add_child(_controls_box)
	add_child(_controls_panel)
	_fill_controls()


func _fill_controls() -> void:
	for child in _controls_box.get_children():
		child.queue_free()
	var title := Label.new()
	title.text = "Styrning – handkontroll" if Game.using_gamepad else "Styrning – tangentbord"
	title.add_theme_font_size_override("font_size", 18)
	_controls_box.add_child(title)
	for row in (GAMEPAD_ROWS if Game.using_gamepad else KEYBOARD_ROWS):
		_controls_box.add_child(_glyph_row(row[0], row[1]))
	if not Game.using_gamepad:
		_controls_box.add_child(_small_label("Piltangenterna funkar också för att köra."))
	_controls_box.add_child(_small_label(GOAL_TEXT))


func _glyph_row(glyphs: Array, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for g in glyphs:
		row.add_child(ButtonGlyph.make(g[0], g[1]))
	var label := Label.new()
	label.text = "  " + text
	label.add_theme_font_size_override("font_size", 17)
	row.add_child(label)
	return row


func _small_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.modulate = Color(1, 1, 1, 0.8)
	return label


## Visar styrningsrutan och tonar bort den efter `seconds` sekunder.
func _show_controls(seconds: float) -> void:
	if _controls_tween:
		_controls_tween.kill()
	_controls_panel.modulate.a = 1.0
	_controls_tween = create_tween()
	_controls_tween.tween_interval(seconds)
	_controls_tween.tween_property(_controls_panel, "modulate:a", 0.0, fade_seconds)


func _on_input_device_changed(_gamepad: bool) -> void:
	_fill_controls()
	_fill_pause_hints()
	_fill_prompt()
	if not get_tree().paused:
		_show_controls(4.0)


# --- Samlad statuspanel: liv, fart, last, förråd, material, kanoner ---------------

const IDLE_ALPHA := 0.45      ## Så genomskinlig panelen blir när inget händer
const WAKE_SECONDS := 4.0     ## Så länge den syns fullt efter en ändring
const NAME_COLOR := UiTheme.TEXT2
const VALUE_COLOR := UiTheme.DOUGH
const GOLD := UiTheme.GOLD

var _status: PanelContainer
var _damage_view: Control
const DamageViewScript := preload("res://scripts/damage_view.gd")
var _values := {}             # rad -> Label med värdet
var _wake_timer := 0.0
var _faded := false
var _last_reload := {-1: 0.0, 1: 0.0}


## Allt viktigt samlat i en panel nere till vänster, med samma typsnitt och färger.
## Panelen tonas ned när inget händer och fram när något ändras.
func _build_status() -> void:
	_status = PanelContainer.new()
	_status.add_theme_stylebox_override("panel", _panel_style())
	_status.anchor_top = 1.0
	_status.anchor_bottom = 1.0
	_status.offset_left = 16
	_status.offset_bottom = -16
	_status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_status.add_child(box)
	# Skrov: namn, värde och mätare
	var hp_row := HBoxContainer.new()
	hp_row.add_child(_name_label("Skrov"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(spacer)
	_hp_label = _value_label(VALUE_COLOR)
	hp_row.add_child(_hp_label)
	box.add_child(hp_row)
	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(300, 12)
	_hp_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.8, 0.4)
	fill.set_corner_radius_all(4)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.15, 0.15, 0.15, 0.9)
	bg.set_corner_radius_all(4)
	_hp_bar.add_theme_stylebox_override("fill", fill)
	_hp_bar.add_theme_stylebox_override("background", bg)
	box.add_child(_hp_bar)
	# Övriga rader i ett rutnät: namn | värde
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	# Raderna till vänster, skadeöversikten (skeppets delar) till höger (Pace 17 steg 8)
	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 12)
	box.add_child(stats_row)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_row.add_child(grid)
	_damage_view = DamageViewScript.new()
	_damage_view.ship = get_tree().get_first_node_in_group("player")
	stats_row.add_child(_damage_view)
	for row in [["speed", "Fart", VALUE_COLOR], ["cargo", "Last", GOLD], ["storage", "Förråd", VALUE_COLOR],
			["materials", "Material", VALUE_COLOR], ["cannons", "Kanoner", VALUE_COLOR]]:
		grid.add_child(_name_label(row[1]))
		var v := _value_label(row[2])
		grid.add_child(v)
		_values[row[0]] = v
	add_child(_status)
	_wake()


func _name_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", NAME_COLOR)
	return label


func _value_label(color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", color)
	label.pivot_offset = Vector2(0, 10)
	return label


## Visa panelen fullt en stund (något har ändrats).
func _wake() -> void:
	_wake_timer = WAKE_SECONDS
	if _faded or _status.modulate.a < 1.0:
		_faded = false
		create_tween().tween_property(_status, "modulate:a", 1.0, 0.15)


func _process_status(delta: float) -> void:
	var ship := get_tree().get_first_node_in_group("player")
	if ship and ship.has_method("broadside_reload"):
		var on_land: bool = ship.ground_factor > 0.0
		var ground: String = ship._surface.get("name", "–") if on_land else ship._water.get("name", "Vatten")
		_values.speed.text = "%d km/h  ·  %s" % [roundi(ship.linear_velocity.length() * 3.6), ground]
		var l: float = ship.broadside_reload(-1)
		var r: float = ship.broadside_reload(1)
		var lt := "borta" if ship.parts.is_gone("cannons_left") else _reload_text(l)
		var rt := "borta" if ship.parts.is_gone("cannons_right") else _reload_text(r)
		_values.cannons.text = "vänster %s  ·  höger %s" % [lt, rt]
		if l > _last_reload[-1] or r > _last_reload[1]:
			_wake()  # nyss sköt man
		_last_reload = {-1: l, 1: r}
	# Tona ned när inget hänt på en stund – men inte när skrovet är illa skadat
	if _wake_timer > 0.0:
		_wake_timer -= delta
	elif not _faded and Game.hp > Game.MAX_HP * 0.3:
		_faded = true
		create_tween().tween_property(_status, "modulate:a", IDLE_ALPHA, 1.0)


func _on_inventory_changed() -> void:
	var cargo := "%d / %d  –  %s" % [Game.onboard_total(), Game.capacity(), _list(Game.onboard, "tomt")]
	var storage := _list(Game.storage, "tomt")
	var mats := "%s, %s" % [Game.describe("plank", Game.materials.plank), Game.describe("wreck", Game.materials.wreck)]
	var changed := false
	for pair in [["cargo", cargo], ["storage", storage], ["materials", mats]]:
		var label: Label = _values[pair[0]]
		if label.text != pair[1]:
			if label.text != "":
				_pop(label)
				changed = true
			label.text = pair[1]
	if changed:
		_wake()


## "2 skatter, 1 tunna" – bara sorter som finns.
func _list(items: Dictionary, empty_text: String) -> String:
	var parts: Array[String] = []
	for kind in items:
		if items[kind] > 0:
			parts.append(Game.describe(kind, items[kind]))
	return ", ".join(parts) if not parts.is_empty() else empty_text


## Liten studs på en rad när den ändras.
func _pop(label: Label) -> void:
	label.scale = Vector2.ONE * 1.15
	create_tween().tween_property(label, "scale", Vector2.ONE, 0.25)


# --- Karta och kompass ---------------------------------------------------------

## Minikartan nere till höger.
func _build_minimap() -> void:
	_minimap = MinimapScript.new()
	_minimap.map = world_map
	_minimap.harbor = harbor_pos
	_minimap.island_center = island_center
	_minimap.island_radius = island_radius
	_minimap.anchor_left = 1.0
	_minimap.anchor_right = 1.0
	_minimap.anchor_top = 1.0
	_minimap.anchor_bottom = 1.0
	_minimap.offset_left = -206
	_minimap.offset_top = -206
	_minimap.offset_right = -16
	_minimap.offset_bottom = -16
	add_child(_minimap)


func _process_minimap() -> void:
	if _minimap.player == null:
		var ship := get_tree().get_first_node_in_group("player")
		_minimap.player = ship
		_big_map.player = ship
		_compass.player = ship
	_compass.visible = not get_tree().paused


## Kompass överst i mitten, med en markör mot hamnen.
func _build_compass() -> void:
	_compass = CompassScript.new()
	_compass.harbor = harbor_pos
	_compass.goal = _goal
	_compass.anchor_left = 0.5
	_compass.anchor_right = 0.5
	_compass.offset_left = -230 * UiTheme.S
	_compass.offset_right = 230 * UiTheme.S
	_compass.offset_top = 28 * UiTheme.S + 12 * UiTheme.S  # plats för markörerna ovanför
	_compass.offset_bottom = _compass.offset_top + 52 * UiTheme.S
	add_child(_compass)


## Stora kartan (M / Create).
func _build_big_map() -> void:
	_big_map = BigMapScript.new()
	_big_map.map = world_map
	_big_map.world = world_map.world if world_map else null
	_big_map.harbor = harbor_pos
	_big_map.island_center = island_center
	_big_map.island_radius = island_radius
	_big_map.places = places
	add_child(_big_map)


func _on_health_changed(hp: float, max_hp: float) -> void:
	var old := _hp_bar.value
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_hp_label.text = "%d / %d" % [ceili(hp), int(max_hp)]
	var f := hp / max_hp
	var fill: StyleBoxFlat = _hp_bar.get_theme_stylebox("fill")
	fill.bg_color = Color(0.35, 0.8, 0.4) if f > 0.5 else (Color(0.95, 0.75, 0.2) if f > 0.25 else Color(0.95, 0.3, 0.25))
	if hp < old:
		_hp_label.modulate = Color(1, 0.4, 0.4)
		create_tween().tween_property(_hp_label, "modulate", Color.WHITE, 0.4)
	if hp != old:
		_wake()  # tog skada eller lagade skeppet


# --- Uppmaning i hamnen ---------------------------------------------------------

func _build_prompt() -> void:
	_prompt = HBoxContainer.new()
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_bottom = -40
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_prompt)
	_fill_prompt()


func _fill_prompt() -> void:
	for child in _prompt.get_children():
		child.queue_free()
	_prompt.add_child(ButtonGlyph.make("cross") if Game.using_gamepad else ButtonGlyph.make("key", "F"))
	var label := Label.new()
	label.text = "  Öppna hamnen – uppgraderingar"
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	_prompt.add_child(label)


func _update_prompt() -> void:
	_prompt.visible = Game.player_in_harbor and not get_tree().paused


# --- Gräva / fiska -------------------------------------------------------------

func _build_hunt() -> void:
	_hunt_box = VBoxContainer.new()
	_hunt_box.anchor_left = 0.5
	_hunt_box.anchor_right = 0.5
	_hunt_box.anchor_top = 1.0
	_hunt_box.anchor_bottom = 1.0
	_hunt_box.offset_bottom = -110
	_hunt_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hunt_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hunt_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_hunt_box.visible = false
	add_child(_hunt_box)
	_hunt_ring = Control.new()
	_hunt_ring.custom_minimum_size = Vector2(64, 64)
	_hunt_ring.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hunt_ring.set_meta("progress", 0.0)
	_hunt_ring.draw.connect(_draw_ring)
	_hunt_box.add_child(_hunt_ring)
	_hunt_row = HBoxContainer.new()
	_hunt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_hunt_box.add_child(_hunt_row)


## Förloppsringen: grå ring med en guldbåge som växer medan man håller in.
func _draw_ring() -> void:
	var p: float = _hunt_ring.get_meta("progress")
	var c := _hunt_ring.size / 2.0
	_hunt_ring.draw_circle(c, 28.0, Color(0, 0, 0, 0.45))
	_hunt_ring.draw_arc(c, 24.0, 0.0, TAU, 48, Color(1, 1, 1, 0.25), 6.0, true)
	if p > 0.0:
		_hunt_ring.draw_arc(c, 24.0, -PI / 2.0, -PI / 2.0 + TAU * p, 48, Color(1.0, 0.82, 0.3), 6.0, true)


func _on_hunt_changed(kind: String, state: String, progress: float) -> void:
	_hunt_box.visible = kind != "" and not get_tree().paused
	if kind == "":
		_hunt_key = ""
		return
	_hunt_ring.visible = state == "ready"
	_hunt_ring.set_meta("progress", progress)
	_hunt_ring.queue_redraw()
	var key := "%s/%s/%s" % [kind, state, Game.using_gamepad]
	if key == _hunt_key:
		return
	_hunt_key = key
	for child in _hunt_row.get_children():
		child.queue_free()
	var text := ""
	match state:
		"ready":
			_hunt_row.add_child(_big_label("Håll  "))
			_hunt_row.add_child(ButtonGlyph.make("cross") if Game.using_gamepad else ButtonGlyph.make("key", "F"))
			text = "  – gräv upp skatten" if kind == "dig" else "  – fiska upp skatten"
		"stop":
			text = "Stanna för att gräva" if kind == "dig" else "Stanna för att fiska"
		"wrong":
			text = "Kör upp på land för att gräva" if kind == "dig" else "Lägg skeppet på vattnet ovanför vraket"
	_hunt_row.add_child(_big_label(text))


func _big_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	return label


# --- Meddelanden ----------------------------------------------------------------

func _build_message() -> void:
	_message = Label.new()
	_message.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_message.offset_top = 120
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", 32)
	_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_message.add_theme_constant_override("outline_size", 8)
	_message.modulate.a = 0.0
	add_child(_message)


func _show_message(text: String) -> void:
	_message.text = text
	if _message_tween:
		_message_tween.kill()
	_message_tween = create_tween()
	_message_tween.tween_property(_message, "modulate:a", 1.0, 0.15)
	_message_tween.tween_interval(2.0)
	_message_tween.tween_property(_message, "modulate:a", 0.0, 0.6)


# --- Pausmeny -------------------------------------------------------------------

func _build_pause_menu() -> void:
	_pause_root = Control.new()
	_pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.visible = false
	add_child(_pause_root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.add_child(center)
	var panel := PanelContainer.new()
	var style := _panel_style()
	style.bg_color = Color(0.05, 0.06, 0.08, 0.92)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Paus"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	box.add_child(title)

	_resume_button = _menu_button("Fortsätt", func() -> void: _set_paused(false))
	box.add_child(_resume_button)
	box.add_child(_menu_button("Återställ skeppet", _on_reset_ship_pressed))
	box.add_child(_menu_button("Visa styrningen", _on_show_controls_pressed))
	_new_game_button = _menu_button("Ny omgång", _on_new_game_pressed)
	box.add_child(_new_game_button)

	_pause_hints = HBoxContainer.new()
	_pause_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_hints.add_theme_constant_override("separation", 6)
	box.add_child(_pause_hints)
	_fill_pause_hints()

	# Världsfröet: samma frö ger samma skatter, fiender och drops
	_seed_label = Label.new()
	_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seed_label.add_theme_font_size_override("font_size", 15)
	_seed_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	box.add_child(_seed_label)


func _menu_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(300, 48)
	button.add_theme_font_size_override("font_size", 20)
	button.pressed.connect(on_pressed)
	return button


func _fill_pause_hints() -> void:
	for child in _pause_hints.get_children():
		child.queue_free()
	if Game.using_gamepad:
		_pause_hints.add_child(_glyph_row([["cross", ""]], "Välj   "))
		_pause_hints.add_child(_glyph_row([["circle", ""]], "Tillbaka"))
	else:
		_pause_hints.add_child(_glyph_row([["key", "Enter"]], "Välj   "))
		_pause_hints.add_child(_glyph_row([["key", "Esc"]], "Tillbaka"))


func _set_paused(paused: bool) -> void:
	get_tree().paused = paused
	_pause_root.visible = paused
	_update_prompt()
	_disarm_new_game()
	if paused:
		_seed_label.text = "Världsfrö: %d" % SeededRandom.world_seed
		_resume_button.grab_focus()  # så att styrkors/spak och ✕ fungerar direkt


func _on_reset_ship_pressed() -> void:
	var ship := get_tree().get_first_node_in_group("player")
	if ship and ship.has_method("reset_upright"):
		ship.reset_upright()
	_set_paused(false)


func _on_show_controls_pressed() -> void:
	_set_paused(false)
	_show_controls(show_seconds)


## Ny omgång nollställer allt, även sparfilen – därför måste man trycka två gånger.
func _on_new_game_pressed() -> void:
	if not _new_game_armed:
		_new_game_armed = true
		_new_game_button.text = "Säker? Allt nollställs – tryck igen"
		return
	_set_paused(false)
	Game.new_game()
	get_tree().reload_current_scene()


func _disarm_new_game() -> void:
	_new_game_armed = false
	if _new_game_button:
		_new_game_button.text = "Ny omgång"
