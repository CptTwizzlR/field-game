extends Node
## Stämningen i världen (Pace 9): ljus, färger och dimma som ger en övergiven känsla.
##
## Dimman och ljuset ändras mjukt efter var spelaren är: varje biom (och öppet hav)
## har en egen dimfärg och täthet i tabellen MOODS. Nära en ö blandas öns stämning
## in, ju närmare desto mer.

## fog = dimfärg, density = dimmans täthet, light = solens färg, energy = solens styrka.
const MOODS := {
	"sea": {"fog": Color(0.58, 0.62, 0.64), "density": 0.0028, "light": Color(1.0, 0.93, 0.82), "energy": 0.8},
	"grass": {"fog": Color(0.62, 0.66, 0.6), "density": 0.0035, "light": Color(1.0, 0.94, 0.82), "energy": 0.85},
	"desert": {"fog": Color(0.78, 0.69, 0.52), "density": 0.006, "light": Color(1.0, 0.88, 0.7), "energy": 0.8},
	"swamp": {"fog": Color(0.42, 0.48, 0.36), "density": 0.014, "light": Color(0.85, 0.9, 0.7), "energy": 0.6},
	"snow": {"fog": Color(0.8, 0.83, 0.87), "density": 0.008, "light": Color(0.92, 0.95, 1.0), "energy": 0.72},
	"mountain": {"fog": Color(0.64, 0.67, 0.72), "density": 0.0045, "light": Color(0.95, 0.95, 0.95), "energy": 0.8},
	"volcano": {"fog": Color(0.5, 0.36, 0.3), "density": 0.01, "light": Color(1.0, 0.7, 0.5), "energy": 0.7},
}
const BLEND_SPEED := 0.6     ## Hur snabbt stämningen glider över (per sekund)
const INFLUENCE := 1.6       ## Hur långt ut från en ö dess stämning märks (gånger radien)

var environment: Environment
var sun: DirectionalLight3D
var world: Node
var player: Node3D

var _target := {}
var _check_timer := 0.0


func _ready() -> void:
	_target = MOODS.sea.duplicate()
	_apply(_target, 1.0)


func _process(delta: float) -> void:
	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = 0.4
		_target = _mood_at(player.global_position if player else Vector3.ZERO)
	_apply(_target, 1.0 - exp(-BLEND_SPEED * delta))


## Stämningen i en punkt: öppet hav, blandat med närmaste ös biom.
func _mood_at(pos: Vector3) -> Dictionary:
	var mood: Dictionary = MOODS.sea.duplicate()
	if world == null:
		return mood
	var best_w := 0.0
	var best_biome := ""
	for island in world.islands:
		var d := Vector2(pos.x, pos.z).distance_to(island.center)
		var reach: float = island.radius * INFLUENCE + 30.0
		var w := clampf(1.0 - (d - island.radius) / (reach - island.radius), 0.0, 1.0)
		if w > best_w:
			best_w = w
			best_biome = island.biome
	if best_biome != "":
		mood = _mix(mood, MOODS[best_biome], best_w)
	return mood


func _mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"fog": (a.fog as Color).lerp(b.fog, t),
		"density": lerpf(a.density, b.density, t),
		"light": (a.light as Color).lerp(b.light, t),
		"energy": lerpf(a.energy, b.energy, t),
	}


func _apply(mood: Dictionary, t: float) -> void:
	if environment == null:
		return
	environment.fog_light_color = environment.fog_light_color.lerp(mood.fog, t)
	environment.fog_density = lerpf(environment.fog_density, mood.density, t)
	var sky_mat := environment.sky.sky_material as ProceduralSkyMaterial
	if sky_mat:
		# Horisonten tar dimmans färg så att havet smälter ihop med himlen
		sky_mat.sky_horizon_color = environment.fog_light_color
		sky_mat.ground_horizon_color = environment.fog_light_color
		sky_mat.ground_bottom_color = environment.fog_light_color.darkened(0.3)
	if sun:
		sun.light_color = sun.light_color.lerp(mood.light, t)
		sun.light_energy = lerpf(sun.light_energy, mood.energy, t)
