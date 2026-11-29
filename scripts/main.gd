extends Node3D
## Bygger världen i kod: himmel, ljus, en ö med strand och insjö, hav runt om,
## några hinder, hamnen, skatter, fiender, amfibieskeppet, kameran och HUD:en.
## Här hanteras också vad som händer när fiender sjunker (drops) och när spelarens
## skepp sjunker (lasten försvinner och man börjar om i hamnen).
## Byt gärna ut delar mot riktiga scener/modeller från Blender allteftersom.

const ShipScript := preload("res://scripts/ship.gd")
const FollowCameraScript := preload("res://scripts/follow_camera.gd")
const HudScript := preload("res://scripts/hud.gd")
const HarborScript := preload("res://scripts/harbor.gd")
const PickupScript := preload("res://scripts/pickup.gd")
const EnemyScript := preload("res://scripts/enemy_ship.gd")

const WATER_LEVEL := 0.0
const TERRAIN_SIZE := 160    ## Terrängens storlek i meter (avstånd mellan punkter: WorldScale.TERRAIN_SPACING)
const LAND_HEIGHT := 1.0     ## Höjden på ön
const SEABED := -4.0         ## Havsbottnens djup
const COAST_RADIUS := 42.0   ## Ungefärligt avstånd från mitten till strandlinjen
var WORLD_LIMIT := WorldScale.world_limit()  ## Osynliga väggar så man inte seglar ut ur världen
const HARBOR_POS := Vector2(0, -38)  ## Hamnen ligger vid stranden (x, z), havet åt -Z
const SHIP_START := Vector2(0, -32)  ## Startplats i hamnen, skeppet tittar mot havet (-Z)
const TREASURE_COUNT := 12           ## Så många skatter finns ute i världen samtidigt
const TREASURE_RESPAWN_SECONDS := 4.0
const TREASURE_MIN_DIST_HARBOR := 22.0
const TREASURE_MAX_RADIUS := 85.0
const ENEMY_COUNT := 4
const ENEMY_RESPAWN_SECONDS := 20.0
const ENEMY_MIN_DIST_HARBOR := 45.0   ## Fiender dyker upp långt från hamnen
const ENEMY_MIN_DIST_PLAYER := 40.0   ## … och inte precis bredvid spelaren
const DROP_LIFETIME := 45.0           ## Sekunder som drops ligger kvar
const CARGO_KINDS := ["barrel", "crate", "sack"]

var _ship: RigidBody3D

var _obstacles: Array[Vector3] = []  ## Hindrens positioner, så skatter inte hamnar i dem
var _rng := RandomNumberGenerator.new()

var _noise := FastNoiseLite.new()


func _ready() -> void:
	_rng.seed = 2026
	_noise.seed = 7
	_noise.frequency = 0.02
	_add_environment()
	_add_sun()
	_add_terrain()
	_add_water()
	_add_bounds()
	_add_obstacles()
	_add_harbor()
	for i in TREASURE_COUNT:
		_spawn_treasure()
	var ship := _add_ship()
	_ship = ship
	for i in ENEMY_COUNT:
		_spawn_enemy()
	_add_camera(ship)
	add_child(HudScript.new())
	Game.ship_sunk.connect(_on_player_sunk)


## Markens höjd i en punkt: en ö med mjuk strand ner till havsbotten och en liten insjö.
func height_at(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var coast := COAST_RADIUS + _noise.get_noise_2d(x, z) * 10.0  # ojämn kustlinje
	var sea_t := smoothstep(coast - 6.0, coast + 10.0, r)  # 0 = land, 1 = hav
	var h := lerpf(LAND_HEIGHT, SEABED, sea_t)
	# Insjö på ön, så att man kan testa vatten utan att åka ut till havet
	var lake_t := 1.0 - smoothstep(5.0, 13.0, Vector2(x + 18.0, z - 12.0).length())
	h = lerpf(h, -2.5, lake_t)
	# Små gupp på land
	h += _noise.get_noise_2d(x * 4.0, z * 4.0) * 0.2 * (1.0 - sea_t) * (1.0 - lake_t)
	return h


func _add_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _add_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)


