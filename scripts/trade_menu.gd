extends Control
## Handel med en handlare i hamnen (Pace 6 steg 4): öppnas med ✕ / F vid handlarens Dumpling.
## Två rader knappar med ikoner: Sälj (saken → skatter) och Köp (skatter → saken). Varje tryck
## säljer eller köper en sak. Vad handlaren köper och säljer står i data/traders/, priserna i
## Balance.TRADE_SELL_PRICE och TRADE_BUY_PRICE. Spelet pausas medan menyn är öppen.

signal closed

var trader: TraderData
var _title: HBoxContainer
var _title_slot: VBoxContainer
var _resources: HBoxContainer
var _sell_row: HBoxContainer
var _buy_row: HBoxContainer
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
	panel.add_theme_stylebox_override("panel", UiTheme.menu_panel(24 * UiTheme.S))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(14 * UiTheme.S))
	panel.add_child(box)
	_title_slot = VBoxContainer.new()
	box.add_child(_title_slot)
	_resources = HBoxContainer.new()
	_resources.alignment = BoxContainer.ALIGNMENT_CENTER
	_resources.add_theme_constant_override("separation", int(22 * UiTheme.S))
	box.add_child(_resources)
	box.add_child(_section("Sälj", UiTheme.MATCHA))
	_sell_row = HBoxContainer.new()
	_sell_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_sell_row.add_theme_constant_override("separation", int(10 * UiTheme.S))
	box.add_child(_sell_row)
	box.add_child(_section("Köp", UiTheme.GOLD))
	_buy_row = HBoxContainer.new()
	_buy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_buy_row.add_theme_constant_override("separation", int(10 * UiTheme.S))
	box.add_child(_buy_row)
	_back_button = Button.new()
	_back_button.text = "Tillbaka"
	_back_button.custom_minimum_size = Vector2(0, 42)
	_back_button.pressed.connect(close)
	box.add_child(_back_button)
	_hints = HBoxContainer.new()
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_hints)
	Game.inventory_changed.connect(_queue_refresh)
	Game.input_device_changed.connect(func(_g: bool) -> void: _refresh_hints())


func is_open() -> bool:
	return visible


func open(t: TraderData) -> void:
	trader = t
	visible = true
	get_tree().paused = true
	_refresh()
	var first := _buttons()
	if not first.is_empty():
		first[0].grab_focus()
	else:
		_back_button.grab_focus()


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


## Knapparna (sälj först, sedan köp).
func _buttons() -> Array:
	return _sell_row.get_children() + _buy_row.get_children()


## Knappen för att sälja eller köpa en sak, eller null.
func button(action: String, kind: String) -> Button:
	for b in _buttons():
		if b.get_meta("action", "") == action and b.get_meta("kind", "") == kind and not b.is_queued_for_deletion():
			return b
	return null


func _section(text: String, color: Color) -> Label:
	var l := UiTheme.label(text, "bold", 17, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


var _refresh_queued := false


func _queue_refresh() -> void:
	if visible and not _refresh_queued:
		_refresh_queued = true
		_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	if trader == null or not is_inside_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	var focus_key := ""
	if focus and is_instance_valid(focus) and focus.has_meta("kind"):
		focus_key = "%s/%s" % [focus.get_meta("action"), focus.get_meta("kind")]
	for child in _title_slot.get_children() + _resources.get_children() + _buttons():
		child.get_parent().remove_child(child)
		child.queue_free()
	_title_slot.add_child(UiTheme.menu_title(trader.name, "shop", trader.color))
	# Det man har av skatter och av sakerna handlaren handlar med
	_resources.add_child(UiTheme.icon_count("treasure", Game.storage.treasure, UiTheme.GOLD))
	var shown: Array[String] = []
	for kind in trader.buys + trader.sells:
		if kind != "treasure" and not shown.has(kind):
			shown.append(kind)
			_resources.add_child(UiTheme.icon_count(kind, Game.owned(kind), UiTheme.ITEM_COLORS.get(kind, UiTheme.TARO)))
	for kind in trader.buys:
		_sell_row.add_child(_trade_button("sell", kind))
	for kind in trader.sells:
		_buy_row.add_child(_trade_button("buy", kind))
	_refresh_hints()
	if visible and focus_key != "":
		var parts := focus_key.split("/")
		var b := button(parts[0], parts[1])
		if b:
			b.grab_focus.call_deferred()


## En knapp: sälj = saken → skatter, köp = skatter → saken. Det man inte har råd med är blekt.
func _trade_button(action: String, kind: String) -> Button:
	var sell := action == "sell"
	var price: int = Balance.TRADE_SELL_PRICE.get(kind, 1) if sell else Balance.TRADE_BUY_PRICE.get(kind, 1)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.set_meta("action", action)
	b.set_meta("kind", kind)
	b.custom_minimum_size = Vector2(150, 64) * UiTheme.S
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(6 * UiTheme.S))
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var item_color: Color = UiTheme.ITEM_COLORS.get(kind, UiTheme.TARO)
	var give := UiTheme.icon_count(kind, 1, item_color) if sell else UiTheme.icon_count("treasure", price, UiTheme.GOLD)
	var receive := UiTheme.icon_count("treasure", price, UiTheme.GOLD) if sell else UiTheme.icon_count(kind, 1, item_color)
	row.add_child(give)
	row.add_child(UiTheme.label("→", "bold", 20, UiTheme.TEXT2))
	row.add_child(receive)
	for c in [give, receive]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var can := Game.can_sell(kind) if sell else Game.can_buy(kind)
	if not can:
		row.modulate = Color(1, 1, 1, 0.4)  # har inget att sälja / räcker inte
	b.mouse_entered.connect(b.grab_focus)
	b.pressed.connect(_on_trade.bind(action, kind))
	return b


func _on_trade(action: String, kind: String) -> void:
	var ok: bool = Game.sell(kind) if action == "sell" else Game.buy(kind)
	var b := button(action, kind)
	if ok:
		Game.rumble(0.25, 0.25, 0.15)
		if b:
			UiTheme.bounce.call_deferred(b, 0.08)
	elif b:
		UiTheme.bounce(b, 0.04)


func _refresh_hints() -> void:
	for child in _hints.get_children():
		child.queue_free()
	var rows := [["cross", ""], ["circle", ""]] if Game.using_gamepad else [["key", "Enter"], ["key", "Esc"]]
	for i in 2:
		_hints.add_child(ButtonGlyph.make(rows[i][0], rows[i][1]))
		_hints.add_child(UiTheme.label(["  Handla     ", "  Tillbaka"][i], "bold", 16, UiTheme.TEXT2))
