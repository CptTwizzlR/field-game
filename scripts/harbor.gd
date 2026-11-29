extends Node3D
## Enkel hamn/docka (platshållare tills Blender-modellen finns): brygga ut i
## vattnet, ett förrådshus, en flagga och en markerad inlämningszon.
## Kör in i zonen med last ombord så flyttas den till förrådet.
## Zonen är också en säker zon: inga fiender följer efter och man tar ingen skada.
## Med ✕ / F öppnas hamnmenyn med uppgraderingar (se harbor_menu.gd).
## Placera noden vid strandlinjen; -Z pekar ut mot havet.

@export var zone_radius := 6.0
## Kattskala (Pace 13): brygga, hus och flagga byggs i den här skalan, så att en
## kattbåt kan lägga till vid bryggan (däcket ca 25 cm över vattnet).
const MODEL_SCALE := 0.4

var _model: Node3D

var _ring_mat: StandardMaterial3D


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
	label.text = "HAMN\nsäker zon"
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
	if Game.deposit_cargo() > 0:
		Game.rumble(0.4, 0.7, 0.4)  # längre, tyngre vibration som kvitto
		# Ringen blinkar till som kvitto
		var tween := create_tween()
		tween.tween_property(_ring_mat, "albedo_color:a", 0.6, 0.15)
		tween.tween_property(_ring_mat, "albedo_color:a", 0.22, 0.6)


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group("player"):
		Game.set_in_harbor(false)


func _mat(color: Color) -> Material:
	return PropMaterial.colored(color, 0.9)  # blir genomskinligt när det skymmer skeppet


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