func _add_terrain() -> void:
	var n := TERRAIN_SIZE + 1
	var half := TERRAIN_SIZE / 2.0
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for zi in n:
		for xi in n:
			heights[zi * n + xi] = height_at(xi - half, zi - half)

	var ground := StaticBody3D.new()
	ground.name = "Terrain"

	# Kollision: höjdkarta med samma punkter som det synliga nätet
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var collision := CollisionShape3D.new()
	collision.shape = shape
	ground.add_child(collision)

	# Synligt nät, färgat efter höjd: gräs, sand och havsbotten
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(n * n)
	normals.resize(n * n)
	colors.resize(n * n)
	for zi in n:
		for xi in n:
			var i := zi * n + xi
			var h := heights[i]
			verts[i] = Vector3(xi - half, h, zi - half)
			var hl := heights[zi * n + maxi(xi - 1, 0)]
			var hr := heights[zi * n + mini(xi + 1, n - 1)]
			var hd := heights[maxi(zi - 1, 0) * n + xi]
			var hu := heights[mini(zi + 1, n - 1) * n + xi]
			normals[i] = Vector3(hl - hr, 2.0, hd - hu).normalized()
			colors[i] = _ground_color(h)
	for zi in n - 1:
		for xi in n - 1:
			var i := zi * n + xi
			indices.append_array([i, i + 1, i + n, i + 1, i + n + 1, i + n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.95
	mesh.surface_set_material(0, mat)
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = mesh
	ground.add_child(mesh_node)
	add_child(ground)

	# Platt havsbotten utanför terrängen
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0, SEABED - 1.0, 0)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(600, 2, 600)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	var floor_mesh := MeshInstance3D.new()
	var floor_plane := PlaneMesh.new()
	floor_plane.size = Vector2(600, 600)
	floor_plane.material = _flat_material(_ground_color(SEABED))
	floor_mesh.mesh = floor_plane
	floor_mesh.position = Vector3(0, 0.98, 0)
	floor_body.add_child(floor_mesh)
	add_child(floor_body)


func _ground_color(h: float) -> Color:
	if h > 0.6:
		return Color(0.35, 0.55, 0.25)  # gräs
	if h > -0.6:
		return Color(0.78, 0.7, 0.5)    # sand
	return Color(0.42, 0.4, 0.32).lerp(Color(0.25, 0.27, 0.25), clampf(-h / 4.0, 0.0, 1.0))


func _add_water() -> void:
	var water := MeshInstance3D.new()
	water.name = "Water"
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.35, 0.5, 0.72)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.1
	mat.metallic = 0.2
	plane.material = mat
	water.mesh = plane
	water.position = Vector3(0, WATER_LEVEL, 0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _add_bounds() -> void:
	for side: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var wall := StaticBody3D.new()
		wall.position = side * WORLD_LIMIT + Vector3(0, 5, 0)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1, 20, WORLD_LIMIT * 2) if side.x != 0 else Vector3(WORLD_LIMIT * 2, 20, 1)
		shape.shape = box
		wall.add_child(shape)
		add_child(wall)


func _add_obstacles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var placed := 0
	var tries := 0
	while placed < 14 and tries < 500:
		tries += 1
		var x := rng.randf_range(-40, 40)
		var z := rng.randf_range(-40, 40)
		var h := height_at(x, z)
		if h < 0.7:
			continue  # bara på land
		if Vector2(x, z).distance_to(HARBOR_POS) < 18.0:
			continue  # håll hamnen fri
		var s := Vector3(rng.randf_range(1.5, 3.5), rng.randf_range(1.5, 4), rng.randf_range(1.5, 3.5))
		_add_box(Vector3(x, h + s.y / 2.0 - 0.2, z), s, Color(0.55, 0.45, 0.35))
		_obstacles.append(Vector3(x, maxf(s.x, s.z), z))  # y = ungefärlig storlek
		placed += 1


