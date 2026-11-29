extends Area3D
## En skatt (skattkista) som plockas upp när skeppet kör på den.
## Den gungar och snurrar, och en svag ljuspelare gör den lätt att se på håll.
## Skatter i vattnet flyter och guppar på ytan.

signal collected(treasure: Area3D)

@export var value := 1

var _model: Node3D
var _time := 0.0
var _base_y := 0.0
var _taken := false


func _ready() -> void:
	_time = randf() * TAU  # så att alla skatter inte guppar i takt
	_base_y = position.y
	monitoring = true
	body_entered.connect(_on_body_entered)

	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.8  # generös, så den är lätt att träffa
	shape.shape = sphere
	add_child(shape)

	_model = Node3D.new()
	add_child(_model)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.5, 0.3, 0.15)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.8, 0.25)
	gold.metallic = 0.8
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.7, 0.2)
	gold.emission_energy_multiplier = 0.6
	_add_box(Vector3(1.0, 0.55, 0.65), Vector3(0, 0.275, 0), wood)    # kista
	_add_box(Vector3(1.04, 0.2, 0.69), Vector3(0, 0.62, 0), gold)     # lock
	_add_box(Vector3(0.12, 0.6, 0.7), Vector3(0, 0.33, 0), gold)      # metallband

	# Ljuspelare så att man ser skatten på håll
	var beam := CylinderMesh.new()
	beam.top_radius = 0.25
	beam.bottom_radius = 0.25
	beam.height = 12.0
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.albedo_color = Color(1.0, 0.85, 0.3, 0.18)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material = beam_mat
	var beam_node := MeshInstance3D.new()
	beam_node.mesh = beam
	beam_node.position = Vector3(0, 6.0, 0)
	beam_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam_node)


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	_model.add_child(node)


func _process(delta: float) -> void:
	_time += delta
	_model.rotation.y += delta * 0.8
	position.y = _base_y + sin(_time * 2.0) * 0.15


func _on_body_entered(body: Node3D) -> void:
	if _taken or not body.is_in_group("player"):
		return
	_taken = true
	Game.add_cargo(value)
	Game.rumble(0.6, 0.0, 0.12)  # kort, lätt surr
	collected.emit(self)
	# Krymp och försvinn
	set_deferred("monitoring", false)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE * 0.01, 0.25)
	tween.tween_callback(queue_free)
