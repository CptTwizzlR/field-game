extends Control
## Anslagstavlan i hamnen (Pace 22 steg 2): bildkort med uppdrag att välja bland.
## Öppnas från hamnmenyn. Högst Balance.QUEST_MAX_ACTIVE aktiva uppdrag åt gången – de
## aktiva syns som ikoner överst. Ett taget kort får en bock; trycker man på ett taget kort
## fästs det (Pace 22 steg 3) – det fästa uppdraget blir målet och får en nål.
## Styrs med styrkors/spak + ✕/◯ eller mus/tangentbord (Enter/Esc).

signal closed

const CARD_SIZE := Vector2(210, 270) * UiTheme.S
const MAX_CARDS := 4
const TreasureMapScript := preload("res://scripts/treasure_map.gd")

var _cards: HBoxContainer
var _active_row: HBoxContainer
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
	panel.add_theme_stylebox_override("panel", UiTheme.menu_panel(22 * UiTheme.S))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(14 * UiTheme.S))
	panel.add_child(box)
	box.add_child(UiTheme.menu_title("Anslagstavla", "board", UiTheme.PLANK))
	# Aktiva uppdrag: en plats per uppdrag man kan ha (fylld = taget)
	_active_row = HBoxContainer.new()
	_active_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_active_row.add_theme_constant_override("separation", int(10 * UiTheme.S))
	box.add_child(_active_row)
	_cards = HBoxContainer.new()
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override("separation", int(14 * UiTheme.S))
	box.add_child(_cards)
	_back_button = Button.new()
	_back_button.text = "Tillbaka"
	_back_button.custom_minimum_size = Vector2(0, 42)
	_back_button.pressed.connect(close)
	box.add_child(_back_button)
	_hints = HBoxContainer.new()
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_hints)
	Game.quests_changed.connect(_refresh)
	Game.input_device_changed.connect(func(_g: bool) -> void: _refresh_hints())


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	_refresh()
	_focus_first()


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


func _focus_first() -> void:
	for child in _cards.get_children():
		if child is Button:
			child.grab_focus()
			return
	_back_button.grab_focus()


## Uppdragen tavlan visar: tavlans egna (inte Dumplingarnas). Aktiva först, sedan helst en
## av varje typ så att det blir blandat. Klara uppdrag kan tas igen.
## Dimuppdragen (Pace 25 steg 9) är sällsynta: de syns först efter några klara uppdrag,
## högst ett åt gången, och ett klart dimuppdrag kommer inte tillbaka.
func offered() -> Array:
	var active: Array = []
	var rest: Array = []
	var dim: Array = []
	for q: QuestData in GameData.quests():
		if q.giver != "board":
			continue
		if q.special:
			if not Game.active_quest(q.id).is_empty():
				active.append(q)
			elif not Game.quests_done.has(q.id):
				dim.append(q)
			continue
		(rest if Game.active_quest(q.id).is_empty() else active).append(q)
	var list := active.duplicate()
	var dim_count := list.filter(func(q: QuestData) -> bool: return q.special).size()
	if Game.quests_done.size() >= Balance.DIM_QUEST_UNLOCK:
		for q in dim:
			if dim_count < Balance.DIM_QUEST_SHOWN and list.size() < MAX_CARDS:
				list.append(q)
				dim_count += 1
	var types := {}
	for q in list:
		types[q.type] = true
	for q in rest:  # först en av varje typ som saknas …
		if not types.has(q.type) and list.size() < MAX_CARDS:
			list.append(q)
			types[q.type] = true
	for q in rest:  # … sedan resten
		if not list.has(q) and list.size() < MAX_CARDS:
			list.append(q)
	return list


func _refresh() -> void:
	if not is_inside_tree():
		return
	# Markeringen följer med kortet (efter uppdragets id), även om korten byter plats
	var focus_owner := get_viewport().gui_get_focus_owner()
	var focus_id := ""
	if focus_owner and focus_owner.get_parent() == _cards:
		focus_id = focus_owner.get_meta("quest", "")
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	for child in _active_row.get_children():
		child.queue_free()
	# Platser för aktiva uppdrag
	for i in Balance.QUEST_MAX_ACTIVE:
		if i < Game.quests_active.size():
			var q := GameData.quest(Game.quests_active[i].id)
			var badge := UiTheme.icon_badge(q.icon, q.color, 40.0)
			if Game.quests_active[i].pinned:  # det fästa har en guldkant
				var st: StyleBoxFlat = badge.get_theme_stylebox("panel")
				st.border_color = UiTheme.DOUGH
				st.set_border_width_all(int(3 * UiTheme.S))
			_active_row.add_child(badge)
		else:
			var empty := PanelContainer.new()
			var st := UiTheme.badge_style(Color(UiTheme.BUTTON, 0.6))
			st.border_color = Color(UiTheme.MUTED, 0.6)
			st.set_border_width_all(2)
			empty.add_theme_stylebox_override("panel", st)
			empty.custom_minimum_size = Vector2.ONE * 40.0 * UiTheme.S
			_active_row.add_child(empty)
	for q in offered():
		_cards.add_child(_card(q))
	_link_focus()
	_refresh_hints()
	if visible and focus_id != "":
		_focus_quest.call_deferred(focus_id)


