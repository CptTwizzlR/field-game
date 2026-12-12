extends "res://scripts/ship.gd"
## Fiendefarkost: samma amfibieskepp som spelarens, men styrd av en enkel "hjärna".
##
## Lägen:
## - PATRULL: åker mellan slumpade punkter runt sin hemplats.
## - JAKT: spelaren är nära – fienden jagar och skadar spelaren när den kommer ikapp.
## - Ger upp när spelaren kommer långt bort eller in i hamnens säkra zon.
## Fienden kör aldrig in i hamnen. När livet tar slut sjunker den och släpper drops.
##
## Svårigheten (0–1, se set_difficulty) bestäms av hur långt från hamnen fienden
## dyker upp: nära hamnen är de lättare, längre ut svårare.
## Fiender långt från spelaren "sover" (fysiken pausad) för att spara prestanda.

signal sunk(enemy: RigidBody3D)

## Liv, skada och avstånd sätts av set_difficulty från balansfilen (Balance.ENEMY_*).
@export var max_hp := Balance.ENEMY_HP.x
@export var detect_range := Balance.ENEMY_DETECT_RANGE.x  ## Börjar jaga inom det här avståndet
@export var give_up_range := Balance.ENEMY_DETECT_RANGE.x + Balance.ENEMY_GIVE_UP_EXTRA
@export var patrol_radius := 30.0
@export var contact_range := 8.0     ## Så nära (modellmått) måste fienden vara för att skada spelaren – skrovet är 6,4 långt, så för mot akter räcker
@export var contact_dps := Balance.ENEMY_CONTACT_DPS.x  ## Skada per sekund när fienden är ikapp
@export var harbor_avoid_margin := 10.0
@export var sleep_distance := 350.0  ## Längre bort än så från spelaren pausas fienden

var difficulty := 0.0  ## 0 = lätt, 1 = svår
var kind := "raider"   ## Piratsort (Pace 23): id i data/enemies/
var _kind := Balance.pirate_kind("raider")  ## Sortens värden (Balance.PIRATE_KINDS)
var leaving := false   ## Jägare som vänt om (Pace 21 steg 5): seglar bort och försvinner
var patrol_seed := 0    ## Frö för patrullvägarna (sätts från världsfröet, se SeededRandom)
var _patrol_rng := RandomNumberGenerator.new()

enum State { PATROL, CHASE }

var home := Vector3.ZERO            ## Patrullerar runt den här punkten
var harbor_pos := Vector3.ZERO
var harbor_radius := 9.0
var player: Node3D
var hp := 100.0
var state := State.PATROL
var hurt_player_msec := -1000000  ## När fienden senast skadade spelaren (Time.get_ticks_msec)
var _waypoint := Vector3.ZERO
var _stuck_time := 0.0
var _reverse_time := 0.0
var _sinking := false
var _hp_bar: Node3D
var _hp_fill: MeshInstance3D
var _weave_time := 0.0  # sicksackens klocka (Katter, Pace 23)
## Måsar (Pace 23 steg 3): flocken är samma lista för alla i den (ledaren först), och var
## och en håller sin plats bredvid ledaren.
var flock: Array = []
var flock_offset := Vector3.ZERO
## Grodor (Pace 23 steg 4): hopp mellan land och vatten
signal hopped
var _hop_clock := 0.0
var _since_hop := 99.0
var _was_in_water := false


func _init() -> void:
	is_player = false
	# Färgerna kommer från fiendetypen i data/enemies/ (mörkt, slitet segel)
	var type := GameData.enemy_type("raider")
	sail_color = type.sail_color
	hull_color = type.hull_color
	# Lite långsammare än spelaren, så att man kan komma undan (se Balance)
	land_max_speed = Balance.ENEMY_LAND_MAX_SPEED
	water_max_speed = Balance.ENEMY_WATER_MAX_SPEED
	land_engine_force = Balance.ENEMY_LAND_ENGINE_FORCE
	water_engine_force = Balance.ENEMY_WATER_ENGINE_FORCE


