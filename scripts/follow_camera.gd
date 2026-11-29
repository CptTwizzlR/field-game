extends Node3D
## Kamera som följer farkosten bakifrån. En SpringArm3D drar in kameran när ett
## hinder hamnar mellan skeppet och kameran, så att den inte klipper igenom.
##
## Titta runt: höger spak, I/J/K/L, eller håll in höger musknapp och dra.
## När man släpper glider kameran tillbaka bakom skeppet efter en kort stund.

@export var target: Node3D
## Kattperspektiv: lågt och nära, så att världen ses ur en katts höjd.
@export var distance := 2.8       ## Avstånd bakom skeppet (m)
@export var height := 0.5         ## Höjden på kamerans vridpunkt ovanför skeppet (m)
@export var pitch_deg := -8.0     ## Hur mycket kameran tittar nedåt
@export var follow_speed := 8.0   ## Hur snabbt kameran följer positionen
@export var turn_speed := 2.5     ## Hur snabbt kameran svänger in bakom skeppet

@export_group("Titta runt")
@export var look_speed := 2.8       ## Hur snabbt spak/tangenter vrider kameran (rad/s)
@export var mouse_sensitivity := 0.005
@export var min_pitch_deg := -55.0  ## Mest nedåt man kan titta
@export var max_pitch_deg := 10.0   ## Mest uppåt man kan titta
@export var return_delay := 0.8     ## Sekunder innan kameran glider tillbaka
@export var return_speed := 2.0     ## Hur snabbt den glider tillbaka

var _arm: SpringArm3D
var _camera: Camera3D
var _base_yaw := 0.0       # skeppets riktning, utjämnad
var _look_yaw := 0.0       # extra vridning från spelaren
var _look_pitch := 0.0     # extra lutning från spelaren
var _idle_time := 0.0      # tid sedan spelaren senast tittade runt
var _mouse_dragging := false


func _ready() -> void:
	top_level = true  # rör sig fritt, inte låst till föräldern
	_arm = SpringArm3D.new()
	_arm.spring_length = distance
	_arm.margin = 0.12
	# Kameran krockar med allt fast, och dessutom med buskar/vass som skeppet kör igenom
	_arm.collision_mask = WorldScale.LAYER_SOLID | (1 << (WorldScale.LAYER_CAMERA_ONLY - 1))
	var sphere := SphereShape3D.new()
	sphere.radius = 0.15
	_arm.shape = sphere
	_arm.rotation_degrees.x = pitch_deg
	add_child(_arm)

	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.far = WorldScale.FOG_END + 100.0  # bortom dimman finns inget att se
	_arm.add_child(_camera)

	if target:
		if target is CollisionObject3D:
			_arm.add_excluded_object(target.get_rid())
		global_position = target.global_position + Vector3.UP * height
		_base_yaw = _yaw_of(target)
		rotation.y = _base_yaw
	_camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_mouse_dragging = event.pressed
	elif event is InputEventMouseMotion and _mouse_dragging:
		_look_yaw -= event.relative.x * mouse_sensitivity
		_look_pitch -= event.relative.y * mouse_sensitivity
		_idle_time = 0.0


func _physics_process(delta: float) -> void:
	if not target:
		return
	var goal := target.global_position + Vector3.UP * height
	global_position = global_position.lerp(goal, 1.0 - exp(-follow_speed * delta))
	_base_yaw = lerp_angle(_base_yaw, _yaw_of(target), 1.0 - exp(-turn_speed * delta))

	# Titta runt med spak eller tangenter (dödzonen ligger i Input Map)
	var look := Input.get_vector("camera_left", "camera_right", "camera_up", "camera_down")
	if look != Vector2.ZERO:
		_look_yaw -= look.x * look_speed * delta
		_look_pitch -= look.y * look_speed * delta
		_idle_time = 0.0
	elif not _mouse_dragging:
		_idle_time += delta
		if _idle_time > return_delay:
			var t := 1.0 - exp(-return_speed * delta)
			_look_yaw = lerp_angle(_look_yaw, 0.0, t)
			_look_pitch = lerpf(_look_pitch, 0.0, t)

	var pitch := deg_to_rad(pitch_deg)
	_look_pitch = clampf(_look_pitch, deg_to_rad(min_pitch_deg) - pitch, deg_to_rad(max_pitch_deg) - pitch)
	rotation.y = _base_yaw + _look_yaw
	_arm.rotation.x = pitch + _look_pitch


## Skeppets riktning i sidled (struntar i lutning framåt/bakåt).
func _yaw_of(node: Node3D) -> float:
	var fwd := -node.global_basis.z
	return atan2(-fwd.x, -fwd.z)
