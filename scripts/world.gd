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

## Biomer: färger (strand, land, högt upp) och hur höga toppar ön kan få (m).
## Formen per biom finns i _biome_shape().
const BIOMES := {
	"grass": {"name": "Gräs", "beach": Color(0.78, 0.7, 0.5), "land": Color(0.35, 0.55, 0.25),
			"high": Color(0.3, 0.46, 0.22), "peak": 0.0},
	"desert": {"name": "Öken", "beach": Color(0.8, 0.7, 0.5), "land": Color(0.78, 0.62, 0.38),
			"high": Color(0.7, 0.5, 0.3), "peak": 3.0},
	"swamp": {"name": "Träsk", "beach": Color(0.38, 0.34, 0.22), "land": Color(0.3, 0.34, 0.18),
			"high": Color(0.24, 0.3, 0.15), "peak": 0.0},
	"snow": {"name": "Snö", "beach": Color(0.55, 0.56, 0.58), "land": Color(0.74, 0.77, 0.82),
			"high": Color(0.86, 0.88, 0.92), "peak": 22.0},
	"mountain": {"name": "Berg", "beach": Color(0.62, 0.6, 0.54), "land": Color(0.42, 0.5, 0.3),
			"high": Color(0.52, 0.5, 0.48), "peak": 28.0},
	"volcano": {"name": "Vulkan", "beach": Color(0.3, 0.28, 0.27), "land": Color(0.22, 0.2, 0.2),
			"high": Color(0.36, 0.31, 0.29), "peak": 20.0},
}
const LAVA_COLOR := Color(1.0, 0.38, 0.06)

## Underlag: hur marken påverkar körningen på land. 1.0 = som vanligt.
## grip = grepp i sidled (lägre = mer glid), speed = toppfart/dragkraft,
## turn = svänghastighet, drag = rullmotstånd.
const SURFACES := {
	"grass": {"name": "Gräs", "grip": 1.0, "speed": 1.0, "turn": 1.0, "drag": 1.0},
	"sand": {"name": "Sand", "grip": 0.8, "speed": 0.85, "turn": 0.9, "drag": 1.6},
	"desert": {"name": "Ökensand", "grip": 0.7, "speed": 0.75, "turn": 0.85, "drag": 2.0},
	"swamp": {"name": "Träsk", "grip": 0.6, "speed": 0.55, "turn": 0.75, "drag": 3.5},
	"snow": {"name": "Snö (halt)", "grip": 0.35, "speed": 0.9, "turn": 0.75, "drag": 0.8},
	"mountain": {"name": "Berg", "grip": 1.2, "speed": 0.95, "turn": 1.05, "drag": 1.1},
	"volcano": {"name": "Aska", "grip": 0.85, "speed": 0.85, "turn": 0.9, "drag": 1.4},
}
const SNOW_CAP_HEIGHT := 18.0  ## Snö på bergstoppar över den här höjden
## Vattentyper: hur vattnet påverkar skeppet. 1.0 = som vanligt.
const WATER_TYPES := {
	"light": {"name": "Vatten", "speed": 1.0, "drag": 1.0, "turn": 1.0, "grip": 1.0},
	"heavy": {"name": "Tjockt vatten", "speed": 0.55, "drag": 2.5, "turn": 0.6, "grip": 1.6},
}
const HEAVY_WATER_COLOR := Color(0.33, 0.32, 0.16, 0.8)
const HEAVY_PATCHES := 6  ## Fläckar med tjockt vatten ute till havs (utöver runt träsken)

## Ordning när biomer delas ut: de största öarna får de första (vulkan, snö, berg …).
const BIOME_ORDER := ["volcano", "snow", "mountain", "desert", "swamp", "grass"]

## Öarna: mitt (x, z), radie till strandlinjen, och om den har en insjö.
var islands: Array[Dictionary] = []
## Områden med tjockt vatten: mitt (x, z) och radie.
var heavy_water: Array[Dictionary] = []

var _noise := FastNoiseLite.new()
var _chunk_count := 0


func _init() -> void:
	_noise.seed = 7
	_noise.frequency = 0.02
	# Startön (samma som tidigare): hamnen ligger på dess södra strand
	islands.append({"center": Vector2.ZERO, "radius": 42.0, "biome": "grass",
			"lake": {"center": Vector2(-18, 12), "radius": 9.0, "depth": -2.5}})
	_generate_archipelago()
	_assign_biomes()
	_place_heavy_water()


