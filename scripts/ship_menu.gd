extends Control
## Skeppsmenyn i hamnen (Pace 10 steg 6): skeppets åtta delar som kort med ikon och nivå
## (fyra prickar). Den markerade delen visas under korten: vad den påverkar som staplar
## före → efter nästa nivå, vad nästa nivå kostar och – för däck, segel och skrov – vilken
## sort som sitter på (byts gratis). Trycker man på ett kort uppgraderas delen.
## Styrs med styrkors/spak + ✕/◯ eller mus/tangentbord (Enter/Esc).

signal closed

const CARD_SIZE := Vector2(124, 112) * UiTheme.S
const BAR_WIDTH := 120.0 * UiTheme.S

## Ikon för varje plats.
const SLOT_ICONS := {"tires": "wheel", "drivetrain": "gear", "sail": "sail", "hull": "hull",
		"rudder": "rudder", "armor": "shield", "ram": "ram", "cargo_hold": "crate"}
## Färg för varje grupp.
const GROUP_COLORS := {"Rörelse": UiTheme.BLUE, "Försvar": UiTheme.PEACH, "Övrigt": UiTheme.TARO}
## Värdena i Balance.SHIP_SLOT_LEVELS: [namn, sort]. "mult" = gånger (visas i procent),
## "less" = mindre är bättre (andel skada), "abs" = riktigt tal.
const STATS := {
	"grip": ["Grepp på land", "mult"], "land_speed": ["Fart på land", "mult"],
	"land_accel": ["Acceleration på land", "mult"], "water_speed": ["Fart på vatten", "mult"],
	"water_accel": ["Acceleration på vatten", "mult"], "heavy_water": ["Fart i tjockt vatten", "mult"],
	"turn": ["Svängar", "mult"], "max_hp": ["Liv", "abs"], "damage_taken": ["Skada man tar", "less"],
	"ram_damage": ["Rammens skada", "abs"], "ram_self": ["Egen skada vid ramning", "less"],
	"capacity": ["Platser i lastrummet", "abs"],
}

var _resources: HBoxContainer
var _grid: GridContainer
var _detail: VBoxContainer
var _back_button: Button
var _hints: HBoxContainer
var _shown := ""   ## Platsen som visas under korten


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	add_child(UiTheme.menu_dim())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.menu_panel(20 * UiTheme.S))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(10 * UiTheme.S))
	panel.add_child(box)
	box.add_child(UiTheme.menu_title("Skeppet", "hull", UiTheme.PEACH))
	_resources = HBoxContainer.new()
	_resources.alignment = BoxContainer.ALIGNMENT_CENTER
	_resources.add_theme_constant_override("separation", int(22 * UiTheme.S))
	box.add_child(_resources)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", int(10 * UiTheme.S))
	_grid.add_theme_constant_override("v_separation", int(10 * UiTheme.S))
	box.add_child(_grid)
	# Den markerade delen
	var detail_panel := PanelContainer.new()
	var st := UiTheme.badge_style(Color(UiTheme.BUTTON, 0.7), UiTheme.RADIUS)
	st.set_content_margin_all(12 * UiTheme.S)
	detail_panel.add_theme_stylebox_override("panel", st)
	box.add_child(detail_panel)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", int(6 * UiTheme.S))
	detail_panel.add_child(_detail)
	_back_button = Button.new()
	_back_button.text = "Tillbaka"
	_back_button.custom_minimum_size = Vector2(0, 42)
	_back_button.pressed.connect(close)
	box.add_child(_back_button)
	_hints = HBoxContainer.new()
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_hints)
	Game.inventory_changed.connect(_queue_refresh)
	Game.upgrades_changed.connect(_queue_refresh)
	Game.input_device_changed.connect(func(_g: bool) -> void: _refresh_hints())


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	_shown = ""
	_refresh()
	if _grid.get_child_count() > 0:
		(_grid.get_child(0) as Control).grab_focus()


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


## Kortet för en plats, eller null.
func card(slot: String) -> Button:
	for c in _grid.get_children():
		if c.get_meta("slot", "") == slot and not c.is_queued_for_deletion():
			return c
	return null


## Ett köp skickar flera signaler – rita om bara en gång (så att markeringen inte tappas).
var _refresh_queued := false


func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	var focus_owner := get_viewport().gui_get_focus_owner()
	var focus_slot := ""
	var focus_part := ""
	if focus_owner and is_instance_valid(focus_owner):
		focus_slot = focus_owner.get_meta("slot", "") if focus_owner.get_parent() == _grid else ""
		focus_part = focus_owner.get_meta("part", "")
	for child in _resources.get_children():
		child.queue_free()
	_resources.add_child(UiTheme.icon_count("treasure", Game.storage.treasure, UiTheme.GOLD))
	_resources.add_child(UiTheme.icon_count("plank", Game.materials.plank, UiTheme.PLANK))
	_resources.add_child(UiTheme.icon_count("wreck", Game.materials.wreck, UiTheme.WRECK))
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for slot: ShipSlotData in GameData.ship_slots():
		_grid.add_child(_card(slot))
	_show(_shown if _shown != "" else GameData.ship_slots()[0].id)
	_refresh_hints()
	if visible:
		if focus_slot != "" and card(focus_slot):
			card(focus_slot).grab_focus.call_deferred()
		elif focus_part != "":
			for b in _detail.find_children("*", "Button", true, false):
				if b.get_meta("part", "") == focus_part:
					b.grab_focus.call_deferred()


