extends RigidBody3D
## Amfibieskepp: ett piratskepp med hjul som kör på land och flyter/seglar på vatten.
##
## Så funkar fysiken:
## - Fyra "hjul" är strålar rakt nedåt med fjädring (ett så kallat raycast-fordon).
##   När hjulen når marken kör skeppet med land-inställningarna.
## - Fem flytpunkter under skrovet ger lyftkraft när de hamnar under vattenytan.
##   När skeppet flyter används vatten-inställningarna.
## - Mellan land och vatten blandas de två mjukt beroende på hur många hjul som
##   har markkontakt och hur många flytpunkter som är under vatten.
## Alla värden nedan går att justera för att ändra körkänslan.
##
## △ på handkontrollen (eller R) återställer skeppet om det har fastnat eller vält.
## Hårda smällar känns som vibration i handkontrollen.
##
## Samma skript används av fienderna (enemy_ship.gd), som bara byter ut
## _read_controls() mot en egen "hjärna" i stället för spelarens knappar.

@export_group("Land")
## Fart, sväng och broms kommer från balansfilen (scripts/balance.gd).
@export var land_engine_force := Balance.PLAYER_LAND_ENGINE_FORCE  ## Dragkraft på land (N)
@export var land_max_speed := Balance.PLAYER_LAND_MAX_SPEED        ## Toppfart framåt på land (m/s)
@export var land_grip := 3.0               ## Hur snabbt sidledsglid försvinner (lägre = mer drift)
var _ground_normal := Vector3.UP  ## Markens normal under hjulen (medel)
const CLIMB_ASSIST := 1.1  ## Andel av tyngdkraften uppför som motorn tar ut (se _physics_process)
@export var land_turn_rate := Balance.PLAYER_LAND_TURN_RATE  ## Svänghastighet vid full fart (rad/s)
@export var land_turn_strength := 12000.0  ## Hur snabbt skeppet når önskad svänghastighet
@export var brake_force := Balance.PLAYER_BRAKE_FORCE  ## Bromskraft på land (N)
@export var rolling_drag := 0.12           ## Rullmotstånd

@export_group("Vatten")
@export var water_engine_force := Balance.PLAYER_WATER_ENGINE_FORCE
@export var water_max_speed := Balance.PLAYER_WATER_MAX_SPEED
@export var water_grip := 0.7              ## Låg = skeppet glider mycket i svängar
@export var water_turn_rate := Balance.PLAYER_WATER_TURN_RATE
@export var water_turn_strength := 6000.0
@export var water_drag := 0.05

@export_group("Fjädring")
@export var suspension_rest := 0.55
@export var wheel_radius := 0.45
@export var spring_strength := 7000.0
@export var spring_damping := 1400.0

@export_group("Flytkraft")
@export var water_level := 0.0
@export var buoyancy := 4200.0
@export var buoyancy_damping := 600.0

## Hjulens fästpunkter på skrovet (lokala koordinater). Framåt är -Z.
const WHEEL_MOUNTS := [
	Vector3(-1.1, -0.1, -1.8), Vector3(1.1, -0.1, -1.8),
	Vector3(-1.1, -0.1, 1.8), Vector3(1.1, -0.1, 1.8),
]
## Flytpunkter under skrovet.
const FLOAT_POINTS := [
	Vector3(-1.0, -0.3, -2.0), Vector3(1.0, -0.3, -2.0),
	Vector3(-1.0, -0.3, 2.0), Vector3(1.0, -0.3, 2.0),
	Vector3(0.0, -0.3, 0.0),
]

const BOTTOM_FEEL := 0.15  ## Hur långt under hjulet botten känns i grunt vatten (m)

## Skalade kopior av punkterna ovan (se WorldScale.SHIP_SCALE).
var _wheel_mounts: Array[Vector3] = []
var _float_points: Array[Vector3] = []
var _s := 1.0              # skeppets skala
var _righting_torque := 4000.0

var surface := "grass"   ## Underlaget skeppet kör på (se World.SURFACES)
var _surface: Dictionary = {}
var water_type := "light"  ## Vattnet skeppet flyter i (se World.WATER_TYPES)
var on_lava := false       ## true när hjulen står i en vulkans lavakrater
@export var lava_dps := Balance.LAVA_DPS  ## Skada per sekund i lava
var _lava_warn_timer := 0.0
var _water: Dictionary = {}
var _surface_timer := 0.0
var _tire_fit: Dictionary = {}  ## Hur bra däcken passar underlaget (Game.part_fit), bara spelaren
var _water_fit: Dictionary = {} ## Hur bra segel och skrov passar vattnet (Game.parts_fit), bara spelaren
var _world: Node

var ground_factor := 0.0  ## 0–1: andel hjul med markkontakt
var water_factor := 0.0   ## 0–1: hur mycket skeppet flyter

@export_group("Vibration")
@export var impact_threshold := 0.8   ## Hastighetsändring (m/s) under ett fysiksteg som räknas som smäll
@export var impact_cooldown := 0.35   ## Minsta tid mellan två vibrationer

@export_group("Utseende")
@export var sail_color := Color(0.92, 0.9, 0.85)
@export var hull_color := Color(0.45, 0.3, 0.18)

## true för spelarens skepp: läser knappar, vibrerar och får uppgraderingar.
var is_player := true