## Byter fiendetyp (data/enemies/): färger och besättning. Anropas innan den läggs i världen.
func set_type(id: String) -> void:
	var type := GameData.enemy_type(id)
	sail_color = type.sail_color
	hull_color = type.hull_color
	butter_crew = type.crew == "butter"
	crew_kind = type.crew
	crew_colors = type.crew_colors
	if type.pirate:
		kind = id
		_kind = Balance.pirate_kind(id)
		size_mult = _kind.size
		set_meta("pirate_kind", id)
	if type.faction != "":
		set_meta("faction", type.faction)
		set_meta("faction_color", type.sail_color)  # minikartan visar dem i faktionens färg


## Ställer in hur svår fienden är (0 = lätt, 1 = svår). Anropas innan den läggs i världen.
func set_difficulty(d: float) -> void:
	difficulty = d
	max_hp = Balance.by_difficulty(Balance.ENEMY_HP, d) * _kind.hp
	contact_dps = Balance.by_difficulty(Balance.ENEMY_CONTACT_DPS, d)
	detect_range = Balance.by_difficulty(Balance.ENEMY_DETECT_RANGE, d)
	give_up_range = detect_range + Balance.ENEMY_GIVE_UP_EXTRA
	var speed: float = Balance.by_difficulty(Balance.ENEMY_SPEED_MULT, d) * _kind.speed
	land_max_speed *= speed
	water_max_speed *= speed
	land_engine_force *= speed
	water_engine_force *= speed
	land_turn_rate *= _kind.turn
	water_turn_rate *= _kind.turn


func _ready() -> void:
	crew_palette = patrol_seed  # piratfärger efter fiendens frö (bara utseende)
	super._ready()
	contact_range *= _s
	add_to_group("enemy")
	_patrol_rng.seed = patrol_seed
	hp = max_hp
	_pick_waypoint()
	_build_hp_bar()


## Fiendens delar är starkare eller svagare efter fiendens liv (spelarens skepp = MAX_HP).
func _part_scale() -> float:
	return max_hp / Balance.MAX_HP


func _build_hp_bar() -> void:
	_hp_bar = Node3D.new()
	_hp_bar.position = Vector3(0, 6.0, 0) * _s
	_hp_bar.scale = Vector3.ONE * (_s / 0.5)  # mätaren följer skeppets storlek
	add_child(_hp_bar)
	var back := MeshInstance3D.new()
	back.mesh = _bar_mesh(Vector3(2.4, 0.25, 0.05), Color(0.1, 0.1, 0.1, 0.8))
	_hp_bar.add_child(back)
	_hp_fill = MeshInstance3D.new()
	_hp_fill.mesh = _bar_mesh(Vector3(2.3, 0.17, 0.06), Color(0.9, 0.25, 0.2))
	_hp_bar.add_child(_hp_fill)
	_hp_bar.visible = false  # visas först när fienden tagit skada


func _bar_mesh(size: Vector3, color: Color) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mesh.material = mat
	return mesh


func _process(_delta: float) -> void:
	# Livmätaren vänds alltid mot kameran
	var cam := get_viewport().get_camera_3d()
	if cam and _hp_bar.visible:
		_hp_bar.global_basis = cam.global_basis
		var f := clampf(hp / max_hp, 0.0, 1.0)
		_hp_fill.scale.x = maxf(f, 0.001)
		_hp_fill.position.x = -1.15 * (1.0 - f)


## Anropas av kanonkulor. `at` = träffpunkten (världskoordinater), som avgör vilken del
## som tar skada (Pace 17). Utan träffpunkt tar skrovet skadan.
func take_damage(amount: float, _from: Node3D = null, at: Variant = null) -> void:
	if _sinking:
		return
	if _from and _from.is_in_group("player"):
		Game.enemy_hit.emit(self)
	var part: String = part_at(at) if at is Vector3 else "hull_back"
	var lost := []
	hp -= parts.damage(part, amount, lost)
	parts.set_hull(hp, part if part in ShipParts.HULL else "")
	apply_lost_parts(lost)
	update_damage_look()
	if crew:
		crew.bump(0.6)  # besättningen plattas till av träffen
	_hp_bar.visible = true
	state = State.CHASE  # blir arg när den blir beskjuten
	_alert_flock()
	if hp <= 0.0:
		_sink()