## Ett kort: delens ikon i gruppens färg, namnet och nivån som fyra prickar. Kort man har
## råd att uppgradera lyser i guld (som i Pace 21 steg 6).
func _card(slot: ShipSlotData) -> Button:
	var level: int = Game.ship_slots[slot.id]
	var b := Button.new()
	b.custom_minimum_size = CARD_SIZE
	b.focus_mode = Control.FOCUS_ALL
	b.set_meta("slot", slot.id)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(8 * UiTheme.S))
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", int(4 * UiTheme.S))
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var color: Color = GROUP_COLORS.get(slot.group, UiTheme.TARO)
	var part := GameData.ship_part(Game.ship_parts.get(slot.id, ""))
	var badge := UiTheme.icon_badge(SLOT_ICONS.get(slot.id, "hull"), color, 46.0)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if part and part.id != GameData.default_ship_parts().get(slot.id, ""):  # inte standard: kant i sortens färg
		var bst: StyleBoxFlat = badge.get_theme_stylebox("panel")
		bst.border_color = part.color
		bst.set_border_width_all(int(3 * UiTheme.S))
	col.add_child(badge)
	var name := UiTheme.label(slot.name, "bold", 15, UiTheme.DOUGH)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(name)
	col.add_child(_pips(level, color))
	if Game.can_afford_slot(slot.id):
		for st_name in ["normal", "hover"]:
			var st := UiTheme.badge_style(UiTheme.BUTTON if st_name == "normal" else UiTheme.BUTTON_HOVER, 14.0)
			st.border_color = UiTheme.GOLD
			st.set_border_width_all(2)
			st.shadow_color = Color(UiTheme.GOLD, 0.35)
			st.shadow_size = int(8 * UiTheme.S)
			b.add_theme_stylebox_override(st_name, st)
	b.focus_entered.connect(_show.bind(slot.id))
	b.mouse_entered.connect(b.grab_focus)
	b.pressed.connect(_on_buy.bind(slot.id))
	return b


## Nivån som fyra prickar (fyllda upp till nivån).
func _pips(level: int, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(4 * UiTheme.S))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in Balance.SHIP_SLOT_MAX_LEVEL:
		var dot := PanelContainer.new()
		var st := UiTheme.badge_style(color if i < level else Color(UiTheme.MUTED, 0.35))
		dot.add_theme_stylebox_override("panel", st)
		dot.custom_minimum_size = Vector2.ONE * 10.0 * UiTheme.S
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(dot)
	return row


## Visar en del under korten: namn och nivå, värdena före → efter, sorterna och kostnaden.
func _show(slot_id: String) -> void:
	_shown = slot_id
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	var slot: ShipSlotData = GameData.find("ship_slots", slot_id)
	var level: int = Game.ship_slots[slot_id]
	var maxed := level >= Balance.SHIP_SLOT_MAX_LEVEL
	var color: Color = GROUP_COLORS.get(slot.group, UiTheme.TARO)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(10 * UiTheme.S))
	head.add_child(UiTheme.icon_badge(SLOT_ICONS.get(slot_id, "hull"), color, 34.0))
	head.add_child(UiTheme.label(slot.name, "title", 20, UiTheme.DOUGH))
	head.add_child(UiTheme.label("nivå %d" % level + ("" if maxed else " → %d" % (level + 1)), "bold", 17, UiTheme.TEXT2))
	_detail.add_child(head)
	# Värdena: en stapel nu och (om det finns en nivå till) en guldstapel efter
	var levels: Dictionary = Balance.SHIP_SLOT_LEVELS.get(slot_id, {})
	for key in levels:
		_detail.add_child(_stat_row(key, levels[key], level, maxed))
	# Sorterna (däck, segel och skrov): byts gratis
	var parts := GameData.ship_parts(slot_id)
	if not parts.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(8 * UiTheme.S))
		for p: ShipPartData in parts:
			row.add_child(_part_button(p))
		_detail.add_child(row)
	# Kostnaden för nästa nivå (eller en bock när delen är fullt uppgraderad)
	var cost_row := HBoxContainer.new()
	cost_row.add_theme_constant_override("separation", int(14 * UiTheme.S))
	if maxed:
		cost_row.add_child(UiTheme.icon_badge("check", UiTheme.MATCHA, 30.0))
		cost_row.add_child(UiTheme.label("Högsta nivån", "bold", 16, UiTheme.MATCHA))
	else:
		var cost := Game.slot_cost(slot_id)
		for kind in ["treasure", "plank", "wreck"]:
			if int(cost.get(kind, 0)) > 0:
				var have: int = Game.storage.treasure if kind == "treasure" else Game.materials[kind]
				var item := UiTheme.icon_count(kind, int(cost[kind]), UiTheme.ITEM_COLORS.get(kind, UiTheme.TARO))
				if have < int(cost[kind]):
					item.modulate = Color(1, 1, 1, 0.45)  # det här räcker inte
				cost_row.add_child(item)
	_detail.add_child(cost_row)


