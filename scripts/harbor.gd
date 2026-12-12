extends Node3D
## Enkel hamn/docka (platshållare tills Blender-modellen finns): brygga ut i
## vattnet, ett förrådshus, en flagga och en markerad inlämningszon.
## Kör in i zonen med last ombord så flyttas den till förrådet.
## Zonen är också en säker zon: inga fiender följer efter och man tar ingen skada.
## Med ✕ / F öppnas hamnmenyn med uppgraderingar (se harbor_menu.gd).
## Placera noden vid strandlinjen; -Z pekar ut mot havet.
## Hamnens nivå syns (Pace 6 steg 2): nivå 2 ger vimplar, ett marknadsskjul och fler lyktor,
## nivå 3 ett utkikstorn och en längre brygga.

@export var zone_radius := 6.0
## Dumplingskala: brygga, hus och flagga byggs i den här skalan, så att en
## dumplingbåt kan lägga till vid bryggan (däcket ca 25 cm över vattnet).
const MODEL_SCALE := 0.4
const TradersScript := preload("res://scripts/traders.gd")

var _model: Node3D

var _ring_mat: StandardMaterial3D
var _level_root: Node3D      ## Det som byggts till för hamnens nivå (byggs om när den ändras)
var _shown_level := 0
var _new_parts: Array[Node3D] = []   ## Det som tillkom på senaste nivån
var _level_counts := {}             ## nivå -> antal delar i _level_root
var _wood: Material
var _dark_wood: Material


func _ready() -> void:
	_model = Node3D.new()
	_model.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model)
	var wood := _mat(Color(0.45, 0.32, 0.2))
	var dark_wood := _mat(Color(0.3, 0.22, 0.14))
	var roof := _mat(Color(0.55, 0.2, 0.15))

	# Brygga ut i vattnet: plankdäck på stolpar
	_add_box(Vector3(4.0, 0.25, 16.0), Vector3(9.0, 0.6, -6.0), wood)
	for z in [-13.0, -8.0, -3.0, 2.0]:
		for x in [7.3, 10.7]:
			_add_box(Vector3(0.35, 4.5, 0.35), Vector3(x, -1.5, z), dark_wood)
	# Förrådshus på land
	_add_box(Vector3(6.0, 3.2, 4.5), Vector3(-10.0, 2.4, 6.0), wood)
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(6.6, 1.6, 5.0)
	roof_mesh.material = roof
	var roof_node := MeshInstance3D.new()
	roof_node.mesh = roof_mesh
	roof_node.position = Vector3(-10.0, 4.8, 6.0)
	_model.add_child(roof_node)
	_add_static_box(Vector3(6.0, 3.2, 4.5), Vector3(-10.0, 2.4, 6.0))
	# Flaggstång
	_add_box(Vector3(0.15, 7.0, 0.15), Vector3(-6.0, 4.5, 2.0), dark_wood)
	_add_box(Vector3(1.8, 1.1, 0.05), Vector3(-5.05, 7.3, 2.0), _mat(Color(0.9, 0.85, 0.75)))

	_add_cozy_details(wood, dark_wood)
	_wood = wood
	_dark_wood = dark_wood
	_build_level()
	Game.harbor_level_changed.connect(_build_level)
	Game.harbor_built.connect(_grow)
	# Handlarna vid stånden (Pace 6 steg 3)
	var traders := TradersScript.new()
	traders.name = "Traders"
	traders.harbor = self
	add_child(traders)

	# Inlämningszon: genomskinlig ring på marken + skylt
	var ring := CylinderMesh.new()
	ring.top_radius = zone_radius
	ring.bottom_radius = zone_radius
	ring.height = 1.2
	ring.cap_top = false
	ring.cap_bottom = false
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_mat.albedo_color = Color(1.0, 0.85, 0.3, 0.22)
	ring.material = _ring_mat
	var ring_node := MeshInstance3D.new()
	ring_node.mesh = ring
	ring_node.position = Vector3(0, 0.45, 0)
	ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring_node)

	var label := Label3D.new()
	label.text = "HAMN"  # "säker zon" syns redan som den gröna ön på kompass och karta
	label.font_size = 40
	label.outline_size = 10
	label.pixel_size = 0.0015
	label.fixed_size = true  # samma storlek på skärmen oavsett avstånd
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 6.5, 0)
	add_child(label)

	# Själva zonen som känner av skeppet
	var zone := Area3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = zone_radius
	cyl.height = 8.0
	shape.shape = cyl
	zone.add_child(shape)
	zone.body_entered.connect(_on_body_entered)
	zone.body_exited.connect(_on_body_exited)
	add_child(zone)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	Game.set_in_harbor(true)
	Game.repair_all_in_harbor()  # i hamnen repareras allt (Pace 17)
	if Game.deposit_cargo() > 0:
		Game.rumble(0.4, 0.7, 0.4)  # längre, tyngre vibration som kvitto
		# Ringen blinkar till som kvitto
		var tween := create_tween()
		tween.tween_property(_ring_mat, "albedo_color:a", 0.6, 0.15)
		tween.tween_property(_ring_mat, "albedo_color:a", 0.22, 0.6)


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group("player"):
		Game.set_in_harbor(false)


