extends Node
## Spelets tillstånd (autoload med namnet "Game"):
## - lasten ombord (skatter + cargo) och hamnens förråd
## - material (plankor och vrakdelar) för uppgraderingar och reparation
## - skeppets liv (skrov)
## - köpta uppgraderingar och vilka som erbjuds i hamnen
## - vilken sorts styrning spelaren senast använde (tangentbord eller handkontroll)
## - vibration i handkontrollen
## Andra skript lyssnar på signalerna i stället för att leta upp varandra.

signal inventory_changed               ## Last, förråd eller material ändrades
signal deposited(summary: String)      ## Last lämnades in vid hamnen
signal cargo_full                      ## Försökte plocka upp något men lastrummet är fullt
signal health_changed(hp: float, max_hp: float)
signal ship_sunk                       ## Livet tog slut
signal upgrades_changed
signal harbor_changed(inside: bool)    ## Spelaren körde in i / ut ur hamnens säkra zon
signal input_device_changed(gamepad: bool)
signal message(text: String)           ## Kort meddelande mitt på skärmen
## Gräva/fiska: kind = "dig"/"fish"/"" (ingen plats nära), state = "ready"/"stop"/"wrong", progress 0–1
signal hunt_changed(kind: String, state: String, progress: float)

## Saker som kan ligga i lastrummet. "treasure" är skatter, resten är cargo.
const CARGO_NAMES := {
	"treasure": ["skatt", "skatter"],
	"barrel": ["tunna", "tunnor"],
	"crate": ["låda", "lådor"],
	"sack": ["säck", "säckar"],
}
const MATERIAL_NAMES := {
	"plank": ["planka", "plankor"],
	"wreck": ["vrakdel", "vrakdelar"],
}

## Uppgraderingar: bonus per nivå och beskrivning. Max MAX_LEVEL nivåer.
const UPGRADES := {
	"top_speed": {"name": "Toppfart", "bonus": 0.12, "desc": "+12 % toppfart på land och vatten"},
	"acceleration": {"name": "Acceleration", "bonus": 0.15, "desc": "+15 % dragkraft"},
	"turning": {"name": "Svängförmåga", "bonus": 0.12, "desc": "+12 % svänghastighet och grepp"},
	"cargo": {"name": "Lastutrymme", "bonus": 3, "desc": "+3 platser i lastrummet"},
}
const MAX_LEVEL := 5
## Kostnad för att köpa nivå 1, 2, 3 … (index = nuvarande nivå).
const COST_TREASURE := [3, 5, 8, 12, 16]
const COST_PLANK := [0, 1, 2, 3, 5]
const COST_WRECK := [0, 0, 1, 1, 2]
const OFFER_COUNT := 3   ## Hur många uppgraderingar hamnen erbjuder åt gången
const BASE_CAPACITY := 5 ## Platser i lastrummet utan uppgradering

const MAX_HP := 100.0
const REPAIR_PLANK := 20.0  ## Liv som en planka lagar
const REPAIR_WRECK := 35.0  ## Liv som en vrakdel lagar

var onboard := {}     ## Lasten ombord: sort -> antal
var storage := {}     ## Hamnens förråd: sort -> antal
var materials := {}   ## Material ombord: sort -> antal (förloras inte när skeppet sjunker)
var hp := MAX_HP
var invulnerable_time := 0.0  ## Skyddstid efter att man börjat om
var upgrade_levels := {}
var offers: Array[String] = []
var player_in_harbor := false
var using_gamepad := false    ## true om senaste inmatningen kom från en handkontroll


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # ska fungera även när spelet är pausat
	_add_gamepad_menu_controls()
	using_gamepad = not Input.get_connected_joypads().is_empty()
	reset()


func _process(delta: float) -> void:
	if not get_tree().paused:
		invulnerable_time = maxf(invulnerable_time - delta, 0.0)


