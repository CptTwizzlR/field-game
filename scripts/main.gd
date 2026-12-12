extends Node3D
## Bygger spelet i kod: himmel, ljus, världen (world.gd: land, terräng, vatten),
## några hinder, hamnen, skatter, fiender, amfibieskeppet, kameran och HUD:en.
## Här hanteras också vad som händer när fiender sjunker (drops) och när spelarens
## skepp sjunker (lasten försvinner och man börjar om i hamnen).
## Byt gärna ut delar mot riktiga scener/modeller från Blender allteftersom.

const ShipScript := preload("res://scripts/ship.gd")
const FollowCameraScript := preload("res://scripts/follow_camera.gd")
const HudScript := preload("res://scripts/hud.gd")
const HarborScript := preload("res://scripts/harbor.gd")
const PickupScript := preload("res://scripts/pickup.gd")
const TreasureSiteScript := preload("res://scripts/treasure_site.gd")
const TreasureHuntScript := preload("res://scripts/treasure_hunt.gd")
const VegetationScript := preload("res://scripts/vegetation.gd")
const SettlementsScript := preload("res://scripts/settlements.gd")
const WorldMapScript := preload("res://scripts/world_map.gd")
const EnemyScript := preload("res://scripts/enemy_ship.gd")
const LifeboatScript := preload("res://scripts/lifeboat.gd")
const WorldScript := preload("res://scripts/world.gd")
const AtmosphereScript := preload("res://scripts/atmosphere.gd")
const StartScreenScript := preload("res://scripts/start_screen.gd")
const QuestsScript := preload("res://scripts/quests.gd")
const LighthousesScript := preload("res://scripts/lighthouses.gd")
var lighthouses: Node3D  ## Main questens fyrar (Pace 25)

const WATER_LEVEL := 0.0
## Hamnen ligger vid stranden söder om världens "hem" (räknas fram när världen finns),
## havet åt -Z. Skeppet startar en bit upp på land i hamnen.
var HARBOR_POS := Vector2(0, -38)
var SHIP_START := Vector2(0, -32)
## Skeppet startar vänt ut mot sundet och fastlandet (+Z; skeppets framåt är -Z, så PI)
const START_YAW := PI
const TREASURE_MIN_DIST_HARBOR := 22.0
const WRECK_MIN_DEPTH := 2.6         ## Sjunkna vrak med skatter ligger minst så här djupt
const ENEMY_MIN_DIST_HARBOR := 110.0  ## Fiender dyker upp en bit från hamnen
const ENEMY_MIN_DIST_PLAYER := 120.0  ## … och inte precis bredvid spelaren
const SPAWN_EDGE_MARGIN := 60.0       ## Håll saker en bit från världskanten
const RUIN_COUNT := 110             ## Ruiner på land (murar, tankar, containrar, torn)
const WRECK_COUNT := 20             ## Skeppsvrak på stränderna
## Antal, svårighet och drops ligger i balansfilen (scripts/balance.gd).

var _ship: RigidBody3D

var _obstacles: Array[Vector3] = []  ## Hindrens positioner, så skatter inte hamnar i dem

var world: Node3D  ## Land, terräng och vatten (world.gd)
var vegetation: Node3D  ## Träd, buskar och stenar (vegetation.gd)
var settlements: Node3D  ## Vägar, hyddor, staket, bryggor och skyltar (settlements.gd)
var world_map: Node  ## Kartbilden över hela världen (world_map.gd)
var _environment: Environment
var _sun: DirectionalLight3D


