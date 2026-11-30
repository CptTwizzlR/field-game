extends Node3D
## Kamera uppifrån (Pace 15) som följer zoomen (Pace 18): inzoomat lågt och snett
## bakifrån för närstrid, utzoomat högt och nästan rakt uppifrån för att resa.
## En SpringArm3D drar in kameran om något fast hamnar mellan skeppet och kameran.
##
## Vrida kameran: höger spak åt sidan, J/L, eller håll in höger musknapp och dra i sidled.
## Tilta (lägger till/drar ifrån zoomens vinkel): höger spak upp/ned, U/O, eller dra musen upp/ned.
## Zooma: styrkorset upp/ned, mushjulet, eller I/K.
## När man släpper glider den tillbaka bakom skeppet efter en kort stund.

## Kamerans vinklar och avstånd – ändra här för att justera.
##
## Zoomen styr vinkeln (Pace 18): helt inzoomat ligger kameran lågt och snett bakifrån
## (bra i närstrid), helt utzoomat nästan rakt uppifrån (bra när man reser).
## height     = höjd ovanför skeppet vid start (m)
## zoom_min/zoom_max = närmast/längst ut (höjd i m)
## tilt_close = vinkel från lodrätt helt inzoomat (0 = rakt ned, 90 = vågrätt bakifrån)
## tilt_far   = vinkel från lodrätt helt utzoomat
## tilt_curve = formen på övergången: 1 = jämn, > 1 = vinkeln ligger kvar lågt längre
##              när man börjar zooma ut, < 1 = rätar upp sig snabbare
## tilt_extra = hur mycket man själv kan tilta mot rakt uppifrån utöver zoomens vinkel (grader)
## tilt_extra_up = hur mycket man själv kan tilta upp mot horisonten utöver zoomens vinkel
##              (grader). Kameran vrider sig då runt skeppet på samma avstånd.
## tilt_min/tilt_max = gränser för den slutliga vinkeln (grader från lodrätt)
## tilt_speed = hur snabbt spaken/tangenterna tiltar (grader per sekund)
## fov        = synfält (grader)
## zoom_step  = hur mycket ett hack på mushjulet zoomar (andel)
## zoom_smooth = hur snabbt kameran glider till ny zoom (högre = snabbare, utan hopp)
## tilt_release = hur snabbt den egna tilten släpper när man zoomar (då gäller zoomens vinkel)
## drag_lock_px = så många pixlar musen dras innan dragningen låses till ett håll:
##               i sidled = vrida, upp/ned = tilta (aldrig båda samtidigt)
## zoom_speed = hur snabbt spaken/tangenterna zoomar (andel per sekund)
## ship_y_close / ship_y_far = var skeppet ligger i bilden räknat från nederkanten
##               (0,5 = mitten, 0,25 = en fjärdedel upp), helt inzoomat / helt utzoomat.
##               Inzoomat ligger det lågt så att man ser mer framför (närstrid).
## see_through = bredd (m) på området runt skeppet där det som skymmer blir genomskinligt
## fog_begin_close / fog_begin_far = var dimman börjar, gånger kamerans avstånd till
##               skeppet, helt inzoomat / helt utzoomat (högre = klarare sikt längre ut)
## fog_end    = var dimman blir helt tät, gånger kamerans avstånd (högst WorldScale.VIEW_MAX)
## fog_begin_min / fog_end_min = dimman börjar aldrig närmare än så här och blir aldrig
##               tät närmare än så här (m) – så att det är klart runt skeppet inzoomat
## follow     = hur snabbt kameran följer skeppets position
## turn       = hur snabbt kameran vrider sig efter skeppets riktning
const CAMERA := {
	"height": 8.0,
	"zoom_min": 3.0,
	"zoom_max": 30.0,     # Ottos val efter test: ungefär 30 m höjd
	"tilt_close": 65.0,   # Ottos val: fullt inzoomat vinklad mer framåt (förut 50)
	"tilt_far": 25.0,
	"tilt_curve": 1.0,
	"tilt_extra": 25.0,
	"tilt_extra_up": 32.0,
	"tilt_min": 0.0,
	"tilt_max": 80.0,
	"tilt_speed": 45.0,
	"fov": 60.0,
	"zoom_step": 0.12,
	"zoom_speed": 1.2,
	"zoom_smooth": 10.0,
	"tilt_release": 6.0,
	"drag_lock_px": 8.0,
	"see_through": 1.4,
	"fog_begin_close": 1.05,
	"fog_begin_far": 1.4,
	"fog_end": 2.6,
	"fog_begin_min": 18.0,
	"fog_end_min": 65.0,
	"ship_y_close": 0.25,
	"ship_y_far": 0.36,
	"follow": 8.0,
	"turn": 2.5,
}

