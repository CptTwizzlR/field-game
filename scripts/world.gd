extends Node3D
## Världen: sammanhängande landmassor, terräng, havsbotten, vatten och kanter (Pace 9).
##
## Landet tas fram med brus (ingen lista med öar): ett lågfrekvent "kontinentbrus"
## avgör var det är land och hav, vilket ger stora landmassor med oregelbundna
## kuster – vikar, uddar och sund. Floder/kanaler och insjöar skärs ut ur landet.
## Runt världskanten är det alltid hav.
##
## Terrängen byggs i bitar (chunks) om CHUNK_SIZE × CHUNK_SIZE meter, med
## WorldScale.TERRAIN_SPACING meter mellan punkterna. Bara bitar med land byggs.
## Bitarna närmast hamnen byggs direkt, resten några i taget per bildruta.
##
## Andra skript frågar världen om markhöjd med height_at(x, z).

signal terrain_ready  ## Alla terrängbitar är byggda

const WATER_LEVEL := 0.0
const SEABED := -4.0         ## Havsbottnens djup
const LAND_HEIGHT := 1.0     ## Grundhöjd på land
const CHUNK_SIZE := 64.0     ## Bitarnas storlek i meter
const BUILD_BUDGET_USEC := 6000  ## Högst så här mycket tid per bildruta går åt till att bygga terräng
## Terrängbitar ritas så långt man kan se helt utzoomad (kamerans far-plan klipper närmare
## in). Avståndet räknas till bitens mitt, så en halv diagonal läggs till – annars
## försvinner bitar vars närmaste kant fortfarande syns.
const VIEW_DISTANCE := WorldScale.VIEW_MAX + CHUNK_SIZE * 0.71

## Landmassorna
const LAND_THRESHOLD := 0.02    ## Högre = mindre land
const COAST_WIDTH := 0.09       ## Hur bred stranden är (i brusvärde)
const EDGE_OCEAN := 0.78        ## Från hur långt ut (andel av halva världen) det blir hav vid kanten
const RIVER_WIDTH := 0.02       ## Bredden på flodernas djupa mitt (i brusvärde)
const RIVER_BANK := 0.08        ## Hur långt ut bankerna sträcker sig – flacka så att man kan köra upp
const RIVER_DEPTH := -1.3       ## Flodernas djup – djupt nog att segla, grunt nog att köra upp ur
const LAKE_LEVEL := 0.6         ## Där insjöbruset är över det här blir det insjö
const LAKE_BANK := 0.22         ## Hur långt ut insjöns strand sträcker sig (i brusvärde)
const LAKE_DEPTH := -1.8

## Var hamnen ska ligga: närmaste strand söder om HOME.
const HOME := Vector2(0, 40)
const HOME_LAND_RADIUS := 230.0     ## Runt hemmet är det garanterat land …
const HOME_SEA := Vector2(0, -160)  ## … och söder om det garanterat hav, så att hamnen får en kust

## Hamnön (Pace 20): en egen, ganska liten ö ute i havet utanför fastlandets kust (åt -Z från
## hemmet) – ett medvetet undantag
## från att resten av världen är sammanhängande land. Ändra här för att flytta eller ändra den.
## center = öns mitt
## radius = avstånd (m) från mitten till stranden (i snitt)
## shape  = hur oregelbunden kusten är (0 = rund, 0,25 = några vikar och uddar)
## slope  = hur fort marken sluttar mot vattnet (lägre = flackare strand och grundare vatten
##          runt ön; fastlandets kuster är ungefär lika flacka)
## blend  = hur långt ut (m) öns form gäller – därutanför tar den vanliga världen över, så att
##          sundet till fastlandet (ca 45 m, ca 10 s i startfarten) förblir öppet vatten
## Hamnplattan: plan mark där skeppet startar, strax innanför hamnen på ön.
## inland = hur långt in från stranden hamnen ligger (m), back = hur mycket längre in plattans
## mitt ligger (så att bryggan når ut i vattnet), height = markhöjden,
## inner/outer = helt plant inom / övergång ut till (m).
const HARBOR_PAD := {"inland": 2.0, "back": 4.0, "height": 0.6, "inner": 4.0, "outer": 8.0}
const HOME_ISLAND := {"center": Vector2(0, -124), "radius": 25.0, "shape": 0.25, "slope": 0.008, "blend": 58.0}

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
	"road": {"name": "Gammal väg", "grip": 1.1, "speed": 1.05, "turn": 1.0, "drag": 0.8},
}
const ROAD_COLOR := Color(0.42, 0.36, 0.27)  ## Gamla vägar (jord och grus)

