extends Control
## Hamnmenyn: öppnas med ✕ / F när skeppet står i hamnen.
## Visar förrådet och materialen och erbjuder 2–3 uppgraderingar att välja mellan.
## Den köpta uppgraderingen byts mot en annan, så man får välja olika varje gång.
## Styrs med styrkors/spak + ✕/◯ eller mus/tangentbord. Spelet pausas medan menyn är öppen.

signal closed

var _resources: Label
var _offer_box: VBoxContainer
var _close_button: Button
var _hints: HBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.05, 0.94)
	style.border_color = Color(1.0, 0.85, 0.35, 0.6)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Hamnen – uppgraderingar"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)
	_resources = Label.new()
	_resources.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resources.add_theme_font_size_override("font_size", 18)
	_resources.modulate = Color(1, 1, 1, 0.85)
	box.add_child(_resources)
	var choose := Label.new()
	choose.text = "Välj en uppgradering:"
	choose.add_theme_font_size_override("font_size", 18)
	box.add_child(choose)
	_offer_box = VBoxContainer.new()
	_offer_box.add_theme_constant_override("separation", 10)
	box.add_child(_offer_box)
	_close_button = Button.new()
	_close_button.text = "Lämna hamnen"
	_close_button.custom_minimum_size = Vector2(460, 46)
	_close_button.add_theme_font_size_override("font_size", 19)
	_close_button.pressed.connect(close)
	box.add_child(_close_button)
	_hints = HBoxContainer.new()
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_hints)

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
	visible = false
	get_tree().paused = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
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

	_resources.text = "Förråd: %s   ·   Material: %s, %s" % [
		Game.describe("treasure", Game.storage.treasure),
		Game.describe("plank", Game.materials.plank),
		Game.describe("wreck", Game.materials.wreck)]

	if Game.offers.is_empty():
		var done := Label.new()
		done.text = "Alla uppgraderingar är köpta!"
		_offer_box.add_child(done)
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
	var info: Dictionary = Game.UPGRADES[id]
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
	button.custom_minimum_size = Vector2(460, 92)
	button.add_theme_font_size_override("font_size", 18)
	button.disabled = not affordable
	button.focus_mode = Control.FOCUS_ALL  # går att markera även om man inte har råd
	button.pressed.connect(_on_buy.bind(id))
	return button


func _on_buy(id: String) -> void:
	if Game.buy_upgrade(id):
		Game.message.emit("%s uppgraderad till nivå %d!" % [Game.UPGRADES[id].name, Game.upgrade_levels[id]])
		Game.rumble(0.4, 0.4, 0.3)


func _refresh_hints() -> void:
	for child in _hints.get_children():
		child.queue_free()
	var rows := [["cross", ""], ["circle", ""]] if Game.using_gamepad else [["key", "Enter"], ["key", "Esc"]]
	for i in 2:
		_hints.add_child(ButtonGlyph.make(rows[i][0], rows[i][1]))
		var l := Label.new()
		l.text = ["  Köp   ", "  Lämna hamnen"][i]
		_hints.add_child(l)
