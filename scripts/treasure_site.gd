extends Node3D
## En plats där en skatt ligger gömd (Pace 9):
## - "dig":  nedgrävd på land. Syns som ett kryss i marken och en glimt.
## - "fish": i ett sjunket vrak på botten. Syns som en mörk siluett genom vattnet
##           och bubblor på ytan.
## Markeringen syns bara när spelaren är nära (REVEAL_DISTANCE).
## Själva grävandet/fiskandet sköts av treasure_hunt.gd.

signal collected(site: Node3D)

const REVEAL_DISTANCE := 35.0
const WATER_LEVEL := 0.0

@export var kind := "dig"   ## "dig" eller "fish"
@export var value := Balance.TREASURE_VALUE  ## Antal skatter

var player: Node3D
var _marker: Node3D
var _glint: MeshInstance3D
var _bubbles: Array[MeshInstance3D] = []
var _time := 0.0
var _check := 0.0
var _taken := false


func _ready() -> void:
	add_to_group("treasure_site")
	_time = randf() * 10.0
	_marker = Node3D.new()
	add_child(_marker)
	if kind == "dig":
		_build_dig_marker()
	else:
		_build_wreck_marker()
	_marker.visible = false


func _mat(color: Color, emissive: bool = false, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 2.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _box(size: Vector3, pos: Vector3, rot_y: float, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.rotation.y = rot_y
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.add_child(node)


## Nedgrävd skatt: ett kryss i marken, en liten hög och en glimt.
func _build_dig_marker() -> void:
	var red := _mat(Color(0.62, 0.14, 0.08))
	# Dumplingskala: krysset är ca 0,9 m, lagom för en dumplingbåt
	_box(Vector3(0.9, 0.04, 0.14), Vector3(0, 0.06, 0), deg_to_rad(45), red)
	_box(Vector3(0.9, 0.04, 0.14), Vector3(0, 0.06, 0), deg_to_rad(-45), red)
	var mound := SphereMesh.new()
	mound.radius = 0.35
	mound.height = 0.16
	mound.material = _mat(Color(0.45, 0.36, 0.24))
	var mound_node := MeshInstance3D.new()
	mound_node.mesh = mound
	mound_node.position = Vector3(0.4, 0.0, 0.25)
	_marker.add_child(mound_node)
	_glint = MeshInstance3D.new()
	var glint := SphereMesh.new()
	glint.radius = 0.08
	glint.height = 0.16
	glint.material = _mat(Color(1.0, 0.85, 0.3), true)
	_glint.mesh = glint
	_glint.position = Vector3(0, 0.22, 0)
	_marker.add_child(_glint)


## Sjunket vrak: mörk siluett på botten och bubblor som stiger till ytan.
func _build_wreck_marker() -> void:
	var dark := _mat(Color(0.04, 0.035, 0.03))
	var bottom := position.y  # noden ligger på botten
	# Dumplingskala: ett sjunket vrak lite större än spelarens båt
	_box(Vector3(0.8, 0.35, 2.2), Vector3(0, 0.15, 0), 0.4, dark)
	_box(Vector3(0.06, 0.7, 0.06), Vector3(0.1, 0.5, 0.1), 0.4, dark)
	# Skumfläck och bubblor på ytan (ovanför vraket)
	var foam := CylinderMesh.new()
	foam.top_radius = 0.8
	foam.bottom_radius = 0.8
	foam.height = 0.02
	foam.material = _mat(Color(0.85, 0.9, 0.88), false, 0.35)
	var foam_node := MeshInstance3D.new()
	foam_node.mesh = foam
	foam_node.position = Vector3(0, WATER_LEVEL - bottom + 0.05, 0)
	foam_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.add_child(foam_node)
	var bubble_mat := _mat(Color(0.95, 0.98, 1.0), false, 0.85)
	for i in 10:
		var b := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.08
		s.height = 0.16
		s.material = bubble_mat
		b.mesh = s
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.position = Vector3(randf_range(-0.6, 0.6), WATER_LEVEL - bottom, randf_range(-0.6, 0.6))
		_marker.add_child(b)
		_bubbles.append(b)


func _process(delta: float) -> void:
	_time += delta
	_check -= delta
	if player == null:
		player = get_tree().get_first_node_in_group("player")
	if _check <= 0.0 and player:
		_check = 0.25
		var near := Vector2(global_position.x - player.global_position.x,
				global_position.z - player.global_position.z).length() < REVEAL_DISTANCE
		if near and not _marker.visible:
			_marker.scale = Vector3.ONE * 0.2
			create_tween().tween_property(_marker, "scale", Vector3.ONE, 0.4)
		_marker.visible = near and not _taken
	if not _marker.visible:
		return
	if _glint:
		var pulse := 0.6 + 0.6 * absf(sin(_time * 3.0))
		_glint.scale = Vector3.ONE * pulse
	var surface := WATER_LEVEL - global_position.y
	for i in _bubbles.size():
		# Varje bubbla dyker upp, växer och "spricker" i en egen takt
		var t := fmod(_time * 0.8 + i * 0.37, 1.0)
		_bubbles[i].position.y = surface + t * 0.15
		_bubbles[i].scale = Vector3.ONE * (0.4 + t)


## Skatten är uppgrävd/uppfiskad: försvinn och säg till.
func take() -> void:
	if _taken:
		return
	_taken = true
	collected.emit(self)
	var tween := create_tween()
	tween.tween_property(_marker, "scale", Vector3.ONE * 0.01, 0.3)
	tween.tween_callback(queue_free)
