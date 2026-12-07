extends Node
## Stämningen i världen (Pace 9): ljus, färger och dimma som ger en övergiven känsla.
##
## Avståndsdimma (som i Valheim): klar sikt närmast skeppet, sedan tätnar dimman
## så att det långt bort försvinner i ett ljust dis. Värdena står i FOG.
##
## Dimmans färg och ljuset ändras mjukt efter var spelaren är: varje biom (och öppet hav)
## har en egen dimfärg i tabellen MOODS, och de blandas efter hur mycket av varje
## biom som finns där spelaren är.

## Grundvärden för avståndsdimman (varje biom har sina egna begin/end i MOODS):
## klar sikt fram till `begin` meter, helt tät vid `end` meter.
## `curve` > 1 håller sikten klar längre och tätnar sedan snabbare.
## `sky_affect` = hur mycket himlen tonas in mot dimman (1 = helt vid horisonten).
const FOG := {"begin": 120.0, "end": WorldScale.FOG_END, "curve": 1.0, "sky_affect": 1.0}
## Kameran uppifrån (Pace 15/18): dimman räknas från kamerans avstånd till skeppet, så att
## marken runt skeppet är klar och bildens kanter tonar i dis. Hur långt ut den börjar och
## blir tät står i CAMERA-tabellen i follow_camera.gd (fog_begin_close/far, fog_end) och
## växer med zoomen, upp till WorldScale.VIEW_MAX.
const CAMERA := preload("res://scripts/follow_camera.gd").CAMERA

## fog = dimfärg, begin/end = var dimman börjar och blir helt tät (m, högst WorldScale.FOG_END),
## light = solens färg, energy = solens styrka. Tät dimma i träsket och snön,
## lätt på havet och i öknen.
const MOODS := {
	"sea": {"fog": Color(0.58, 0.62, 0.64), "begin": 150.0, "end": WorldScale.FOG_END, "light": Color(1.0, 0.93, 0.82), "energy": 0.8},
	"grass": {"fog": Color(0.62, 0.66, 0.6), "begin": 120.0, "end": 330.0, "light": Color(1.0, 0.94, 0.82), "energy": 0.85},
	"desert": {"fog": Color(0.78, 0.69, 0.52), "begin": 140.0, "end": 340.0, "light": Color(1.0, 0.88, 0.7), "energy": 0.8},
	"swamp": {"fog": Color(0.42, 0.48, 0.36), "begin": 40.0, "end": 170.0, "light": Color(0.85, 0.9, 0.7), "energy": 0.6},
	"snow": {"fog": Color(0.8, 0.83, 0.87), "begin": 60.0, "end": 220.0, "light": Color(0.92, 0.95, 1.0), "energy": 0.72},
	"mountain": {"fog": Color(0.64, 0.67, 0.72), "begin": 110.0, "end": 300.0, "light": Color(0.95, 0.95, 0.95), "energy": 0.8},
	"volcano": {"fog": Color(0.5, 0.36, 0.3), "begin": 70.0, "end": 240.0, "light": Color(1.0, 0.7, 0.5), "energy": 0.7},
}
const BLEND_SPEED := 0.6     ## Hur snabbt stämningen glider över (per sekund)

var environment: Environment
var sun: DirectionalLight3D
var world: Node
var player: Node3D
var camera_rig: Node3D  ## FollowCamera (för hur långt ut man har zoomat)

var _target := {}
var _thickness := 1.0  # 1 = öppet hav, lägre = tätare dimma (träsk, snö …)
var _check_timer := 0.0


func _ready() -> void:
	_target = MOODS.sea.duplicate()
	if environment:
		environment.fog_enabled = true
		environment.fog_mode = Environment.FOG_MODE_DEPTH
		environment.fog_density = 1.0
		environment.fog_depth_begin = FOG.begin
		environment.fog_depth_end = FOG.end
		environment.fog_depth_curve = FOG.curve
		environment.fog_sky_affect = FOG.sky_affect
	_apply(_target, 1.0)


func _process(delta: float) -> void:
	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = 0.4
		_target = _mood_at(player.global_position if player else Vector3.ZERO)
	_apply(_target, 1.0 - exp(-BLEND_SPEED * delta))


## Stämningen i en punkt: biomernas stämningar blandade efter hur mycket av varje
## som finns där. Ute på vattnet blandas havets stämning in.
func _mood_at(pos: Vector3) -> Dictionary:
	if world == null:
		return MOODS.sea.duplicate()
	var w: PackedFloat32Array = world.biome_weights(pos.x, pos.z)
	var mood: Dictionary = MOODS[world.BIOME_KEYS[0]].duplicate()
	var acc := w[0]
	for i in range(1, w.size()):
		if w[i] > 0.001:
			acc += w[i]
			mood = _mix(mood, MOODS[world.BIOME_KEYS[i]], w[i] / acc)
	# Ute på öppet vatten tar havets stämning över
	var sea := 1.0 - smoothstep(-3.0, 0.0, world.height_at(pos.x, pos.z))
	mood = _mix(mood, MOODS.sea, sea * 0.7)
	return _clear_fog(mood, clear_at(Vector2(pos.x, pos.z)))