func _ready() -> void:
	_add_environment()
	_add_sun()
	world = WorldScript.new()
	world.name = "World"
	# Hamnen ligger på hamnön (Pace 20), på öns strand mot fastlandet; skeppet startar
	# 4 m upp på land (på hamnplattan), inne i hamnens zon (radie 6 m)
	HARBOR_POS = world.island_harbor_pos()
	SHIP_START = HARBOR_POS - world._toward_mainland() * 4.0
	# Vägarna planeras innan terrängen byggs, så att marken får vägfärg. De börjar vid
	# fastlandets strand mitt emot ön.
	var mainland_shore: Vector2 = world.find_shore(world.HOME, Vector2(0, -1))
	settlements = SettlementsScript.new()
	settlements.name = "Settlements"
	settlements.world = world
	settlements.start = mainland_shore + Vector2(0, 22)
	settlements.plan_roads()
	world.roads = settlements
	add_child(world)
	_add_obstacles()
	_add_harbor()
	add_child(settlements)
	settlements.on_placed = func(x: float, z: float, size: float) -> void:
		_obstacles.append(Vector3(x, size, z))
	settlements.build()
	# Fyrarnas platser planeras före skatterna och vegetationen (Pace 25)
	lighthouses = LighthousesScript.new()
	lighthouses.name = "Lighthouses"
	lighthouses.main = self
	lighthouses.plan()
	add_child(lighthouses)
	lighthouses.build()
	_spawn_start_treasure()
	for i in Balance.TREASURE_COUNT:
		_spawn_treasure()
	_add_vegetation()
	var ship := _add_ship()
	_ship = ship
	for i in Balance.ENEMY_COUNT:
		# Några lätta fiender nära hamnen, resten utspridda (svårare längre ut)
		_spawn_enemy(Balance.ENEMY_NEAR_RADIUS if i < Balance.ENEMY_NEAR_COUNT else INF, i < Balance.ENEMY_NEAR_COUNT)
	lighthouses.spawn_guards(true)  # Smörets skepp vaktar fyrarna (Pace 25 steg 3)
	_add_camera(ship)
	_add_atmosphere()
	var quests := QuestsScript.new()
	quests.name = "Quests"
	quests.main = self
	add_child(quests)
	var hunt := TreasureHuntScript.new()
	hunt.name = "TreasureHunt"
	add_child(hunt)
	# Kartbilden (ritas i bakgrunden) och HUD:en med minikarta
	world_map = WorldMapScript.new()
	world_map.name = "WorldMap"
	world_map.world = world
	world_map.roads = settlements
	add_child(world_map)
	var hud := HudScript.new()
	hud.world_map = world_map
	hud.harbor_pos = HARBOR_POS
	hud.island_center = world.HOME_ISLAND.center
	hud.island_radius = world.HOME_ISLAND.radius * (1.0 + world.HOME_ISLAND.shape) + 3.0
	hud.places = settlements.places
	add_child(hud)
	Game.ship_sunk.connect(_on_player_sunk)
	Game.deposited.connect(func(_s: String) -> void: _call_off_hunt())
	# Startskärmen "Välj din Dumpling" (testerna hoppar över den med --no-save / --no-start-screen)
	var args := OS.get_cmdline_user_args()
	if not (args.has("--no-save") or args.has("--no-start-screen")):
		var start := StartScreenScript.new()
		start.name = "StartScreen"
		start.camera_rig = get_node("FollowCamera")
		start.ship = ship
		start.hud = hud
		add_child(start)


## Hela hamnön är säker zon (Pace 20): ingen skada, och fiender följer inte efter dit.
func _physics_process(delta: float) -> void:
	if _ship:
		Game.set_on_island(world.on_home_island(_ship.global_position.x, _ship.global_position.z, 3.0))
		_process_wanted(delta)


## Markens höjd i en punkt (frågar världen).
func height_at(x: float, z: float) -> float:
	return world.height_at(x, z)


## Himmel och ljus med övergiven känsla: dov, disig himmel, dimma och lite urblekta
## färger. Dimman och solen justeras sedan efter var man är (atmosphere.gd).
func _add_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.36, 0.45, 0.55)
	sky_mat.sky_horizon_color = Color(0.6, 0.63, 0.64)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.2, 0.24, 0.25)
	sky_mat.ground_horizon_color = Color(0.6, 0.63, 0.64)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	_environment = Environment.new()
	var env := _environment
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6  # dovt ljus
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.2
	# Dimma: döljer horisonten och gör världen disig och ödslig
	env.fog_enabled = true  # avstånd och färg ställs in av atmosphere.gd
	env.fog_light_color = Color(0.6, 0.63, 0.64)
	# Lite urblekta färger
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.82
	env.adjustment_contrast = 1.05
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _add_sun() -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-38, 35, 0)  # lägre sol, längre skuggor
	_sun.light_color = Color(1.0, 0.93, 0.82)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 80.0
	add_child(_sun)


