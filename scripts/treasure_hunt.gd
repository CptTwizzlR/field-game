extends Node
## Gräva upp och fiska upp skatter (Pace 9).
##
## Varje fysiksteg letas närmaste skattplats (treasure_site.gd) upp. Står skeppet
## vid den och nästan stilla kan man hålla in Interagera (F / ✕): en förloppsring
## fylls, och släpper man avbryts det. När ringen är full hamnar skatten i lasten.
## - "dig":  skeppet står på land vid krysset
## - "fish": skeppet flyter ovanför vraket
## HUD:en får veta läget via signalen Game.hunt_changed.

const DURATION := {"dig": 2.5, "fish": 3.0}  ## Sekunder man måste hålla in
const REACH := {"dig": 3.5, "fish": 4.5}     ## Hur nära man måste vara (m, i sidled)
const MAX_SPEED := 1.5                       ## Så stilla måste skeppet stå (m/s)

var player: RigidBody3D
var progress := 0.0  ## 0–1
var _site: Node3D
var _rumble_timer := 0.0


func _physics_process(delta: float) -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player")
		return
	var site := _find_site()
	if site != _site:
		_site = site
		progress = 0.0
	if site == null:
		Game.hunt_changed.emit("", "", 0.0)
		return

	var state := _state(site)
	if state == "ready" and Input.is_action_pressed("interact"):
		progress += delta / DURATION[site.kind]
		_rumble_timer -= delta
		if _rumble_timer <= 0.0:
			_rumble_timer = 0.25
			Game.rumble(0.25, 0.0, 0.1)  # lätt surr medan man gräver/fiskar
		if progress >= 1.0:
			_complete(site)
			return
	else:
		progress = 0.0  # släppte knappen (eller rörde sig) – börja om
	Game.hunt_changed.emit(site.kind, state, progress)


## "ready" = går att gräva/fiska, "stop" = stanna först, "wrong" = fel läge (t.ex. i vattnet vid ett kryss).
func _state(site: Node3D) -> String:
	if site.kind == "dig" and player.ground_factor < 0.5:
		return "wrong"
	if site.kind == "fish" and player.water_factor < 0.5:
		return "wrong"
	if player.linear_velocity.length() > MAX_SPEED:
		return "stop"
	return "ready"


func _find_site() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	var p := Vector2(player.global_position.x, player.global_position.z)
	for site in get_tree().get_nodes_in_group("treasure_site"):
		if site._taken or site.kind == "fish":  # fiske kommer i steg 18
			continue
		var d := p.distance_to(Vector2(site.global_position.x, site.global_position.z))
		if d < REACH[site.kind] and d < best_d:
			best = site
			best_d = d
	return best


func _complete(site: Node3D) -> void:
	progress = 0.0
	if not Game.pick_up("treasure", site.value):
		return  # lastrummet är fullt (HUD:en säger till)
	site.take()
	_site = null
	Game.message.emit("Du grävde upp en skatt!" if site.kind == "dig" else "Du fiskade upp en skatt!")
	Game.rumble(0.6, 0.5, 0.35)
	Game.hunt_changed.emit("", "", 0.0)
