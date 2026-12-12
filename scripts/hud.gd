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
const TradeMenuScript := preload("res://scripts/trade_menu.gd")
const MinimapScript := preload("res://scripts/minimap.gd")
const BigMapScript := preload("res://scripts/big_map.gd")
const CompassScript := preload("res://scripts/compass.gd")
const HudGoalScript := preload("res://scripts/hud_goal.gd")
const LogbookScript := preload("res://scripts/logbook.gd")
const DreamVisionScript := preload("res://scripts/dream_vision.gd")
var _dream: Control  ## Drömsynen när en fyr tänds (Pace 25 steg 6)
var _logbook: Control  ## Loggboken (Pace 22 steg 8)
var _logbook_from_pause := false
const DREAM_DELAY := 1.6  ## Sekunder från att fyren tänds tills drömsynen börjar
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
var _last_hp := -1.0
var _message: Label
var _message_tween: Tween
var _pause_root: Control
var _pause_hints: HBoxContainer
var _seed_label: Label  ## Världsfröet i pausmenyn (Pace 14 steg 5)
var _resume_button: Button
var _new_game_button: Button
var _new_game_armed := false  ## Första trycket på "Ny omgång" frågar, det andra startar
var _harbor_menu: Control
var _trade_menu: Control       ## Handel med en handlare i hamnen (Pace 6 steg 4)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # menyerna måste fungera när spelet är pausat
	_build_controls_panel()
	_goal = HudGoalScript.new()
	_goal.harbor = harbor_pos
	_goal.goal_changed.connect(func() -> void: if _status: _wake())
	add_child(_goal)
	_build_status()
	_build_minimap()
	_build_compass()
	_build_center()
	_build_message()
	_harbor_menu = Control.new()
	_harbor_menu.set_script(HarborMenuScript)
	add_child(_harbor_menu)
	_trade_menu = TradeMenuScript.new()
	add_child(_trade_menu)
	_trade_menu.closed.connect(_update_prompt)
	_build_big_map()
	_logbook = LogbookScript.new()
	add_child(_logbook)
	_dream = DreamVisionScript.new()
	add_child(_dream)
	_dream.finished.connect(_update_prompt)
	# En stund efter att fyren tänts (så att man hinner se ljuset) kommer drömsynen
	Game.lighthouse_lit.connect(func(id: String) -> void:
		_center.hide_prompt()
		get_tree().create_timer(DREAM_DELAY, false).timeout.connect(func() -> void:
			if not _dream.is_playing():
				_dream.play(GameData.lighthouse(id))))
	_logbook.closed.connect(func() -> void:
		if _logbook_from_pause:
			_pause_root.visible = true
			_resume_button.grab_focus()
		else:
			get_tree().paused = false
			_update_prompt())
	_build_pause_menu()
	Game.inventory_changed.connect(_on_inventory_changed)
	Game.health_changed.connect(_on_health_changed)
	Game.deposited.connect(func(summary: String) -> void: _center.celebrate(_last_cargo_total, summary))
	# Drömskärva (Pace 25 steg 7): flyger upp och glimmar
	Game.dream_shard_found.connect(func() -> void:
		var to := Vector2(get_viewport().get_visible_rect().size.x / 2.0, 40.0 * UiTheme.S)
		_center.reward_fly("+1 drömskärva!", to))
	# Klart uppdrag (Pace 22 steg 4–8): konfetti, skatterna räknas upp och belöningen står under
	Game.quest_completed.connect(func(id: String) -> void:
		var q := GameData.quest(id)
		if q:
			var parts: Array[String] = []
			for kind in q.reward:
				parts.append(Game.describe(kind, int(q.reward[kind])))
			_center.celebrate(int(q.reward.get("treasure", 0)), "%s\n%s" % [q.title, ", ".join(parts)]))
	Game.cargo_full.connect(func() -> void: _show_message("Lastrummet är fullt – åk hem och lämna in!"))
	Game.message.connect(_show_message)
	Game.harbor_changed.connect(func(_inside: bool) -> void: _update_prompt())
	# Uppdragsgivarna (Pace 22 steg 7) – Quests-noden kan komma efter HUD:en
	(func() -> void:
		if _quests():
			_quests().giver_changed.connect(_update_prompt)).call_deferred()
	Game.input_device_changed.connect(_on_input_device_changed)
	Game.hunt_changed.connect(_on_hunt_changed)
	_on_inventory_changed()
	_on_health_changed(Game.hp, Game.max_hp())
	_update_prompt()
	# Styrningsrutan visas inte av sig själv vid start längre (Pace 21 steg 7) – uppmaningarna
	# vid sakerna lär ut knapparna. Den finns i pausmenyn och visas när man byter kontroll.
	_controls_panel.modulate.a = 0.0
	UiTheme.apply(self)  # typsnitt, färger och knappar från HUD-temat (Pace 24)
	get_viewport().size_changed.connect(_fit_to_window)
	_fit_to_window()


