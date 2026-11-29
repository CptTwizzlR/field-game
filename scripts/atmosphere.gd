extends Node
## Stämningen i världen (Pace 9): ljus, färger och dimma som ger en övergiven känsla.
##
## Avståndsdimma (som i Valheim): klar sikt närmast skeppet, sedan tätnar dimman
## så att det långt bort försvinner i ett ljust dis. Värdena står i FOG.
##
## Dimmans färg och ljuset ändras mjukt efter var spelaren är: varje biom (och öppet hav)
## har en egen dimfärg i tabellen MOODS, och de blandas efter hur mycket av varje
## biom som finns där spelaren är.

## Avståndsdimman: klar sikt fram till `begin` meter, helt tät vid `end` meter.
## `curve` > 1 håller sikten klar längre och tätnar sedan snabbare.
## `sky_affect` = hur mycket himlen tonas in mot dimman (1 = helt vid horisonten).
const FOG := {"begin": 120.0, "end": WorldScale.FOG_END, "curve": 1.0, "sky_affect": 1.0}

## fog = dimfärg, light = solens färg, energy = solens styrka.
const MOODS := {
	"sea": {"fog": Color(0.58, 0.62, 0.64), "light": Color(1.0, 0.93, 0.82), "energy": 0.8},
	"grass": {"fog": Color(0.62, 0.66, 0.6), "light": Color(1.0, 0.94, 0.82), "energy": 0.85},
	"desert": {"fog": Color(0.78, 0.69, 0.52), "light": Color(1.0, 0.88, 0.7), "energy": 0.8},
	"swamp": {"fog": Color(0.42, 0.48, 0.36), "light": Color(0.85, 0.9, 0.7), "energy": 0.6},
	"snow": {"fog": Color(0.8, 0.83, 0.87), "light": Color(0.92, 0.95, 1.0), "energy": 0.72},
	"mountain": {"fog": Color(0.64, 0.67, 0.72), "light": Color(0.95, 0.95, 0.95), "energy": 0.8},
	"volcano": {"fog": Color(0.5, 0.36, 0.3), "light": Color(1.0, 0.7, 0.5), "energy": 0.7},
}
const BLEND_SPEED := 0.6     ## Hur snabbt stämningen glider över (per sekund)

var environment: Environment
var sun: DirectionalLight3D
var world: Node
var player: Node3D

var _target := {}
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
	return _mix(mood, MOODS.sea, sea * 0.7)


func _mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"fog": (a.fog as Color).lerp(b.fog, t),
		"light": (a.light as Color).lerp(b.light, t),
		"energy": lerpf(a.energy, b.energy, t),
	}


func _apply(mood: Dictionary, t: float) -> void:
	if environment == null:
		return
	environment.fog_light_color = environment.fog_light_color.lerp(mood.fog, t)
	var sky_mat := environment.sky.sky_material as ProceduralSkyMaterial
	if sky_mat:
		# Horisonten tar dimmans färg så att havet smälter ihop med himlen
		sky_mat.sky_horizon_color = environment.fog_light_color
		sky_mat.ground_horizon_color = environment.fog_light_color
		sky_mat.ground_bottom_color = environment.fog_light_color.darkened(0.3)
	if sun:
		sun.light_color = sun.light_color.lerp(mood.light, t)
		sun.light_energy = lerpf(sun.light_energy, mood.energy, t)
