extends Control
## Hamnens utbyggnad (Pace 6 steg 1): en egen meny från hamnmenyn där man lägger skatter på
## hamnen (inte på skeppet). Visar hamnens nivå som stora prickar, vad nästa nivå ger
## (ikoner), kostnaden och en knapp för att bygga ut. Styrs med ✕/◯ eller Enter/Esc/mus.

signal closed

var _resources: HBoxContainer
var _levels: HBoxContainer      ## En bricka per nivå: ikon för vad den ger, bock när den är byggd
var _cost: HBoxContainer
var _build_button: Button
var _back_button: Button
var _hints: HBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	add_child(UiTheme.menu_dim())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.menu_panel(24 * UiTheme.S))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(14 * UiTheme.S))
	panel.add_child(box)
	box.add_child(UiTheme.menu_title("Hamnen", "harbor", UiTheme.MATCHA))
	_resources = HBoxContainer.new()
	_resources.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_resources)
	_levels = HBoxContainer.new()
	_levels.alignment = BoxContainer.ALIGNMENT_CENTER
	_levels.add_theme_constant_override("separation", int(14 * UiTheme.S))
	box.add_child(_levels)
	_cost = HBoxContainer.new()
	_cost.alignment = BoxContainer.ALIGNMENT_CENTER
	_cost.add_theme_constant_override("separation", int(12 * UiTheme.S))
	box.add_child(_cost)
	_build_button = Button.new()
	_build_button.text = "  Bygg ut hamnen"
	_build_button.icon = UiTheme.icon("build")
	_build_button.expand_icon = false
	_build_button.add_theme_constant_override("icon_max_width", int(26 * UiTheme.S))
	_build_button.custom_minimum_size = Vector2(420, 54)
	_build_button.pressed.connect(_on_build)
	box.add_child(_build_button)
	_back_button = Button.new()
	_back_button.text = "Tillbaka"
	_back_button.custom_minimum_size = Vector2(420, 42)
	_back_button.pressed.connect(close)
	box.add_child(_back_button)
	_hints = HBoxContainer.new()
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_hints)
	Game.inventory_changed.connect(_refresh)
	Game.harbor_level_changed.connect(_refresh)
	Game.input_device_changed.connect(func(_g: bool) -> void: _refresh_hints())


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	_refresh()
	if _build_button.visible:
		_build_button.grab_focus()
	else:
		_back_button.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("back") \
			or event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	if not is_inside_tree():
		return
	for child in _resources.get_children() + _levels.get_children() + _cost.get_children():
		child.get_parent().remove_child(child)
		child.queue_free()
	_resources.add_child(UiTheme.icon_count("treasure", Game.storage.treasure, UiTheme.GOLD))
	# Nivåerna: byggda = bock i grönt, nästa = guldkant, senare = svaga
	for level in range(1, Balance.HARBOR_MAX_LEVEL + 1):
		_levels.add_child(_level_badge(level))
	var cost := Game.harbor_cost()
	var maxed := cost < 0
	_build_button.visible = not maxed
	if maxed:
		_cost.add_child(UiTheme.icon_badge("check", UiTheme.MATCHA, 30.0))
		_cost.add_child(UiTheme.label("Hamnen är fullt utbyggd", "bold", 17, UiTheme.MATCHA))
	else:
		var item := UiTheme.icon_count("treasure", cost, UiTheme.GOLD)
		if not Game.can_afford_harbor():
			item.modulate = Color(1, 1, 1, 0.45)  # räcker inte
		_cost.add_child(item)
		_set_glow(_build_button, Game.can_afford_harbor())
	_refresh_hints()


## En bricka för en nivå: siffran och vad den ger – en handlare som butiksikon i handlarens
## färg, och under den de saker handlaren säljer (Pace 6 steg 5: nya handlare, nya saker).
func _level_badge(level: int) -> Control:
	var built := level <= Game.harbor_level
	var next := level == Game.harbor_level + 1
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", int(4 * UiTheme.S))
	var color := UiTheme.MATCHA if built else (UiTheme.GOLD if next else UiTheme.MUTED)
	var trader: TraderData = null
	for t: TraderData in GameData.traders():
		if t.unlock_level == level:
			trader = t
	var badge := UiTheme.icon_badge("harbor" if trader == null else "shop", trader.color if trader else color, 56.0)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if not built and not next:
		badge.modulate = Color(1, 1, 1, 0.5)
	col.add_child(badge)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(4 * UiTheme.S))
	row.add_child(UiTheme.label(str(level), "title", 20, color))
	if built:
		row.add_child(UiTheme.icon_badge("check", UiTheme.MATCHA, 20.0))
	col.add_child(row)
	if trader:
		var goods := HBoxContainer.new()
		goods.alignment = BoxContainer.ALIGNMENT_CENTER
		goods.add_theme_constant_override("separation", int(3 * UiTheme.S))
		for kind in trader.sells:
			goods.add_child(UiTheme.icon_badge(kind, UiTheme.ITEM_COLORS.get(kind, UiTheme.TARO), 24.0))
		col.add_child(goods)
	return col


func _set_glow(b: Button, on: bool) -> void:
	if not on:
		b.remove_theme_stylebox_override("normal")
		return
	var st := UiTheme.badge_style(UiTheme.BUTTON, 14.0)
	st.border_color = UiTheme.GOLD
	st.set_border_width_all(2)
	st.shadow_color = Color(UiTheme.GOLD, 0.35)
	st.shadow_size = int(8 * UiTheme.S)
	b.add_theme_stylebox_override("normal", st)


func _on_build() -> void:
	if Game.buy_harbor_level():
		Game.rumble(0.5, 0.5, 0.4)
		UiTheme.bounce.call_deferred(_levels, 0.1)
		if _build_button.visible:
			_build_button.grab_focus.call_deferred()
		else:
			_back_button.grab_focus.call_deferred()
	else:
		UiTheme.bounce(_build_button, 0.05)  # räcker inte: knappen studsar lite


func _refresh_hints() -> void:
	for child in _hints.get_children():
		child.queue_free()
	var rows := [["cross", ""], ["circle", ""]] if Game.using_gamepad else [["key", "Enter"], ["key", "Esc"]]
	for i in 2:
		_hints.add_child(ButtonGlyph.make(rows[i][0], rows[i][1]))
		_hints.add_child(UiTheme.label(["  Bygg ut     ", "  Tillbaka"][i], "bold", 16, UiTheme.TEXT2))