func _sink() -> void:
	_sinking = true
	flock.erase(self)  # flocken fortsätter utan den här
	_hp_bar.visible = false
	sunk.emit(self)
	# Sjunk: stäng av fysiken och glid ner under ytan med slagsida
	freeze = true
	collision_layer = 0
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "position:y", position.y - 5.0, 3.0)
	tween.tween_property(self, "rotation:z", rotation.z + 0.9, 3.0)
	tween.chain().tween_callback(queue_free)


func _physics_process(delta: float) -> void:
	if _sinking:
		return
	if leaving and player and global_position.distance_to(player.global_position) > Balance.WANTED_LEAVE_DIST:
		queue_free()  # utom synhåll – jakten är över
		return
	# Sov när spelaren är långt borta (sparar prestanda), vakna när den kommer närmare
	if player:
		var far := global_position.distance_to(player.global_position) > sleep_distance
		if far != freeze:
			freeze = far
		if far:
			return
	_update_state()
	_update_hop(delta)
	super._physics_process(delta)
	# Skada spelaren när fienden är ikapp (bordning/ramning)
	if state == State.CHASE and player and global_position.distance_to(player.global_position) < contact_range:
		# Skadan tar på spelarens del som vetter mot fienden (Pace 17 steg 7)
		var toward: Vector3 = (global_position - player.global_position)
		toward.y = 0.0
		var at: Vector3 = player.global_position + toward.normalized() * 0.3 * _s / 0.2 + Vector3.UP * 0.1 * _s / 0.2
		if Game.can_take_damage():
			hurt_player_msec = Time.get_ticks_msec()  # kaptenen minns vem som skadade en (Pace 28)
		if player.has_method("take_hit"):
			# Rammar spelaren tar rammen en del av smällen (Pace 10 steg 5)
			var share: float = Game.slot_value("ram", "ram_self") if player.ramming(self) else 1.0
			player.take_hit(contact_dps * delta * share, at)
		else:
			Game.damage(contact_dps * delta)
		if not Game.is_player_safe() and Game.invulnerable_time == 0.0:
			Game.rumble(0.2, 0.5, 0.1)


func _update_state() -> void:
	if not player:
		return
	var dist := global_position.distance_to(player.global_position)
	match state:
		State.PATROL:
			if dist < detect_range and not Game.is_player_safe() and not leaving:
				state = State.CHASE
				_alert_flock()
		State.CHASE:
			# Eftersökt (Pace 21 steg 3): med skatter i lasten jagar alla pirater längre
			var give_up := give_up_range + Game.wanted * Balance.WANTED_GIVE_UP_BONUS
			if dist > give_up or Game.is_player_safe() or Game.invulnerable_time > 0.0:
				state = State.PATROL
				_pick_waypoint()


## Fiendens "knappar": (gas/broms, sväng), samma som spelarens.
func _read_controls() -> Vector2:
	var target := _waypoint
	var leader := _flock_leader()
	if state == State.CHASE and player:
		target = player.global_position
		target += _weave_offset(target)
		if leader:
			# Flocken ringar in spelaren från flera håll – och kommer rakt på när den är nära
			var near := clampf((_flat_dist(global_position, target) - contact_range) / 15.0, 0.0, 1.0)
			target += flock_offset * 0.4 * near
	elif leader:
		target = leader.global_position + leader.global_basis * flock_offset  # flyg bredvid ledaren
	elif _flat_dist(global_position, _waypoint) < 6.0:
		_pick_waypoint()
		target = _waypoint

	# Håll dig borta från hamnen: sikta bort från den om fienden kommer för nära
	var from_harbor := global_position - harbor_pos
	from_harbor.y = 0.0
	if from_harbor.length() < harbor_radius + harbor_avoid_margin:
		target = global_position + from_harbor.normalized() * 20.0

	# Fastnat? Backa och sväng en stund
	var speed := linear_velocity.length()
	if speed < 1.0:
		_stuck_time += get_physics_process_delta_time()
	else:
		_stuck_time = 0.0
	if _stuck_time > 1.5:
		_stuck_time = 0.0
		_reverse_time = 1.6
	if _reverse_time > 0.0:
		_reverse_time -= get_physics_process_delta_time()
		return Vector2(-1.0, 1.0)

	var to := target - global_position
	to.y = 0.0
	var fwd := -global_basis.z
	fwd.y = 0.0
	var angle := fwd.signed_angle_to(to, Vector3.UP)
	var steer := clampf(angle * 2.0, -1.0, 1.0)
	var throttle := 1.0 if state == State.CHASE else 0.7
	if absf(angle) > 2.0 and to.length() < 12.0:
		throttle = -0.6  # målet är bakom – backa runt
		steer = -steer
	return Vector2(throttle, steer)


