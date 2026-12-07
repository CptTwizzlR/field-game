extends CanvasLayer
## Startskärmen "Välj din Dumpling" (Pace 19 steg 4): visas innan spelet börjar (och därmed
## också efter "Ny omgång", som startar om världen). Man väljer färg och storlek på sin
## kapten – bara utseende. En egen kamera visar kaptenen vid rodret framifrån, och valet
## syns direkt.
##
## Styrning: mus, tangentbord (pilar + Enter) eller handkontroll (styrkors/spak + ✕).
## Spelet är pausat medan skärmen visas.

const CrewScript := preload("res://scripts/dumpling_crew.gd")

var camera_rig: Node3D   ## FollowCamera – tar över igen när man seglar iväg
var ship: Node3D         ## Spelarens skepp (kaptenen sitter i ship.crew)
var hud: CanvasLayer     ## Döljs medan man väljer

var _portrait: Camera3D

var _color_buttons: Array[Button] = []
var _size_buttons: Array[Button] = []
var _start_button: Button
var _hints: HBoxContainer


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS  # fungerar fast spelet är pausat
	_build()
	UiTheme.apply(self)  # HUD-temat (Pace 24)
	_refresh()
	get_tree().paused = true
	if hud:
		hud.visible = false
	_add_portrait_camera.call_deferred()
	# Markera nuvarande färg så att styrkors/spak och ✕ fungerar direkt
	_color_buttons[_index_of(CrewScript.CAPTAIN_COLORS, Game.captain.color)].grab_focus()


## Porträttkamera framför kaptenen. Bilden förskjuts så att kaptenen hamnar till vänster
## om panelen.
func _add_portrait_camera() -> void:
	if ship == null or ship.crew == null:
		return
	var captain: Node3D = ship.crew._dumplings[0]
	var at := captain.global_position + ship.global_basis.y * 0.07
	_portrait = Camera3D.new()
	_portrait.near = 0.02
	_portrait.fov = 40.0
	ship.add_child(_portrait)
	# Snett framför kaptenen (som tittar mot skeppets -Z), från sidan så att masten inte skymmer
	_portrait.global_position = at + ship.global_basis * Vector3(0.42, 0.14, -0.34)
	_portrait.look_at(at, ship.global_basis.y)
	_portrait.h_offset = 0.1  # kaptenen till vänster i bilden
	_portrait.make_current()


func _input(event: InputEvent) -> void:
	# Paus, karta och "tillbaka" gör inget här – startskärmen stängs med Segla iväg!
	for action in ["pause", "map", "back"]:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			return


func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.anchor_left = 0.5  # panelen till höger, kaptenen syns till vänster om den
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.menu_panel())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	box.add_child(UiTheme.menu_title("Välj din Dumpling"))
	box.add_child(_label("Du är kapten – välj färg och storlek. Det är bara utseende.", 16, UiTheme.TEXT2))

	box.add_child(_label("Färg", 20, UiTheme.GOLD, "title"))
	var colors := GridContainer.new()
	colors.columns = 6
	colors.add_theme_constant_override("h_separation", 8)
	box.add_child(colors)
	for c in CrewScript.CAPTAIN_COLORS:
		var b := _swatch(c.color, c.name)
		b.pressed.connect(func() -> void: Game.set_captain(c.id, Game.captain.size); _refresh())
		colors.add_child(b)
		_color_buttons.append(b)

	box.add_child(_label("Storlek", 20, UiTheme.GOLD, "title"))
	var sizes := HBoxContainer.new()
	sizes.add_theme_constant_override("separation", 8)
	box.add_child(sizes)
	for s in CrewScript.CAPTAIN_SIZES:
		var b := Button.new()
		b.text = s.name
		b.custom_minimum_size = Vector2(110, 44)
		b.pressed.connect(func() -> void: Game.set_captain(Game.captain.color, s.id); _refresh())
		sizes.add_child(b)
		_size_buttons.append(b)

	_start_button = Button.new()
	_start_button.text = "Segla iväg!"
	_start_button.custom_minimum_size = Vector2(0, 54)
	_start_button.add_theme_font_size_override("font_size", int(24 * UiTheme.S * 1.1))
	# Startknappen i guld, så att man ser vart man ska
	for st_name in ["normal", "hover", "focus"]:
		var st := UiTheme.badge_style(UiTheme.GOLD if st_name != "hover" else UiTheme.GOLD.lightened(0.15), 16.0)
		if st_name == "focus":
			st.draw_center = false
			st.border_color = UiTheme.DOUGH
			st.set_border_width_all(3)
		_start_button.add_theme_stylebox_override(st_name, st)
	for c_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		_start_button.add_theme_color_override(c_name, UiTheme.PANEL)
	_start_button.pressed.connect(_on_start)
	box.add_child(_start_button)

	_hints = HBoxContainer.new()
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_hints)
	_fill_hints()
	Game.input_device_changed.connect(func(_g: bool) -> void: _fill_hints())


func _label(text: String, size: int, color: Color = UiTheme.DOUGH, kind := "bold") -> Label:
	var l := UiTheme.label(text, kind, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## En färgruta som knapp: fylld med färgen, vit ram när den är markerad (fokus).
func _swatch(color: Color, tip: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(56, 56)
	b.tooltip_text = tip
	for state in ["normal", "hover", "pressed", "focus"]:
		var st := StyleBoxFlat.new()
		st.bg_color = color
		st.set_corner_radius_all(28)
		if state == "focus" or state == "hover":
			st.set_border_width_all(4)
			st.border_color = Color.WHITE
		b.add_theme_stylebox_override(state, st)
	return b


## Visar vilket val som gäller: guldram på vald färg, vald storlek nedtryckt.
func _refresh() -> void:
	var ci := _index_of(CrewScript.CAPTAIN_COLORS, Game.captain.color)
	for i in _color_buttons.size():
		var st: StyleBoxFlat = _color_buttons[i].get_theme_stylebox("normal").duplicate()
		st.set_border_width_all(4 if i == ci else 0)
		st.border_color = Color(1.0, 0.82, 0.3)
		_color_buttons[i].add_theme_stylebox_override("normal", st)
	var si := _index_of(CrewScript.CAPTAIN_SIZES, Game.captain.size)
	for i in _size_buttons.size():
		_size_buttons[i].modulate = Color(1.0, 0.85, 0.4) if i == si else Color.WHITE


func _index_of(list: Array, id: String) -> int:
	for i in list.size():
		if list[i].id == id:
			return i
	return 0


func _fill_hints() -> void:
	for c in _hints.get_children():
		c.queue_free()
	var parts := [["cross", ""], "Välj   "] if Game.using_gamepad else [["key", "Enter"], "Välj   ", ["key", "Pilar"], "Flytta"]
	for p in parts:
		if p is Array:
			_hints.add_child(ButtonGlyph.make(p[0], p[1]))
		else:
			_hints.add_child(_label(" " + p, 16, UiTheme.TEXT2))
	if Game.using_gamepad:
		_hints.add_child(_label(" Styrkors/spak: flytta", 16, UiTheme.TEXT2))


## Klart: spara valet, starta spelet och låt kameran glida ut till vanlig zoom.
func _on_start() -> void:
	SaveGame.save(Game)
	get_tree().paused = false
	if _portrait:
		_portrait.queue_free()
	if camera_rig:
		camera_rig._camera.make_current()
	if hud:
		hud.visible = true
		if hud.has_method("_show_controls"):
			hud._show_controls(hud.show_seconds)  # styrningen visas när spelet börjar
	queue_free()