const CannonballScript := preload("res://scripts/cannonball.gd")
const DumplingCrewScript := preload("res://scripts/dumpling_crew.gd")
var parts: ShipParts  ## Skeppets delar med eget liv (Pace 17)
const BroadsideAimScript := preload("res://scripts/broadside_aim.gd")
var _aim: Node3D  ## Siktet för bredsidan (bara spelaren, Pace 16)
var _trigger_held := {-1: false, 1: false}  # var L2/R2 (Q/E) nedtryckt förra fysiksteget?
var _aiming := {-1: false, 1: false}        # siktar man just nu (skjuter när man släpper)?
var _key_charge := {-1: 0.0, 1: 0.0}        # hur långt Q/E-siktet har vuxit (0–1)
var crew: Node3D  ## Dumplings-besättningen på däck
var crew_palette := 0  ## Vilken piratfärgsättning besättningen får (bara fiender)
var butter_crew := false  ## Smörpaket i stället för Dumplings (Smörets skepp, Pace 25)
@export_group("Bredsida")
@export var broadside_cooldown := Balance.BROADSIDE_COOLDOWN  ## Sekunder mellan två salvor per sida
@export var cannonball_speed := Balance.CANNONBALL_SPEED
@export var cannonball_damage := Balance.CANNONBALL_DAMAGE
var _broadside_timer := {-1: 0.0, 1: 0.0}  # -1 = vänster, 1 = höger

var _base_stats := {}          # värdena innan uppgraderingar
var _teleport_to: Variant = null  # Transform3D när skeppet ska flyttas (t.ex. tillbaka till hamnen)

var _prev_velocity := Vector3.ZERO
var _impact_timer := 0.0
var _reset_requested := false

var _model: Node3D
var _part_nodes := {}   # del -> synliga noder (Pace 17)
var _part_mats := {}    # "del/variant" -> material som mörknar med skadan
var _smoke := {}        # del -> rök när den är skadad
var _hit_zone: Area3D
var _last_hit := ""     # senaste skrovhalvan som träffades (för hur skadan fördelas)
var _zone_shapes := {}  # del -> träffzonens former
## Ungefär var varje del sitter (modellens mått) – för rök och delar som flyger av.
const PART_SPOTS := {
	"hull_front": Vector3(0, 0.7, -2.0), "hull_back": Vector3(0, 1.4, 1.7),
	"mast_lower": Vector3(0, 1.8, -0.4), "mast_upper": Vector3(0, 4.4, -0.4), "sail": Vector3(0, 3.6, -0.3),
	"wheel_left": Vector3(-1.4, -0.5, 0), "wheel_right": Vector3(1.4, -0.5, 0),
	"rudder": Vector3(0, 0.0, 2.6), "cannons_left": Vector3(-1.3, 0.6, 0), "cannons_right": Vector3(1.3, 0.6, 0),
}
var _wheel_pivots: Array[Node3D] = []
var _wheel_spin: Array[Node3D] = []


func _ready() -> void:
	mass = 900.0
	can_sleep = false
	angular_damp = 1.5
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_apply_ship_scale()
	_world = get_tree().get_first_node_in_group("world")
	center_of_mass = Vector3(0, -0.5, 0) * _s  # låg tyngdpunkt så skeppet inte välter
	_build_model()
	parts = ShipParts.new(_part_scale())
	for key in ["land_engine_force", "land_max_speed", "land_turn_rate", "land_grip",
			"water_engine_force", "water_max_speed", "water_turn_rate", "water_grip"]:
		_base_stats[key] = get(key)
	if is_player:
		Game.upgrades_changed.connect(apply_upgrades)
		apply_upgrades()
		# Skrovets liv är spelarens liv (Game.hp): håll delarna i takt med det
		Game.health_changed.connect(func(hp: float, _max: float) -> void:
			parts.set_hull(hp, _last_hit)
			update_damage_look())
	if is_player:
		_aim = BroadsideAimScript.new()
		_aim.ship = self
		add_child(_aim)
	# Dumplings-besättning på däck – piraterna har egna färger (Pace 19 steg 5)
	crew = DumplingCrewScript.new()
	crew.name = "Crew"
	crew.ship = self
	crew.pirate = not is_player
	crew.pirate_palette = crew_palette
	crew.butter = butter_crew
	add_child(crew)


## Hur starka delarna är jämfört med spelarens skepp (fiender ändrar efter sitt liv).
func _part_scale() -> float:
	return 1.0


## Skalar om skeppets mått och fysik efter WorldScale.SHIP_SCALE, så att
## körkänslan blir densamma oavsett storlek: samma massa och fart, men fjädring,
## flytkraft och svängkraft anpassas efter de nya måtten.
func _apply_ship_scale() -> void:
	_s = WorldScale.SHIP_SCALE
	_wheel_mounts.clear()
	_float_points.clear()
	for m: Vector3 in WHEEL_MOUNTS:
		_wheel_mounts.append(m * _s)
	for p: Vector3 in FLOAT_POINTS:
		_float_points.append(p * _s)
	suspension_rest *= _s
	wheel_radius *= _s
	spring_strength /= _s              # samma vikt bärs upp av kortare fjädring
	spring_damping /= sqrt(_s)
	buoyancy /= _s                     # samma lyftkraft vid grundare djupgående
	buoyancy_damping /= sqrt(_s)
	land_turn_strength *= _s * _s      # mindre skepp = mindre tröghetsmoment
	water_turn_strength *= _s * _s
	_righting_torque *= _s * _s


## Räknar om skeppets värden utifrån köpta uppgraderingar (se Game.upgrades) och
## delarnas nivåer (Pace 10 steg 2, Game.slot_value): drivlina = fart och acceleration
## på land, segel = fart på vatten, skrov = acceleration på vatten, roder = svängar,
## däck = grepp på land.
func apply_upgrades() -> void:
	var speed_mult := 1.0 + Game.upgrade_bonus("top_speed")
	var accel_mult := 1.0 + Game.upgrade_bonus("acceleration")
	var turn_mult := 1.0 + Game.upgrade_bonus("turning")
	var slot_turn := Game.slot_value("rudder", "turn")
	land_max_speed = _base_stats.land_max_speed * speed_mult * Game.slot_value("drivetrain", "land_speed")
	water_max_speed = _base_stats.water_max_speed * speed_mult * Game.slot_value("sail", "water_speed")
	land_engine_force = _base_stats.land_engine_force * accel_mult * Game.slot_value("drivetrain", "land_accel")
	water_engine_force = _base_stats.water_engine_force * accel_mult * Game.slot_value("hull", "water_accel")
	land_turn_rate = _base_stats.land_turn_rate * turn_mult * slot_turn
	water_turn_rate = _base_stats.water_turn_rate * turn_mult * slot_turn
	land_grip = _base_stats.land_grip * (1.0 + (turn_mult - 1.0) * 0.6) * Game.slot_value("tires", "grip")
	water_grip = _base_stats.water_grip * (1.0 + (turn_mult - 1.0) * 0.6)