## Biomer: färger (strand, land, högt upp). Ordningen i BIOME_KEYS används för vikterna.
const BIOME_KEYS := ["grass", "desert", "swamp", "snow", "mountain", "volcano"]
const BIOMES := {
	"grass": {"name": "Gräs", "beach": Color(0.78, 0.7, 0.5), "land": Color(0.35, 0.55, 0.25),
			"high": Color(0.3, 0.46, 0.22)},
	"desert": {"name": "Öken", "beach": Color(0.8, 0.7, 0.5), "land": Color(0.78, 0.62, 0.38),
			"high": Color(0.7, 0.5, 0.3)},
	"swamp": {"name": "Träsk", "beach": Color(0.38, 0.34, 0.22), "land": Color(0.3, 0.34, 0.18),
			"high": Color(0.24, 0.3, 0.15)},
	"snow": {"name": "Snö", "beach": Color(0.55, 0.56, 0.58), "land": Color(0.74, 0.77, 0.82),
			"high": Color(0.86, 0.88, 0.92)},
	"mountain": {"name": "Berg", "beach": Color(0.62, 0.6, 0.54), "land": Color(0.45, 0.47, 0.38),
			"high": Color(0.52, 0.5, 0.48)},
	"volcano": {"name": "Vulkan", "beach": Color(0.3, 0.28, 0.27), "land": Color(0.22, 0.2, 0.2),
			"high": Color(0.36, 0.31, 0.29)},
}
const LAVA_COLOR := Color(1.0, 0.38, 0.06)
const VOLCANO_COUNT := 3
## Landskapets former per biom (höjder i meter)
const INLAND_RAMP := 0.12       ## Hur långt in från kusten formerna växer fram (i brusvärde)
const HILL_HEIGHT := 3.5        ## Gräs: kullar
const DUNE_HEIGHT := 5.0        ## Öken: sanddyner
const SNOW_PEAK := 20.0         ## Snö: toppar
const MOUNTAIN_PEAK := 28.0     ## Berg: toppar
const VOLCANO_HEIGHT := 28.0    ## Vulkan: konens höjd
const CRATER_RADIUS := 32.0
const LAVA_RADIUS := 16.0       ## Lavan i kraterns botten
const SNOW_CAP_HEIGHT := 18.0   ## Snö på bergstoppar över den här höjden
const VOLCANO_RADIUS := 170.0     ## Hur stort område runt en vulkan som är vulkanbiom
const HOME_GRASS_RADIUS := 260.0  ## Runt hamnen är det gräs

## Vattentyper: hur vattnet påverkar skeppet. 1.0 = som vanligt.
const WATER_TYPES := {
	"light": {"name": "Vatten", "speed": 1.0, "drag": 1.0, "turn": 1.0, "grip": 1.0},
	"heavy": {"name": "Tjockt vatten", "speed": 0.55, "drag": 2.5, "turn": 0.6, "grip": 1.6},
}
const HEAVY_WATER_COLOR := Color(0.33, 0.32, 0.16, 0.8)
const SWAMP_WATER_BOTTOM := Color(0.2, 0.22, 0.1)  ## Grumlig botten i träskvatten
const HEAVY_PATCHES := 8  ## Fläckar med tjockt vatten

## Gamla vägar (settlements.gd) – sätts innan terrängen byggs, så att marken får vägfärg.
var roads: Node = null
## Kvar för andra skript som letar efter öar (tom – landet är sammanhängande nu).
var islands: Array[Dictionary] = []
## Områden med tjockt vatten: mitt (x, z) och radie.
var heavy_water: Array[Dictionary] = []