const GROUND_CLEARANCE := 0.25 ## Kamerans vridpunkt ligger minst så här högt över marken (m)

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
var _drag_axis := ""          # "" = inte bestämt än, "yaw" = vrida, "tilt" = tilta
var _drag_start := Vector2.ZERO  # hur långt musen dragits innan låsningen
var _zoom_goal: float = CAMERA.height  # höjden kameran glider mot
var _zooming_time := 0.0      # > 0 en stund efter att man zoomat – då släpper egen tilt
var _tilt_extra := 0.0     # spelarens egen tilt utöver zoomens vinkel (grader)
var _tilt_deg := 0.0       # den slutliga vinkeln från lodrätt (räknas i _apply_angle)
var _height: float = CAMERA.height   # nuvarande zoom (höjd ovanför skeppet)


func _ready() -> void:
	top_level = true  # rör sig fritt, inte låst till föräldern
	_arm = SpringArm3D.new()
	_arm.margin = 0.12
	# Kameran krockar bara med marken – träd, tak och ruiner som skymmer blir i stället
	# genomskinliga (shaders/see_through_prop.gdshader), så att kameran inte dras ned.
	_arm.collision_mask = 1 << (WorldScale.LAYER_GROUND - 1)
	_setup_see_through()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.15
	_arm.shape = sphere
	add_child(_arm)

	_camera = Camera3D.new()
	_camera.far = WorldScale.FOG_END + 100.0  # följer dimman sedan (atmosphere.gd)
	_arm.add_child(_camera)
	_apply_angle()

	if target:
		if target is CollisionObject3D:
			_arm.add_excluded_object(target.get_rid())
		global_position = target.global_position
		_base_yaw = _yaw_of(target)
		rotation.y = _base_yaw
	_camera.make_current()


## Globala shader-värden för genomsikten: var skeppet är och hur bred cylindern är.
func _setup_see_through() -> void:
	for p in [["see_through_target", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO],
			["see_through_radius", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0]]:
		if not RenderingServer.global_shader_parameter_get_list().has(p[0]):
			RenderingServer.global_shader_parameter_add(p[0], p[1], p[2])


## Hur långt ut man har zoomat: 0 = helt in, 1 = helt ut (räknat i förhållanden, så
## att varje hack på hjulet känns lika stort).
func zoom_amount() -> float:
	return clampf(log(_height / CAMERA.zoom_min) / log(CAMERA.zoom_max / CAMERA.zoom_min), 0.0, 1.0)


## Vinkeln som zoomen ger (grader från lodrätt): lågt bakifrån inzoomat, rakt uppifrån utzoomat.
func zoom_tilt() -> float:
	return lerpf(CAMERA.tilt_close, CAMERA.tilt_far, pow(zoom_amount(), CAMERA.tilt_curve))


## Ställer armen så att kameran hamnar `height` meter ovanför skeppet, i zoomens vinkel
## plus spelarens egen tilt, och tittar mot skeppet.
func _apply_angle() -> void:
	_tilt_deg = clampf(zoom_tilt() + _tilt_extra, CAMERA.tilt_min, CAMERA.tilt_max)
	var tilt := deg_to_rad(_tilt_deg)
	_arm.rotation.x = -(PI / 2.0 - tilt)       # armen pekar uppåt och lite bakåt
	_arm.spring_length = _distance()
	_camera.fov = CAMERA.fov


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step: float = CAMERA.zoom_step if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -CAMERA.zoom_step
		# Styrplattor skickar många små hack (factor < 1) – zooma lika mycket som de rör sig
		var amount: float = event.factor if event.factor > 0.0 else 1.0
		_zoom(pow(1.0 + step, minf(amount, 3.0)))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_mouse_dragging = event.pressed
		_drag_axis = ""
		_drag_start = Vector2.ZERO
	elif event is InputEventMouseMotion and _mouse_dragging:
		# Låsning: de första pixlarna avgör om man vrider (sidled) eller tiltar (upp/ned),
		# och sedan gäller bara det hållet tills man släpper knappen
		if _drag_axis == "":
			_drag_start += event.relative
			if _drag_start.length() < CAMERA.drag_lock_px:
				return
			_drag_axis = "yaw" if absf(_drag_start.x) >= absf(_drag_start.y) else "tilt"
		if _drag_axis == "yaw":
			_look_yaw -= event.relative.x * mouse_sensitivity
		else:
			_tilt(event.relative.y * mouse_sensitivity * 10.0)  # dra uppåt = mer rakt uppifrån
		_idle_time = 0.0