func _unhandled_input(event: InputEvent) -> void:
	if _harbor_menu.is_open() or _trade_menu.is_open() or _big_map.is_open() or _logbook.is_open() or _dream.is_playing():
		return  # menyn/kartan/loggboken sköter sig själv
	if event.is_action_pressed("logbook") and not get_tree().paused:
		open_logbook()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("map") and not get_tree().paused:
		_center.hide_prompt()
		_big_map.open()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()
	elif get_tree().paused and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("back")):
		_set_paused(false)
		get_viewport().set_input_as_handled()
	elif not get_tree().paused and event.is_action_pressed("interact") and _quests() and _quests().near_giver:
		# Uppdragsgivare (Pace 22 steg 7): ta Dumplingens uppdrag (fullt = brickan studsar)
		if not _quests().talk():
			UiTheme.bounce(_center, 0.08)
		get_viewport().set_input_as_handled()
	elif not get_tree().paused and event.is_action_pressed("interact") and _traders() and _traders().near_trader:
		# Handlare (Pace 6 steg 4): handla
		_center.hide_prompt()
		_trade_menu.open(_traders().near_data())
		get_viewport().set_input_as_handled()
	elif not get_tree().paused and event.is_action_pressed("interact") and Game.player_in_harbor:
		_center.hide_prompt()
		_learned.harbor += 1
		_harbor_menu.open()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_process_minimap()
	_process_status(delta)
	if not _harbor_menu.is_open() and not _trade_menu.is_open() and not _pause_root.visible:
		_update_prompt()


# --- Skalning i små fönster (Pace 24 steg 10) -------------------------------------

## Spelet skalar hela bilden efter fönstret (stretch "canvas_items"). I ett litet
## webbläsarfönster blir texten då för liten, så HUD:en förstoras lite – men bara så
## mycket att panelerna fortfarande får plats bredvid varandra.
func _fit_to_window() -> void:
	var root := get_tree().root
	var win := Vector2(root.size)
	var base := Vector2(1280, 720)
	var s := minf(win.x / base.x, win.y / base.y)  # hur mycket spelet skalas nu
	if s <= 0.0:
		return
	var canvas := win / s  # ytan HUD:en har att rita på (minst 1280 × 720)
	var f := clampf(UiTheme.MIN_UI_SCALE / s, 1.0, UiTheme.MAX_UI_BOOST)
	f = minf(f, minf(canvas.x / UiTheme.MIN_HUD_SIZE.x, canvas.y / UiTheme.MIN_HUD_SIZE.y))
	root.content_scale_factor = maxf(f, 1.0)


# --- Styrningsruta ------------------------------------------------------------

func _build_controls_panel() -> void:
	_controls_panel = PanelContainer.new()
	# Uppe till höger, så att den inte skymmer mål-rutan eller statuspanelen
	_controls_panel.anchor_left = 1.0
	_controls_panel.anchor_right = 1.0
	_controls_panel.offset_right = -32 * UiTheme.S
	_controls_panel.offset_top = 104 * UiTheme.S  # under kompassen
	_controls_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_controls_panel.scale = Vector2.ONE * 0.78  # lite mindre – den visas bara en stund
	_controls_panel.resized.connect(func() -> void: _controls_panel.pivot_offset = Vector2(_controls_panel.size.x, 0))
	_controls_panel.add_theme_stylebox_override("panel", UiTheme.panel_style())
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
	var label := UiTheme.label("  " + text, "bold", 17, UiTheme.DOUGH)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
	_update_prompt()
	_minimap.fill_label()
	if not get_tree().paused:
		_show_controls(4.0)


# --- Paneler: status, last/material/kanoner och mål --------------------------------

