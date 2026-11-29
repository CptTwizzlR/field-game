extends CanvasLayer
## HUD:
## - Styrningen visas i övre vänstra hörnet vid start och tonar sedan bort.
## - Räknare uppe till höger: skatter ombord och skatter i förrådet.
## - Ett kort meddelande mitt på skärmen när skatter lämnas in.

@export var show_seconds := 7.0
@export var fade_seconds := 1.5

const CONTROLS_TEXT := """Styrning
W / pil upp  –  gas
S / pil ner  –  broms / back
A / pil vänster  –  sväng vänster
D / pil höger  –  sväng höger

Samla skattkistorna och lämna in dem i hamnen!"""

var _cargo_label: Label
var _storage_label: Label
var _message: Label


func _ready() -> void:
	_build_controls_panel()
	_build_counters()
	_build_message()
	Game.cargo_changed.connect(_on_cargo_changed)
	Game.storage_changed.connect(_on_storage_changed)
	Game.deposited.connect(_on_deposited)
	_on_cargo_changed(Game.cargo)
	_on_storage_changed(Game.storage)


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.55)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	return style


func _build_controls_panel() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	panel.add_theme_stylebox_override("panel", _panel_style())
	var label := Label.new()
	label.text = CONTROLS_TEXT
	label.add_theme_font_size_override("font_size", 18)
	panel.add_child(label)
	add_child(panel)
	# Vänta, tona bort och ta sedan bort panelen
	var tween := create_tween()
	tween.tween_interval(show_seconds)
	tween.tween_property(panel, "modulate:a", 0.0, fade_seconds)
	tween.tween_callback(panel.queue_free)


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
