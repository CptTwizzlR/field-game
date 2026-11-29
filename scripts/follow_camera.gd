extends Node3D
## Kamera nästan rakt uppifrån (Pace 15): tittar ned på skeppet lite snett bakifrån,
## så att man ser skeppet och mer av världen runt omkring.
## En SpringArm3D drar in kameran om något fast hamnar mellan skeppet och kameran.
##
## Vrida kameran: höger spak åt sidan, J/L, eller håll in höger musknapp och dra.
## När man släpper glider den tillbaka bakom skeppet efter en kort stund.

## Kamerans vinklar och avstånd – ändra här för att justera.
## tilt_deg   = vinkel från lodrätt (0 = rakt ned, 90 = vågrätt bakifrån)
## height     = höjd ovanför skeppet (m)
## fov        = synfält (grader)
## follow     = hur snabbt kameran följer skeppets position
## turn       = hur snabbt kameran vrider sig efter skeppets riktning
const CAMERA := {
	"tilt_deg": 10.0,
	"height": 8.0,
	"fov": 60.0,
	"follow": 8.0,
	"turn": 2.5,
}

@export var target: Node3D

@export_group("Vrida kameran")
@export var look_speed := 2.8       ## Hur snabbt spak/tangenter vrider kameran (rad/s)
@export var mouse_sensitivity := 0.005
@export var return_delay := 0.8     ## Sekunder innan kameran glider tillbaka
@export var return_speed := 2.0     ## Hur snabbt den glider tillbaka

var _arm: SpringArm3D
var _camera: Camera3D
var _base_yaw := 0.0       # skeppets riktning, utjämnad
var _look_yaw := 0.0       # extra vridning från spelaren
var _idle_time := 0.0      # tid sedan spelaren senast vred kameran
var _mouse_dragging := false


func _ready() -> void:
	top_level = true  # rör sig fritt, inte låst till föräldern
	_arm = SpringArm3D.new()
	_arm.margin = 0.12
	# Kameran krockar med allt fast, och dessutom med buskar/vass som skeppet kör igenom
	_arm.collision_mask = WorldScale.LAYER_SOLID | (1 << (WorldScale.LAYER_CAMERA_ONLY - 1))
	var sphere := SphereShape3D.new()
	sphere.radius = 0.15
	_arm.shape = sphere
	add_child(_arm)

	_camera = Camera3D.new()
	_camera.far = WorldScale.FOG_END + 100.0  # bortom dimman finns inget att se
	_arm.add_child(_camera)
	_apply_angle()

	if target:
		if target is CollisionObject3D:
			_arm.add_excluded_object(target.get_rid())
		global_position = target.global_position
		_base_yaw = _yaw_of(target)
		rotation.y = _base_yaw
	_camera.make_current()


## Ställer armen så att kameran hamnar `height` meter ovanför skeppet, `tilt_deg`
## från lodrätt bakåt, och tittar mot skeppet.
func _apply_angle() -> void:
	var tilt := deg_to_rad(CAMERA.tilt_deg)
	_arm.rotation.x = -(PI / 2.0 - tilt)       # armen pekar uppåt och lite bakåt
	_arm.spring_length = CAMERA.height / cos(tilt)
	_camera.fov = CAMERA.fov


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_mouse_dragging = event.pressed
	elif event is InputEventMouseMotion and _mouse_dragging:
		_look_yaw -= event.relative.x * mouse_sensitivity
		_idle_time = 0.0


func _physics_process(delta: float) -> void:
	if not target:
		return
	global_position = global_position.lerp(target.global_position, 1.0 - exp(-CAMERA.follow * delta))
	_base_yaw = lerp_angle(_base_yaw, _yaw_of(target), 1.0 - exp(-CAMERA.turn * delta))

	# Vrida kameran med spak eller tangenter (dödzonen ligger i Input Map)
	var look := Input.get_axis("camera_left", "camera_right")
	if look != 0.0:
		_look_yaw -= look * look_speed * delta
		_idle_time = 0.0
	elif not _mouse_dragging:
		_idle_time += delta
		if _idle_time > return_delay:
			_look_yaw = lerp_angle(_look_yaw, 0.0, 1.0 - exp(-return_speed * delta))
	rotation.y = _base_yaw + _look_yaw


## Skeppets riktning i sidled (struntar i lutning framåt/bakåt).
func _yaw_of(node: Node3D) -> float:
	var fwd := -node.global_basis.z
	return atan2(-fwd.x, -fwd.z)
