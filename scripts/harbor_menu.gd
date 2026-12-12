extends Control
## Hamnmenyn: öppnas med ✕ / F när skeppet står i hamnen.
## Visar förrådet och materialen, och öppnar skeppsmenyn (Pace 10 steg 6: uppgradera
## skeppets delar) och anslagstavlan (Pace 22).
## Styrs med styrkors/spak + ✕/◯ eller mus/tangentbord. Spelet pausas medan menyn är öppen.

signal closed

var _resources: HBoxContainer  ## Förråd och material som ikoner med antal
var _ship_button: Button
var _ship_menu: Control          ## Skeppets delar (Pace 10 steg 6)
var _harbor_button: Button
var _harbor_upgrade: Control     ## Bygg ut hamnen (Pace 6 steg 1)
var _close_button: Button
var _hints: HBoxContainer
var _panel: Control              ## Hamnmenyns panel (döljs medan anslagstavlan är öppen)
var _board_button: Button
var _board: Control              ## Anslagstavlan (Pace 22 steg 2)
const QuestBoardScript := preload("res://scripts/quest_board.gd")
const ShipMenuScript := preload("res://scripts/ship_menu.gd")
const HarborUpgradeScript := preload("res://scripts/harbor_upgrade.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

	add_child(UiTheme.menu_dim())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.menu_panel(22 * UiTheme.S))
	center.add_child(panel)
	_panel = center

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(10 * UiTheme.S))
	panel.add_child(box)
	box.add_child(UiTheme.menu_title("Hamnen", "harbor", UiTheme.MATCHA))
	# Förrådet och materialen som ikoner med antal
	var res_panel := PanelContainer.new()
	var res_style := UiTheme.badge_style(Color(UiTheme.BUTTON, 0.7), UiTheme.RADIUS)
	res_style.set_content_margin_all(12 * UiTheme.S)
	res_panel.add_theme_stylebox_override("panel", res_style)
	box.add_child(res_panel)
	_resources = HBoxContainer.new()
	_resources.alignment = BoxContainer.ALIGNMENT_CENTER
	_resources.add_theme_constant_override("separation", int(22 * UiTheme.S))
	res_panel.add_child(_resources)
	# Skeppets delar (Pace 10 steg 6)
	_ship_button = Button.new()
	_ship_button.text = "  Skeppet – uppgradera delar"
	_ship_button.icon = UiTheme.icon("hull")
	_ship_button.expand_icon = false
	_ship_button.add_theme_constant_override("icon_max_width", int(28 * UiTheme.S))
	_ship_button.custom_minimum_size = Vector2(460, 54)
	_ship_button.pressed.connect(open_ship)
	box.add_child(_ship_button)
	# Bygg ut hamnen (Pace 6 steg 1): skatterna läggs på hamnen i stället för på skeppet
	_harbor_button = Button.new()
	_harbor_button.text = "  Hamnen – bygg ut"
	_harbor_button.icon = UiTheme.icon("build")
	_harbor_button.expand_icon = false
	_harbor_button.add_theme_constant_override("icon_max_width", int(26 * UiTheme.S))
	_harbor_button.custom_minimum_size = Vector2(460, 46)
	_harbor_button.pressed.connect(open_harbor_upgrade)
	box.add_child(_harbor_button)
	# Anslagstavlan med uppdrag (Pace 22 steg 2)
	_board_button = Button.new()
	_board_button.text = "  Anslagstavla – uppdrag"
	_board_button.icon = UiTheme.icon("board")
	_board_button.expand_icon = false
	_board_button.add_theme_constant_override("icon_max_width", int(28 * UiTheme.S))
	_board_button.custom_minimum_size = Vector2(460, 46)
	_board_button.pressed.connect(open_board)
	box.add_child(_board_button)
	_close_button = Button.new()
	_close_button.text = "Lämna hamnen"
	_close_button.custom_minimum_size = Vector2(460, 42)
	_close_button.pressed.connect(close)
	box.add_child(_close_button)
	_hints = HBoxContainer.new()
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_hints)

	_board = QuestBoardScript.new()
	add_child(_board)
	_board.closed.connect(func() -> void:
		_panel.visible = true
		_board_button.grab_focus())
	_ship_menu = ShipMenuScript.new()
	add_child(_ship_menu)
	_ship_menu.closed.connect(func() -> void:
		_panel.visible = true
		_ship_button.grab_focus())
	_harbor_upgrade = HarborUpgradeScript.new()
	add_child(_harbor_upgrade)
	_harbor_upgrade.closed.connect(func() -> void:
		_panel.visible = true
		_harbor_button.grab_focus())
	Game.harbor_level_changed.connect(_refresh)
	Game.inventory_changed.connect(_refresh)
	Game.upgrades_changed.connect(_refresh)
	Game.input_device_changed.connect(func(_g: bool) -> void: _refresh_hints())


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	get_tree().paused = true
	_refresh()
	_focus_first()