const IDLE_ALPHA := 0.45      ## Så genomskinliga panelerna blir när inget händer
const WAKE_SECONDS := 4.0     ## Så länge den syns fullt efter en ändring

var _status: PanelContainer
const HudStatusScript := preload("res://scripts/hud_status.gd")
const HudCargoScript := preload("res://scripts/hud_cargo.gd")
var _cargo: HBoxContainer  ## Last, material och kanoner nere i mitten
var _wake_timer := 0.0
var _faded := false
var _last_reload := {-1: 0.0, 1: 0.0}


## Allt viktigt samlat i en panel nere till vänster, med samma typsnitt och färger.
## Panelen tonas ned när inget händer och fram när något ändras.
func _build_status() -> void:
	# Statuspanelen nere till vänster (Pace 24 steg 5): kapten, skrov, delarnas skick och fart
	_status = HudStatusScript.new()
	_status.anchor_top = 1.0
	_status.anchor_bottom = 1.0
	_status.offset_left = 32 * UiTheme.S
	_status.offset_bottom = -32 * UiTheme.S
	_status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_status)
	# Last, material och kanoner nere i mitten (Pace 24 steg 6)
	_cargo = HudCargoScript.new()
	_cargo.anchor_top = 1.0
	_cargo.anchor_bottom = 1.0
	_cargo.offset_left = (32 + 380 + 32) * UiTheme.S
	_cargo.offset_bottom = -32 * UiTheme.S
	_cargo.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_cargo)
	_wake()


## Panelerna som tonas ned när inget händer – kompassen och minikartan syns alltid.
func _fading_panels() -> Array[Control]:
	return [_status, _cargo, _goal]


## Visa panelerna fullt en stund (något har ändrats).
func _wake() -> void:
	_wake_timer = WAKE_SECONDS
	if _faded or _status.modulate.a < 1.0:
		_faded = false
		for panel in _fading_panels():
			UiTheme.fade(panel, 1.0, 0.15)


func _process_status(delta: float) -> void:
	var ship := get_tree().get_first_node_in_group("player")
	if ship and ship.has_method("broadside_reload"):
		var l: float = ship.broadside_reload(-1)
		var r: float = ship.broadside_reload(1)
		if l > _last_reload[-1] or r > _last_reload[1]:
			_wake()  # nyss sköt man
		_last_reload = {-1: l, 1: r}
	if _hunt.kind != "":
		_wake_timer = maxf(_wake_timer, 1.0)  # medan man gräver/fiskar syns panelerna fullt
	# Tona ned när inget hänt på en stund – men inte när skrovet är illa skadat
	if _wake_timer > 0.0:
		_wake_timer -= delta
	elif not _faded and Game.hp > Game.max_hp() * 0.3:
		_faded = true
		for panel in _fading_panels():
			UiTheme.fade(panel, IDLE_ALPHA, 1.0)


## Last eller material ändrades: visa panelerna fullt en stund (panelerna sköter sig själva).
func _on_inventory_changed() -> void:
	_wake()
	_reward_pickups()


# --- Karta och kompass ---------------------------------------------------------

## Minikartan nere till höger.
func _build_minimap() -> void:
	_minimap = MinimapScript.new()
	_minimap.map = world_map
	_minimap.harbor = harbor_pos
	_minimap.island_center = island_center
	_minimap.island_radius = island_radius
	_minimap.goal = _goal
	_minimap.anchor_left = 1.0
	_minimap.anchor_right = 1.0
	_minimap.anchor_top = 1.0
	_minimap.anchor_bottom = 1.0
	# Rund karta nere till höger; kontrollen är lite större än kartan (plats för en ring runt)
	var full: float = MinimapScript.MAP_SIZE + MinimapScript.RING_SPACE * 2.0
	var edge: float = 32 * UiTheme.S - MinimapScript.RING_SPACE
	_minimap.offset_left = -edge - full
	_minimap.offset_top = -edge - full
	_minimap.offset_right = -edge
	_minimap.offset_bottom = -edge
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


func _on_health_changed(hp: float, _max_hp: float) -> void:
	if hp != _last_hp:
		_wake()  # tog skada eller lagade skeppet (statuspanelen visar skrovet)
	_last_hp = hp


# --- Uppmaning och belöning i mitten (Pace 24 steg 8) ------------------------------