## Tjockt vatten runt träsköarna och i några fläckar ute till havs (inte nära hamnen).
func _place_heavy_water() -> void:
	for island in islands:
		if island.biome == "swamp":
			heavy_water.append({"center": island.center, "radius": island.radius * 1.3 + 35.0})
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var limit := WorldScale.world_limit() - 150.0
	var placed := 0
	var tries := 0
	while placed < HEAVY_PATCHES and tries < 500:
		tries += 1
		var c := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
		var r := rng.randf_range(40.0, 90.0)
		if c.length() < 200.0 + r:
			continue  # håll hamnens närhet fri
		heavy_water.append({"center": c, "radius": r})
		placed += 1


## Delar ut biomer: största öarna först, i BIOME_ORDER-ordning, så att alla biomer finns.
## Startön förblir gräs.
func _assign_biomes() -> void:
	var others := islands.slice(1)
	others.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.radius > b.radius)
	for i in others.size():
		var biome: String = BIOME_ORDER[i % BIOME_ORDER.size()]
		others[i]["biome"] = biome
		if biome in ["volcano", "snow", "mountain"]:
			others[i].erase("lake")  # inga insjöar på bergen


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
	_add_lava()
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


## Vilken biom som gäller i en punkt ("grass", "desert" …), eller "sea" ute på havet.
func biome_at(x: float, z: float) -> String:
	var best := SEABED
	var biome := "sea"
	for island in islands:
		var h := _island_height(island, x, z)
		if h > best:
			best = h
			biome = island.biome
	return biome if best > -0.6 else "sea"


## Vilket underlag (nyckel i SURFACES) som gäller i en punkt på land.
## Stranden på gräs- och ökenöar räknas som sand.
func surface_at(x: float, z: float) -> String:
	var biome := biome_at(x, z)
	if biome == "sea":
		return "sand"  # botten i grunt vatten
	if biome in ["grass", "desert"] and height_at(x, z) < 0.6:
		return "sand"
	return biome


## Vilket slags vatten (nyckel i WATER_TYPES) som gäller i en punkt.
func water_at(x: float, z: float) -> String:
	for zone in heavy_water:
		if Vector2(x, z).distance_to(zone.center) < zone.radius:
			return "heavy"
	return "light"


## true om punkten ligger i en vulkans lavakrater.
func is_lava(x: float, z: float) -> bool:
	for island in islands:
		if island.biome == "volcano" and _inner(island, x, z) > LAVA_INNER:
			return true
	return false


## 0 vid kusten, 1 i öns mitt.
func _inner(island: Dictionary, x: float, z: float) -> float:
	var c: Vector2 = island.center
	return clampf(1.0 - Vector2(x - c.x, z - c.y).length() / island.radius, 0.0, 1.0)


## Höjden för en enskild ö: platå med mjuk strand ner till havsbotten, ev. insjö,
## biomens form (berg, dyner, krater …) och små gupp.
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
	h += _biome_shape(island, x, z, 1.0 - sea_t) * (1.0 - lake_t)
	return h


const LAVA_INNER := 0.9  ## Hur långt in i vulkanen lavan börjar (0 = kust, 1 = mitt)


## Extra höjd som ger biomen sin form. `land` = 0 i vattnet, 1 på land.
func _biome_shape(island: Dictionary, x: float, z: float, land: float) -> float:
	var biome: String = island.biome
	var t := _inner(island, x, z)  # 0 vid kusten, 1 i mitten
	var size_factor := clampf(island.radius / 100.0, 0.4, 1.2)
	var peak: float = BIOMES[biome].peak * size_factor
	match biome:
		"mountain", "snow":
			# Höga, ojämna toppar mot mitten
			var ridges := (_noise.get_noise_2d(x * 2.5, z * 2.5) + 1.0) * 0.5
			return land * (peak * pow(t, 1.5) * (0.7 + ridges * 0.6))
		"volcano":
			# Kon med krater i mitten, där lavan ligger
			var cone := peak * smoothstep(0.0, 0.8, t)
			var crater := smoothstep(0.78, LAVA_INNER, t) * peak * 0.6
			return land * (cone - crater)
		"desert":
			# Sanddyner
			var dunes := (_noise.get_noise_2d(x * 1.5 + 100.0, z * 1.5) + 1.0) * 0.5
			return land * dunes * peak * sqrt(t)
		"swamp":
			# Låg, platt mark med vattenpölar
			var puddles := _noise.get_noise_2d(x * 3.0 + 50.0, z * 3.0)
			return land * (-0.5 + puddles * 1.2) * smoothstep(0.0, 0.3, t)
	return 0.0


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



