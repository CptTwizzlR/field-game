extends Node3D
## Main questens fyrar (Pace 25). Världen delas i 4 områden – sektorer runt hamnön,
## medsols från fastlandsriktningen i Balance.AREA_ORDER (Smör först). Varje fyr i
## data/lighthouses/ får en plats: riktning och avstånd från hamnön, flyttad till närmaste
## bra kustplats. Bara fyrarna i Balance.LIGHTHOUSE_OPEN_AREAS byggs ut i världen; de andra
## syns som grå och låsta på kartan.

const LighthouseScript := preload("res://scripts/lighthouse.gd")

var main: Node3D           ## main.gd: världen och hindren
var spots := {}            ## LighthouseData.id -> plats (x, z)
var _center := Vector2.ZERO
var _base := 0.0           ## Fastlandsriktningens vinkel (mitten av Smörets område)
var _guard_clock := {}     ## LighthouseData.id -> sekunder kvar tills en ny vakt kommer
var near: Node3D = null    ## Släckt fyr man står vid (Pace 25 steg 4), eller null
var hold := 0.0            ## 0–1: hur långt man hållit in Interagera vid fyren
var _check := 0.0


## Räknar ut alla 16 platser. Anropas av main innan vegetationen, så att ingenting
## växer där fyrarna står.
func plan() -> void:
	add_to_group("lighthouses")
	_center = main.world.HOME_ISLAND.center
	_base = main.world._toward_mainland().angle()
	for lh: LighthouseData in GameData.lighthouses():
		var p := _find_spot(lh)
		spots[lh.id] = p
		if is_open(lh):
			main._obstacles.append(Vector3(p.x, 4.0, p.y))


## Bygger fyrarna i de öppna områdena. (Vakterna sätts ut av main när skeppet finns.)
func build() -> void:
	for lh: LighthouseData in GameData.lighthouses():
		if not is_open(lh):
			continue
		var p: Vector2 = spots[lh.id]
		var node := LighthouseScript.new()
		node.data = lh
		node.position = Vector3(p.x, main.height_at(p.x, p.y), p.y)
		add_child(node)


## Smörets skepp vaktar varje släckt fyr: de patrullerar runt den, och en sänkt vakt
## ersätts efter en stund (Balance.SMOR_*). `now` = sätt ut alla som saknas direkt.
func spawn_guards(now := false) -> void:
	var rng := SeededRandom.stream("smor_guards")
	var ship := get_tree().get_first_node_in_group("player") as Node3D
	for lh: LighthouseData in GameData.lighthouses():
		if not is_open(lh) or Game.lighthouses_lit.has(lh.id):
			continue
		var have := guards(lh.id).size()
		if have >= Balance.SMOR_GUARDS_PER_LIGHTHOUSE:
			_guard_clock.erase(lh.id)
			continue
		if not now:
			if not _guard_clock.has(lh.id):
				_guard_clock[lh.id] = Balance.SMOR_RESPAWN_SECONDS
				continue
			if _guard_clock[lh.id] > 0.0:
				continue
			_guard_clock.erase(lh.id)
		var home: Vector2 = spots[lh.id]
		for i in (Balance.SMOR_GUARDS_PER_LIGHTHOUSE - have) if now else 1:
			var p := home
			for attempt in 60:
				p = home + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(Balance.SMOR_GUARD_DIST.x, Balance.SMOR_GUARD_DIST.y)
				if main._near_obstacle(p.x, p.y) or not main.world.is_good_spot(p.x, p.y):
					continue
				if ship and p.distance_to(Vector2(ship.global_position.x, ship.global_position.z)) < 50.0 and not now:
					continue  # inte mitt framför spelaren
				break
			var pos := Vector3(p.x, maxf(main.height_at(p.x, p.y), main.WATER_LEVEL) + 1.5, p.y)
			var enemy: RigidBody3D = main._create_enemy(pos, rng.randf() * TAU, Balance.SMOR_DIFFICULTY, "smor")
			enemy.home = Vector3(home.x, pos.y, home.y)
			enemy.patrol_radius = Balance.SMOR_GUARD_RADIUS
			enemy.add_to_group("faction_ship")
			enemy.set_meta("lighthouse", lh.id)


## Vakterna (Smörets skepp) vid en fyr.
func guards(id: String) -> Array:
	return get_tree().get_nodes_in_group("faction_ship").filter(func(e: Node) -> bool:
		return e.get_meta("lighthouse", "") == id and not e.is_queued_for_deletion() and not e._sinking)