## Nollställer allt inför en ny omgång.
func reset() -> void:
	for kind in CARGO_NAMES:
		onboard[kind] = 0
		storage[kind] = 0
	for kind in MATERIAL_NAMES:
		materials[kind] = 0
	for id in UPGRADES:
		upgrade_levels[id] = 0
	offers.clear()
	_refill_offers()
	hp = MAX_HP
	invulnerable_time = 0.0
	player_in_harbor = false
	inventory_changed.emit()
	health_changed.emit(hp, MAX_HP)
	upgrades_changed.emit()


## Svensk benämning, t.ex. "3 tunnor" eller "1 planka".
static func describe(kind: String, amount: int) -> String:
	var names: Array = CARGO_NAMES.get(kind, MATERIAL_NAMES.get(kind, [kind, kind]))
	return "%d %s" % [amount, names[0] if amount == 1 else names[1]]


# --- Last och förråd ----------------------------------------------------------

func capacity() -> int:
	return BASE_CAPACITY + int(UPGRADES.cargo.bonus) * upgrade_levels.cargo


func onboard_total() -> int:
	var total := 0
	for kind in onboard:
		total += onboard[kind]
	return total


func cargo_space_left() -> int:
	return capacity() - onboard_total()


## Försöker lägga något i lastrummet (skatt eller cargo) eller bland materialen.
## Returnerar false om lastrummet är fullt. Material tar ingen plats.
func pick_up(kind: String, amount: int = 1) -> bool:
	if MATERIAL_NAMES.has(kind):
		materials[kind] += amount
	elif cargo_space_left() >= amount:
		onboard[kind] += amount
	else:
		cargo_full.emit()
		return false
	inventory_changed.emit()
	return true


## Flyttar allt ombord till förrådet. Returnerar hur många saker som lämnades in.
func deposit_cargo() -> int:
	var total := onboard_total()
	if total == 0:
		return 0
	var parts: Array[String] = []
	for kind in onboard:
		if onboard[kind] > 0:
			parts.append(describe(kind, onboard[kind]))
			storage[kind] += onboard[kind]
			onboard[kind] = 0
	inventory_changed.emit()
	deposited.emit(", ".join(parts))
	return total


## Allt ombord går förlorat (när skeppet sjunker).
func lose_cargo() -> void:
	for kind in onboard:
		onboard[kind] = 0
	inventory_changed.emit()


func set_in_harbor(inside: bool) -> void:
	if inside != player_in_harbor:
		player_in_harbor = inside
		harbor_changed.emit(inside)


# --- Liv och reparation -------------------------------------------------------

func damage(amount: float) -> void:
	if hp <= 0.0 or invulnerable_time > 0.0 or player_in_harbor:
		return
	hp = maxf(hp - amount, 0.0)
	health_changed.emit(hp, MAX_HP)
	if hp <= 0.0:
		ship_sunk.emit()


func heal_full() -> void:
	hp = MAX_HP
	health_changed.emit(hp, MAX_HP)


## Lagar skeppet med en planka (eller en vrakdel om plankorna är slut).
func repair_with_material() -> void:
	if hp >= MAX_HP:
		message.emit("Skrovet är redan helt")
		return
	var kind := "plank" if materials.plank > 0 else ("wreck" if materials.wreck > 0 else "")
	if kind == "":
		message.emit("Inga plankor eller vrakdelar att laga med")
		return
	materials[kind] -= 1
	hp = minf(hp + (REPAIR_PLANK if kind == "plank" else REPAIR_WRECK), MAX_HP)
	health_changed.emit(hp, MAX_HP)
	inventory_changed.emit()
	message.emit("Lagade skrovet med %s" % describe(kind, 1))
	rumble(0.5, 0.2, 0.25)


# --- Uppgraderingar -----------------------------------------------------------

## Total bonus från en uppgradering (t.ex. 0.24 = +24 %).
func upgrade_bonus(id: String) -> float:
	return UPGRADES[id].bonus * upgrade_levels[id]


## Kostnaden för nästa nivå: {"treasure": x, "plank": y, "wreck": z}.
func upgrade_cost(id: String) -> Dictionary:
	var level: int = upgrade_levels[id]
	if level >= MAX_LEVEL:
		return {}
	return {"treasure": COST_TREASURE[level], "plank": COST_PLANK[level], "wreck": COST_WRECK[level]}