## Stämning som följer spelaren (dimma och ljus per biom).
func _add_atmosphere() -> void:
	var atmosphere := AtmosphereScript.new()
	atmosphere.name = "Atmosphere"
	atmosphere.environment = _environment
	atmosphere.sun = _sun
	atmosphere.world = world
	atmosphere.player = _ship
	atmosphere.camera_rig = get_node_or_null("FollowCamera")
	add_child(atmosphere)


## Ruiner, vrak och rost (platshållare, se ruins.gd) utspridda på alla öar.
## Vrak ligger på stränderna och i grunt vatten. Hamnen och lavan hålls fria.
func _add_obstacles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	# Ruiner på land: ungefär en per 7 000 m² land
	for i in RUIN_COUNT:
		for attempt in 20:
			var p: Vector2 = world.random_land_point(rng)
			if p == Vector2.INF:
				break
			var h := height_at(p.x, p.y)
			if world.is_lava(p.x, p.y) or absf(height_at(p.x + 3.0, p.y) - h) > 1.5:
				continue  # inte i lava eller i branta backar
			var kind: String = Ruins.KINDS_LAND[rng.randi() % Ruins.KINDS_LAND.size()]
			if _place_ruin(kind, p, h - 0.2, rng):
				break
	# Vrak på stränderna och i grunt vatten
	var limit := WorldScale.world_limit() - SPAWN_EDGE_MARGIN
	var wrecks := 0
	for attempt in 3000:
		if wrecks >= WRECK_COUNT:
			break
		var p := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
		var h := height_at(p.x, p.y)
		if h > -2.2 and h < 0.3 and _place_ruin("wreck", p, h, rng):
			wrecks += 1


## Placerar en ruin om det finns plats (inte i hamnen, inte ovanpå en annan ruin).
func _place_ruin(kind: String, p: Vector2, y: float, rng: RandomNumberGenerator) -> bool:
	if p.distance_to(HARBOR_POS) < 22.0 or settlements.road_distance(p.x, p.y) < 6.0 \
			or world.on_home_island(p.x, p.y, 12.0):
		return false  # inte i hamnen, på vägar eller på hamnön
	var built: Array = Ruins.build(kind, rng)
	var size: float = built[1]
	if _near_obstacle(p.x, p.y, size):
		built[0].free()
		return false
	var body: StaticBody3D = built[0]
	body.position = Vector3(p.x, y, p.y)
	body.rotation.y = rng.randf() * TAU
	add_child(body)
	_obstacles.append(Vector3(p.x, size, p.y))  # y = ungefärlig storlek
	return true


func _add_harbor() -> void:
	var harbor := Node3D.new()
	harbor.name = "Harbor"
	harbor.set_script(HarborScript)
	harbor.position = Vector3(HARBOR_POS.x, 0.0, HARBOR_POS.y)
	harbor.rotation.y = PI  # bryggan pekar ut i sundet, mot fastlandet (+Z)
	add_child(harbor)


## Lägger ut en ny skatt på en slumpad plats: på land eller flytande i vattnet,
## inte för nära hamnen och inte inuti ett hinder.
func _spawn_treasure() -> void:
	var rng := SeededRandom.stream("treasure_spawn")
	var pos := Vector3.ZERO
	var limit := WorldScale.world_limit() - SPAWN_EDGE_MARGIN
	var on_land := rng.randf() < Balance.TREASURE_ON_LAND_CHANCE  # nedgrävd på land, annars i ett vrak i vattnet
	for attempt in 200:
		var x := rng.randf_range(-limit, limit)
		var z := rng.randf_range(-limit, limit)
		if on_land:
			var lp: Vector2 = world.random_land_point(rng)
			if lp != Vector2.INF:
				x = lp.x
				z = lp.y
		elif height_at(x, z) > -WRECK_MIN_DEPTH:
			continue  # vraken ligger på botten, så djupt att de är under ytan
		if Vector2(x, z).distance_to(HARBOR_POS) < TREASURE_MIN_DIST_HARBOR or world.on_home_island(x, z, 15.0):
			continue  # inga skatter på eller runt hamnön
		if _near_obstacle(x, z) or not world.is_good_spot(x, z, 25.0):
			continue
		var h := height_at(x, z)
		if h > -0.3 and h < 0.4:
			continue  # inte precis i strandkanten, där ser det konstigt ut
		# På land ligger skatten nedgrävd, i vattnet i ett sjunket vrak på botten
		pos = Vector3(x, h, z)
		break
	_add_site(pos)