var _continent := FastNoiseLite.new()  # land eller hav
var _river := FastNoiseLite.new()      # floder/kanaler
var _lake := FastNoiseLite.new()       # insjöar
var _detail := FastNoiseLite.new()     # små gupp
var _temp := FastNoiseLite.new()       # temperatur: kallt = snö, varmt = öken
var _moist := FastNoiseLite.new()      # fuktighet: blött = träsk, torrt = öken
var _mount := FastNoiseLite.new()      # var bergsområdena ligger
var _hills := FastNoiseLite.new()      # gräsets kullar
var _dunes := FastNoiseLite.new()      # ökenns sanddyner
var _peaks := FastNoiseLite.new()      # bergens och snöns toppar
## Vulkanernas mittpunkter (på land, långt från hamnen).
var volcanoes: Array[Vector2] = []
var _chunk_count := 0
var _queue: Array[Vector2] = []        # bitar som väntar på att byggas
var _terrain_mat: StandardMaterial3D


func _init() -> void:
	_continent.seed = 9
	_continent.frequency = 0.0011
	_continent.fractal_octaves = 5
	_continent.fractal_gain = 0.5
	_river.seed = 21
	_river.frequency = 0.0022
	_river.fractal_octaves = 2
	_lake.seed = 33
	_lake.frequency = 0.006
	_detail.seed = 7
	_detail.frequency = 0.08
	_temp.seed = 101
	_temp.frequency = 0.0013
	_moist.seed = 202
	_moist.frequency = 0.0016
	_mount.seed = 303
	_mount.frequency = 0.0019
	_hills.seed = 404
	_hills.frequency = 0.011
	_hills.fractal_octaves = 2
	_dunes.seed = 505
	_dunes.frequency = 0.011
	_dunes.fractal_octaves = 2
	_dunes.domain_warp_enabled = true      # böjda, naturliga dynryggar
	_dunes.domain_warp_amplitude = 25.0
	_peaks.seed = 606
	_peaks.frequency = 0.006
	_peaks.fractal_octaves = 4
	_place_volcanoes()
	_place_heavy_water()


func _ready() -> void:
	add_to_group("world")
	_terrain_mat = StandardMaterial3D.new()
	_terrain_mat.vertex_color_use_as_albedo = true
	_terrain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_terrain_mat.roughness = 0.95
	_queue_chunks()
	_build_queued(INF, 300.0)  # bitarna nära hamnen direkt
	_add_lava()
	_add_seabed()
	_add_water()
	_add_bounds()


func _process(_delta: float) -> void:
	if _queue.is_empty():
		return
	# Resten några åt gången: bygg så länge det ryms inom tidsbudgeten, så att spelet inte hackar
	var start := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - start < BUILD_BUDGET_USEC:
		_build_queued(1, INF)
	if _queue.is_empty():
		terrain_ready.emit()


## Bygger alla bitar som är kvar direkt (används av tester och verktyg).
func build_all_now() -> void:
	_build_queued(INF, INF)


# --- Höjd ---------------------------------------------------------------------

## "Hur mycket land" i en punkt: > 0 är land, < 0 är hav.
func land_value(x: float, z: float) -> float:
	var v := _continent.get_noise_2d(x, z) - LAND_THRESHOLD
	# Hav runt världskanten
	var edge := maxf(absf(x), absf(z)) / WorldScale.world_limit()
	v -= smoothstep(EDGE_OCEAN, 0.97, edge) * 0.8
	# Land runt hemmet och hav söder om det, så att hamnen får en strand
	v += (1.0 - smoothstep(HOME_LAND_RADIUS * 0.4, HOME_LAND_RADIUS, Vector2(x, z).distance_to(HOME))) * 0.35
	v -= (1.0 - smoothstep(60.0, 170.0, Vector2(x, z).distance_to(HOME_SEA))) * 0.6
	# Hamnön: nära ön ersätts landet av öns egen, jämnt sluttande form
	var d := Vector2(x, z).distance_to(HOME_ISLAND.center)
	if d < HOME_ISLAND.blend:
		var island_v: float = (island_radius_toward(x, z) - d) * HOME_ISLAND.slope
		v = lerpf(v, island_v, 1.0 - smoothstep(HOME_ISLAND.blend * 0.7, HOME_ISLAND.blend, d))
	return v