## Katter (Pace 23 steg 2) sicksackar fram mot spelaren – smidiga och svåra att träffa.
## Nära spelaren rakt på, så att de ändå kommer ikapp.
func _weave_offset(target: Vector3) -> Vector3:
	var amount: float = _kind.get("weave", 0.0)
	if amount <= 0.0:
		return Vector3.ZERO
	_weave_time += get_physics_process_delta_time()
	var to := target - global_position
	to.y = 0.0
	var near := clampf((to.length() - contact_range) / 15.0, 0.0, 1.0)
	var side := to.normalized().cross(Vector3.UP)
	return side * sin(_weave_time * Balance.PIRATE_WEAVE_SPEED) * amount * near


## Grodor hoppar: i jakten med jämna mellanrum, och direkt när de går från vatten till land
## (eller tvärtom) eller har fastnat – så kommer de över stränder och kanter.
func _update_hop(delta: float) -> void:
	var every: float = _kind.get("hop", 0.0)
	if every <= 0.0:
		return
	_since_hop += delta
	var in_water := water_factor > 0.5
	var shore := in_water != _was_in_water
	_was_in_water = in_water
	var touching := ground_factor > 0.3 or water_factor > 0.3
	if not touching or _since_hop < Balance.PIRATE_HOP_MIN_GAP:
		return
	if state == State.CHASE:
		_hop_clock += delta
	if shore or _stuck_time > 0.8 or _hop_clock >= every:
		hop()


## Ett grodhopp: upp och framåt.
func hop() -> void:
	_hop_clock = 0.0
	_since_hop = 0.0
	_stuck_time = 0.0
	var fwd := -global_basis.z
	fwd.y = 0.0
	apply_central_impulse((Vector3.UP * Balance.PIRATE_HOP_UP + fwd.normalized() * Balance.PIRATE_HOP_FORWARD) * mass)
	if crew:
		crew.bump(0.4)
	hopped.emit()


## Flockens ledare (den första som flyter) – null för ledaren själv och för skepp utan flock.
func _flock_leader() -> Node3D:
	for m in flock:
		if is_instance_valid(m) and not m.is_queued_for_deletion():
			return null if m == self else m
	return null


## Hela flocken blir arg samtidigt (Måsar kommer alla på en gång).
func _alert_flock() -> void:
	for m in flock:
		if is_instance_valid(m) and m != self and m.state != State.CHASE and not m.leaving:
			m.state = State.CHASE


## Släpp jakten och vänd om (Pace 21 steg 5). Jägare seglar bort från spelaren och
## försvinner när de är långt borta; vanliga pirater går tillbaka till sin patrull.
func call_off(away_from: Vector3) -> void:
	state = State.PATROL
	if is_in_group("hunter"):
		leaving = true
		var away := global_position - away_from
		away.y = 0.0
		home = global_position + away.normalized() * Balance.WANTED_LEAVE_DIST
		_waypoint = home
	else:
		_pick_waypoint()


func _pick_waypoint() -> void:
	if leaving:
		_waypoint = home
		return
	for attempt in 20:
		var angle := _patrol_rng.randf() * TAU
		var p := home + Vector3(cos(angle), 0, sin(angle)) * _patrol_rng.randf_range(8.0, patrol_radius)
		if _flat_dist(p, harbor_pos) > harbor_radius + harbor_avoid_margin + 8.0:
			_waypoint = p
			return
	_waypoint = home


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