func _focus_quest(id: String) -> void:
	for card in _cards.get_children():
		if card.get_meta("quest", "") == id and not card.is_queued_for_deletion():
			card.grab_focus()
			return
	_focus_first()


## Fasta fokusgrannar: vänster/höger går runt bland korten, ner går till Tillbaka och
## upp från Tillbaka till korten – så hoppar fokus aldrig till knappar bakom tavlan.
func _link_focus() -> void:
	var cards := _cards.get_children()
	var n := cards.size()
	for i in n:
		var c: Control = cards[i]
		c.focus_neighbor_left = c.get_path_to(cards[(i - 1 + n) % n])
		c.focus_neighbor_right = c.get_path_to(cards[(i + 1) % n])
		c.focus_neighbor_top = c.get_path_to(c)
		c.focus_neighbor_bottom = c.get_path_to(_back_button)
		c.focus_previous = c.focus_neighbor_left
		c.focus_next = c.focus_neighbor_right
	var first: Control = cards[0] if n > 0 else _back_button
	_back_button.focus_neighbor_top = _back_button.get_path_to(first)
	for side in ["focus_neighbor_bottom", "focus_neighbor_left", "focus_neighbor_right"]:
		_back_button.set(side, _back_button.get_path_to(_back_button))


## Ett bildkort: bild (eller ikon i kortets färg), titel och belöningen som ikoner.
func _card(q: QuestData) -> Button:
	var active := not Game.active_quest(q.id).is_empty()
	var full := Game.quests_active.size() >= Balance.QUEST_MAX_ACTIVE
	var b := Button.new()
	b.custom_minimum_size = CARD_SIZE
	b.focus_mode = Control.FOCUS_ALL
	b.set_meta("quest", q.id)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(10 * UiTheme.S))
	box.add_theme_constant_override("separation", int(8 * UiTheme.S))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	box.add_child(picture(q, Vector2(CARD_SIZE.x - 20 * UiTheme.S, 120 * UiTheme.S), active,
			active and Game.active_quest(q.id).pinned))
	var title := UiTheme.label(q.title, "title", 18, UiTheme.DOUGH)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.custom_minimum_size = Vector2(CARD_SIZE.x - 20 * UiTheme.S, 0)
	box.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)
	box.add_child(reward_row(q))
	if q.special:
		_make_dim_card(b)
	if not active and full:
		b.modulate = Color(1, 1, 1, 0.5)  # inga lediga platser
	b.pressed.connect(_on_card_pressed.bind(q.id, b))
	return b


## Dimuppdragets kort glöder: en ljusblå kant med ett sken som andas.
func _make_dim_card(b: Button) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		var base := b.get_theme_stylebox(state)
		if not base is StyleBoxFlat:
			continue
		var st: StyleBoxFlat = base.duplicate()
		if state != "focus":
			st.bg_color = st.bg_color.lerp(UiTheme.DIM.darkened(0.6), 0.35)
		st.border_color = UiTheme.DIM if state != "focus" else st.border_color
		st.set_border_width_all(maxi(st.border_width_left, int(3 * UiTheme.S)))
		st.shadow_color = Color(UiTheme.DIM, 0.45)
		st.shadow_size = int(12 * UiTheme.S)
		b.add_theme_stylebox_override(state, st)
	var tween := b.create_tween().set_loops()
	tween.tween_property(b, "self_modulate", Color(1.12, 1.18, 1.25), 1.2).set_trans(Tween.TRANS_SINE)
	tween.tween_property(b, "self_modulate", Color.WHITE, 1.2).set_trans(Tween.TRANS_SINE)