## Öns strandradie åt hållet mot (x, z): varierar runt om (några vikar och uddar), så att
## ön inte blir en rund platta. `shape` i HOME_ISLAND = hur mycket den varierar.
func island_radius_toward(x: float, z: float) -> float:
	var a := (Vector2(x, z) - HOME_ISLAND.center).angle()
	var n := 0.5 * sin(3.0 * a + 1.3) + 0.3 * sin(5.0 * a + 0.4) + 0.2 * sin(2.0 * a + 2.2)
	return HOME_ISLAND.radius * (1.0 + HOME_ISLAND.shape * n)


## Hur mycket av hamnön som finns i en punkt: 1 på ön, 0 en bit ut i vattnet.
func island_amount(x: float, z: float) -> float:
	var r: float = HOME_ISLAND.radius
	return 1.0 - smoothstep(r, r + 20.0, Vector2(x, z).distance_to(HOME_ISLAND.center))


## true om punkten ligger på (eller strax intill) hamnön.
func on_home_island(x: float, z: float, margin: float = 0.0) -> bool:
	return Vector2(x, z).distance_to(HOME_ISLAND.center) < HOME_ISLAND.radius + margin


## Markens höjd i en punkt.
func height_at(x: float, z: float) -> float:
	var v := land_value(x, z)
	if v < -COAST_WIDTH:
		return SEABED  # öppet hav
	var land := smoothstep(-COAST_WIDTH, COAST_WIDTH * 0.25, v)  # 0 = hav, 1 = land
	var h := lerpf(SEABED, LAND_HEIGHT, land)
	h += _detail.get_noise_2d(x, z) * 0.25 * land
	if land > 0.0:
		# Biomernas form växer fram en bit in från kusten, så att stränderna är flacka
		var inland := smoothstep(0.0, INLAND_RAMP, v)
		if inland > 0.0:
			h += _biome_shape(x, z, inland)
		h = _carve_water(x, z, h, land)
	# Hamnplattan på ön: plan mark runt hamnen så att skeppet står still vid start
	var pad := Vector2(x, z).distance_to(island_harbor_pos() - _toward_mainland() * HARBOR_PAD.back)
	if pad < HARBOR_PAD.outer:
		h = lerpf(HARBOR_PAD.height, h, smoothstep(HARBOR_PAD.inner, HARBOR_PAD.outer, pad))
	return h


## Biomernas form: varje biom har sin egen sorts "vågor" i landskapet, och de
## blandas efter hur mycket av varje biom som finns i punkten. `inland` = 0 vid
## kusten, 1 en bit in på land.
func _biome_shape(x: float, z: float, inland: float) -> float:
	var w := biome_weights(x, z)
	var h := 0.0
	if w[0] > 0.01:  # gräs: mjuka kullar
		h += w[0] * (_hills.get_noise_2d(x, z) + 1.0) * 0.5 * HILL_HEIGHT * inland
	if w[1] > 0.01:  # öken: stora böljande sanddyner (ryggar med rundade toppar)
		var n := _dunes.get_noise_2d(x, z)
		var dune := 1.0 - sqrt(n * n + 0.05)  # som 1 - |n| men utan vass topp
		h += w[1] * dune * dune * DUNE_HEIGHT * inland
	if w[2] > 0.01:  # träsk: platt och lågt, med vattenpölar
		h += w[2] * (-0.55 + _detail.get_noise_2d(x * 0.4, z * 0.4) * 0.9) * inland
	if w[3] > 0.01 or w[4] > 0.01:  # snö och berg: höga toppar
		var peaks := pow((_peaks.get_noise_2d(x, z) + 1.0) * 0.5, 1.6)
		h += (w[3] * SNOW_PEAK + w[4] * MOUNTAIN_PEAK) * peaks * inland
	if w[5] > 0.01:  # vulkan: en kon med krater
		h += w[5] * _volcano_shape(x, z) * inland
	return h


## Vulkanens kon (ca VOLCANO_HEIGHT hög) med en krater i toppen där lavan ligger.
func _volcano_shape(x: float, z: float) -> float:
	var d := INF
	for v in volcanoes:
		d = minf(d, Vector2(x, z).distance_to(v))
	var cone := pow(1.0 - smoothstep(0.0, VOLCANO_RADIUS * 0.9, d), 1.3) * VOLCANO_HEIGHT
	var crater := (1.0 - smoothstep(LAVA_RADIUS, CRATER_RADIUS, d)) * VOLCANO_HEIGHT * 0.45
	return cone - crater