## Hur mycket Drömmarens dimma har lättat i en punkt (Pace 25 steg 5), 0–1: nära en tänd
## fyr, och i ett helt område när alla dess fyrar är tända.
func clear_at(p: Vector2) -> float:
	var lh = get_tree().get_first_node_in_group("lighthouses") if is_inside_tree() else null
	if lh == null:
		return 0.0
	var clear := 0.0
	for id in Game.lighthouses_lit:
		if lh.spots.has(id):
			var d: float = p.distance_to(lh.spots[id])
			clear = maxf(clear, Balance.FOG_CLEAR_AMOUNT * (1.0 - smoothstep(Balance.FOG_CLEAR_RADIUS.x, Balance.FOG_CLEAR_RADIUS.y, d)))
	var area: String = lh.area_at(p)
	if lh.area_lit(area):
		clear = maxf(clear, Balance.FOG_AREA_CLEAR)
	return clear


## Lättad dimma: når längre bort och blir ljusare och varmare, solen lite starkare.
func _clear_fog(mood: Dictionary, clear: float) -> Dictionary:
	if clear <= 0.0:
		return mood
	var m := mood.duplicate()
	m.begin = mood.begin * lerpf(1.0, Balance.FOG_CLEAR_END, clear)
	m.end = mood.end * lerpf(1.0, Balance.FOG_CLEAR_END, clear)
	m.fog = (mood.fog as Color).lerp(Color(0.86, 0.86, 0.8), clear * 0.5)
	m.energy = mood.energy + 0.12 * clear
	return m


func _mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"fog": (a.fog as Color).lerp(b.fog, t),
		"begin": lerpf(a.begin, b.begin, t),
		"end": lerpf(a.end, b.end, t),
		"light": (a.light as Color).lerp(b.light, t),
		"energy": lerpf(a.energy, b.energy, t),
	}


## Dimmans avstånd efter kamerans avstånd till skeppet (uppdateras varje bildruta, så
## att den följer zoom och tilt direkt) och biomens täthet.
func _apply_fog_distance() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or player == null or environment == null:
		return
	var dist := cam.global_position.distance_to(player.global_position)
	var zoom: float = camera_rig.zoom_amount() if camera_rig else 0.0
	var begin: float = lerpf(CAMERA.fog_begin_close, CAMERA.fog_begin_far, zoom)
	var soft := lerpf(0.55, 1.0, _thickness)  # tätare biomer drar in dimman, men inte över skeppet
	# Inzoomat är kameran så nära att avståndet ensamt ger dimma bara några meter bort –
	# därför ett minsta avstånd (tätare biomer drar in det lite)
	var fog_begin := maxf(dist * begin, CAMERA.fog_begin_min) * lerpf(0.85, 1.0, _thickness)
	environment.fog_depth_begin = fog_begin
	var end := maxf(dist * (begin + (CAMERA.fog_end - begin) * soft), CAMERA.fog_end_min * soft)
	end = minf(maxf(end, fog_begin + 10.0), WorldScale.VIEW_MAX)
	environment.fog_depth_end = end
	# Bortom tät dimma finns inget att se – ritavståndet följer dimman (sparar mycket utzoomat
	# och närmare in, där bara det som syns ritas)
	cam.far = end + 40.0


func _apply(mood: Dictionary, t: float) -> void:
	if environment == null:
		return
	environment.fog_light_color = environment.fog_light_color.lerp(mood.fog, t)
	# Hur tät biomens dimma är jämfört med havet (1 = havet, lägre = tätare), mjukt blandad
	var thickness: float = mood.end / WorldScale.FOG_END
	_thickness = lerpf(_thickness, thickness, t)
	_apply_fog_distance()
	var sky_mat := environment.sky.sky_material as ProceduralSkyMaterial
	if sky_mat:
		# Horisonten tar dimmans färg så att havet smälter ihop med himlen
		sky_mat.sky_horizon_color = environment.fog_light_color
		sky_mat.ground_horizon_color = environment.fog_light_color
		sky_mat.ground_bottom_color = environment.fog_light_color.darkened(0.3)
	if sun:
		sun.light_color = sun.light_color.lerp(mood.light, t)
		sun.light_energy = lerpf(sun.light_energy, mood.energy, t)
