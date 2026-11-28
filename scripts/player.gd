extends CharacterBody3D
## Tredjepersonsspelare: WASD för att gå, Space för att hoppa, Shift för att springa.
## Klicka i spelet för att styra kameran med musen, Esc för att släppa musen.

@export var walk_speed := 5.0
@export var run_speed := 9.0
@export var jump_velocity := 5.0
@export var mouse_sensitivity := 0.003

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _pivot: Node3D
var _camera: Camera3D
var _body_mesh: MeshInstance3D


func _ready() -> void:
	# Kollision
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0, 0.9, 0)
	add_child(shape)

	# Platshållare för karaktären – byt mot en Blender-modell senare
	_body_mesh = MeshInstance3D.new()
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = 0.4
	capsule_mesh.height = 1.8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.4, 0.9)
	capsule_mesh.material = mat
	_body_mesh.mesh = capsule_mesh
	_body_mesh.position = Vector3(0, 0.9, 0)
	add_child(_body_mesh)

	# Kamera på en pivot som roterar med musen
	_pivot = Node3D.new()
	_pivot.position = Vector3(0, 1.6, 0)
	add_child(_pivot)
	var arm := SpringArm3D.new()
	arm.spring_length = 5.0
	arm.position = Vector3(0, 0.3, 0)
	arm.add_excluded_object(get_rid())
	_pivot.add_child(arm)
	_camera = Camera3D.new()
	arm.add_child(_camera)
	_camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_pivot.rotate_y(-event.relative.x * mouse_sensitivity)
		_pivot.rotation.x = clamp(
			_pivot.rotation.x - event.relative.y * mouse_sensitivity, deg_to_rad(-60), deg_to_rad(30)
		)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = jump_velocity

	var input := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	)
	var speed := run_speed if Input.is_physical_key_pressed(KEY_SHIFT) else walk_speed
	var dir := (Basis(Vector3.UP, _pivot.rotation.y) * Vector3(input.x, 0, input.y)).normalized()

	if dir != Vector3.ZERO:
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		# Vrid karaktären åt det håll den går
		_body_mesh.rotation.y = lerp_angle(_body_mesh.rotation.y, atan2(-dir.x, -dir.z), 10 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()