## Skär ut floder/kanaler och insjöar i landet (men inte vid hamnen eller uppe i bergen).
func _carve_water(x: float, z: float, h: float, land: float) -> float:
	land *= smoothstep(140.0, 260.0, Vector2(x, z).distance_to(HOME))
	land *= 1.0 - island_amount(x, z)  # inga floder eller insjöar på hamnön
	land *= 1.0 - smoothstep(3.0, 7.0, h)  # floderna tar slut där landet blir högt
	if land <= 0.0:
		return h
	var river := absf(_river.get_noise_2d(x, z))
	var river_t := (1.0 - smoothstep(RIVER_WIDTH, RIVER_BANK, river)) * land
	h = lerpf(h, RIVER_DEPTH, river_t)
	var lake := _lake.get_noise_2d(x + 500.0, z)
	var lake_t := smoothstep(LAKE_LEVEL - LAKE_BANK, LAKE_LEVEL + 0.04, lake) * land
	return lerpf(h, LAKE_DEPTH, lake_t)


## Hur mycket av varje biom som finns i en punkt (samma ordning som BIOME_KEYS),
## summan är 1. Biomerna är stora regioner med mjuka övergångar emellan.
func biome_weights(x: float, z: float) -> PackedFloat32Array:
	var t := _temp.get_noise_2d(x, z) * 1.6       # temperatur
	var m := _moist.get_noise_2d(x, z) * 1.6      # fuktighet
	var mo := _mount.get_noise_2d(x, z) * 1.6     # bergighet
	var snow := smoothstep(-0.25, -0.45, t)
	var desert := smoothstep(0.2, 0.4, t) * smoothstep(0.1, -0.1, m)
	var swamp := smoothstep(0.2, 0.4, m) * (1.0 - snow) * (1.0 - desert)
	var mountain := smoothstep(0.18, 0.38, mo) * (1.0 - swamp) * (1.0 - desert)
	var volcano := 0.0
	for v in volcanoes:
		volcano = maxf(volcano, 1.0 - smoothstep(VOLCANO_RADIUS * 0.55, VOLCANO_RADIUS, Vector2(x, z).distance_to(v)))
	# Runt hamnen är det gräs
	var home := smoothstep(HOME_GRASS_RADIUS * 0.6, HOME_GRASS_RADIUS, Vector2(x, z).distance_to(HOME))
	home *= 1.0 - island_amount(x, z)  # hamnön är alltid gräs
	var w := PackedFloat32Array([0.0, desert * home, swamp * home, snow * home, mountain * home, volcano])
	# Vulkanen tar över sitt område helt
	for i in range(1, 5):
		w[i] *= 1.0 - volcano
	var sum := w[1] + w[2] + w[3] + w[4] + w[5]
	if sum > 1.0:
		for i in range(1, 6):
			w[i] /= sum
		sum = 1.0
	w[0] = 1.0 - sum  # resten är gräs
	return w


## Vilken biom som gäller i en punkt (den största), eller "sea" i vattnet.
func biome_at(x: float, z: float) -> String:
	if height_at(x, z) <= -0.6:
		return "sea"
	var w := biome_weights(x, z)
	var best := 0
	for i in range(1, w.size()):
		if w[i] > w[best]:
			best = i
	return BIOME_KEYS[best]


## Vilket underlag (nyckel i SURFACES) som gäller i en punkt på land.
## Stranden räknas som sand, utom i biomer med egen strand (träsk, snö, berg, vulkan).
func surface_at(x: float, z: float) -> String:
	if roads and roads.road_distance(x, z) < roads.ROAD_WIDTH and height_at(x, z) > 0.3:
		return "road"
	var biome := biome_at(x, z)
	if biome == "sea":
		return "sand"  # grund botten
	if biome in ["grass", "desert"] and height_at(x, z) < 0.6:
		return "sand"
	return biome