func _add_site(pos: Vector3, value: int = Balance.TREASURE_VALUE) -> Node3D:
	var site := Node3D.new()
	site.set_script(TreasureSiteScript)
	site.kind = "dig" if pos.y > WATER_LEVEL else "fish"
	site.value = value
	site.position = pos
	site.collected.connect(_on_treasure_collected)
	add_child(site)
	return site


## Mjuk start (Pace 21 steg 2): första skatten ligger nedgrävd på fastlandet mitt emot
## hamnön, och den är lite större (Balance.START_TREASURE_*).
func _spawn_start_treasure() -> void:
	var rng := SeededRandom.stream("start_treasure")
	var fwd: Vector2 = world._toward_mainland()
	for attempt in 300:
		var dir := fwd.rotated(rng.randf_range(-0.7, 0.7))
		var p := HARBOR_POS + dir * rng.randf_range(Balance.START_TREASURE_DIST.x, Balance.START_TREASURE_DIST.y)
		var h := height_at(p.x, p.y)
		if h < 0.6 or world.on_home_island(p.x, p.y, 10.0) or _near_obstacle(p.x, p.y) \
				or not world.is_good_spot(p.x, p.y, 25.0):
			continue
		_add_site(Vector3(p.x, h, p.y), Balance.START_TREASURE_VALUE).add_to_group("start_treasure")
		return


func _near_obstacle(x: float, z: float, extra: float = 0.0) -> bool:
	for o in _obstacles:
		if Vector2(x, z).distance_to(Vector2(o.x, o.z)) < o.y + 2.5 + extra:
			return true
	return false


## En skatt plockades upp: lägg ut en ny någon annanstans efter en stund.
func _on_treasure_collected(_treasure: Node3D) -> void:
	get_tree().create_timer(Balance.TREASURE_RESPAWN_SECONDS, false).timeout.connect(_spawn_treasure)


## Träd, buskar och stenar per biom (vegetation.gd). Hamnen, ruinerna och
## skattplatserna hålls fria.
func _add_vegetation() -> void:
	vegetation = VegetationScript.new()
	vegetation.name = "Vegetation"
	vegetation.world = world
	vegetation.home = HARBOR_POS
	vegetation.is_blocked = func(x: float, z: float) -> bool:
		if Vector2(x, z).distance_to(HARBOR_POS) < 30.0 or _near_obstacle(x, z):
			return true
		if settlements.road_distance(x, z) < settlements.ROAD_WIDTH + 2.0:
			return true  # inga träd mitt på vägen
		for site in get_tree().get_nodes_in_group("treasure_site"):
			if Vector2(x, z).distance_to(Vector2(site.position.x, site.position.z)) < 5.0:
				return true
		return false
	add_child(vegetation)
	vegetation.build(250.0)
	_decorate_island()