## En rad för ett värde: namn, stapel nu, pil och guldstapel efter nästa nivå, och ändringen.
func _stat_row(key: String, values: Array, level: int, maxed: bool) -> HBoxContainer:
	var info: Array = STATS.get(key, [key, "mult"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * UiTheme.S))
	var name := UiTheme.label(info[0], "bold", 15, UiTheme.TEXT2)
	name.custom_minimum_size = Vector2(200 * UiTheme.S, 0)
	row.add_child(name)
	var now: float = values[level - 1]
	row.add_child(_bar(_share(values, now, info[1]), UiTheme.MUTED))
	if not maxed:
		var next: float = values[level]
		row.add_child(UiTheme.label("→", "bold", 15, UiTheme.TEXT2))
		row.add_child(_bar(_share(values, next, info[1]), UiTheme.GOLD))
		row.add_child(UiTheme.label(_change(values[0], now, next, info[1]), "bold", 15, UiTheme.GOLD))
	return row


## Hur full stapeln är (0–1) jämfört med högsta nivån.
func _share(values: Array, v: float, kind: String) -> float:
	if kind == "less":
		return clampf((1.0 / v) / (1.0 / float(values[-1])), 0.0, 1.0)
	return clampf(v / float(values[-1]), 0.0, 1.0)


## Ändringen till nästa nivå, t.ex. "+12 %" eller "120 → 145".
func _change(first: float, now: float, next: float, kind: String) -> String:
	match kind:
		"abs":
			return "%d → %d" % [roundi(now), roundi(next)]
		"less":
			return "−%d %%" % roundi((1.0 - next / first) * 100.0)
	return "+%d %%" % roundi((next / first - 1.0) * 100.0)


func _bar(share: float, color: Color) -> Control:
	var back := PanelContainer.new()
	back.add_theme_stylebox_override("panel", UiTheme.badge_style(Color(UiTheme.PANEL, 0.8), 6.0 * UiTheme.S))
	back.custom_minimum_size = Vector2(BAR_WIDTH, 14.0 * UiTheme.S)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := Panel.new()
	fill.add_theme_stylebox_override("panel", UiTheme.badge_style(color, 6.0 * UiTheme.S))
	fill.custom_minimum_size = Vector2(BAR_WIDTH * share, 14.0 * UiTheme.S)
	fill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.add_child(fill)
	return back


## En knapp för en sorts del: färgprick och namn; den som sitter på har en bock.
func _part_button(p: ShipPartData) -> Button:
	var on: bool = Game.ship_parts.get(p.slot, "") == p.id
	var b := Button.new()
	b.text = p.name
	b.focus_mode = Control.FOCUS_ALL
	b.set_meta("part", p.id)
	b.icon = UiTheme.icon("check") if on else null
	b.add_theme_constant_override("icon_max_width", int(18 * UiTheme.S))
	b.custom_minimum_size = Vector2(0, 38 * UiTheme.S)
	var st := UiTheme.badge_style(UiTheme.BUTTON if not on else UiTheme.BUTTON_HOVER, 12.0)
	st.border_color = p.color
	st.set_border_width_all(int((3 if on else 2) * UiTheme.S))
	st.set_content_margin_all(8 * UiTheme.S)
	b.add_theme_stylebox_override("normal", st)
	b.pressed.connect(func() -> void:
		if Game.set_ship_part(p.slot, p.id):
			Game.rumble(0.25, 0.2, 0.15)
			if not OS.get_cmdline_user_args().has("--no-save"):
				SaveGame.save(Game))
	return b


func _on_buy(slot_id: String) -> void:
	var c := card(slot_id)
	if Game.buy_slot(slot_id):
		Game.rumble(0.4, 0.4, 0.3)
		c = card(slot_id)
		if c:
			UiTheme.bounce.call_deferred(c, 0.1)
	elif c:
		UiTheme.bounce(c, 0.05)  # räcker inte (eller högsta nivån): kortet studsar lite


func _refresh_hints() -> void:
	for child in _hints.get_children():
		child.queue_free()
	var rows := [["cross", ""], ["circle", ""]] if Game.using_gamepad else [["key", "Enter"], ["key", "Esc"]]
	for i in 2:
		_hints.add_child(ButtonGlyph.make(rows[i][0], rows[i][1]))
		_hints.add_child(UiTheme.label(["  Uppgradera / välj     ", "  Tillbaka"][i], "bold", 16, UiTheme.TEXT2))
