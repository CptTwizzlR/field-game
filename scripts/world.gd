extends Node3D
## Världen: öar, terräng, havsbotten, vatten och världskanter (Pace 9).
##
## Terrängen byggs i bitar (chunks) om CHUNK_SIZE × CHUNK_SIZE meter, med
## WorldScale.TERRAIN_SPACING meter mellan punkterna. Bara bitar som innehåller
## land byggs – ute på öppet hav räcker den platta havsbottnen. Det gör att
## världen kan bli stor utan att webbversionen blir tung.
##
## Andra skript frågar världen om markhöjd med height_at(x, z).

const WATER_LEVEL := 0.0
const SEABED := -4.0         ## Havsbottnens djup
const LAND_HEIGHT := 1.0     ## Grundhöjden på öarna
const CHUNK_SIZE := 64.0     ## Bitarnas storlek i meter
const BEACH_IN := 6.0        ## Hur långt in på land stranden börjar (m)
const BEACH_OUT := 10.0      ## Hur långt ut i vattnet stranden slutar (m)
const COAST_WOBBLE := 0.24   ## Hur ojämn kustlinjen är (andel av radien)
const MIN_ISLAND_RADIUS := 18.0
const MAX_ISLAND_RADIUS := 150.0
const CHANNEL_WIDTH := 30.0  ## Minsta havskanal mellan två öar (m)
const VIEW_DISTANCE := 900.0 ## Terrängbitar längre bort än så ritas inte

## Öarna: mitt (x, z), radie till strandlinjen, och om den har en insjö.
var islands: Array[Dictionary] = []

var _noise := FastNoiseLite.new()
var _chunk_count := 0


func _init() -> void:
	_noise.seed = 7
	_noise.frequency = 0.02
	# Startön (samma som tidigare): hamnen ligger på dess södra strand
	islands.append({"center": Vector2.ZERO, "radius": 42.0,
			"lake": {"center": Vector2(-18, 12), "radius": 9.0, "depth": -2.5}})
	_generate_archipelago()


## Skärgården: slumpade öar i olika storlekar med hav emellan. Samma slumpfrö varje
## gång, så att världen ser likadan ut för alla och mellan omstarter.
func _generate_archipelago() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var limit := WorldScale.world_limit() - 120.0  # håll öarna en bit från världskanten
	var tries := 0
	while islands.size() < WorldScale.ISLAND_COUNT and tries < 5000:
		tries += 1
		# Fler små än stora öar
		var radius := lerpf(MIN_ISLAND_RADIUS, MAX_ISLAND_RADIUS, pow(rng.randf(), 2.2))
		var center := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
		if _too_close(center, radius):
			continue
		var island := {"center": center, "radius": radius}
		# Ibland en insjö på större öar
		if radius > 60.0 and rng.randf() < 0.4:
			var a := rng.randf() * TAU
			island["lake"] = {"center": Vector2(cos(a), sin(a)) * radius * 0.35,
					"radius": radius * rng.randf_range(0.15, 0.25), "depth": -2.5}
		islands.append(island)


## Öar får inte gå ihop: det ska finnas en havskanal mellan dem.
func _too_close(center: Vector2, radius: float) -> bool:
	for other in islands:
		var min_gap: float = (radius + other.radius) * (1.0 + COAST_WOBBLE) + BEACH_OUT * 2.0 + CHANNEL_WIDTH
		if center.distance_to(other.center) < min_gap:
			return true
	return false


func _ready() -> void:
	add_to_group("world")
	_build_terrain()
	_add_seabed()
	_add_water()
	_add_bounds()


# --- Höjd ---------------------------------------------------------------------

## Markens höjd i en punkt: högsta ön som når dit, annars havsbotten.
func height_at(x: float, z: float) -> float:
	var h := SEABED
	for island in islands:
		h = maxf(h, _island_height(island, x, z))
	return h


## Höjden för en enskild ö: platå med mjuk strand ner till havsbotten, ev. insjö och små gupp.
func _island_height(island: Dictionary, x: float, z: float) -> float:
	var c: Vector2 = island.center
	var radius: float = island.radius
	var r := Vector2(x - c.x, z - c.y).length()
	if r > radius * (1.0 + COAST_WOBBLE) + BEACH_OUT + 1.0:
		return SEABED  # långt ute till havs – snabbt svar
	var coast := radius + _noise.get_noise_2d(x, z) * radius * COAST_WOBBLE
	var sea_t := smoothstep(coast - BEACH_IN, coast + BEACH_OUT, r)  # 0 = land, 1 = hav
	var h := lerpf(LAND_HEIGHT, SEABED, sea_t)
	var lake_t := 0.0
	if island.has("lake"):
		var lake: Dictionary = island.lake
		lake_t = 1.0 - smoothstep(lake.radius * 0.55, lake.radius * 1.45,
				Vector2(x, z).distance_to(c + lake.center))
		h = lerpf(h, lake.depth, lake_t)
	h += _noise.get_noise_2d(x * 4.0, z * 4.0) * 0.2 * (1.0 - sea_t) * (1.0 - lake_t)
	return h


## Ytterkant för en ö: allt utanför är havsbotten.
func _island_reach(island: Dictionary) -> float:
	return island.radius * (1.0 + COAST_WOBBLE) + BEACH_OUT + 1.0