## Hamnöns handplacerade träd, buskar och stenar (Pace 20 steg 3), så att ön känns
## "lived in" och trygg. [i sidled, framåt mot fastlandet] i meter från öns mitt, sort, storlek.
## Hamnen ligger ca 23 m framåt, så där hålls det fritt.
const ISLAND_DECOR := [
	[-12, -6, "tree", 1.1], [-7, -14, "tree", 0.95], [4, -16, "tree", 1.2], [12, -9, "tree", 1.0],
	[15, 1, "tree", 0.9], [-16, 3, "tree", 1.05], [-3, -4, "tree", 1.25], [8, 4, "tree", 0.85],
	[-6, 3, "bush", 1.0], [6, -4, "bush", 0.9], [-11, 11, "bush", 1.1], [11, 12, "bush", 1.0],
	[-2, -20, "bush", 0.9], [17, -5, "bush", 0.8], [-18, -4, "boulder", 0.5], [16, 9, "boulder", 0.35],
	[1, -21, "boulder", 0.45], [-9, -19, "pebble:boulder", 0.22], [9, -18, "pebble:boulder", 0.2],
	[-14, 12, "pebble:boulder", 0.25], [13, 15, "pebble:boulder", 0.2],
]


func _decorate_island() -> void:
	var c: Vector2 = world.HOME_ISLAND.center
	var fwd: Vector2 = world._toward_mainland()
	var side := Vector2(-fwd.y, fwd.x)
	var groups := {}
	for d in ISLAND_DECOR:
		var p: Vector2 = c + side * float(d[0]) + fwd * float(d[1])
		var h := height_at(p.x, p.y)
		if h < 0.8 or world.slope_at(p.x, p.y) > 25.0:
			continue  # inte i strandkanten eller i en brant
		var yaw := float(d[0] * 7 + d[1] * 3) * 0.37  # olika vridning, utan slump
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * float(d[3])), Vector3(p.x, h - 0.1, p.y))
		if not groups.has(d[2]):
			groups[d[2]] = []
		groups[d[2]].append(xf)
		_obstacles.append(Vector3(p.x, 1.0, p.y))  # inga skatter eller annat ovanpå
	vegetation.place(groups, "IslandDecor")


# --- Fiender ---------------------------------------------------------------

## Placerar en fiende på en slumpad plats en bit från hamnen och från spelaren,
## högst max_dist meter från hamnen.
func _spawn_enemy(max_dist: float = INF, easy := false) -> void:
	var rng := SeededRandom.stream("enemy_spawn")
	var pos := Vector3(300, 1.5, 300)
	var limit := WorldScale.world_limit() - SPAWN_EDGE_MARGIN
	for attempt in 200:
		var p := _pirate_spot(rng, limit)
		if max_dist < INF:
			p = HARBOR_POS + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(ENEMY_MIN_DIST_HARBOR, max_dist)
		if p.distance_to(HARBOR_POS) < ENEMY_MIN_DIST_HARBOR or _near_obstacle(p.x, p.y) \
				or absf(p.x) > limit or absf(p.y) > limit or not world.is_good_spot(p.x, p.y):
			continue
		if _ship and p.distance_to(Vector2(_ship.global_position.x, _ship.global_position.z)) < ENEMY_MIN_DIST_PLAYER:
			continue
		pos = Vector3(p.x, maxf(height_at(p.x, p.y), WATER_LEVEL) + 1.5, p.y)
		break
	# Lättare fiender nära hamnen, svårare längre ut
	var dist_harbor := Vector2(pos.x, pos.z).distance_to(HARBOR_POS)
	var difficulty := clampf(inverse_lerp(Balance.ENEMY_EASY_RADIUS, Balance.ENEMY_HARD_RADIUS, dist_harbor), 0.0, 1.0)
	if easy:
		difficulty = Balance.ENEMY_NEAR_DIFFICULTY  # mjuk start: de närmaste är lättast
	# Piratsort (Pace 23): de första nära hamnen är alltid Dumplings, längre ut svårare sorter
	var kind := "raider" if easy else _pick_pirate_kind(difficulty)
	var yaw := rng.randf() * TAU
	var leader := _create_enemy(pos, yaw, difficulty, kind)
	var count: int = Balance.pirate_kind(kind).flock
	if count > 1:
		_add_flock(leader, count)


