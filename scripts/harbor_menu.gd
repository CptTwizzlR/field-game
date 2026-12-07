extends Control
## Hamnmenyn: öppnas med ✕ / F när skeppet står i hamnen.
## Visar förrådet och materialen och erbjuder 2–3 uppgraderingar att välja mellan.
## Den köpta uppgraderingen byts mot en annan, så man får välja olika varje gång.
## Styrs med styrkors/spak + ✕/◯ eller mus/tangentbord. Spelet pausas medan menyn är öppen.

signal closed

var _resources: HBoxContainer  ## Förråd och material som ikoner med antal
var _offer_box: VBoxContainer
var _close_button: Button
var _hints: HBoxContainer
var _panel: Control              ## Hamnmenyns panel (döljs medan anslagstavlan är öppen)
var _board_button: Button
var _board: Control              ## Anslagstavlan (Pace 22 steg 2)
const QuestBoardScript := preload("res://scripts/quest_board.gd")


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
	# Anslagstavlan med uppdrag (Pace 22 steg 2)
	_board_button = Button.new()
	_board_button.text = "  Anslagstavla – uppdrag"
	_board_button.icon = UiTheme.icon("board")
	_board_button.expand_icon = false
	_board_button.add_theme_constant_override("icon_max_width", int(28 * UiTheme.S))
	_board_button.custom_minimum_size = Vector2(460, 46)
	_board_button.pressed.connect(open_board)
	box.add_child(_board_button)
	box.add_child(UiTheme.label("Välj en uppgradering", "bold", 18, UiTheme.TEXT2))
	_offer_box = VBoxContainer.new()
	_offer_box.add_theme_constant_override("separation", int(8 * UiTheme.S))
	box.add_child(_offer_box)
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
	_panel.visible = true
	visible = false
	get_tree().paused = false
	closed.emit()


## Öppnar anslagstavlan ovanpå hamnmenyn.
func open_board() -> void:
	_panel.visible = false
	_board.open()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _board.is_open():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("back") \
			or event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _focus_first() -> void:
	for child in _offer_box.get_children():
		if child is Button and not child.disabled:
			child.grab_focus()
			return
	_close_button.grab_focus()


func _refresh() -> void:
	if not is_inside_tree():
		return
	var focused_index := -1
	var focus_owner := get_viewport().gui_get_focus_owner()
	for child in _offer_box.get_children():
		if child == focus_owner:
			focused_index = child.get_index()
		child.queue_free()
		_offer_box.remove_child(child)

	for child in _resources.get_children():
		child.queue_free()
	# Förrådet (allt som lämnats in) och materialen ombord
	for kind in Game.storage:
		if kind == "treasure" or Game.storage[kind] > 0:
			_resources.add_child(UiTheme.icon_count(kind, Game.storage[kind], UiTheme.ITEM_COLORS.get(kind, UiTheme.TARO)))
	_resources.add_child(UiTheme.icon_count("plank", Game.materials.plank, UiTheme.PLANK))
	_resources.add_child(UiTheme.icon_count("wreck", Game.materials.wreck, UiTheme.WRECK))
	_resources.add_child(UiTheme.icon_count("dimglass", Game.materials.dimglass, UiTheme.DIM))

	if Game.offers.is_empty():
		_offer_box.add_child(UiTheme.label("Alla uppgraderingar är köpta!", "bold", 18, UiTheme.GOLD))
	for id in Game.offers:
		_offer_box.add_child(_offer_button(id))
	_refresh_hints()

	# Behåll markeringen på samma plats efter ett köp
	if visible:
		var buttons := _offer_box.get_children()
		if focused_index >= 0 and focused_index < buttons.size() and not buttons[focused_index].disabled:
			buttons[focused_index].grab_focus()
		elif focus_owner == null or not is_instance_valid(focus_owner) or focus_owner.get_parent() == _offer_box:
			_focus_first()


func _offer_button(id: String) -> Button:
	var info: Dictionary = Game.upgrades[id]
	var level: int = Game.upgrade_levels[id]
	var cost := Game.upgrade_cost(id)
	var parts: Array[String] = [Game.describe("treasure", cost.treasure)]
	if cost.plank > 0:
		parts.append(Game.describe("plank", cost.plank))
	if cost.wreck > 0:
		parts.append(Game.describe("wreck", cost.wreck))
	var affordable := Game.can_afford(id)
	var button := Button.new()
	button.text = "%s   nivå %d → %d\n%s\nKostar: %s%s" % [
		info.name, level, level + 1, info.desc, ", ".join(parts),
		"" if affordable else "   (räcker inte)"]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(460, 76)
	button.add_theme_font_size_override("font_size", int(18 * UiTheme.S * 1.1))
	button.disabled = not affordable
	if affordable:
		# Det man har råd med lyser i guld (Pace 21 steg 6)
		for st_name in ["normal", "hover"]:
			var st := UiTheme.badge_style(UiTheme.BUTTON if st_name == "normal" else UiTheme.BUTTON_HOVER, 14.0)
			st.border_color = UiTheme.GOLD
			st.set_border_width_all(2)
			st.shadow_color = Color(UiTheme.GOLD, 0.35)
			st.shadow_size = int(10 * UiTheme.S)
			st.set_content_margin_all(12)
			button.add_theme_stylebox_override(st_name, st)
		var glow := button.create_tween().set_loops()
		glow.tween_property(button, "self_modulate", Color(1.12, 1.08, 0.95), 0.7)
		glow.tween_property(button, "self_modulate", Color.WHITE, 0.7)
	button.focus_mode = Control.FOCUS_ALL  # går att markera även om man inte har råd
	button.pressed.connect(_on_buy.bind(id))
	return button


func _on_buy(id: String) -> void:
	if Game.buy_upgrade(id):
		Game.message.emit("%s uppgraderad till nivå %d!" % [Game.upgrades[id].name, Game.upgrade_levels[id]])
		Game.rumble(0.4, 0.4, 0.3)


func _refresh_hints() -> void:
	for child in _hints.get_children():
		child.queue_free()
	var rows := [["cross", ""], ["circle", ""]] if Game.using_gamepad else [["key", "Enter"], ["key", "Esc"]]
	for i in 2:
		_hints.add_child(ButtonGlyph.make(rows[i][0], rows[i][1]))
		_hints.add_child(UiTheme.label(["  Köp     ", "  Lämna hamnen"][i], "bold", 16, UiTheme.TEXT2))
