extends Node3D
## Kamera som följer farkosten bakifrån. En SpringArm3D drar in kameran när ett
## hinder hamnar mellan skeppet och kameran, så att den inte klipper igenom.

@export var target: Node3D
@export var distance := 11.0      ## Avstånd bakom skeppet
@export var height := 2.5         ## Höjden på kamerans vridpunkt ovanför skeppet
@export var pitch_deg := -15.0    ## Hur mycket kameran tittar nedåt
@export var follow_speed := 8.0   ## Hur snabbt kameran följer positionen
@export var turn_speed := 2.5     ## Hur snabbt kameran svänger in bakom skeppet

var _arm: SpringArm3D
var _camera: Camera3D


func _ready() -> void:
	top_level = true  # rör sig fritt, inte låst till föräldern
	_arm = SpringArm3D.new()
	_arm.spring_length = distance
	_arm.margin = 0.3
	var sphere := SphereShape3D.new()
	sphere.radius = 0.4
	_arm.shape = sphere
	_arm.rotation_degrees.x = pitch_deg
	add_child(_arm)

	_camera = Camera3D.new()
	_camera.fov = 70.0
	_arm.add_child(_camera)

	if target:
		if target is CollisionObject3D:
			_arm.add_excluded_object(target.get_rid())
		global_position = target.global_position + Vector3.UP * height
		rotation.y = _yaw_of(target)
	_camera.make_current()


func _physics_process(delta: float) -> void:
	if not target:
		return
	var goal := target.global_position + Vector3.UP * height
	global_position = global_position.lerp(goal, 1.0 - exp(-follow_speed * delta))
	rotation.y = lerp_angle(rotation.y, _yaw_of(target), 1.0 - exp(-turn_speed * delta))


## Skeppets riktning i sidled (struntar i lutning framåt/bakåt).
func _yaw_of(node: Node3D) -> float:
	var fwd := -node.global_basis.z
	return atan2(-fwd.x, -fwd.z)
