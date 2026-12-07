extends HBoxContainer
## Tre paneler nere i mitten (Pace 24 steg 6): lasten som rutor med ikoner (tomma platser
## streckade), material med ikoner och siffror, och kanonerna som ringar som fylls under
## omladdningen (L2/R2 på handkontroll, Q/E på tangentbord).

var _cargo_count: Label
var _slots: HBoxContainer
var _mat_labels := {}
var _rings := {}           # sida -> ring (Control som ritar sig själv)
var _ring_labels := {}
var _last_kinds: Array = []
var cargo_panel: PanelContainer     ## Upplockade saker flyger hit (Pace 21 steg 6)
var material_panel: PanelContainer
const MATERIALS := ["plank", "wreck", "dimglass"]  ## Dimglas (Pace 25 steg 2) glöder
var _dim_icon: Control
var _time := 0.0


func _ready() -> void:
	var S := UiTheme.S
	add_theme_constant_override("separation", int(16 * S))
	alignment = BoxContainer.ALIGNMENT_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Last
	var cargo := _panel()
	cargo_panel = cargo
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", int(10 * S))
	cargo.add_child(cbox)
	var head := HBoxContainer.new()
	cbox.add_child(head)
	head.add_child(UiTheme.label("Last", "bold", 15, UiTheme.GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_cargo_count = UiTheme.label("", "title", 18)
	head.add_child(_cargo_count)
	_slots = HBoxContainer.new()
	_slots.add_theme_constant_override("separation", int(8 * S))
	cbox.add_child(_slots)
	# Material
	var mats := _panel()
	material_panel = mats
	var mbox := VBoxContainer.new()
	mbox.add_theme_constant_override("separation", int(10 * S))
	mats.add_child(mbox)
	mbox.add_child(UiTheme.label("Material", "bold", 15, UiTheme.PLANK))
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", int(14 * S))
	mrow.custom_minimum_size = Vector2(0, 52 * S)
	mbox.add_child(mrow)
	for kind in MATERIALS:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", int(6 * S))
		item.add_child(UiTheme.icon_rect(kind, 28.0, UiTheme.ITEM_COLORS[kind]))
		var n := UiTheme.label("0", "title", 24)
		item.add_child(n)
		if kind == "dimglass":
			_dim_icon = item.get_child(0)  # glöder (pulserar) i _process
		_mat_labels[kind] = n
		mrow.add_child(item)
	# Kanoner
	var guns := _panel()
	var gbox := VBoxContainer.new()
	gbox.add_theme_constant_override("separation", int(10 * S))
	guns.add_child(gbox)
	gbox.add_child(UiTheme.label("Kanoner", "bold", 15, UiTheme.BLUE))
	var grow := HBoxContainer.new()
	grow.add_theme_constant_override("separation", int(12 * S))
	gbox.add_child(grow)
	for side in [-1, 1]:
		var ring := Control.new()
		ring.custom_minimum_size = Vector2.ONE * 52 * S
		ring.set_meta("progress", 1.0)
		ring.set_meta("gone", false)
		ring.draw.connect(_draw_ring.bind(ring))
		grow.add_child(ring)
		var lab := UiTheme.label("", "number", 16, UiTheme.BLUE)
		lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ring.add_child(lab)
		_rings[side] = ring
		_ring_labels[side] = lab
	Game.inventory_changed.connect(_on_inventory_changed)
	Game.input_device_changed.connect(func(_g: bool) -> void: _set_ring_labels())
	_set_ring_labels()
	_on_inventory_changed()


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var st := UiTheme.panel_style(UiTheme.RADIUS_BIG, UiTheme.PANEL_ALPHA, 0)
	st.content_margin_left = 20 * UiTheme.S
	st.content_margin_right = 20 * UiTheme.S
	st.content_margin_top = 16 * UiTheme.S
	st.content_margin_bottom = 16 * UiTheme.S
	st.shadow_offset = Vector2(0, 8 * UiTheme.S)
	p.add_theme_stylebox_override("panel", st)
	p.size_flags_vertical = Control.SIZE_SHRINK_END
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	return p


func _set_ring_labels() -> void:
	_ring_labels[-1].text = "L2" if Game.using_gamepad else "Q"
	_ring_labels[1].text = "R2" if Game.using_gamepad else "E"


## Lasten: en ruta per plats – fyllda med sakens ikon, tomma streckade.
func _on_inventory_changed() -> void:
	var kinds: Array = []
	for kind in Game.cargo_kinds():
		for i in Game.onboard.get(kind, 0):
			kinds.append(kind)
	# Leverera-uppdragens last (Pace 22 steg 6): i uppdragets färg, sist i raden
	for q in Game.quests_active:
		var data := GameData.quest(q.id)
		if data.type == "deliver":
			for i in int(q.progress):
				kinds.append("quest:" + q.id)
	var capacity := Game.capacity()
	_cargo_count.text = "%d / %d" % [kinds.size(), capacity]
	for kind in MATERIALS:
		var n: Label = _mat_labels[kind]
		var text := str(Game.materials.get(kind, 0))
		if n.text != text:
			n.text = text
			UiTheme.bounce(n)
	if kinds == _last_kinds and _slots.get_child_count() == capacity:
		return
	var added := kinds.size() > _last_kinds.size()
	_last_kinds = kinds
	for c in _slots.get_children():
		c.queue_free()
	# Större lastrum = mindre rutor, så att panelen inte blir för bred
	var size: float = 52.0 if capacity <= 6 else (40.0 if capacity <= 10 else 30.0)
	for i in capacity:
		var slot: Control
		if i < kinds.size():
			var kind: String = kinds[i]
			if kind.begins_with("quest:"):
				var data := GameData.quest(kind.substr(6))
				slot = UiTheme.icon_badge(data.cargo, data.color, size, 18.0 * size / 52.0)
			else:
				slot = UiTheme.icon_badge(kind, UiTheme.ITEM_COLORS.get(kind, UiTheme.TARO), size, 18.0 * size / 52.0)
			if added and i == kinds.size() - 1:
				slot.ready.connect(UiTheme.bounce.bind(slot))  # det nya studsar
		else:
			slot = Control.new()
			slot.custom_minimum_size = Vector2.ONE * size * UiTheme.S
			slot.draw.connect(_draw_empty_slot.bind(slot))
		_slots.add_child(slot)


## En tom plats: streckad, rundad ram.
func _draw_empty_slot(slot: Control) -> void:
	var r := Rect2(Vector2.ONE, slot.size - Vector2.ONE * 2)
	var rad := minf(18.0 * UiTheme.S * slot.size.x / (52.0 * UiTheme.S), r.size.x / 2.0)
	var col := Color(UiTheme.DOUGH, 0.25)
	var w := 2.0
	var dash := 5.0 * UiTheme.S
	slot.draw_dashed_line(r.position + Vector2(rad, 0), r.position + Vector2(r.size.x - rad, 0), col, w, dash)
	slot.draw_dashed_line(r.position + Vector2(rad, r.size.y), r.end - Vector2(rad, 0), col, w, dash)
	slot.draw_dashed_line(r.position + Vector2(0, rad), r.position + Vector2(0, r.size.y - rad), col, w, dash)
	slot.draw_dashed_line(r.position + Vector2(r.size.x, rad), r.end - Vector2(0, rad), col, w, dash)
	for c in [[Vector2(rad, rad), PI], [Vector2(r.size.x - rad, rad), PI * 1.5], [Vector2(r.size.x - rad, r.size.y - rad), 0.0], [Vector2(rad, r.size.y - rad), PI * 0.5]]:
		slot.draw_arc(r.position + c[0], rad, c[1], c[1] + PI / 2.0, 6, col, w, true)


func _process(delta: float) -> void:
	# Dimglaset glöder: ikonen pulserar mjukt mellan turkos och nästan vitt
	_time += delta
	if _dim_icon:
		_dim_icon.modulate = UiTheme.DIM.lerp(Color(1, 1, 1), 0.35 + 0.35 * sin(_time * 2.4))
	var ship := get_tree().get_first_node_in_group("player")
	if ship == null:
		return
	for side in [-1, 1]:
		var ring: Control = _rings[side]
		var cooldown: float = maxf(ship.broadside_cooldown, 0.01)
		var p := 1.0 - clampf(ship.broadside_reload(side) / cooldown, 0.0, 1.0)
		var gone: bool = ship.parts.is_gone("cannons_left" if side < 0 else "cannons_right")
		if not is_equal_approx(p, ring.get_meta("progress")) or gone != ring.get_meta("gone"):
			ring.set_meta("progress", p)
			ring.set_meta("gone", gone)
			ring.queue_redraw()
			var lab: Label = _ring_labels[side]
			lab.add_theme_color_override("font_color", UiTheme.PEACH if gone else (UiTheme.BLUE if p >= 1.0 else UiTheme.TEXT2))
			if p >= 1.0 and not gone:
				UiTheme.bounce(ring, 0.1)  # laddad!


## Kanonringen: blå båge som fylls under omladdningen; persika när kanonerna är borta.
func _draw_ring(ring: Control) -> void:
	var c := ring.size / 2.0
	var r := ring.size.x / 2.0
	var p: float = ring.get_meta("progress")
	var gone: bool = ring.get_meta("gone")
	ring.draw_circle(c, r, Color(UiTheme.DOUGH, 0.15))
	if gone:
		ring.draw_circle(c, r, Color(UiTheme.PEACH, 0.5))
	elif p > 0.0:
		ring.draw_arc(c, r - 3.0 * UiTheme.S, -PI / 2.0, -PI / 2.0 + TAU * p, 48, UiTheme.BLUE, 6.0 * UiTheme.S, true)
		if p >= 1.0:
			ring.draw_circle(c, r, UiTheme.BLUE)
	ring.draw_circle(c, r * 0.77, UiTheme.PANEL)