## Bygger det som hör till hamnens nivå.
func _build_level() -> void:
	_new_parts.clear()
	var before := _shown_level
	_shown_level = Game.harbor_level
	if _level_root:
		_level_root.queue_free()
	_level_root = Node3D.new()
	_model.add_child(_level_root)
	var parent := _model
	_model = _level_root  # _add_box och de andra lägger i _model
	if Game.harbor_level >= 2:
		_add_level_2()
	if Game.harbor_level >= 3:
		_add_level_3()
	_model = parent
	# Det som tillkom på den senaste nivån (växer fram om hamnen just byggdes ut)
	if before > 0 and _shown_level > before:
		var count := _level_root.get_child_count()
		_new_parts.assign(_level_root.get_children().slice(_level_counts.get(_shown_level - 1, 0), count))
	_level_counts[_shown_level] = _level_root.get_child_count()


## Hamnen byggdes just ut: det nya växer fram.
func _grow() -> void:
	for child: Node3D in _new_parts:
		var size := child.scale
		child.scale = Vector3.ONE * 0.01
		child.create_tween().tween_property(child, "scale", size, 0.5) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_new_parts.clear()


## Nivå 2: vimplar från flaggstången till huset, ett marknadsskjul med randigt tak och två
## lyktor till.
func _add_level_2() -> void:
	var colors := [Color(0.95, 0.75, 0.3), Color(0.55, 0.78, 0.95), Color(0.95, 0.55, 0.55), Color(0.65, 0.85, 0.55)]
	var a := Vector3(-6.0, 7.6, 2.0)
	var b := Vector3(-12.6, 4.6, 6.0)
	for i in 9:
		var t := (i + 0.5) / 9.0
		var p := a.lerp(b, t) + Vector3.DOWN * sin(PI * t) * 0.9
		_add_box(Vector3(0.5, 0.6, 0.05), p, _mat(colors[i % colors.size()]))
	# Marknadsskjulet: fyra stolpar, ett disktak i ränder och en disk
	var c := Vector3(-16.5, 0.0, 3.0)
	for x in [-1.6, 1.6]:
		for z in [-1.2, 1.2]:
			_add_box(Vector3(0.25, 3.0, 0.25), c + Vector3(x, 1.5, z), _dark_wood)
	for i in 6:
		var stripe := _mat(Color(0.95, 0.92, 0.85) if i % 2 == 0 else Color(0.85, 0.35, 0.3))
		_add_box(Vector3(0.6, 0.15, 3.0), c + Vector3(-1.5 + i * 0.6, 3.1, 0), stripe)
	_add_box(Vector3(3.4, 0.7, 0.7), c + Vector3(0, 0.35, -1.1), _wood)
	# Två lyktor till längs stranden
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.8, 0.45)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.72, 0.35)
	glow.emission_energy_multiplier = 1.6
	for p in [Vector3(-18.5, 0.0, 2.5), Vector3(15.0, 0.0, 3.5)]:
		_add_box(Vector3(0.22, 2.4, 0.22), p + Vector3(0, 1.2, 0), _dark_wood)
		_add_box(Vector3(0.55, 0.6, 0.55), p + Vector3(0, 2.05, 0), glow)