## Måsar (Pace 23 steg 3) kommer i flock: fler skepp bredvid ledaren, som följer den,
## anfaller tillsammans och ersätts först när hela flocken är sänkt.
func _add_flock(leader: RigidBody3D, count: int) -> void:
	var flock: Array = [leader]
	leader.flock = flock
	var rng := SeededRandom.stream("pirate_kind")
	for i in count - 1:
		var angle := PI * 0.75 + (i * 2 - (count - 2)) * 0.6  # bakom ledaren, åt var sitt håll
		var offset := Vector3(sin(angle), 0, -cos(angle)) * Balance.PIRATE_FLOCK_SPREAD * rng.randf_range(0.85, 1.15)
		var p: Vector3 = leader.position + Basis(Vector3.UP, leader.rotation.y) * offset
		p.y = maxf(height_at(p.x, p.z), WATER_LEVEL) + 1.5
		var member := _create_enemy(p, leader.rotation.y, leader.difficulty, leader.kind)
		member.home = leader.home
		member.flock = flock
		member.flock_offset = offset
		flock.append(member)


## Var en vanlig pirat patrullerar (Pace 23 steg 5): oftast nära hamnön (avståndet slumpas
## som slump^PIRATE_NEAR_BIAS) och gärna vid gränserna mellan factions områden.
func _pirate_spot(rng: RandomNumberGenerator, limit: float) -> Vector2:
	var center: Vector2 = world.HOME_ISLAND.center
	var r := lerpf(ENEMY_MIN_DIST_HARBOR, limit * 1.3, pow(rng.randf(), Balance.PIRATE_NEAR_BIAS))
	var angle := rng.randf() * TAU
	if lighthouses and rng.randf() < Balance.PIRATE_BORDER_CHANCE:
		var n := Balance.AREA_ORDER.size()
		var border: float = lighthouses.area_angle(Balance.AREA_ORDER[rng.randi() % n]) + PI / n
		angle = border + rng.randf_range(-1.0, 1.0) * Balance.PIRATE_BORDER_SPREAD
	return center + Vector2.from_angle(angle) * r


## Hur vanlig en piratsort är vid en viss svårighet (Balance.PIRATE_SPAWN), 0 = inte alls.
static func pirate_kind_weight(id: String, difficulty: float) -> float:
	var w: Dictionary = Balance.PIRATE_SPAWN[id]
	if difficulty < w.from:
		return 0.0
	return lerpf(w.near, w.far, difficulty)


## Slumpar en piratsort för en svårighet (0–1, efter avståndet från hamnen) med en egen
## seedad slump. `flocks` = false hoppar över sorter som kommer i flock (t.ex. jägare).
func _pick_pirate_kind(difficulty: float, flocks := true) -> String:
	var rng := SeededRandom.stream("pirate_kind")
	var weights := {}
	var total := 0.0
	for id: String in Balance.PIRATE_SPAWN:
		var w := pirate_kind_weight(id, difficulty)
		if not flocks and Balance.pirate_kind(id).flock > 1:
			w = 0.0
		weights[id] = w
		total += w
	var roll := rng.randf() * total
	for id: String in weights:
		roll -= weights[id]
		if roll <= 0.0 and weights[id] > 0.0:
			return id
	return "raider"


## Skapar en fiende på en plats med en viss svårighet (0–1).
func _create_enemy(pos: Vector3, yaw: float, difficulty: float, type_id := "raider") -> RigidBody3D:
	var enemy := RigidBody3D.new()
	enemy.set_script(EnemyScript)
	enemy.name = "Enemy"
	enemy.position = pos
	enemy.rotation.y = yaw
	enemy.home = pos
	# Fienderna håller sig borta från hela hamnön (säker zon)
	var island: Vector2 = world.HOME_ISLAND.center
	enemy.harbor_pos = Vector3(island.x, 0, island.y)
	enemy.harbor_radius = world.HOME_ISLAND.radius * (1.0 + world.HOME_ISLAND.shape) + 4.0
	enemy.player = _ship
	enemy.patrol_seed = SeededRandom.stream("patrol").randi()  # egen patrullslump per fiende
	enemy.set_type(type_id)
	enemy.set_difficulty(difficulty)
	enemy.sunk.connect(_on_enemy_sunk)
	add_child(enemy, true)
	return enemy