# --- Modell (platshållare tills Blender-modellen finns) ---------------------

func _build_model() -> void:
	for id in Balance.SHIP_PARTS:
		_part_nodes[id] = []

	# Kollision för skrovet
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 1.0, 6.4) * _s
	shape.shape = box
	shape.position = Vector3(0, 0.2, -0.5) * _s
	add_child(shape)

	# Alla synliga delar läggs i en nod som skalas med skeppet
	_model = Node3D.new()
	_model.scale = Vector3.ONE * _s
	add_child(_model)

	# Skrov i två halvor (fram och bak), så att de kan ta skada var för sig (Pace 17)
	_add_part_mesh("hull_front", _box_mesh(Vector3(2.4, 1.0, 2.5), _part_mat("hull_front", hull_color)), Vector3(0, 0.2, -1.25))
	_add_part_mesh("hull_back", _box_mesh(Vector3(2.4, 1.0, 2.5), _part_mat("hull_back", hull_color)), Vector3(0, 0.2, 1.25))
	# Fören: ett prisma som pekar framåt (-Z)
	var bow := PrismMesh.new()
	bow.size = Vector3(2.4, 1.4, 1.0)
	bow.material = _part_mat("hull_front", hull_color)
	var bow_node := _add_part_mesh("hull_front", bow, Vector3(0, 0.2, -3.2))
	bow_node.rotation_degrees = Vector3(-90, 0, 0)
	# Reling och hytt i aktern
	_add_part_mesh("hull_front", _box_mesh(Vector3(2.5, 0.2, 2.5), _part_mat("hull_front", Color(0.3, 0.2, 0.12), "trim")), Vector3(0, 0.8, -1.25))
	_add_part_mesh("hull_back", _box_mesh(Vector3(2.5, 0.2, 2.5), _part_mat("hull_back", Color(0.3, 0.2, 0.12), "trim")), Vector3(0, 0.8, 1.25))
	_add_part_mesh("hull_back", _box_mesh(Vector3(1.8, 0.9, 1.4), _part_mat("hull_back", Color(0.3, 0.2, 0.12), "trim")), Vector3(0, 1.15, 1.7))
	# Kanoner: tre på varje sida, där bredsidan skjuter ifrån (Pace 17)
	for side in [-1, 1]:
		var part := "cannons_left" if side < 0 else "cannons_right"
		for i in 3:
			var barrel := CylinderMesh.new()
			barrel.top_radius = 0.09
			barrel.bottom_radius = 0.13
			barrel.height = 0.6
			barrel.radial_segments = 8
			barrel.material = _part_mat(part, Color(0.12, 0.12, 0.13))
			var node := _add_part_mesh(part, barrel, Vector3(side * 1.25, 0.72, -1.4 + i * 1.4))
			node.rotation_degrees = Vector3(0, 0, -90 * side)  # pipan pekar ut åt sidan
	# Roder i aktern (Pace 17)
	_add_part_mesh("rudder", _box_mesh(Vector3(0.12, 0.9, 0.7), _part_mat("rudder", Color(0.3, 0.2, 0.12))), Vector3(0, 0.05, 2.85))
	# Mast i två delar (nedre och övre) och segel
	for m in [["mast_lower", 0.12, 0.105, 1.85], ["mast_upper", 0.105, 0.09, 4.35]]:
		var mast := CylinderMesh.new()
		mast.bottom_radius = m[1]
		mast.top_radius = m[2]
		mast.height = 2.5
		mast.material = _part_mat(m[0], Color(0.3, 0.2, 0.12))
		_add_part_mesh(m[0], mast, Vector3(0, m[3], -0.4))
	_add_part_mesh("sail", _box_mesh(Vector3(2.8, 2.6, 0.05), _part_mat("sail", sail_color)), Vector3(0, 3.6, -0.3))
	_build_hit_zones()

	# Hjul: pivot (fjädring + rullning) med ett liggande cylindernät i
	for mount: Vector3 in _wheel_mounts:
		var pivot := Node3D.new()
		pivot.position = Vector3(mount.x * 1.25, mount.y - suspension_rest, mount.z)
		pivot.scale = Vector3.ONE * _s
		add_child(pivot)
		var spin := Node3D.new()
		pivot.add_child(spin)
		var wheel := CylinderMesh.new()
		wheel.top_radius = wheel_radius / _s  # pivoten är redan skalad
		wheel.bottom_radius = wheel_radius / _s
		wheel.height = 0.3
		var side := "wheel_left" if mount.x < 0.0 else "wheel_right"
		wheel.material = _part_mat(side, Color(0.12, 0.12, 0.12), "rubber")
		var wheel_node := MeshInstance3D.new()
		wheel_node.mesh = wheel
		wheel_node.rotation_degrees = Vector3(0, 0, 90)
		spin.add_child(wheel_node)
		_part_nodes[side].append(wheel_node)
		# Ett eker-block så att man ser att hjulet snurrar
		var spoke := MeshInstance3D.new()
		spoke.mesh = _box_mesh(Vector3(0.32, 0.7, 0.12), _part_mat(side, hull_color, "spoke"))
		spin.add_child(spoke)
		_part_nodes[side].append(spoke)
		_wheel_pivots.append(pivot)
		_wheel_spin.append(spin)