# --- Terräng i bitar ------------------------------------------------------------

func _build_terrain() -> void:
	var limit := WorldScale.world_limit()
	var count := int(ceil(limit * 2.0 / CHUNK_SIZE))
	var start := -count * CHUNK_SIZE / 2.0
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.95
	for cz in count:
		for cx in count:
			var origin := Vector2(start + cx * CHUNK_SIZE, start + cz * CHUNK_SIZE)
			var nearby := _islands_touching(origin, CHUNK_SIZE)
			if not nearby.is_empty():
				_build_chunk(origin, nearby, mat)


## Öar som når in i en bit (så att bara de behöver räknas på för bitens punkter).
func _islands_touching(origin: Vector2, size: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for island in islands:
		var c: Vector2 = island.center
		var closest := Vector2(clampf(c.x, origin.x, origin.x + size), clampf(c.y, origin.y, origin.y + size))
		if closest.distance_to(c) < _island_reach(island):
			result.append(island)
	return result


func _chunk_height(nearby: Array[Dictionary], x: float, z: float) -> float:
	var h := SEABED
	for island in nearby:
		h = maxf(h, _island_height(island, x, z))
	return h


func _build_chunk(origin: Vector2, nearby: Array[Dictionary], mat: Material) -> void:
	var spacing := WorldScale.TERRAIN_SPACING
	var n := int(CHUNK_SIZE / spacing) + 1          # punkter per sida
	var b := n + 2                                   # med en kantpunkt runt om för normalerna
	var heights := PackedFloat32Array()
	heights.resize(b * b)
	for zi in b:
		for xi in b:
			heights[zi * b + xi] = _chunk_height(nearby,
					origin.x + (xi - 1) * spacing, origin.y + (zi - 1) * spacing)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var collision := PackedFloat32Array()
	verts.resize(n * n)
	normals.resize(n * n)
	colors.resize(n * n)
	collision.resize(n * n)
	for zi in n:
		for xi in n:
			var i := zi * n + xi
			var bi := (zi + 1) * b + (xi + 1)
			var h := heights[bi]
			verts[i] = Vector3(xi * spacing, h, zi * spacing)
			normals[i] = Vector3(heights[bi - 1] - heights[bi + 1], 2.0 * spacing,
					heights[bi - b] - heights[bi + b]).normalized()
			colors[i] = ground_color(h)
			collision[i] = h / spacing  # kollisionen skalas med spacing (se nedan)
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
	mesh.surface_set_material(0, mat)

	var body := StaticBody3D.new()
	body.name = "Chunk_%d_%d" % [int(origin.x), int(origin.y)]
	body.position = Vector3(origin.x, 0, origin.y)
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = mesh
	mesh_node.visibility_range_end = VIEW_DISTANCE  # rita inte öar långt bort
	body.add_child(mesh_node)
	# Höjdkarta för kollision. Den har alltid 1 enhet mellan punkterna, så den skalas
	# lika mycket åt alla håll med spacing – därför delades höjderna med spacing ovan.
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = collision
	var col := CollisionShape3D.new()
	col.shape = shape
	col.scale = Vector3.ONE * spacing
	col.position = Vector3(CHUNK_SIZE / 2.0, 0, CHUNK_SIZE / 2.0)  # höjdkartan är centrerad
	body.add_child(col)
	add_child(body)
	_chunk_count += 1


static func ground_color(h: float) -> Color:
	if h > 0.6:
		return Color(0.35, 0.55, 0.25)  # gräs
	if h > -0.6:
		return Color(0.78, 0.7, 0.5)    # sand
	return Color(0.42, 0.4, 0.32).lerp(Color(0.25, 0.27, 0.25), clampf(-h / 4.0, 0.0, 1.0))


# --- Havsbotten, vatten och kanter ------------------------------------------------

func _add_seabed() -> void:
	var size := WorldScale.WORLD_SIZE + 400.0
	var floor_body := StaticBody3D.new()
	floor_body.name = "Seabed"
	floor_body.position = Vector3(0, SEABED - 1.0, 0)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(size, 2, size)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	var floor_mesh := MeshInstance3D.new()
	var floor_plane := PlaneMesh.new()
	floor_plane.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ground_color(SEABED)
	floor_plane.material = mat
	floor_mesh.mesh = floor_plane
	floor_mesh.position = Vector3(0, 0.98, 0)  # strax under terrängens lägsta punkt
	floor_body.add_child(floor_mesh)
	add_child(floor_body)


func _add_water() -> void:
	var water := MeshInstance3D.new()
	water.name = "Water"
	var plane := PlaneMesh.new()
	var size := WorldScale.WORLD_SIZE + 800.0
	plane.size = Vector2(size, size)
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


## Osynliga väggar så man inte seglar ut ur världen.
func _add_bounds() -> void:
	var limit := WorldScale.world_limit()
	for side: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var wall := StaticBody3D.new()
		wall.position = side * limit + Vector3(0, 5, 0)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1, 20, limit * 2) if side.x != 0 else Vector3(limit * 2, 20, 1)
		shape.shape = box
		wall.add_child(shape)
		add_child(wall)