## Kortets bild: en egen bild om uppdraget har en, annars en ritad platshållare med
## ikonen i kortets färg och en liten typbricka (karta, kanon eller låda).
static func picture(q: QuestData, size: Vector2, done := false, pinned := false) -> Control:
	var pic := PanelContainer.new()
	var st := UiTheme.badge_style(q.color.darkened(0.15), 16.0 * UiTheme.S)
	pic.add_theme_stylebox_override("panel", st)
	pic.custom_minimum_size = size
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var aq := Game.active_quest(q.id)
	var quests := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("quests")
	if q.type == "find" and not aq.is_empty() and aq.target.size() == 2 and quests:
		# Taget Hitta-uppdrag: kortets bild blir skattkartan (Pace 22 steg 4)
		var map := TreasureMapScript.new()
		map.center = quests.area_center(aq)
		pic.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		pic.add_child(map)
	elif q.picture:
		var tex := TextureRect.new()
		tex.texture = q.picture
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.add_child(tex)
	else:
		var icon := UiTheme.icon_rect(q.icon, size.y / UiTheme.S * 0.55, q.color.darkened(0.75))
		pic.add_child(icon)
	if q.special:  # dimuppdrag: dimma som sakta driver över bilden
		var fog := DimFog.new()
		fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.add_child(fog)
		pic.clip_contents = true  # dimman stannar inom bilden
		st.border_color = UiTheme.DIM
		st.set_border_width_all(maxi(2, int(2 * UiTheme.S)))
	var type_icon: String = {"find": "map", "hunt": "cannon", "deliver": "crate"}[q.type]
	var badge := UiTheme.icon_badge(type_icon, UiTheme.PANEL, 34.0)
	(badge.get_child(0) as TextureRect).modulate = UiTheme.DOUGH
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pic.add_child(badge)
	if pinned:
		var pin := UiTheme.icon_badge("pin", UiTheme.GOLD, 40.0)
		pin.size_flags_horizontal = Control.SIZE_SHRINK_END
		pin.size_flags_vertical = Control.SIZE_SHRINK_END
		pic.add_child(pin)
	if done:
		var check := UiTheme.icon_badge("check", UiTheme.MATCHA, 40.0)
		check.size_flags_horizontal = Control.SIZE_SHRINK_END
		check.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pic.add_child(check)
	return pic


## Belöningen som ikoner med antal (skatter, plankor …).
static func reward_row(q: QuestData) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(10 * UiTheme.S))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for kind in q.reward:
		var item := UiTheme.icon_count(kind, int(q.reward[kind]), UiTheme.ITEM_COLORS.get(kind, UiTheme.TARO))
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(item)
	return row


func _on_card_pressed(id: String, card: Button) -> void:
	if Game.active_quest(id).is_empty():
		if Game.accept_quest(id):
			Game.rumble(0.3, 0.2, 0.2)
		else:
			UiTheme.bounce(_active_row, 0.12)  # fullt – platserna studsar
	else:
		Game.pin_quest(id)  # taget kort: fäst (eller lossa) det
	card.pivot_offset = card.size / 2.0
	UiTheme.bounce(card, 0.06)


func _refresh_hints() -> void:
	for child in _hints.get_children():
		child.queue_free()
	var rows := [["cross", ""], ["circle", ""]] if Game.using_gamepad else [["key", "Enter"], ["key", "Esc"]]
	for i in 2:
		_hints.add_child(ButtonGlyph.make(rows[i][0], rows[i][1]))
		_hints.add_child(UiTheme.label(["  Ta / fäst     ", "  Tillbaka"][i], "bold", 16, UiTheme.TEXT2))


## Dimma över ett dimuppdrags bild: mjuka, genomskinliga moln som driver sakta, och några
## små glödande prickar (dimglas).
class DimFog extends Control:
	var _time := 0.0

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var r := size.y * 0.32
		for i in 6:
			var x := fposmod(i * 0.23 + _time * (0.02 + i * 0.006), 1.2) - 0.1
			var y := 0.25 + 0.5 * fmod(i * 0.37, 1.0) + sin(_time * 0.6 + i) * 0.05
			draw_circle(Vector2(x * size.x, y * size.y), r * (0.7 + 0.1 * (i % 3)), Color(0.85, 0.9, 1.0, 0.16))
		for i in 5:
			var p := Vector2(fmod(i * 0.29 + 0.1, 1.0), fmod(i * 0.53 + 0.2, 1.0)) * size
			var a := 0.4 + 0.4 * sin(_time * 2.0 + i * 1.7)
			draw_circle(p, 2.5 * UiTheme.S, Color(UiTheme.DIM, a))