func _physics_process(delta: float) -> void:
	if not target:
		return
	# Titta en bit framför skeppet så att det hamnar lägre ned i bilden (mer ju närmare)
	var fwd := -target.global_basis.z
	fwd.y = 0.0
	var goal := target.global_position + fwd.normalized() * _lead()
	# Punkten framför skeppet får aldrig hamna inne i marken (t.ex. när skeppet ligger i
	# vattnet vid stranden eller nedanför en backe) – då startar kamerans arm under marken,
	# tar stopp mot markytan underifrån och hela bilden blir blå.
	var world := get_tree().get_first_node_in_group("world")
	if world:
		goal.y = maxf(goal.y, world.height_at(goal.x, goal.z) + GROUND_CLEARANCE)
	global_position = global_position.lerp(goal, 1.0 - exp(-CAMERA.follow * delta))
	# Vrider sig efter skeppets riktning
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

	# Zoomen glider mjukt mot målet (räknat i förhållanden, så att det känns lika långt ut som in)
	if not is_equal_approx(_height, _zoom_goal):
		_height = exp(lerpf(log(_height), log(_zoom_goal), 1.0 - exp(-CAMERA.zoom_smooth * delta)))
		if absf(_height - _zoom_goal) < 0.01:
			_height = _zoom_goal
		_apply_angle()
	# När man zoomar släpper den egna tilten, så att zoomens vinkel gäller (låst till zoomen)
	if _zooming_time > 0.0:
		_zooming_time -= delta
		_tilt_extra = lerpf(_tilt_extra, 0.0, 1.0 - exp(-CAMERA.tilt_release * delta))
		_apply_angle()

	# Genomsikt: allt mellan kameran och skeppet blir genomskinligt (bredare när man zoomar ut)
	RenderingServer.global_shader_parameter_set("see_through_target", target.global_position + Vector3.UP * 0.2)
	RenderingServer.global_shader_parameter_set("see_through_radius", CAMERA.see_through + _height * 0.06)

	# Tilta med höger spak upp/ned eller U/O (upp = mer rakt uppifrån)
	var tilt := Input.get_axis("camera_tilt_up", "camera_tilt_down")
	if tilt != 0.0:
		_tilt(tilt * CAMERA.tilt_speed * delta)
	# Zooma med styrkorset upp/ned eller I/K (upp = in, ned = ut)
	var zoom := Input.get_axis("camera_zoom_in", "camera_zoom_out")
	if zoom != 0.0:
		_zoom(pow(1.0 + CAMERA.zoom_speed, zoom * delta))


## Var skeppet ska ligga i bilden (0 = nederkanten, 0,5 = mitten) vid nuvarande zoom.
func ship_screen_y() -> float:
	return lerpf(CAMERA.ship_y_close, CAMERA.ship_y_far, zoom_amount())


## Hur långt framför skeppet kameran ska titta (m) för att skeppet ska hamna på
## ship_screen_y() i bilden, med hänsyn till kamerans vinkel och avstånd.
## Kamerans avstånd till skeppet: bestäms av zoomen (höjden i zoomens egen vinkel), så
## att egen tilt vrider kameran runt skeppet utan att den åker längre bort.
func _distance() -> float:
	return _height / cos(deg_to_rad(zoom_tilt()))


func _lead() -> float:
	var k := (0.5 - ship_screen_y()) * 2.0 * tan(deg_to_rad(CAMERA.fov) / 2.0)
	var tilt := deg_to_rad(_tilt_deg)
	var dist := _distance()
	return k * dist / (cos(tilt) + k * sin(tilt))


## Tiltar kameran (grader, positivt = upp mot horisonten), högst tilt_extra_up uppåt
## och tilt_extra mot rakt uppifrån, räknat från zoomens vinkel.
func _tilt(degrees: float) -> void:
	_tilt_extra = clampf(_tilt_extra + degrees, -CAMERA.tilt_extra, CAMERA.tilt_extra_up)
	_apply_angle()


## Zoomar med en faktor (>1 = ut, <1 = in) inom zoom_min–zoom_max. Kameran glider dit
## mjukt (se _physics_process).
func _zoom(factor: float) -> void:
	_zoom_goal = clampf(_zoom_goal * factor, CAMERA.zoom_min, CAMERA.zoom_max)
	_zooming_time = 0.6


## Ställer zoomen direkt utan glidning (för tester och verktyg).
func set_zoom_now(height: float) -> void:
	_zoom_goal = clampf(height, CAMERA.zoom_min, CAMERA.zoom_max)
	_height = _zoom_goal
	_apply_angle()


## Skeppets riktning i sidled (struntar i lutning framåt/bakåt).
func _yaw_of(node: Node3D) -> float:
	var fwd := -node.global_basis.z
	return atan2(-fwd.x, -fwd.z)