## Ett material som hör till en del: mörknar när delen tar skada. `variant` skiljer
## olika färger inom samma del (t.ex. trä och gummi på hjulen).
func _part_mat(part: String, color: Color, variant: String = "") -> StandardMaterial3D:
	var key := part + "/" + variant
	if not _part_mats.has(key):
		var mat := _material(color)
		mat.set_meta("base_color", color)
		_part_mats[key] = mat
	return _part_mats[key]


func _add_part_mesh(part: String, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var node := _add_mesh(mesh, pos)
	_part_nodes[part].append(node)
	return node


## Osynliga träffzoner för masten, seglet och hjulen (lager LAYER_HITZONE): kanonkulor kan
## träffa dem fast de inte krockar med något annat. Skrovet träffas via skeppets vanliga
## kollisionslåda.
func _build_hit_zones() -> void:
	_hit_zone = Area3D.new()
	_hit_zone.name = "HitZones"
	_hit_zone.collision_layer = 1 << (WorldScale.LAYER_HITZONE - 1)
	_hit_zone.collision_mask = 0
	_hit_zone.monitoring = false
	add_child(_hit_zone)
	var mast := CylinderShape3D.new()
	mast.radius = 0.35 * _s
	mast.height = 5.0 * _s
	_add_zone_shape(mast, Vector3(0, 3.1, -0.4) * _s, "mast_lower")
	var sail := BoxShape3D.new()
	sail.size = Vector3(2.8, 2.6, 0.4) * _s
	_add_zone_shape(sail, Vector3(0, 3.6, -0.3) * _s, "sail")
	for mount: Vector3 in _wheel_mounts:
		var wheel := SphereShape3D.new()
		wheel.radius = 0.55 * _s
		_add_zone_shape(wheel, Vector3(mount.x * 1.25, mount.y - suspension_rest, mount.z),
				"wheel_left" if mount.x < 0.0 else "wheel_right")


func _add_zone_shape(shape: Shape3D, pos: Vector3, part: String) -> void:
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = pos
	_hit_zone.add_child(col)
	if not _zone_shapes.has(part):
		_zone_shapes[part] = []
	_zone_shapes[part].append(col)


## Vilken del en träff i punkten `at` (världskoordinater) gäller.
func part_at(at: Vector3) -> String:
	var p := global_transform.affine_inverse() * at / _s  # i modellens mått
	var side := "left" if p.x < 0.0 else "right"
	if p.y > 2.2:  # uppe i riggen
		if absf(p.x) < 0.3:
			return "mast_upper" if p.y > 3.4 else "mast_lower"
		return "sail" if p.y < 5.0 else "mast_upper"
	if p.y > 0.9 and absf(p.x) < 0.4 and absf(p.z + 0.4) < 0.5:
		return "mast_lower"
	if p.y < 0.0 and absf(p.x) > 0.8 and absf(absf(p.z) - 1.8) < 0.8:
		return "wheel_" + side
	if p.z > 2.2 and p.y < 0.5:
		return "rudder"
	if absf(p.x) > 0.9 and p.y > 0.35 and absf(p.z) < 1.9:
		return "cannons_" + side
	return "hull_front" if p.z < 0.0 else "hull_back"


## Delar som just gick sönder: göm dem (och visa vad som händer, t.ex. mindre segel).
func apply_lost_parts(lost: Array) -> void:
	for id in lost:
		for node in _part_nodes.get(id, []):
			node.visible = false
		for col in _zone_shapes.get(id, []):  # det som är borta kan inte träffas
			col.set_deferred("disabled", true)
		if _smoke.has(id):
			_smoke[id].queue_free()
			_smoke.erase(id)
		_throw_debris(id)
	# Övre masten knäckt men seglet kvar: seglet blir mindre (bara nedre halvan)
	if parts.is_gone("mast_upper") and not parts.is_gone("sail"):
		for node in _part_nodes.sail:
			node.scale.y = 0.55
			node.position.y = 2.3 + 2.6 * 0.55 / 2.0


## Ungefärlig storlek (modellens mått) på delarna när de flyger av.
const DEBRIS_SIZE := {
	"mast_lower": Vector3(0.22, 2.5, 0.22), "mast_upper": Vector3(0.2, 2.5, 0.2),
	"sail": Vector3(2.4, 1.6, 0.06), "wheel_left": Vector3(0.3, 0.9, 0.9), "wheel_right": Vector3(0.3, 0.9, 0.9),
	"rudder": Vector3(0.12, 0.9, 0.7), "cannons_left": Vector3(0.6, 0.25, 0.25), "cannons_right": Vector3(0.6, 0.25, 0.25),
}


## En avskjuten del flyger av med lite fysik och blir sedan en planka eller vrakdel som går
## att plocka upp (Balance.PART_DROPS). Riktningen är seedad – den avgör var dropsen hamnar.
func _throw_debris(id: String) -> void:
	if not DEBRIS_SIZE.has(id) or get_parent() == null:
		return
	var rng := SeededRandom.stream("debris")
	var piece := RigidBody3D.new()
	piece.collision_layer = 0  # stör inga skepp
	piece.collision_mask = WorldScale.LAYER_SOLID | (1 << (WorldScale.LAYER_GROUND - 1))
	piece.mass = 5.0
	var size: Vector3 = DEBRIS_SIZE[id] * _s
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat: StandardMaterial3D = _part_mats.get(id + "/", _part_mats.get(id + "/rubber"))
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	piece.add_child(node)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	piece.add_child(col)
	get_parent().add_child(piece)
	piece.global_transform = global_transform.translated_local(PART_SPOTS.get(id, Vector3.ZERO) * _s)
	# Ut från skeppet, uppåt och lite snurr
	var out := global_basis * Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0)).normalized()
	piece.linear_velocity = linear_velocity + out * rng.randf_range(1.5, 3.0) + Vector3.UP * rng.randf_range(2.5, 4.0)
	piece.angular_velocity = Vector3(rng.randf_range(-6, 6), rng.randf_range(-6, 6), rng.randf_range(-6, 6))
	# Blir en drop efter en stund
	var kind: String = Balance.PART_DROPS.get(id, "plank")
	var main := get_parent()
	get_tree().create_timer(Balance.DEBRIS_SECONDS, false).timeout.connect(func() -> void:
		if is_instance_valid(piece):
			if main.has_method("_spawn_drop"):
				main._spawn_drop(kind, piece.global_position)
			piece.queue_free())