func close() -> void:
	_board.visible = false
	_ship_menu.visible = false
	_harbor_upgrade.visible = false
	_panel.visible = true
	visible = false
	get_tree().paused = false
	closed.emit()


## Öppnar skeppsmenyn ovanpå hamnmenyn.
func open_ship() -> void:
	_panel.visible = false
	_ship_menu.open()


## Öppnar hamnens utbyggnad ovanpå hamnmenyn.
func open_harbor_upgrade() -> void:
	_panel.visible = false
	_harbor_upgrade.open()


## Öppnar anslagstavlan ovanpå hamnmenyn.
func open_board() -> void:
	_panel.visible = false
	_board.open()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _board.is_open() or _ship_menu.is_open() or _harbor_upgrade.is_open():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("back") \
			or event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _focus_first() -> void:
	_ship_button.grab_focus()


func _refresh() -> void:
	if not is_inside_tree():
		return
	for child in _resources.get_children():
		child.queue_free()
	# Förrådet (allt som lämnats in) och materialen ombord
	for kind in Game.storage:
		if kind == "treasure" or Game.storage[kind] > 0:
			_resources.add_child(UiTheme.icon_count(kind, Game.storage[kind], UiTheme.ITEM_COLORS.get(kind, UiTheme.TARO)))
	_resources.add_child(UiTheme.icon_count("plank", Game.materials.plank, UiTheme.PLANK))
	_resources.add_child(UiTheme.icon_count("wreck", Game.materials.wreck, UiTheme.WRECK))
	_resources.add_child(UiTheme.icon_count("dimglass", Game.materials.dimglass, UiTheme.DIM))

	# Skeppsknappen lyser i guld när man har råd att uppgradera någon del (Pace 21 steg 6)
	var any := GameData.ship_slots().any(func(slot: ShipSlotData) -> bool: return Game.can_afford_slot(slot.id))
	_set_glow(_ship_button, any)
	_set_glow(_harbor_button, Game.can_afford_harbor())
	_refresh_hints()


## Guldkant och ett svagt sken på en knapp (eller tillbaka till vanlig).
func _set_glow(button: Button, on: bool) -> void:
	if button.has_meta("glow"):
		(button.get_meta("glow") as Tween).kill()
		button.remove_meta("glow")
		button.self_modulate = Color.WHITE
	for st_name in ["normal", "hover"]:
		button.remove_theme_stylebox_override(st_name)
	if not on:
		return
	for st_name in ["normal", "hover"]:
		var st := UiTheme.badge_style(UiTheme.BUTTON if st_name == "normal" else UiTheme.BUTTON_HOVER, 14.0)
		st.border_color = UiTheme.GOLD
		st.set_border_width_all(2)
		st.shadow_color = Color(UiTheme.GOLD, 0.35)
		st.shadow_size = int(10 * UiTheme.S)
		st.set_content_margin_all(10)
		button.add_theme_stylebox_override(st_name, st)
	var glow := button.create_tween().set_loops()
	glow.tween_property(button, "self_modulate", Color(1.12, 1.08, 0.95), 0.7)
	glow.tween_property(button, "self_modulate", Color.WHITE, 0.7)
	button.set_meta("glow", glow)


func _refresh_hints() -> void:
	for child in _hints.get_children():
		child.queue_free()
	var rows := [["cross", ""], ["circle", ""]] if Game.using_gamepad else [["key", "Enter"], ["key", "Esc"]]
	for i in 2:
		_hints.add_child(ButtonGlyph.make(rows[i][0], rows[i][1]))
		_hints.add_child(UiTheme.label(["  Välj     ", "  Lämna hamnen"][i], "bold", 16, UiTheme.TEXT2))