## Tända en fyr (steg 4): stå vid en släckt fyr och håll in Interagera. Räcker dimglaset
## fylls ringen och fyren tänds; släpper man börjar det om.
func _physics_process(delta: float) -> void:
	var ship := get_tree().get_first_node_in_group("player") as Node3D
	var found: Node3D = null
	if ship:
		var here := Vector2(ship.global_position.x, ship.global_position.z)
		for t in get_tree().get_nodes_in_group("lighthouse"):
			if not t.is_lit() and here.distance_to(Vector2(t.position.x, t.position.z)) < Balance.LIGHTHOUSE_REACH:
				found = t
	if found != near:
		near = found
		hold = 0.0
	if near == null:
		return
	var enough: bool = Game.materials.dimglass >= Game.lighthouse_cost(near.data.id)
	if enough and Input.is_action_pressed("interact") and not get_tree().paused:
		hold += delta / Balance.LIGHTHOUSE_HOLD_SECONDS
		if hold >= 1.0:
			var lit := near
			if Game.light_lighthouse(lit.data.id, false):
				Game.rumble(0.7, 0.6, 0.5)
				lit.celebrate()
			near = null
			hold = 0.0
	else:
		hold = 0.0


func _process(delta: float) -> void:
	for id in _guard_clock:
		_guard_clock[id] -= delta
	_check -= delta
	if _check <= 0.0:
		_check = 1.0
		spawn_guards()


## true när alla fyrar i ett område är tända (då lättar dimman i hela området).
func area_lit(area: String) -> bool:
	var any := false
	for lh: LighthouseData in GameData.lighthouses():
		if lh.area == area:
			any = true
			if not Game.lighthouses_lit.has(lh.id):
				return false
	return any


func is_open(lh: LighthouseData) -> bool:
	return Balance.LIGHTHOUSE_OPEN_AREAS.has(lh.area)


## Områdets mittvinkel (rad).
func area_angle(area: String) -> float:
	return _base + Balance.AREA_ORDER.find(area) * TAU / Balance.AREA_ORDER.size()


## Vilket område en plats (x, z) ligger i.
func area_at(p: Vector2) -> String:
	var n := Balance.AREA_ORDER.size()
	var rel := fposmod((p - _center).angle() - _base + PI / n, TAU)
	return Balance.AREA_ORDER[int(rel / (TAU / n)) % n]


## Närmaste bra kustplats (låg, flack mark nära vattnet) runt fyrens tänkta plats.
## Hittas ingen tas närmaste land, och annars den tänkta platsen.
func _find_spot(lh: LighthouseData) -> Vector2:
	var world = main.world
	var limit: float = WorldScale.world_limit() - main.SPAWN_EDGE_MARGIN
	var want := _center + Vector2.from_angle(area_angle(lh.area) + lh.angle) * lh.distance
	want = want.clamp(Vector2.ONE * -limit, Vector2.ONE * limit)
	var best := Vector2.INF
	var best_land := Vector2.INF
	for ring in range(0, 25):
		var r := ring * 6.0
		var steps := maxi(1, ring * 6)
		for k in steps:
			var p := want + Vector2.from_angle(TAU * k / steps) * r
			if absf(p.x) > limit or absf(p.y) > limit:
				continue
			var h: float = main.height_at(p.x, p.y)
			if h < 0.6 or world.on_home_island(p.x, p.y, 20.0) or main._near_obstacle(p.x, p.y):
				continue
			if not world.is_good_spot(p.x, p.y, 22.0):
				continue
			if best_land == Vector2.INF:
				best_land = p
			if h < 3.0 and _near_water(p):
				best = p
				break
		if best != Vector2.INF:
			break
	if best != Vector2.INF:
		return best
	return best_land if best_land != Vector2.INF else want


func _near_water(p: Vector2) -> bool:
	for k in 8:
		var q := p + Vector2.from_angle(TAU * k / 8.0) * 12.0
		if main.height_at(q.x, q.y) < 0.0:
			return true
	return false


## Alla fyrar som listor för kartan: [{data, pos, lit, open}].
func all() -> Array:
	var list := []
	for lh: LighthouseData in GameData.lighthouses():
		list.append({"data": lh, "pos": spots.get(lh.id, Vector2.ZERO),
				"lit": Game.lighthouses_lit.has(lh.id), "open": is_open(lh)})
	return list
