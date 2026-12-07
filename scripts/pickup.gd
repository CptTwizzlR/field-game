extends Area3D
## Något som plockas upp när skeppet kör på det:
## - "treasure": skattkista
## - cargo: "barrel" (tunna), "crate" (låda), "sack" (säck) – tas hem till hamnen
## - material: "plank" (planka), "wreck" (vrakdel) – används till reparation och uppgraderingar
## Den gungar och snurrar, och en svag ljuspelare gör den lätt att se på håll.
## Saker i vattnet flyter och guppar på ytan. Drops från fiender försvinner efter `lifetime` sekunder.

signal collected(pickup: Area3D)

@export var kind := "treasure"
@export var amount := 1
@export var lifetime := 0.0   ## 0 = ligger kvar för alltid
@export var show_beam := true


var _model: Node3D
var _time := 0.0
var _base_y := 0.0
var _age := 0.0
var _taken := false


func _ready() -> void:
	_time = randf() * TAU  # så att alla inte guppar i takt
	_base_y = position.y
	monitoring = true
	body_entered.connect(_on_body_entered)

	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.9  # generös, så den är lätt att träffa
	shape.shape = sphere
	add_child(shape)

	_model = Node3D.new()
	_model.scale = Vector3.ONE * WorldScale.ITEM_SCALE  # dumplingskala
	add_child(_model)
	_build_model()

	if show_beam:
		var beam := CylinderMesh.new()
		beam.top_radius = 0.12
		beam.bottom_radius = 0.12
		beam.height = 12.0 if kind == "treasure" else 7.0
		var beam_mat := StandardMaterial3D.new()
		beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam_mat.albedo_color = GameData.item(kind).beam_color if GameData.item(kind) else Color(1, 1, 1, 0.15)  # färg från data/items/
		beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		beam.material = beam_mat
		var beam_node := MeshInstance3D.new()
		beam_node.mesh = beam
		beam_node.position = Vector3(0, beam.height / 2.0, 0)
		beam_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(beam_node)


func _build_model() -> void:
	var wood := _mat(Color(0.5, 0.3, 0.15))
	var light_wood := _mat(Color(0.72, 0.55, 0.35))
	var gold := _mat(Color(1.0, 0.8, 0.25))
	gold.metallic = 0.8
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.7, 0.2)
	gold.emission_energy_multiplier = 0.6
	var iron := _mat(Color(0.25, 0.25, 0.27))
	match kind:
		"treasure":
			_add_box(Vector3(1.0, 0.55, 0.65), Vector3(0, 0.275, 0), wood)    # kista
			_add_box(Vector3(1.04, 0.2, 0.69), Vector3(0, 0.62, 0), gold)     # lock
			_add_box(Vector3(0.12, 0.6, 0.7), Vector3(0, 0.33, 0), gold)      # metallband
		"barrel":
			var barrel := CylinderMesh.new()
			barrel.top_radius = 0.35
			barrel.bottom_radius = 0.35
			barrel.height = 0.9
			barrel.material = wood
			_add_mesh(barrel, Vector3(0, 0.45, 0))
			for y in [0.15, 0.75]:
				var ring := CylinderMesh.new()
				ring.top_radius = 0.37
				ring.bottom_radius = 0.37
				ring.height = 0.07
				ring.material = iron
				_add_mesh(ring, Vector3(0, y, 0))
		"crate":
			_add_box(Vector3(0.8, 0.8, 0.8), Vector3(0, 0.4, 0), light_wood)
			_add_box(Vector3(0.84, 0.1, 0.84), Vector3(0, 0.4, 0), wood)
		"sack":
			var sack := SphereMesh.new()
			sack.radius = 0.45
			sack.height = 0.7
			sack.material = _mat(Color(0.78, 0.7, 0.5))
			_add_mesh(sack, Vector3(0, 0.35, 0))
		"plank":
			for i in 3:
				var p := _add_box(Vector3(0.25, 0.08, 1.6), Vector3(i * 0.3 - 0.3, 0.06 + i * 0.03, 0), light_wood)
				p.rotation.y = i * 0.25
		"dimglass":  # en glödande kristall (Pace 25)
			var glass := _mat(Color(0.62, 0.9, 0.95, 0.85))
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.emission_enabled = true
			glass.emission = Color(0.55, 0.9, 1.0)
			glass.emission_energy_multiplier = 1.6
			var gem := CylinderMesh.new()
			gem.top_radius = 0.0
			gem.bottom_radius = 0.3
			gem.height = 0.5
			gem.radial_segments = 6
			gem.material = glass
			_add_mesh(gem, Vector3(0, 0.6, 0))
			var low := CylinderMesh.new()
			low.top_radius = 0.3
			low.bottom_radius = 0.0
			low.height = 0.35
			low.radial_segments = 6
			low.material = glass
			_add_mesh(low, Vector3(0, 0.18, 0))
		"wreck":
			_add_box(Vector3(0.9, 0.35, 0.6), Vector3(0, 0.2, 0), _mat(Color(0.35, 0.3, 0.27)))
			var spar := _add_box(Vector3(0.12, 0.12, 1.3), Vector3(0.2, 0.45, 0), iron)
			spar.rotation = Vector3(0.4, 0.6, 0)


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	return _add_mesh(mesh, pos)


func _add_mesh(mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	_model.add_child(node)
	return node


func _process(delta: float) -> void:
	_time += delta
	_model.rotation.y += delta * 0.8
	position.y = _base_y + sin(_time * 2.0) * 0.15
	if lifetime > 0.0 and not _taken:
		_age += delta
		# Blinka de sista sekunderna som varning, försvinn sedan
		if _age > lifetime - 6.0:
			visible = fmod(_age * 4.0, 1.0) > 0.3
		if _age > lifetime:
			queue_free()


func _on_body_entered(body: Node3D) -> void:
	if _taken or not body.is_in_group("player"):
		return
	if not Game.pick_up(kind, amount):
		return  # lastrummet fullt – saken ligger kvar
	_taken = true
	visible = true
	Game.rumble(0.6, 0.0, 0.12)  # kort, lätt surr
	collected.emit(self)
	# Krymp och försvinn
	set_deferred("monitoring", false)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE * 0.01, 0.25)
	tween.tween_callback(queue_free)