## Spelarens skepp tar en träff (Pace 17 steg 7): delen vid `at` (världskoordinater) tar
## skadan, och skrovets del går till Game.hp. Utan träffpunkt tar skrovet skadan.
func take_hit(amount: float, at: Variant = null) -> void:
	if not Game.can_take_damage():
		return
	var part: String = part_at(at) if at is Vector3 else "hull_back"
	_last_hit = part if part in ShipParts.HULL else ""
	amount *= Game.slot_value("armor", "damage_taken")  # pansret tar en del av smällen (Pace 10 steg 5)
	var lost := []
	var to_hull := parts.damage(part, amount, lost)
	apply_lost_parts(lost)
	if not lost.is_empty():
		Game.message.emit("Du tappade %s!" % ", ".join(lost.map(func(id): return Balance.SHIP_PARTS[id].name.to_lower())))
		Game.rumble(0.8, 1.0, 0.4)
	Game.damage(to_hull)
	update_damage_look()


## Vilken del som mest behöver lagas: först delar som är borta, sedan den med minst liv
## kvar (andel). "hull" = skrovet (spelarens liv), "" = allt är helt.
func most_needed_repair() -> String:
	var best := ""
	var best_share := 1.0
	for id in parts.hp:
		if id in ShipParts.HULL:
			continue
		var share: float = parts.hp[id] / parts.max_hp[id]
		if share < best_share:
			best = id
			best_share = share
	var hull_share := Game.hp / Game.max_hp()
	if hull_share < best_share and best_share > 0.0:
		return "hull"  # skrovet är värst (men delar som är borta byggs alltid först)
	return best


## Lagar en del (bygger en ny om den var borta) och visar den igen.
func repair_part(id: String, amount: float) -> void:
	parts.repair(id, amount)
	restore_parts_look()


## Allt lagat och tillbaka på plats (t.ex. när skeppet börjar om efter att ha sjunkit).
func restore_all_parts() -> void:
	parts.repair_all()
	restore_parts_look()


## Visar alla delar som finns igen (efter reparation): delar med liv kvar syns och kan träffas.
func restore_parts_look() -> void:
	for id in _part_nodes:
		if parts.is_gone(id):
			continue
		for node in _part_nodes[id]:
			node.visible = true
		for col in _zone_shapes.get(id, []):
			col.set_deferred("disabled", false)
	if not parts.is_gone("mast_upper"):
		for node in _part_nodes.sail:
			node.scale.y = 1.0
			node.position.y = 3.6
	update_damage_look()


## Hur fort skeppet går på vatten med de delar som finns kvar (1 = allt helt).
func part_water_speed() -> float:
	if parts.is_gone("mast_lower"):
		return Balance.NO_MAST_WATER_SPEED
	if parts.is_gone("sail"):
		return Balance.NO_SAIL_WATER_SPEED
	if parts.is_gone("mast_upper"):
		return Balance.MAST_TOP_LOST_WATER_SPEED
	return 1.0


## Fart på land med de hjul som finns kvar (1 = alla hjul hela).
func part_land_speed() -> float:
	var lost := int(parts.is_gone("wheel_left")) + int(parts.is_gone("wheel_right"))
	return pow(Balance.WHEEL_LOST_LAND_SPEED, lost)


## Hur mycket skeppet drar åt sidan på land (rad/s, positivt = åt vänster) när hjulen på
## ena sidan är borta.
func part_wheel_pull() -> float:
	return Balance.WHEEL_LOST_PULL * (int(parts.is_gone("wheel_left")) - int(parts.is_gone("wheel_right")))


## Hur bra skeppet svänger med det roder som finns kvar (1 = helt roder).
func part_turn() -> float:
	return Balance.RUDDER_LOST_TURN if parts.is_gone("rudder") else 1.0


## Visar skadan: delens färg mörknar efter hur skadad den är, och skadade delar ryker.
## Delar som är borta göms (det sköts av _on_part_lost).
func update_damage_look() -> void:
	for key in _part_mats:
		var part: String = key.get_slice("/", 0)
		var mat: StandardMaterial3D = _part_mats[key]
		var health: float = parts.hp[part] / parts.max_hp[part]
		mat.albedo_color = (mat.get_meta("base_color") as Color).lerp(Color(0.08, 0.06, 0.05), (1.0 - health) * 0.75)
	for part in Balance.SHIP_PARTS:
		var smoking: bool = parts.state(part) == "damaged"
		if smoking and not _smoke.has(part):
			_smoke[part] = _make_smoke(part)
		elif not smoking and _smoke.has(part):
			_smoke[part].queue_free()
			_smoke.erase(part)


