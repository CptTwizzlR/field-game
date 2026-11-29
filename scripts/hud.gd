extends CanvasLayer
## HUD:
## - Styrningen visas i övre vänstra hörnet vid start och tonar sedan bort. Knappsymbolerna
##   byter automatiskt mellan tangentbord och PS-handkontroll efter vad man senast använde,
##   och rutan visas igen en stund när man byter.
## - Räknare uppe till höger: skatter ombord och skatter i förrådet.
## - Ett kort meddelande mitt på skärmen när skatter lämnas in.
## - Pausmeny (Options / Esc / P) som går att styra med styrkors/spak och ✕/◯.

@export var show_seconds := 7.0
@export var fade_seconds := 1.5

## Rader i styrningsrutan: [symboler, text]. Symbol = [sort, text] (se ButtonGlyph).
const KEYBOARD_ROWS := [
	[[["key", "W"]], "Gas"],
	[[["key", "S"]], "Broms / back"],
	[[["key", "A"], ["key", "D"]], "Sväng"],
	[[["key", "I"], ["key", "J"], ["key", "K"], ["key", "L"]], "Titta runt (eller höger musknapp)"],
	[[["key", "R"]], "Återställ skeppet"],
	[[["key", "Esc"]], "Paus"],
]
const GAMEPAD_ROWS := [
	[[["pill", "R2"]], "Gas"],
	[[["pill", "L2"]], "Broms / back"],
	[[["stick", "L"]], "Sväng"],
	[[["stick", "R"]], "Titta runt"],
	[[["triangle", ""]], "Återställ skeppet"],
	[[["pill", "Options"]], "Paus"],
]
const GOAL_TEXT := "Samla skattkistorna och lämna in dem i hamnen!"

var _controls_panel: PanelContainer
var _controls_box: VBoxContainer
var _controls_tween: Tween
var _cargo_label: Label
var _storage_label: Label
var _message: Label
var _pause_root: Control
var _pause_hints: HBoxContainer
var _resume_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # pausmenyn måste fungera när spelet är pausat
	_build_controls_panel()
	_build_counters()
	_build_message()
	_build_pause_menu()
	Game.cargo_changed.connect(_on_cargo_changed)
	Game.storage_changed.connect(_on_storage_changed)
	Game.deposited.connect(_on_deposited)
	Game.input_device_changed.connect(_on_input_device_changed)
	_on_cargo_changed(Game.cargo)
	_on_storage_changed(Game.storage)
	_show_controls(show_seconds)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()
	elif get_tree().paused and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("back")):
		_set_paused(false)
		get_viewport().set_input_as_handled()


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.55)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	return style


# --- Styrningsruta ------------------------------------------------------------

func _build_controls_panel() -> void:
	_controls_panel = PanelContainer.new()
	_controls_panel.position = Vector2(16, 16)
	_controls_panel.add_theme_stylebox_override("panel", _panel_style())
	_controls_box = VBoxContainer.new()
	_controls_box.add_theme_constant_override("separation", 6)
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
	if not get_tree().paused:
		_show_controls(4.0)


# --- Räknare och meddelanden ------------------------------------------------

func _build_counters() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	# Förankra i övre högra hörnet
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_right = -16
	panel.offset_top = 16
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	panel.add_child(box)
	_cargo_label = _counter_label(Color(1.0, 0.85, 0.35))
	_storage_label = _counter_label(Color(0.85, 0.9, 1.0))
	box.add_child(_cargo_label)
	box.add_child(_storage_label)
	add_child(panel)


func _counter_label(color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", color)
	label.pivot_offset = Vector2(0, 14)
	return label


func _build_message() -> void:
	_message = Label.new()
	_message.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_message.offset_top = 120
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", 34)
	_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_message.add_theme_constant_override("outline_size", 8)
	_message.modulate.a = 0.0
	add_child(_message)


func _on_cargo_changed(amount: int) -> void:
	_cargo_label.text = "Skatter ombord: %d" % amount
	_pop(_cargo_label)


func _on_storage_changed(amount: int) -> void:
	_storage_label.text = "Förråd: %d" % amount
	_pop(_storage_label)


func _on_deposited(amount: int) -> void:
	_message.text = "+%d %s till förrådet!" % [amount, "skatt" if amount == 1 else "skatter"]
	var tween := create_tween()
	tween.tween_property(_message, "modulate:a", 1.0, 0.2)
	tween.tween_interval(1.8)
	tween.tween_property(_message, "modulate:a", 0.0, 0.6)


## Liten studs på en räknare när den ändras.
func _pop(label: Label) -> void:
	label.scale = Vector2.ONE * 1.25
	create_tween().tween_property(label, "scale", Vector2.ONE, 0.25)


# --- Pausmeny ---------------------------------------------------------------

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
	box.add_child(_menu_button("Börja om från början", _on_restart_pressed))

	_pause_hints = HBoxContainer.new()
	_pause_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_hints.add_theme_constant_override("separation", 6)
	box.add_child(_pause_hints)
	_fill_pause_hints()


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
	if paused:
		_resume_button.grab_focus()  # så att styrkors/spak och ✕ fungerar direkt


func _on_reset_ship_pressed() -> void:
	var ship := get_tree().get_first_node_in_group("player")
	if ship and ship.has_method("reset_upright"):
		ship.reset_upright()
	_set_paused(false)


func _on_restart_pressed() -> void:
	_set_paused(false)
	Game.reset()
	get_tree().reload_current_scene()