## Höjd och vilken ö som är högst i en punkt (index i nearby, -1 = ingen).
var _last_top := -1
func _chunk_sample(nearby: Array[Dictionary], x: float, z: float) -> float:
	var h := SEABED
	_last_top = -1
	for i in nearby.size():
		var ih := _island_height(nearby[i], x, z)
		if ih > h:
			h = ih
			_last_top = i
	return h


## Markfärg i en punkt: efter biomen på den ö som är högst där (top).
func _chunk_color(top: Dictionary, x: float, z: float, h: float) -> Color:
	if top.is_empty() or h < -0.6:
		return ground_color(h)
	var b: Dictionary = BIOMES[top.biome]
	if top.biome == "volcano" and _inner(top, x, z) > LAVA_INNER - 0.03:
		return LAVA_COLOR
	if h < 0.6:
		return b.beach
	var peak: float = maxf(b.peak, 1.0)
	var c: Color = (b.land as Color).lerp(b.high, clampf((h - 1.0) / peak, 0.0, 1.0))
	if top.biome == "mountain" and h > SNOW_CAP_HEIGHT:
		c = c.lerp(Color.WHITE, clampf((h - SNOW_CAP_HEIGHT) / 4.0, 0.0, 1.0))
	if top.biome == "snow" and h < 3.0:
		c = c.lerp(Color(0.55, 0.55, 0.57), 0.5)  # stenig strandkant
	return c


func _build_chunk(origin: Vector2, nearby: Array[Dictionary], mat: Material) -> void:
	var spacing := WorldScale.TERRAIN_SPACING
	var n := int(CHUNK_SIZE / spacing) + 1          # punkter per sida
	var b := n + 2                                   # med en kantpunkt runt om för normalerna
	var heights := PackedFloat32Array()
	heights.resize(b * b)
	var tops := PackedInt32Array()
	tops.resize(b * b)
	for zi in b:
		for xi in b:
			heights[zi * b + xi] = _chunk_sample(nearby,
					origin.x + (xi - 1) * spacing, origin.y + (zi - 1) * spacing)
			tops[zi * b + xi] = _last_top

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
			var top: Dictionary = nearby[tops[bi]] if tops[bi] >= 0 else {}
			# Punktfärger tolkas som linjära av renderaren – omvandla från vanliga (sRGB) färger
			colors[i] = _chunk_color(top, origin.x + xi * spacing, origin.y + zi * spacing, h).srgb_to_linear()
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


## Lysande lavayta i varje vulkans krater, så att lavan syns och känns farlig.
func _add_lava() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = LAVA_COLOR
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.3, 0.02)
	mat.emission_energy_multiplier = 2.5
	for island in islands:
		if island.biome != "volcano":
			continue
		var c: Vector2 = island.center
		var disc := CylinderMesh.new()
		var r: float = island.radius * (1.0 - LAVA_INNER) * 1.15
		disc.top_radius = r
		disc.bottom_radius = r
		disc.height = 0.05
		disc.radial_segments = 32
		disc.material = mat
		var node := MeshInstance3D.new()
		node.mesh = disc
		node.position = Vector3(c.x, height_at(c.x, c.y) + 0.15, c.y)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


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
	mat.albedo_color = Color(0.13, 0.26, 0.3, 0.86)  # mörkt, grumligt vatten
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.4   # matt nog för att den låga solen inte ska blända
	mat.metallic = 0.1
	plane.material = mat
	water.mesh = plane
	water.position = Vector3(0, WATER_LEVEL, 0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	# Tjockt vatten: sörjiga fläckar strax ovanför vattenytan
	var heavy_mat := StandardMaterial3D.new()
	heavy_mat.albedo_color = HEAVY_WATER_COLOR
	heavy_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	heavy_mat.roughness = 0.6
	heavy_mat.render_priority = 1  # ritas ovanpå det vanliga vattnet
	for zone in heavy_water:
		var disc := CylinderMesh.new()
		disc.top_radius = zone.radius
		disc.bottom_radius = zone.radius
		disc.height = 0.02
		disc.radial_segments = 48
		disc.rings = 1
		disc.material = heavy_mat
		var node := MeshInstance3D.new()
		node.mesh = disc
		node.position = Vector3(zone.center.x, WATER_LEVEL + 0.04, zone.center.y)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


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
