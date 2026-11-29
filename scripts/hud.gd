extends CanvasLayer
## Enkel HUD: visar styrningen i övre vänstra hörnet vid start och tonar
## sedan bort den efter några sekunder.

@export var show_seconds := 7.0
@export var fade_seconds := 1.5

const CONTROLS_TEXT := """Styrning
W / pil upp  –  gas
S / pil ner  –  broms / back
A / pil vänster  –  sväng vänster
D / pil höger  –  sväng höger

Kör ner i vattnet för att segla!"""


func _ready() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.55)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)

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