## Vilket slags vatten (nyckel i WATER_TYPES) som gäller i en punkt.
## Floder och insjöar i träskområden är tjocka, liksom fläckarna ute till havs.
func water_at(x: float, z: float) -> String:
	for zone in heavy_water:
		if Vector2(x, z).distance_to(zone.center) < zone.radius:
			return "heavy"
	if land_value(x, z) > 0.0 and biome_weights(x, z)[2] > 0.5:
		return "heavy"  # träskvatten
	return "light"


## Lutningen (i grader) i en punkt.
func slope_at(x: float, z: float) -> float:
	var gx := (height_at(x + 1.0, z) - height_at(x - 1.0, z)) / 2.0
	var gz := (height_at(x, z + 1.0) - height_at(x, z - 1.0)) / 2.0
	return rad_to_deg(atan(sqrt(gx * gx + gz * gz)))


## true om skeppet kan stå här: inte i lava och inte i en brant sluttning.
func is_good_spot(x: float, z: float, max_slope: float = 20.0) -> bool:
	return not is_lava(x, z) and slope_at(x, z) < max_slope


## true om punkten ligger i en vulkans lavakrater.
func is_lava(x: float, z: float) -> bool:
	for v in volcanoes:
		if Vector2(x, z).distance_to(v) < LAVA_RADIUS:
			return true
	return false


## Vulkanerna: på land, långt från hamnen och från varandra.
func _place_volcanoes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 666
	var limit := WorldScale.world_limit() * EDGE_OCEAN - VOLCANO_RADIUS * 0.5
	for attempt in 3000:
		if volcanoes.size() >= VOLCANO_COUNT:
			break
		var p := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
		if p.distance_to(HOME) < 600.0 or land_value(p.x, p.y) < 0.12:
			continue
		var ok := true
		for v in volcanoes:
			if p.distance_to(v) < VOLCANO_RADIUS * 3.0:
				ok = false
		if ok:
			volcanoes.append(p)


## En slumpad punkt på land (höjd minst min_height), eller Vector2.INF om ingen hittas.
func random_land_point(rng: RandomNumberGenerator, min_height: float = 0.7) -> Vector2:
	var limit := WorldScale.world_limit() * EDGE_OCEAN
	for attempt in 200:
		var p := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
		if height_at(p.x, p.y) >= min_height and is_good_spot(p.x, p.y) and not on_home_island(p.x, p.y, 10.0):
			return p  # hamnön är reserverad för hamnen
	return Vector2.INF


## Hamnens plats på ön: på öns strand mot sundet och fastlandet, en bit upp på land.
func island_harbor_pos() -> Vector2:
	var c: Vector2 = HOME_ISLAND.center
	var dir := _toward_mainland()
	var r := island_radius_toward(c.x + dir.x, c.y + dir.y)  # öns radie åt det hållet
	return c + dir * (r - HARBOR_PAD.inland)


## Riktningen från ön mot fastlandet (hemmet).
func _toward_mainland() -> Vector2:
	return (HOME - HOME_ISLAND.center).normalized()


## Strandkanten: går från `from` i riktningen `dir` tills land blir hav.
func find_shore(from: Vector2, dir: Vector2) -> Vector2:
	var p := from
	for i in 2000:
		if height_at(p.x, p.y) < WATER_LEVEL:
			return p
		p += dir.normalized() * 0.5
	return from


func _place_heavy_water() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var limit := WorldScale.world_limit() - 150.0
	var tries := 0
	while heavy_water.size() < HEAVY_PATCHES and tries < 2000:
		tries += 1
		var c := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
		var r := rng.randf_range(40.0, 90.0)
		if c.distance_to(HOME_SEA) < 220.0 + r or height_at(c.x, c.y) > -1.0:
			continue  # i vattnet, och inte nära hamnen
		heavy_water.append({"center": c, "radius": r})


# --- Terräng i bitar ------------------------------------------------------------

## Lägger alla bitar som kan innehålla land i kön, närmast hemmet först.
func _queue_chunks() -> void:
	var count := int(ceil(WorldScale.WORLD_SIZE / CHUNK_SIZE))
	var start := -count * CHUNK_SIZE / 2.0
	for cz in count:
		for cx in count:
			var origin := Vector2(start + cx * CHUNK_SIZE, start + cz * CHUNK_SIZE)
			if _chunk_has_land(origin):
				_queue.append(origin)
	_queue.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_to(HOME) < b.distance_to(HOME))