const HudCenterScript := preload("res://scripts/hud_center.gd")
var _center: Control
var _hunt := {"kind": "", "state": "", "progress": 0.0}  ## Senaste läget från grävning/fiske
var _hunt_key := ""      ## Vad mitten visar just nu (testerna läser den)
var _seen := {}
## Hur många gånger man har grävt, fiskat och öppnat hamnen (Pace 21 steg 7). Efter
## UiTheme.LEARN_COUNT gånger visas bara knappen, utan text.
var _learned := {"dig": 0, "fish": 0, "harbor": 0}
var _last_cargo_total := 0  ## Saker i lastrummet före senaste ändringen (räknas upp vid inlämning)          ## Last och material förra gången, för att se vad som plockades upp


func _build_center() -> void:
	_center = HudCenterScript.new()
	_center.anchor_left = 0.5
	_center.anchor_right = 0.5
	_center.anchor_top = 1.0
	_center.anchor_bottom = 1.0
	_center.offset_top = -200 * UiTheme.S  # ovanför panelerna nere i mitten
	_center.offset_bottom = -200 * UiTheme.S
	add_child(_center)
	_seen = _inventory_snapshot()


## Öppnar loggboken (L / pekplattan, eller från pausmenyn). Spelet står still under tiden.
func open_logbook(from_pause := false) -> void:
	_logbook_from_pause = from_pause
	_center.hide_prompt()
	if from_pause:
		_pause_root.visible = false
	get_tree().paused = true
	_logbook.open()


func _lighthouses() -> Node:
	return get_tree().get_first_node_in_group("lighthouses") if is_inside_tree() else null


func _traders() -> Node:
	return get_tree().get_first_node_in_group("traders") if is_inside_tree() else null


func _quests() -> Node:
	return get_tree().get_first_node_in_group("quests") if is_inside_tree() else null


func _interact_glyph() -> Array:
	return ["cross", ""] if Game.using_gamepad else ["key", "F"]


## Väljer vad mitten visar: grävning/fiske först, annars hamnen, annars ingenting.
func _update_prompt() -> void:
	if not is_inside_tree():
		return  # t.ex. när spelet stängs och hamnen märker att skeppet försvann
	if get_tree().paused:
		_center.hide_prompt()
		_hunt_key = ""
		return
	var kind: String = _hunt.kind
	var state: String = _hunt.state
	var key := "%s/%s/%s" % [kind, state, Game.using_gamepad]
	var anchor: Variant = null
	var learned := false
	if kind != "":
		var dig := kind == "dig"
		var site: Node3D = _hunt_site()
		if site:
			anchor = site.global_position + Vector3.UP * 0.6
		learned = state == "ready" and _learned[kind] >= UiTheme.LEARN_COUNT
		match state:
			"ready":
				_center.show_prompt(key, _interact_glyph(), "",
						"Håll för att gräva" if dig else "Håll för att fiska", _hunt.progress)
			"stop":
				_center.show_prompt(key, [], "treasure", "Stanna för att gräva" if dig else "Stanna för att fiska", 0.0)
			_:
				_center.show_prompt(key, [], "treasure" if dig else "wreck",
						"Kör upp på land" if dig else "Lägg dig över vraket", 0.0)
	elif _lighthouses() and _lighthouses().near:
		# Fyr (Pace 25 steg 4): håll för att tända – eller hur mycket dimglas som fattas
		var lh = _lighthouses()
		var tower: Node3D = lh.near
		var cost: int = Game.lighthouse_cost(tower.data.id)
		var have: int = Game.materials.dimglass
		anchor = tower.global_position + Vector3.UP * 9.0
		if have >= cost:
			key = "lighthouse/%s/%s" % [tower.data.id, Game.using_gamepad]
			_center.show_prompt(key, _interact_glyph(), "", "Håll för att tända fyren", lh.hold)
		else:
			key = "lighthouse/%s/%d" % [tower.data.id, have]
			_center.show_prompt(key, [], "dimglass", "%d / %d" % [have, cost], float(have) / cost)
	elif _quests() and _quests().near_giver:
		# Uppdragsgivare: knappen, uppdragets namn och ikon ovanför Dumplingen
		var giver: Node3D = _quests().near_giver
		var q: QuestData = _quests().giver_quest(giver)
		key = "giver/%s/%s" % [q.id, Game.using_gamepad]
		_center.show_prompt(key, _interact_glyph(), "", q.title)
		anchor = giver.global_position + Vector3.UP * 0.8
	elif _traders() and _traders().near_trader:
		# Handlare: knappen, handlarens namn och butiksikonen ovanför Dumplingen
		var t: Node3D = _traders().near_trader
		key = "trader/%s/%s" % [t.get_meta("trader"), Game.using_gamepad]
		_center.show_prompt(key, _interact_glyph(), "", _traders().near_data().name)
		anchor = t.global_position + Vector3.UP * 0.8
	elif Game.player_in_harbor:
		key = "harbor/%s" % Game.using_gamepad
		_center.show_prompt(key, _interact_glyph(), "", "Öppna hamnen")
		anchor = Vector3(harbor_pos.x, 1.5, harbor_pos.y)
		learned = _learned.harbor >= UiTheme.LEARN_COUNT
	else:
		_center.hide_prompt()
		key = ""
	_center.anchor_world = anchor
	_center.set_text_visible(not learned)
	_hunt_key = key


