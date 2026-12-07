extends Control
## Loggboken (Pace 22 steg 8): bildkort för de aktiva uppdragen (överst, det fästa med nål)
## och mindre kort för de klara (med bock). Trycker man på ett aktivt kort fästs det.
## Öppnas med L / pekplattan på handkontrollen, eller från pausmenyn.
## Styrs med styrkors/spak + ✕/◯ eller mus/tangentbord (Enter/Esc).

signal closed

const QuestBoardScript := preload("res://scripts/quest_board.gd")
const DreamPuzzleScript := preload("res://scripts/dream_puzzle.gd")
const CARD_SIZE := Vector2(190, 230) * UiTheme.S
const DONE_SIZE := Vector2(110, 120) * UiTheme.S

var _active: HBoxContainer
var _done: HFlowContainer
var puzzle: Control   ## Drömpusslet (Pace 25 steg 7)
var _shard_count: Label
var _empty: Label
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
	box.add_theme_constant_override("separation", int(12 * UiTheme.S))
	panel.add_child(box)
	box.add_child(UiTheme.menu_title("Loggbok", "book", UiTheme.PLANK))
	_active = HBoxContainer.new()
	_active.alignment = BoxContainer.ALIGNMENT_CENTER
	_active.add_theme_constant_override("separation", int(14 * UiTheme.S))
	box.add_child(_active)
	_empty = UiTheme.label("", "bold", 16, UiTheme.TEXT2)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_empty)
	# Klara uppdrag: en rad med små kort med bock
	var done_head := HBoxContainer.new()
	done_head.alignment = BoxContainer.ALIGNMENT_CENTER
	done_head.add_child(UiTheme.icon_badge("check", UiTheme.MATCHA, 26.0))
	box.add_child(done_head)
	_done = HFlowContainer.new()
	_done.alignment = FlowContainer.ALIGNMENT_CENTER
	_done.custom_minimum_size = Vector2(4 * CARD_SIZE.x, 0)
	_done.add_theme_constant_override("h_separation", int(10 * UiTheme.S))
	_done.add_theme_constant_override("v_separation", int(10 * UiTheme.S))
	box.add_child(_done)
	# Drömpusslet: drömskärvorna fyller i bilden bit för bit
	var dream_head := HBoxContainer.new()
	dream_head.alignment = BoxContainer.ALIGNMENT_CENTER
	dream_head.add_theme_constant_override("separation", int(8 * UiTheme.S))
	dream_head.add_child(UiTheme.icon_badge("shard", UiTheme.DIM, 26.0))
	_shard_count = UiTheme.label("", "number", 18, UiTheme.DIM)
	dream_head.add_child(_shard_count)
	box.add_child(dream_head)
	puzzle = DreamPuzzleScript.new()
	puzzle.custom_minimum_size = Vector2(420, 200) * UiTheme.S
	puzzle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(puzzle)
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
	var first := _active.get_children().filter(func(c: Node) -> bool: return c is Button)
	if not first.is_empty():
		(first[0] as Control).grab_focus()
	else:
		_back_button.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("back") \
			or event.is_action_pressed("pause") or event.is_action_pressed("logbook"):
		close()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	if not is_inside_tree():
		return
	var focus_owner := get_viewport().gui_get_focus_owner()
	var focus_id: String = focus_owner.get_meta("quest", "") if focus_owner and focus_owner.get_parent() == _active else ""
	for child in _active.get_children():
		_active.remove_child(child)
		child.queue_free()
	for child in _done.get_children():
		child.queue_free()
	# Aktiva uppdrag: stora kort (bild, titel, belöning); det fästa har en nål
	for aq in Game.quests_active:
		var q := GameData.quest(aq.id)
		var b := Button.new()
		b.custom_minimum_size = CARD_SIZE
		b.focus_mode = Control.FOCUS_ALL
		b.set_meta("quest", q.id)
		var col := VBoxContainer.new()
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(10 * UiTheme.S))
		col.add_theme_constant_override("separation", int(6 * UiTheme.S))
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(col)
		col.add_child(QuestBoardScript.picture(q, Vector2(CARD_SIZE.x - 20 * UiTheme.S, 105 * UiTheme.S), false, aq.pinned))
		var title := UiTheme.label(q.title, "title", 16, UiTheme.DOUGH)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.custom_minimum_size = Vector2(CARD_SIZE.x - 20 * UiTheme.S, 0)
		col.add_child(title)
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(spacer)
		col.add_child(QuestBoardScript.reward_row(q))
		b.pressed.connect(func() -> void:
			Game.pin_quest(q.id)
			b.pivot_offset = b.size / 2.0
			UiTheme.bounce(b, 0.06))
		_active.add_child(b)
	# Tomma platser för aktiva uppdrag
	for i in Balance.QUEST_MAX_ACTIVE - Game.quests_active.size():
		var slot := PanelContainer.new()
		var st := UiTheme.badge_style(Color(UiTheme.BUTTON, 0.4), 18.0 * UiTheme.S)
		st.border_color = Color(UiTheme.MUTED, 0.5)
		st.set_border_width_all(2)
		slot.add_theme_stylebox_override("panel", st)
		slot.custom_minimum_size = CARD_SIZE
		_active.add_child(slot)
	_empty.visible = Game.quests_active.is_empty()
	_empty.text = "Ta uppdrag på anslagstavlan i hamnen"
	# Klara uppdrag: små bilder med bock
	for id in Game.quests_done:
		var q := GameData.quest(id)
		if q:
			_done.add_child(QuestBoardScript.picture(q, DONE_SIZE, true))
	_shard_count.text = "%d / %d" % [Game.dream_shards, Balance.DREAM_SHARD_COUNT]
	_link_focus()
	_refresh_hints()
	if visible:
		for c in _active.get_children():
			if c is Button and c.get_meta("quest") == focus_id:
				c.grab_focus.call_deferred()


## Fasta fokusgrannar: korten i en ring, ner till Tillbaka (fokus stannar i loggboken).
func _link_focus() -> void:
	var cards := _active.get_children().filter(func(c: Node) -> bool: return c is Button)
	var n := cards.size()
	for i in n:
		var c: Control = cards[i]
		c.focus_neighbor_left = c.get_path_to(cards[(i - 1 + n) % n])
		c.focus_neighbor_right = c.get_path_to(cards[(i + 1) % n])
		c.focus_neighbor_top = c.get_path_to(c)
		c.focus_neighbor_bottom = c.get_path_to(_back_button)
		c.focus_next = c.focus_neighbor_right
		c.focus_previous = c.focus_neighbor_left
	_back_button.focus_neighbor_top = _back_button.get_path_to(cards[0] if n > 0 else _back_button)
	for side in ["focus_neighbor_bottom", "focus_neighbor_left", "focus_neighbor_right"]:
		_back_button.set(side, _back_button.get_path_to(_back_button))


func _refresh_hints() -> void:
	for child in _hints.get_children():
		child.queue_free()
	var rows := [["cross", ""], ["circle", ""]] if Game.using_gamepad else [["key", "Enter"], ["key", "Esc"]]
	for i in 2:
		_hints.add_child(ButtonGlyph.make(rows[i][0], rows[i][1]))
		_hints.add_child(UiTheme.label(["  Fäst     ", "  Tillbaka"][i], "bold", 16, UiTheme.TEXT2))
