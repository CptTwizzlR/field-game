extends Control
## Uppmaning och belöning i mitten (Pace 24 steg 8).
## - Uppmaningen är en rundad bricka: knappsymbolen sitter inuti en ring som fylls i guld
##   medan man håller in, med en kort text bredvid. Utan knapp visas en ikon i ringen.
## - Belöningar ("+2 skatter!") flyger upp i guld ovanför brickan och tonas bort.
## Noden sitter förankrad nere i mitten; brickan växer uppåt och åt båda håll.

const RING_SIZE := 70.0 * UiTheme.S    ## Ringens storlek
const RING_WIDTH := 6.0 * UiTheme.S    ## Ringens tjocklek
const REWARD_RISE := 90.0 * UiTheme.S  ## Så långt belöningstexten flyger upp
const REWARD_SECONDS := 1.6

var _card: PanelContainer
var _ring: Control
var _label: Label
var _key := ""          ## Vad brickan visar just nu, så den bara byggs om vid ändring
var _progress := -1.0   ## -1 = ingen guldbåge (bara ringen)
var _rewards: Array[Node] = []  ## Belöningstexter som flyger just nu


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiTheme.panel_style(999, 0.92, 10 * UiTheme.S))
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	add_child(_card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(14 * UiTheme.S))
	_card.add_child(row)
	_ring = Control.new()
	_ring.custom_minimum_size = Vector2.ONE * RING_SIZE
	_ring.draw.connect(_draw_ring)
	row.add_child(_ring)
	_label = UiTheme.label("", "title", 26, UiTheme.DOUGH)
	_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_label)
	var spacer := Control.new()  # lite luft till höger om texten
	spacer.custom_minimum_size = Vector2(8 * UiTheme.S, 0)
	row.add_child(spacer)


## Visar brickan. `glyph` är en knappsymbol som [sort, text] (tom = ingen knapp), `icon` en
## ikon i ringen när det inte finns någon knapp. `progress` 0–1 fyller ringen, -1 = ingen båge.
func show_prompt(key: String, glyph: Array, icon: String, text: String, progress := -1.0) -> void:
	_progress = progress
	_ring.queue_redraw()
	_card.visible = true
	if key == _key:
		return
	var fresh := _key == ""
	_key = key
	for child in _ring.get_children():
		child.queue_free()
	var inner: Control = ButtonGlyph.make(glyph[0], glyph[1]) if glyph else UiTheme.icon_rect(icon, RING_SIZE * 0.5, UiTheme.GOLD)
	_ring.add_child(inner)
	inner.reset_size()
	inner.position = (Vector2.ONE * RING_SIZE - inner.get_combined_minimum_size()) / 2.0
	_label.text = text
	_place()
	if fresh:
		UiTheme.bounce(_card, 0.08)


func hide_prompt() -> void:
	_key = ""
	_card.visible = false


func is_showing() -> bool:
	return _card.visible


## Belöningstext som flyger upp i guld och tonas bort. Kommer flera tätt
## knuffas de äldre uppåt, så att texterna aldrig hamnar ovanpå varandra.
func reward(text: String) -> void:
	var label := UiTheme.label(text, "number", 34, UiTheme.GOLD)
	label.add_theme_color_override("font_outline_color", UiTheme.PANEL)
	label.add_theme_constant_override("outline_size", int(10 * UiTheme.S))
	var holder := Control.new()  # flyger uppåt; etiketten inuti kan knuffas
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(label)
	label.reset_size()
	var h := label.size.y * 0.9
	for old in _rewards:
		if is_instance_valid(old):
			var old_label: Control = old.get_child(0)
			old_label.position.y -= h
	_rewards.assign(_rewards.filter(func(n: Node) -> bool: return is_instance_valid(n)))
	_rewards.append(holder)
	add_child(holder)
	label.position = Vector2(-label.size.x / 2.0, -label.size.y)
	label.pivot_offset = label.size / 2.0
	label.scale = Vector2.ONE * 0.6
	var start_y := -_card_height() - 12 * UiTheme.S
	holder.position = Vector2(0, start_y)
	var t := holder.create_tween().set_parallel()
	t.tween_property(label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(holder, "position:y", start_y - REWARD_RISE, REWARD_SECONDS).set_ease(Tween.EASE_OUT)
	t.tween_property(holder, "modulate:a", 0.0, 0.5).set_delay(REWARD_SECONDS - 0.5)
	t.chain().tween_callback(holder.queue_free)


func _card_height() -> float:
	return _card.get_combined_minimum_size().y


## Brickan centreras över förankringspunkten och växer uppåt.
func _place() -> void:
	_card.reset_size()
	var s := _card.get_combined_minimum_size()
	_card.size = s
	_card.position = Vector2(-s.x / 2.0, -s.y)
	_card.pivot_offset = s / 2.0


func _draw_ring() -> void:
	var c := _ring.size / 2.0
	var r := RING_SIZE / 2.0 - RING_WIDTH / 2.0
	_ring.draw_circle(c, RING_SIZE / 2.0, Color(0, 0, 0, 0.25))
	_ring.draw_arc(c, r, 0.0, TAU, 48, UiTheme.BUTTON, RING_WIDTH, true)
	if _progress > 0.0:
		_ring.draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * minf(_progress, 1.0), 48, UiTheme.GOLD, RING_WIDTH, true)
	elif _progress < 0.0:
		# Ingen hålltid: en tunn guldring visar att knappen gör något direkt
		_ring.draw_arc(c, r, 0.0, TAU, 48, Color(UiTheme.GOLD, 0.6), RING_WIDTH * 0.5, true)