func _add_box(pos: Vector3, s: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = s
	shape.shape = box_shape
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = s
	box_mesh.material = _flat_material(color)
	mesh.mesh = box_mesh
	body.add_child(mesh)
	add_child(body)


func _flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	return mat


func _add_harbor() -> void:
	var harbor := Node3D.new()
	harbor.name = "Harbor"
	harbor.set_script(HarborScript)
	harbor.position = Vector3(HARBOR_POS.x, 0.0, HARBOR_POS.y)
	add_child(harbor)


## Lägger ut en ny skatt på en slumpad plats: på land eller flytande i vattnet,
## inte för nära hamnen och inte inuti ett hinder.
func _spawn_treasure() -> void:
	var pos := Vector3.ZERO
	for attempt in 200:
		var angle := _rng.randf() * TAU
		var dist := sqrt(_rng.randf()) * TREASURE_MAX_RADIUS  # jämnt fördelat över ytan
		var x := cos(angle) * dist
		var z := sin(angle) * dist
		if Vector2(x, z).distance_to(HARBOR_POS) < TREASURE_MIN_DIST_HARBOR:
			continue
		if _near_obstacle(x, z):
			continue
		var h := height_at(x, z)
		if h > -0.3 and h < 0.4:
			continue  # inte precis i strandkanten, där ser det konstigt ut
		# På land ligger kistan på marken, i vattnet flyter den på ytan
		pos = Vector3(x, h + 0.1 if h > 0.0 else WATER_LEVEL - 0.15, z)
		break
	var treasure := Area3D.new()
	treasure.set_script(PickupScript)
	treasure.kind = "treasure"
	treasure.position = pos
	treasure.collected.connect(_on_treasure_collected)
	add_child(treasure)


func _near_obstacle(x: float, z: float) -> bool:
	for o in _obstacles:
		if Vector2(x, z).distance_to(Vector2(o.x, o.z)) < o.y + 2.5:
			return true
	return false


## En skatt plockades upp: lägg ut en ny någon annanstans efter en stund.
func _on_treasure_collected(_treasure: Area3D) -> void:
	get_tree().create_timer(TREASURE_RESPAWN_SECONDS, false).timeout.connect(_spawn_treasure)


# --- Fiender ---------------------------------------------------------------

## Placerar en fiende på en slumpad plats långt från hamnen och från spelaren.
func _spawn_enemy() -> void:
	var pos := Vector3(60, 0, 60)
	for attempt in 200:
		var angle := _rng.randf() * TAU
		var dist := _rng.randf_range(30.0, 95.0)
		var p := Vector2(cos(angle), sin(angle)) * dist
		if p.distance_to(HARBOR_POS) < ENEMY_MIN_DIST_HARBOR or _near_obstacle(p.x, p.y):
			continue
		if _ship and p.distance_to(Vector2(_ship.global_position.x, _ship.global_position.z)) < ENEMY_MIN_DIST_PLAYER:
			continue
		pos = Vector3(p.x, maxf(height_at(p.x, p.y), WATER_LEVEL) + 1.5, p.y)
		break
	var enemy := RigidBody3D.new()
	enemy.set_script(EnemyScript)
	enemy.name = "Enemy"
	enemy.position = pos
	enemy.rotation.y = _rng.randf() * TAU
	enemy.home = pos
	enemy.harbor_pos = Vector3(HARBOR_POS.x, 0, HARBOR_POS.y)
	enemy.player = _ship
	enemy.sunk.connect(_on_enemy_sunk)
	add_child(enemy, true)


## En fiende sjönk: släpp drops där den låg och skicka ut en ny fiende senare.
func _on_enemy_sunk(enemy: RigidBody3D) -> void:
	var at := enemy.global_position
	var drops: Array[String] = []
	for i in _rng.randi_range(1, 3):
		drops.append("treasure")
	for i in _rng.randi_range(0, 2):
		drops.append(CARGO_KINDS[_rng.randi() % CARGO_KINDS.size()])
	for i in _rng.randi_range(1, 3):
		drops.append("plank")
	if _rng.randf() < 0.5:
		drops.append("wreck")
	for i in drops.size():
		var angle := TAU * i / drops.size() + _rng.randf() * 0.5
		var offset := Vector3(cos(angle), 0, sin(angle)) * _rng.randf_range(1.5, 4.0)
		_spawn_drop(drops[i], at + offset)
	Game.message.emit("Fienden sjönk!")
	get_tree().create_timer(ENEMY_RESPAWN_SECONDS, false).timeout.connect(_spawn_enemy)


## En drop flyter på vattnet eller ligger på marken, och försvinner efter en stund.
func _spawn_drop(kind: String, at: Vector3) -> void:
	var h := height_at(at.x, at.z)
	var drop := Area3D.new()
	drop.set_script(PickupScript)
	drop.kind = kind
	drop.lifetime = DROP_LIFETIME
	drop.position = Vector3(at.x, h + 0.1 if h > WATER_LEVEL else WATER_LEVEL - 0.15, at.z)
	add_child.call_deferred(drop)


## Spelarens skepp sjönk: lasten går förlorad och man börjar om i hamnen.
func _on_player_sunk() -> void:
	Game.lose_cargo()
	Game.message.emit("Skeppet sjönk! Lasten gick förlorad.")
	Game.rumble(1.0, 1.0, 0.8)
	_ship.teleport(Transform3D(Basis.IDENTITY, _ship_start_position()))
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
	add_child(ship)
	return ship


func _add_camera(ship: Node3D) -> void:
	var cam := Node3D.new()
	cam.name = "FollowCamera"
	cam.set_script(FollowCameraScript)
	cam.target = ship
	add_child(cam)