# --- Eftersökt (Pace 21 steg 3) -------------------------------------------------

var _wanted_clock := 0.0


## Inlämning i hamnen (Pace 21 steg 5): eftersökt är noll (skatterna är i förrådet),
## och alla pirater släpper jakten och vänder om.
func _call_off_hunt() -> void:
	_wanted_clock = 0.0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.is_in_group("quest_enemy"):
			continue  # uppdragets pirat stannar kvar (den slutar jaga i hamnen ändå)
		if enemy.state == enemy.State.CHASE or enemy.is_in_group("hunter"):
			enemy.call_off(_ship.global_position)


## Med skatter i lasten skickas jaktlag ut mot spelaren – oftare, fler och svårare ju mer
## eftersökt man är. På hamnön är man säker (klockan står still).
func _process_wanted(delta: float) -> void:
	var w := Game.wanted
	if w <= 0.0 or Game.is_player_safe():
		_wanted_clock = 0.0
		return
	_wanted_clock += delta
	if _wanted_clock < lerpf(Balance.WANTED_SPAWN_SECONDS.x, Balance.WANTED_SPAWN_SECONDS.y, w):
		return
	_wanted_clock = 0.0
	var room := roundi(lerpf(Balance.WANTED_MAX_HUNTERS.x, Balance.WANTED_MAX_HUNTERS.y, w)) \
			- get_tree().get_nodes_in_group("hunter").size()
	for i in mini(roundi(lerpf(Balance.WANTED_GROUP.x, Balance.WANTED_GROUP.y, w)), room):
		_spawn_hunter()


## En jägare dyker upp en bit från spelaren (utanför synhåll) och börjar jaga direkt.
func _spawn_hunter() -> RigidBody3D:
	var rng := SeededRandom.stream("wanted")
	var here := Vector2(_ship.global_position.x, _ship.global_position.z)
	var limit := WorldScale.world_limit() - SPAWN_EDGE_MARGIN
	for attempt in 60:
		var p := here + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(Balance.WANTED_SPAWN_DIST.x, Balance.WANTED_SPAWN_DIST.y)
		if absf(p.x) > limit or absf(p.y) > limit or world.on_home_island(p.x, p.y, 25.0) \
				or _near_obstacle(p.x, p.y) or not world.is_good_spot(p.x, p.y):
			continue
		var pos := Vector3(p.x, maxf(height_at(p.x, p.y), WATER_LEVEL) + 1.5, p.y)
		var base := clampf(inverse_lerp(Balance.ENEMY_EASY_RADIUS, Balance.ENEMY_HARD_RADIUS, p.distance_to(HARBOR_POS)), 0.0, 1.0)
		var yaw := atan2(p.x - here.x, p.y - here.y)  # vänd mot spelaren (skeppets framåt är -Z)
		var d := clampf(base + Game.wanted * Balance.WANTED_DIFFICULTY_BONUS, 0.0, 1.0)
		var enemy := _create_enemy(pos, yaw, d, _pick_pirate_kind(d, false))
		enemy.add_to_group("hunter")
		enemy.give_up_range = Balance.WANTED_HUNTER_GIVE_UP
		enemy.state = enemy.State.CHASE
		return enemy
	return null