## Snabb koll med ett glest rutnät om biten kan innehålla land.
func _chunk_has_land(origin: Vector2) -> bool:
	for zi in 9:
		for xi in 9:
			if land_value(origin.x + xi * CHUNK_SIZE / 8.0, origin.y + zi * CHUNK_SIZE / 8.0) > -COAST_WIDTH * 1.5:
				return true
	return false


## Bygger köade bitar: högst `max_count` stycken, och bara de inom `max_dist` från hemmet.
func _build_queued(max_count: float, max_dist: float) -> void:
	var built := 0
	while not _queue.is_empty() and built < max_count:
		var origin: Vector2 = _queue[0]
		if (origin + Vector2.ONE * CHUNK_SIZE / 2.0).distance_to(HOME) > max_dist:
			return
		_queue.pop_front()
		_build_chunk(origin)
		built += 1


func _build_chunk(origin: Vector2) -> void:
	var spacing := WorldScale.TERRAIN_SPACING
	var n := int(CHUNK_SIZE / spacing) + 1          # punkter per sida
	var b := n + 2                                   # med en kantpunkt runt om för normalerna
	var heights := PackedFloat32Array()
	heights.resize(b * b)
	for zi in b:
		for xi in b:
			heights[zi * b + xi] = height_at(origin.x + (xi - 1) * spacing, origin.y + (zi - 1) * spacing)

	# Vägbitar som går genom den här terrängbiten (oftast inga)
	var road_segs: Array = roads.segments_near(origin, CHUNK_SIZE, 4.0) if roads else []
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
			# Punktfärger tolkas som linjära av renderaren – omvandla från vanliga (sRGB) färger
			var c := biome_color(origin.x + xi * spacing, origin.y + zi * spacing, h)
			if not road_segs.is_empty() and h > 0.4:
				var rd: float = roads.road_distance(origin.x + xi * spacing, origin.y + zi * spacing, road_segs)
				c = c.lerp(ROAD_COLOR, 1.0 - smoothstep(roads.ROAD_WIDTH * 0.5, roads.ROAD_WIDTH * 1.6, rd))
			colors[i] = c.srgb_to_linear()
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
	mesh.surface_set_material(0, _terrain_mat)

	var body := StaticBody3D.new()
	body.name = "Chunk_%d_%d" % [int(origin.x), int(origin.y)]
	body.collision_layer = WorldScale.LAYER_SOLID | (1 << (WorldScale.LAYER_GROUND - 1))  # fast + mark
	body.position = Vector3(origin.x, 0, origin.y)
	# Nära: full upplösning. Långt bort: en grövre version med varannan punkt.
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = mesh
	mesh_node.visibility_range_end = WorldScale.TERRAIN_LOD_DISTANCE
	body.add_child(mesh_node)
	var far_node := MeshInstance3D.new()
	far_node.mesh = _coarse_mesh(verts, normals, colors, n)
	far_node.visibility_range_begin = WorldScale.TERRAIN_LOD_DISTANCE
	far_node.visibility_range_end = VIEW_DISTANCE  # rita inte land långt bort
	far_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # skuggor finns bara nära
	body.add_child(far_node)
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


## Grov version av en terrängbit: varannan punkt åt varje håll (kanterna är kvar, så
## att den passar ihop med grannarna). n = punkter per sida i den fina versionen.
func _coarse_mesh(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, n: int) -> ArrayMesh:
	var m := (n - 1) / 2 + 1
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var c := PackedColorArray()
	for zi in m:
		for xi in m:
			var i := (zi * 2) * n + xi * 2
			v.append(verts[i])
			nr.append(normals[i])
			c.append(colors[i])
	var idx := PackedInt32Array()
	for zi in m - 1:
		for xi in m - 1:
			var i := zi * m + xi
			idx.append_array([i, i + 1, i + m, i + 1, i + m + 1, i + m])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nr
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _terrain_mat)
	return mesh