## Skattplatsen man står vid just nu (grävning/fiske), eller null.
func _hunt_site() -> Node3D:
	var hunt := get_parent().get_node_or_null("TreasureHunt")
	return hunt._site if hunt and is_instance_valid(hunt._site) else null


func _on_hunt_changed(kind: String, state: String, progress: float) -> void:
	if kind == "" and _hunt.kind != "" and _hunt.progress > 0.8:
		_learned[_hunt.kind] += 1  # grävde/fiskade klart
	_hunt = {"kind": kind, "state": state, "progress": progress}
	_update_prompt()


func _inventory_snapshot() -> Dictionary:
	var snap := {}
	for kind in Game.onboard:
		snap[kind] = Game.onboard[kind]
	for kind in Game.materials:
		snap[kind] = Game.materials[kind]
	return snap


## Allt som blev fler sedan sist flyger upp i guld, t.ex. "+1 skatt!".
func _reward_pickups() -> void:
	if not is_inside_tree():
		return
	var now := _inventory_snapshot()
	_last_cargo_total = 0
	for kind in Game.onboard:
		_last_cargo_total += _seen.get(kind, 0)
	_seen_rewards(now)
	_seen = now


## Allt som blev fler flyger som "+1 skatt" till lastrummet (eller materialpanelen),
## som studsar när det kommer fram (Pace 21 steg 6).
func _seen_rewards(now: Dictionary) -> void:
	if get_tree().paused:
		return
	var cargo: Array[String] = []
	var mats: Array[String] = []
	for kind in now:
		var more: int = now[kind] - _seen.get(kind, 0)
		if more > 0:
			(mats if Game.materials.has(kind) else cargo).append("+" + Game.describe(kind, more))
	for group in [[cargo, _cargo.cargo_panel], [mats, _cargo.material_panel]]:
		if group[0].is_empty():
			continue
		var panel: Control = group[1]
		var to: Vector2 = panel.get_global_rect().get_center()
		_center.reward_fly(", ".join(group[0]) + "!", to, func() -> void:
			panel.pivot_offset = panel.size / 2.0
			UiTheme.bounce(panel, 0.1))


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

	_pause_root.add_child(UiTheme.menu_dim())

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.menu_panel())
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(UiTheme.menu_title("Paus"))

	_resume_button = _menu_button("Fortsätt", func() -> void: _set_paused(false))
	box.add_child(_resume_button)
	var log_button := _menu_button("  Loggbok", func() -> void: open_logbook(true))
	log_button.icon = UiTheme.icon("book")
	log_button.expand_icon = false
	log_button.add_theme_constant_override("icon_max_width", int(26 * UiTheme.S))
	box.add_child(_menu_button("Återställ skeppet", _on_reset_ship_pressed))
	box.add_child(_menu_button("Visa styrningen", _on_show_controls_pressed))
	box.add_child(log_button)
	_new_game_button = _menu_button("Ny omgång", _on_new_game_pressed)
	box.add_child(_new_game_button)

	_pause_hints = HBoxContainer.new()
	_pause_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_hints.add_theme_constant_override("separation", 6)
	box.add_child(_pause_hints)
	_fill_pause_hints()

	# Världsfröet: samma frö ger samma skatter, fiender och drops
	_seed_label = UiTheme.label("", "text", 15, UiTheme.MUTED)
	_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_seed_label)


func _menu_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(320, 50)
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