## En fiende sjönk: släpp drops där den låg och skicka ut en ny fiende senare.
func _on_enemy_sunk(enemy: RigidBody3D) -> void:
	var at := enemy.global_position
	_launch_lifeboat(enemy)
	var rng := SeededRandom.stream("drops")
	var drops: Array[String] = []
	for i in rng.randi_range(Balance.DROP_TREASURE.x, Balance.DROP_TREASURE.y):
		drops.append("treasure")
	for i in rng.randi_range(Balance.DROP_CARGO.x, Balance.DROP_CARGO.y):
		var cargo := GameData.item_ids("cargo")
		drops.append(cargo[SeededRandom.stream("cargo").randi() % cargo.size()])
	for i in rng.randi_range(Balance.DROP_PLANK.x, Balance.DROP_PLANK.y):
		drops.append("plank")
	if rng.randf() < Balance.DROP_WRECK_CHANCE:
		drops.append("wreck")
	# Factions skepp släpper dimglas (Pace 25) – aldrig vanliga pirater
	if enemy.get_meta("faction", "") == "yellow":
		for i in rng.randi_range(Balance.SMOR_DIMGLASS_DROP.x, Balance.SMOR_DIMGLASS_DROP.y):
			drops.append("dimglass")
	for i in drops.size():
		var angle := TAU * i / drops.size() + rng.randf() * 0.5
		var offset := Vector3(cos(angle), 0, sin(angle)) * rng.randf_range(0.6, 2.0)  # dumplingskala
		_spawn_drop(drops[i], at + offset)
	# Jägare ersätts inte (nya kommer med eftersökt), och inte heller uppdragens pirater.
	# En flock (Måsar) ersätts först när den sista i den är sänkt.
	var flock_left: bool = enemy.flock.any(func(m): return is_instance_valid(m) and m != enemy)
	if not enemy.is_in_group("hunter") and not enemy.is_in_group("quest_enemy") and not flock_left \
			and not enemy.is_in_group("faction_ship"):  # vakterna ersätts av fyrarna (lighthouses.gd)
		get_tree().create_timer(Balance.ENEMY_RESPAWN_SECONDS, false).timeout.connect(_spawn_enemy)


## Barnvänlig sjunkning (Pace 23 steg 6): besättningen hoppar i en livbåt och ror iväg
## bort från spelaren. Skeppets egen besättning försvinner från däck.
func _launch_lifeboat(enemy: RigidBody3D) -> Node3D:
	if enemy.crew:
		enemy.crew.visible = false
	var boat := LifeboatScript.new()
	boat.main = self
	boat.away_from = _ship.global_position if _ship else Vector3.ZERO
	boat.crew_kind = enemy.crew_kind
	boat.crew_colors = enemy.crew_colors
	boat.butter = enemy.butter_crew
	var side: Vector3 = enemy.global_basis.x * 0.5 * enemy.size_mult  # bredvid skeppet
	var at: Vector3 = enemy.global_position + side
	boat.position = Vector3(at.x, maxf(height_at(at.x, at.z), WATER_LEVEL) + 0.03, at.z)
	add_child(boat)
	return boat


## En drop flyter på vattnet eller ligger på marken, och försvinner efter en stund.
func _spawn_drop(kind: String, at: Vector3) -> void:
	var h := height_at(at.x, at.z)
	var drop := Area3D.new()
	drop.set_script(PickupScript)
	drop.kind = kind
	drop.lifetime = Balance.DROP_LIFETIME
	drop.position = Vector3(at.x, h + 0.1 if h > WATER_LEVEL else WATER_LEVEL - 0.15, at.z)
	add_child.call_deferred(drop)


## Spelarens skepp sjönk: lasten går förlorad och man börjar om i hamnen.
func _on_player_sunk() -> void:
	Game.lose_cargo()
	Game.message.emit("Skeppet sjönk! Lasten gick förlorad.")
	Game.rumble(1.0, 1.0, 0.8)
	_ship.teleport(Transform3D(Basis(Vector3.UP, START_YAW), _ship_start_position()))
	_ship.restore_all_parts()  # börjar om med ett helt skepp
	Game.heal_full()
	Game.invulnerable_time = 3.0  # en stunds skydd så man hinner komma undan


func _ship_start_position() -> Vector3:
	return Vector3(SHIP_START.x, height_at(SHIP_START.x, SHIP_START.y) + 1.5, SHIP_START.y)


func _add_ship() -> RigidBody3D:
	var ship := RigidBody3D.new()
	ship.name = "Ship"
	ship.add_to_group("player")
	ship.set_script(ShipScript)
	ship.position = _ship_start_position()
	ship.rotation.y = START_YAW
	add_child(ship)
	return ship


func _add_camera(ship: Node3D) -> void:
	var cam := Node3D.new()
	cam.name = "FollowCamera"
	cam.set_script(FollowCameraScript)
	cam.target = ship
	add_child(cam)