## Markfärg i en punkt: biomernas färger blandade efter hur mycket av varje som finns där.
func biome_color(x: float, z: float, h: float) -> Color:
	if h < -0.6:
		# Botten: grumlig och mörk i träskvatten (syns genom vattnet), annars vanlig havsbotten
		var swamp := biome_weights(x, z)[2] if land_value(x, z) > 0.0 else 0.0
		return ground_color(h).lerp(SWAMP_WATER_BOTTOM, smoothstep(0.3, 0.6, swamp))
	if is_lava(x, z):
		return LAVA_COLOR
	var w := biome_weights(x, z)
	var c := Color(0, 0, 0)
	for i in w.size():
		if w[i] <= 0.001:
			continue
		var b: Dictionary = BIOMES[BIOME_KEYS[i]]
		var bc: Color = b.beach if h < 0.6 else (b.land as Color).lerp(b.high, clampf((h - 1.0) / 15.0, 0.0, 1.0))
		c += bc * w[i]
	if h > SNOW_CAP_HEIGHT:  # snö på de högsta topparna (men inte på vulkaner)
		var snow := clampf((h - SNOW_CAP_HEIGHT) / 5.0, 0.0, 0.9) * (1.0 - w[5])
		c = c.lerp(Color(0.88, 0.9, 0.94), snow)
	c.a = 1.0
	return c


static func ground_color(h: float) -> Color:
	if h > 0.6:
		return Color(0.35, 0.55, 0.25)  # gräs
	if h > -0.6:
		return Color(0.78, 0.7, 0.5)    # sand
	return Color(0.42, 0.4, 0.32).lerp(Color(0.25, 0.27, 0.25), clampf(-h / 4.0, 0.0, 1.0))


## Lysande lavayta i varje vulkans krater.
func _add_lava() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = LAVA_COLOR
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.3, 0.02)
	mat.emission_energy_multiplier = 2.5
	for v in volcanoes:
		var disc := CylinderMesh.new()
		disc.top_radius = LAVA_RADIUS
		disc.bottom_radius = LAVA_RADIUS
		disc.height = 0.05
		disc.radial_segments = 32
		disc.material = mat
		var node := MeshInstance3D.new()
		node.mesh = disc
		node.position = Vector3(v.x, height_at(v.x, v.y) + 0.3, v.y)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


# --- Havsbotten, vatten och kanter ------------------------------------------------

func _add_seabed() -> void:
	var size := WorldScale.WORLD_SIZE + 400.0
	var floor_body := StaticBody3D.new()
	floor_body.name = "Seabed"
	floor_body.collision_layer = WorldScale.LAYER_SOLID | (1 << (WorldScale.LAYER_GROUND - 1))
	floor_body.position = Vector3(0, SEABED - 1.0, 0)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(size, 2, size)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	var floor_mesh := MeshInstance3D.new()
	var floor_plane := PlaneMesh.new()
	floor_plane.size = Vector2(size, size)
	# Samma material som terrängen (fast utan vertexfärger), så att havsbotten ser likadan ut
	# under terrängbitarna som utanför dem när man ser den uppifrån genom vattnet.
	var mat := _terrain_mat.duplicate() as StandardMaterial3D
	mat.vertex_color_use_as_albedo = false
	# Terrängens punktfärger omvandlas med srgb_to_linear (se _build_chunk) – samma här,
	# annars blir botten utanför terrängbitarna ljusare (syns som rektanglar utzoomat)
	mat.albedo_color = ground_color(SEABED).srgb_to_linear()
	floor_plane.material = mat
	floor_mesh.mesh = floor_plane
	# En bit under terrängens lägsta punkt – annars flimrar de om varandra långt bort
	floor_mesh.position = Vector3(0, 0.75, 0)
	floor_body.add_child(floor_mesh)
	add_child(floor_body)


func _add_water() -> void:
	var water := MeshInstance3D.new()
	water.name = "Water"
	var plane := PlaneMesh.new()
	var size := WorldScale.WORLD_SIZE + 800.0
	plane.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.26, 0.3, 0.78)  # mörkt, grumligt vatten – botten syns svagt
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
		node.visibility_range_end = WorldScale.VIEW_MAX + zone.radius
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