## Skatter betalas från förrådet, material från det man har ombord.
func can_afford(id: String) -> bool:
	var cost := upgrade_cost(id)
	if cost.is_empty():
		return false
	return storage.treasure >= cost.treasure and materials.plank >= cost.plank \
			and materials.wreck >= cost.wreck


func buy_upgrade(id: String) -> bool:
	if not can_afford(id):
		return false
	var cost := upgrade_cost(id)
	storage.treasure -= cost.treasure
	materials.plank -= cost.plank
	materials.wreck -= cost.wreck
	upgrade_levels[id] += 1
	# Den köpta byts mot en annan, så att man väljer mellan olika varje gång
	offers.erase(id)
	_refill_offers(id)
	inventory_changed.emit()
	upgrades_changed.emit()
	return true


func _refill_offers(just_bought: String = "") -> void:
	var candidates: Array[String] = []
	for id in UPGRADES:
		if upgrade_levels[id] < MAX_LEVEL and not offers.has(id) and id != just_bought:
			candidates.append(id)
	candidates.shuffle()
	while offers.size() < OFFER_COUNT and not candidates.is_empty():
		offers.append(candidates.pop_back())
	# Om inget annat finns kvar får den nyss köpta komma tillbaka
	if offers.size() < OFFER_COUNT and just_bought != "" and upgrade_levels[just_bought] < MAX_LEVEL:
		offers.append(just_bought)


# --- Styrning: tangentbord eller handkontroll -------------------------------

func _input(event: InputEvent) -> void:
	var gamepad := using_gamepad
	if event is InputEventJoypadButton:
		gamepad = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		gamepad = true  # bara tydliga spakrörelser, inte brus
	elif event is InputEventKey or event is InputEventMouseButton:
		gamepad = false
	if gamepad != using_gamepad:
		using_gamepad = gamepad
		input_device_changed.emit(using_gamepad)


## Ser till att Godots menyhandlingar (ui_*) fungerar med handkontrollen:
## styrkors och vänster spak flyttar markeringen, ✕ väljer och ◯ går tillbaka.
func _add_gamepad_menu_controls() -> void:
	_ensure_event("ui_accept", _button(JOY_BUTTON_A))
	_ensure_event("ui_cancel", _button(JOY_BUTTON_B))
	_ensure_event("ui_up", _button(JOY_BUTTON_DPAD_UP))
	_ensure_event("ui_down", _button(JOY_BUTTON_DPAD_DOWN))
	_ensure_event("ui_left", _button(JOY_BUTTON_DPAD_LEFT))
	_ensure_event("ui_right", _button(JOY_BUTTON_DPAD_RIGHT))
	_ensure_event("ui_up", _axis(JOY_AXIS_LEFT_Y, -1.0))
	_ensure_event("ui_down", _axis(JOY_AXIS_LEFT_Y, 1.0))
	_ensure_event("ui_left", _axis(JOY_AXIS_LEFT_X, -1.0))
	_ensure_event("ui_right", _axis(JOY_AXIS_LEFT_X, 1.0))


func _ensure_event(action: StringName, event: InputEvent) -> void:
	if InputMap.has_action(action) and not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)


func _button(index: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	return e


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e


# --- Vibration --------------------------------------------------------------

## Vibrerar alla anslutna handkontroller. weak/strong = 0–1, duration i sekunder.
## På webben används även webbläsarens vibrations-API där det finns (t.ex. Chrome/Edge).
func rumble(weak: float, strong: float, duration: float) -> void:
	for id in Input.get_connected_joypads():
		Input.start_joy_vibration(id, weak, strong, duration)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("""
			(function () {
				var pads = navigator.getGamepads ? navigator.getGamepads() : [];
				for (var i = 0; i < pads.length; i++) {
					var p = pads[i];
					if (p && p.vibrationActuator && p.vibrationActuator.playEffect) {
						p.vibrationActuator.playEffect('dual-rumble', {
							duration: %d, weakMagnitude: %f, strongMagnitude: %f
						}).catch(function () {});
					}
				}
			})();
		""" % [int(duration * 1000.0), clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0)])