## Rök från en skadad del (små grå moln som stiger).
func _make_smoke(part: String) -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.amount = 6
	smoke.lifetime = 1.6
	smoke.local_coords = false
	smoke.direction = Vector3.UP
	smoke.spread = 15.0
	smoke.initial_velocity_min = 0.3 * _s / 0.2
	smoke.initial_velocity_max = 0.6 * _s / 0.2
	smoke.gravity = Vector3.ZERO
	smoke.scale_amount_min = 0.6
	smoke.scale_amount_max = 1.2
	var mesh := SphereMesh.new()
	mesh.radius = 0.06
	mesh.height = 0.12
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.25, 0.24, 0.23, 0.55)
	mesh.material = mat
	smoke.mesh = mesh
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	smoke.color_ramp = gradient
	smoke.position = PART_SPOTS.get(part, Vector3.ZERO) * _s
	add_child(smoke)
	return smoke


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	return mat


func _box_mesh(size: Vector3, mat: Material) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	return mesh


func _add_mesh(mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	_model.add_child(node)
	return node


# --- Fysik ------------------------------------------------------------------

## Ställer skeppet upprätt en bit ovanför där det står, utan fart.
func reset_upright() -> void:
	_reset_requested = true


## Flyttar skeppet till en ny plats (t.ex. tillbaka till hamnen) och stannar det.
func teleport(where: Transform3D) -> void:
	_teleport_to = where


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _teleport_to != null:
		state.transform = _teleport_to
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_teleport_to = null
		_prev_velocity = Vector3.ZERO
		reset_physics_interpolation.call_deferred()
		return
	if not _reset_requested:
		return
	_reset_requested = false
	var fwd := -state.transform.basis.z
	var yaw := atan2(-fwd.x, -fwd.z)
	var pos := state.transform.origin + Vector3.UP * 2.5
	pos.y = maxf(pos.y, 1.5)
	state.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO
	_prev_velocity = Vector3.ZERO
	reset_physics_interpolation.call_deferred()


## Spelarens styrning: (gas/broms, sväng). Fiender ersätter den här funktionen.
func _read_controls() -> Vector2:
	return Vector2(Input.get_axis("brake", "throttle"), Input.get_axis("steer_right", "steer_left"))


func _physics_process(delta: float) -> void:
	for side in _broadside_timer:
		_broadside_timer[side] = maxf(_broadside_timer[side] - delta, 0.0)
	if is_player:
		if Input.is_action_just_pressed("reset_ship"):
			reset_upright()
		# Siktet syns medan man håller in L2/R2 (Q/E). På handkontrollen är avtryckarna
		# tryckkänsliga: hårdare tryck = längre ut (Pace 16 steg 3)
		# Håll in för att sikta, släpp för att skjuta (Pace 16 steg 4). Medan kanonerna
		# laddar om går siktet inte att få fram.
		for side in [-1, 1]:
			var action := "broadside_left" if side < 0 else "broadside_right"
			var held := Input.is_action_pressed(action)
			# Handkontroll: avtryckarens tryck. Tangentbord: siktet växer ut sakta medan man
			# håller in Q/E (Pace 16 steg 5).
			if held:
				_key_charge[side] = minf(_key_charge[side] + delta / Balance.AIM_KEY_GROW_SECONDS, 1.0)
			else:
				_key_charge[side] = 0.0
			var strength: float = Input.get_action_strength(action) if Game.using_gamepad else _key_charge[side]
			var cannons := "cannons_left" if side < 0 else "cannons_right"
			var can_aim: bool = _broadside_timer[side] <= 0.0 and not parts.is_gone(cannons)
			_aim.show_side(side, held and can_aim, strength, delta, Game.using_gamepad)
			if held and not _trigger_held[side] and parts.is_gone(cannons):
				fire_broadside(side)  # säger att kanonerna är borta
			if held and can_aim:
				_aiming[side] = true
			elif not held and _aiming[side]:
				fire_broadside(side, _aim.lift[side])  # släppt: skjut dit siktet pekade
				_aiming[side] = false
			_trigger_held[side] = held
		if Input.is_action_just_pressed("repair"):
			Game.repair_with_material()
		_check_impact(delta)

	var up := global_basis.y
	var forward := -global_basis.z
	var right := global_basis.x
	var controls := _read_controls()
	var throttle := controls.x
	var steer := controls.y

	_update_surface(delta)
	# Däcken passar olika bra på olika underlag (Pace 10 steg 3)
	var grip_mult: float = _surface.get("grip", 1.0) * _tire_fit.get("grip", 1.0)
	var speed_mult: float = _surface.get("speed", 1.0) * _tire_fit.get("speed", 1.0) * part_land_speed()  # avskjutna hjul
	var turn_mult: float = _surface.get("turn", 1.0)
	var drag_mult: float = _surface.get("drag", 1.0)
	# Segel och skrov passar olika bra i olika vatten (Pace 10 steg 4)
	var w_speed: float = _water.get("speed", 1.0) * _water_fit.get("speed", 1.0) * part_water_speed()  # avskjuten mast/segel
	if is_player and water_type == "heavy":  # skrovet tar sig fram bättre i tjockt vatten (Pace 10)
		w_speed = minf(w_speed * Game.slot_value("hull", "heavy_water"), part_water_speed())
	var w_drag: float = _water.get("drag", 1.0) * _water_fit.get("drag", 1.0)
	var w_turn: float = _water.get("turn", 1.0) * _water_fit.get("turn", 1.0)
	var w_grip: float = _water.get("grip", 1.0) * _water_fit.get("grip", 1.0)

	ground_factor = _apply_suspension(up, delta)
	water_factor = _apply_buoyancy()
	if on_lava and ground_factor > 0.0:
		_burn(delta)
	# På land tar hjulen över; vattenstyrningen används när hjulen inte når botten
	var sea := water_factor * (1.0 - ground_factor)

	var speed := linear_velocity.dot(forward)
	var lateral := linear_velocity.dot(right)

	# Motor, broms och back
	if ground_factor > 0.0:
		apply_central_force(forward * _drive_force(throttle, speed, land_engine_force * speed_mult,
				land_max_speed * speed_mult, brake_force) * ground_factor)
		# Klätterhjälp: motorn tar ut tyngdkraften uppför, så att startfarten räcker
		# för att ta sig upp för branta stränder och flodbankar
		if throttle > 0.0 and speed < land_max_speed * speed_mult:
			# Lutningen framåt: skrovets egen lutning, eller markens under hjulen (när
			# skeppet ännu flyter plant men framhjulen tar i en bank)
			var slope := maxf(forward.y, -_ground_normal.dot(forward))
			var climb := maxf(slope, 0.0) * mass * 9.8 * CLIMB_ASSIST
			apply_central_force(forward * climb * throttle * ground_factor)
	if sea > 0.0:
		apply_central_force(forward * _drive_force(throttle, speed, water_engine_force * w_speed,
				water_max_speed * w_speed, water_engine_force) * sea)

	# Grepp i sidled: lite glid på land, mycket glid på vatten
	var grip := land_grip * grip_mult * ground_factor + water_grip * w_grip * sea
	apply_central_force(-right * lateral * mass * grip)

	# Motstånd
	var drag := rolling_drag * drag_mult * ground_factor
	if ground_factor > 0.5 and throttle == 0.0 and absf(speed) < 1.0:
		drag = 3.0  # "parkeringsbroms" så skeppet inte rullar iväg av sig själv
	apply_central_force(-forward * speed * mass * drag)
	var flat_vel := Vector3(linear_velocity.x, 0, linear_velocity.z)
	apply_central_force(-flat_vel * mass * water_drag * w_drag * sea)

	# Styrning: svänga kräver fart (precis som en bil eller båt)
	# Full svängförmåga redan i låg fart (farten är bara några m/s)
	var land_speed_factor := clampf(speed / 1.5, -1.0, 1.0)
	var water_speed_factor := clampf(speed / 1.2, -1.0, 1.0)
	if absf(water_speed_factor) < 0.3:
		water_speed_factor = 0.3 * (signf(speed) if speed != 0.0 else 1.0)
	var target_yaw := steer * part_turn() * (land_turn_rate * turn_mult * land_speed_factor * ground_factor
			+ water_turn_rate * w_turn * water_speed_factor * sea)
	# Saknas hjulen på ena sidan drar skeppet åt den sidan på land
	target_yaw += part_wheel_pull() * clampf(speed / land_max_speed, -1.0, 1.0) * ground_factor
	var yaw_rate := angular_velocity.dot(up)
	var turn_strength := land_turn_strength * ground_factor + water_turn_strength * sea
	apply_torque(up * (target_yaw - yaw_rate) * turn_strength)

	# Vill alltid stå upprätt (hjälper om den lutar mycket)
	apply_torque(up.cross(Vector3.UP) * _righting_torque)

	# Snurra hjulen efter farten
	for spin in _wheel_spin:
		spin.rotation.x -= speed / wheel_radius * delta


## Skjuter en salva med tre kanonkulor åt en sida (-1 = vänster, 1 = höger).
## Returnerar false om kanonerna på den sidan laddar om.
func fire_broadside(side: int, lift: float = Balance.AIM_LIFT) -> bool:
	if _broadside_timer[side] > 0.0:
		return false
	# Är kanonerna på den sidan avskjutna går det inte att skjuta åt det hållet (Pace 17)
	var cannons := "cannons_left" if side < 0 else "cannons_right"
	if parts and parts.is_gone(cannons):
		if is_player:
			Game.message.emit("Kanonerna på %s sida är borta – laga dem med plankor eller i hamnen" % ("vänster" if side < 0 else "höger"))
		return false
	_broadside_timer[side] = broadside_cooldown
	var spread := SeededRandom.stream("cannon")  # spridningen påverkar träffar → seedad
	for i in 3:
		var local := Vector3(side * 1.35, 0.55, -1.4 + i * 1.4) * _s
		var ball := Node3D.new()
		ball.set_script(CannonballScript)
		ball.shooter = self
		ball.damage = cannonball_damage
		# Samma bana som siktet visar (launch_velocity), plus lite spridning
		ball.velocity = launch_velocity(side, lift) \
				+ Vector3(spread.randf_range(-1, 1), spread.randf_range(-1, 1), spread.randf_range(-1, 1)) * Balance.BROADSIDE_SPREAD
		get_parent().add_child(ball)
		ball.global_position = global_transform * local
	if is_player:
		Game.rumble(0.3, 0.8, 0.2)
	return true


## Hur länge (sekunder) kanonerna på en sida laddar om, 0 = redo.
## Kulans startfart för en bredsida: ut åt sidan med skeppets fart, och lite uppåt.
func launch_velocity(side: int, lift: float = Balance.AIM_LIFT) -> Vector3:
	return linear_velocity + global_basis.x * side * cannonball_speed + Vector3.UP * lift


## Var bredsidan skjuts ifrån (mittersta kanonen på den sidan), i världskoordinater.
func cannon_origin(side: int) -> Vector3:
	return global_transform * (Vector3(side * 1.35, 0.55, 0.0) * _s)


func broadside_reload(side: int) -> float:
	return _broadside_timer[side]


## Känner av smällar (plötslig fartändring, t.ex. in i ett hinder eller en hård
## landning) och vibrerar handkontrollen lika hårt som smällen.
func _check_impact(delta: float) -> void:
	_impact_timer = maxf(_impact_timer - delta, 0.0)
	var change := (linear_velocity - _prev_velocity).length()
	_prev_velocity = linear_velocity
	if change > impact_threshold and _impact_timer == 0.0:
		var strength := clampf(change / 4.0, 0.25, 1.0)  # skalat efter den låga farten
		Game.rumble(strength * 0.6, strength, 0.15 + strength * 0.2)
		if crew:
			crew.bump(strength)
		_impact_timer = impact_cooldown
		if is_player:
			ram(strength)


## Rammen (Pace 10 steg 5): smäller spelaren in i en fiende som ligger framför fören tar
## fienden skada efter rammens nivå och hur hård smällen var. Returnerar fienden, eller null.
func ram(strength: float) -> Node3D:
	var forward := -global_basis.z
	var best: Node3D = null
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy._sinking:
			continue
		var to: Vector3 = enemy.global_position - global_position
		to.y = 0.0
		# Räckvidd: halva skeppslängden för båda skeppen (fiender kan vara större)
		var reach: float = Balance.RAM_REACH_SHIPS * 3.2 * (_s + enemy._s)
		if to.length() < reach and forward.dot(to.normalized()) > Balance.RAM_CONE \
				and (best == null or to.length() < best.global_position.distance_to(global_position)):
			best = enemy
	if best == null:
		return null
	var at := global_position + forward * 3.2 * _s
	best.take_damage(Game.slot_value("ram", "ram_damage", 0.0) * strength, self, at)
	return best


## Kör spelaren mot `enemy` (rammar)? Då tar spelaren mindre skada av krocken.
func ramming(enemy: Node3D) -> bool:
	var to := enemy.global_position - global_position
	to.y = 0.0
	return linear_velocity.dot(to.normalized()) > Balance.RAM_MIN_SPEED


## Lava: skrovet brinner. Spelaren tar skada (med varning och vibration),
## fiender tar skada via take_damage.
func _burn(delta: float) -> void:
	if is_player:
		Game.damage(lava_dps * delta)
		_lava_warn_timer -= delta
		if _lava_warn_timer <= 0.0:
			_lava_warn_timer = 2.5
			Game.message.emit("Lava! Skrovet brinner – kör därifrån!")
			Game.rumble(0.6, 0.9, 0.4)
	elif has_method("take_damage"):
		call("take_damage", lava_dps * delta, null)


## Kollar vilket underlag skeppet står på några gånger i sekunden.
func _update_surface(delta: float) -> void:
	_surface_timer -= delta
	if _surface_timer > 0.0 or _world == null:
		return
	_surface_timer = 0.2
	surface = _world.surface_at(global_position.x, global_position.z)
	_surface = _world.SURFACES.get(surface, {})
	water_type = _world.water_at(global_position.x, global_position.z)
	_water = _world.WATER_TYPES.get(water_type, {})
	on_lava = surface == "volcano" and _world.is_lava(global_position.x, global_position.z)
	if is_player:
		_tire_fit = Game.part_fit("tires", surface)
		_water_fit = Game.parts_fit(["sail", "hull"], water_type)


## Räknar ut motorkraften utifrån gas/broms och nuvarande fart.
func _drive_force(throttle: float, speed: float, engine: float, max_speed: float,
		brake: float) -> float:
	if throttle == 0.0:
		return 0.0
	# Bromsa om man trycker åt motsatt håll mot hur man åker
	if signf(throttle) != signf(speed) and absf(speed) > 0.5:
		return throttle * brake
	# Back går långsammare än framåt
	var limit := max_speed if throttle > 0.0 else max_speed * 0.4
	# Full kraft upp till ca 75 % av toppfarten, sedan avtar den – så att toppfarten
	# faktiskt nås trots motståndet (viktigt i den låga farten)
	var headroom := clampf((1.0 - absf(speed) / limit) * 4.0, 0.0, 1.0)
	return throttle * engine * headroom


## Fjädring för de fyra hjulen. Returnerar andel hjul med markkontakt (0–1).
func _apply_suspension(up: Vector3, _delta: float) -> float:
	var space := get_world_3d().direct_space_state
	var grounded := 0
	var normal_sum := Vector3.ZERO
	for i in _wheel_mounts.size():
		var mount: Vector3 = _wheel_mounts[i]
		var origin := global_transform * mount
		var reach := suspension_rest + wheel_radius
		# Strålen når lite längre än hjulet: i grunt vatten "känner" hjulen botten och
		# ger fäste uppför stranden, även om skeppet ännu flyter (viktigt för små skepp).
		var query := PhysicsRayQueryParameters3D.create(origin, origin - up * (reach + BOTTOM_FEEL),
				WorldScale.LAYER_SOLID)  # hjulen känner inte buskar och vass
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		var length := suspension_rest
		if hit:
			normal_sum += hit.normal
		if hit and origin.distance_to(hit.position) > reach:
			grounded += 1  # fäste men ingen fjäderkraft
		elif hit:
			grounded += 1
			length = origin.distance_to(hit.position) - wheel_radius
			var compression := suspension_rest - length
			var offset := origin - global_position
			var point_vel := linear_velocity + angular_velocity.cross(offset)
			var force := spring_strength * compression - spring_damping * point_vel.dot(up)
			apply_force(up * maxf(force, 0.0), offset)
		# Flytta hjulet visuellt till där det möter marken
		_wheel_pivots[i].position.y = mount.y - length
	_ground_normal = normal_sum.normalized() if grounded > 0 else Vector3.UP
	return grounded / float(_wheel_mounts.size())


## Flytkraft från punkterna under vattenytan. Returnerar hur mycket skeppet flyter (0–1).
func _apply_buoyancy() -> float:
	var submerged := 0.0
	for point: Vector3 in _float_points:
		var p := global_transform * point
		var depth := water_level - p.y
		if depth <= 0.0:
			continue
		submerged += 1.0
		var offset := p - global_position
		var point_vel := linear_velocity + angular_velocity.cross(offset)
		var force := buoyancy * minf(depth, 1.2 * _s) - buoyancy_damping * point_vel.y
		apply_force(Vector3.UP * maxf(force, 0.0), offset)
	return clampf(submerged / 3.0, 0.0, 1.0)