## Nivå 3: ett utkikstorn med flagga bakom huset, Glasmakarens bord med glasflaskor vid
## bryggans andra sida och en tvärbrygga längst ut.
func _add_level_3() -> void:
	var c := Vector3(-16.0, 0.0, 10.0)
	for x in [-1.2, 1.2]:
		for z in [-1.2, 1.2]:
			_add_box(Vector3(0.3, 7.0, 0.3), c + Vector3(x, 3.5, z), _dark_wood)
	_add_box(Vector3(3.2, 0.3, 3.2), c + Vector3(0, 7.0, 0), _wood)
	for side in [-1.0, 1.0]:  # räcke
		_add_box(Vector3(3.2, 0.6, 0.15), c + Vector3(0, 7.45, side * 1.55), _dark_wood)
		_add_box(Vector3(0.15, 0.6, 3.2), c + Vector3(side * 1.55, 7.45, 0), _dark_wood)
	var roof := PrismMesh.new()
	roof.size = Vector3(3.8, 1.4, 3.8)
	roof.material = _mat(Color(0.55, 0.2, 0.15))
	var roof_node := MeshInstance3D.new()
	roof_node.mesh = roof
	roof_node.position = c + Vector3(0, 9.4, 0)
	_model.add_child(roof_node)
	for x in [-1.4, 1.4]:
		_add_box(Vector3(0.2, 1.8, 0.2), c + Vector3(x, 8.0, 0), _dark_wood)
	_add_box(Vector3(0.12, 3.0, 0.12), c + Vector3(0, 11.2, 0), _dark_wood)
	_add_box(Vector3(1.4, 0.8, 0.05), c + Vector3(0.75, 12.2, 0), _mat(Color(0.95, 0.75, 0.3)))
	# Glasmakarens bord på andra sidan bryggan, med lysande flaskor av dimglas
	var t := Vector3(11.0, 0.0, 2.3)
	t.y = _ground_y(t)  # marken stiger lite här
	_add_box(Vector3(2.6, 0.7, 0.8), t + Vector3(0, 0.35, 0), _wood)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.72, 0.6, 0.95)
	glass.emission_enabled = true
	glass.emission = Color(0.6, 0.5, 0.95)
	glass.emission_energy_multiplier = 0.8
	for i in 4:
		_add_box(Vector3(0.3, 0.55, 0.3), t + Vector3(-0.9 + i * 0.6, 0.98, 0), glass)
	# Tvärbrygga längst ut på bryggan
	_add_box(Vector3(10.0, 0.25, 3.0), Vector3(9.0, 0.6, -15.5), _wood)
	for x in [5.0, 13.0]:
		_add_box(Vector3(0.35, 4.5, 0.35), Vector3(x, -1.5, -15.5), _dark_wood)


## Det som gör hamnen hemtrevlig (Pace 20 steg 3): lyktor som lyser varmt, tunnor och
## lådor vid förrådshuset, en bänk vid flaggan och några staketstolpar. Mått i modellens skala.
func _add_cozy_details(wood: Material, dark_wood: Material) -> void:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.8, 0.45)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.72, 0.35)
	glow.emission_energy_multiplier = 1.6
	# Lyktor: vid bryggans början och slut, och vid husets dörr
	for p in [Vector3(6.6, 0.0, 2.6), Vector3(11.4, 0.73, -13.0), Vector3(-6.6, 0.0, 8.0)]:
		_add_box(Vector3(0.22, 2.4, 0.22), p + Vector3(0, 1.2, 0), dark_wood)
		_add_box(Vector3(0.8, 0.12, 0.8), p + Vector3(0, 2.45, 0), dark_wood)   # tak över lyktan
		_add_box(Vector3(0.55, 0.6, 0.55), p + Vector3(0, 2.05, 0), glow)       # lyktan
	# Tunnor och lådor vid förrådshuset
	var barrel := _mat(Color(0.5, 0.33, 0.18))
	for p in [Vector3(-13.9, 0.6, 2.6), Vector3(-12.8, 0.6, 2.9), Vector3(-13.4, 1.8, 2.75)]:
		_add_cylinder(0.5, 1.2, p, barrel)
	for p in [Vector3(-6.4, 0.5, 9.2), Vector3(-5.3, 0.5, 9.4), Vector3(-5.9, 1.5, 9.3)]:
		_add_box(Vector3(1.0, 1.0, 1.0), p, wood)
	# Bänk vid flaggan
	_add_box(Vector3(2.6, 0.18, 0.7), Vector3(-3.6, 0.9, 3.8), wood)
	for x in [-4.7, -2.5]:
		_add_box(Vector3(0.18, 0.9, 0.6), Vector3(x, 0.45, 3.8), dark_wood)
	# Några staketstolpar längs stranden bredvid bryggan
	for i in 5:
		_add_box(Vector3(0.2, 1.3, 0.2), Vector3(13.5 + i * 2.2, 0.65, 1.5 + (i % 2) * 0.3), dark_wood)


func _add_cylinder(radius: float, height: float, pos: Vector3, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.9
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	_model.add_child(node)


func _mat(color: Color) -> Material:
	return PropMaterial.colored(color, 0.9)  # blir genomskinligt när det skymmer skeppet


## Markens höjd under en punkt i modellens skala (0 om ön inte går att fråga).
func _ground_y(p: Vector3) -> float:
	var main := get_parent()
	if not main or not main.has_method("height_at") or not is_inside_tree():
		return 0.0
	var world := global_transform * (p * MODEL_SCALE)
	return maxf((main.height_at(world.x, world.z) - global_position.y) / MODEL_SCALE, 0.0)


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	_model.add_child(node)


func _add_static_box(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_model.add_child(body)
