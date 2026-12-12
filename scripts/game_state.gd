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
signal harbor_level_changed            ## Hamnens nivå ändrades (utbyggd, laddad eller ny omgång), Pace 6
signal harbor_built                    ## Spelaren byggde just ut hamnen (det nya växer fram)
signal input_device_changed(gamepad: bool)
signal message(text: String)           ## Kort meddelande mitt på skärmen
## Gräva/fiska: kind = "dig"/"fish"/"" (ingen plats nära), state = "ready"/"stop"/"wrong", progress 0–1
signal hunt_changed(kind: String, state: String, progress: float)
signal captain_changed                 ## Kaptenens utseende ändrades (startskärmen)
signal wanted_changed(wanted: float)   ## Eftersökt ändrades (Pace 21 steg 3)
signal quests_changed                  ## Ett uppdrag togs, klarades eller ändrades (Pace 22)
signal quest_completed(id: String)     ## Ett uppdrag klarades (Pace 22 steg 4–6)
signal lighthouses_changed             ## En fyr tändes (Pace 25)
signal lighthouse_lit(id: String)      ## Spelaren tände en fyr (drömsynen visas, steg 6)
signal dream_shard_found               ## En drömskärva hittades (Pace 25 steg 7)
signal player_hit                      ## Spelarens skepp blev träffat (kaptenen blir rädd, Pace 28)
signal enemy_hit(enemy: Node3D)        ## Spelaren träffade en fiende (kaptenen kan bli arg, Pace 28)
signal goal_changed                    ## Ett mål sattes eller togs bort (Pace 21, se set_goal)

## Sakerna (skatter, cargo och material) och skeppets delar läses från data/ (GameData).
## Balanssiffrorna ligger i Balance (scripts/balance.gd); de här är bara genvägar.
const MAX_HP := Balance.MAX_HP  ## Liv utan pansar – max_hp() ger livet med pansret

var onboard := {}     ## Lasten ombord: sort -> antal
var storage := {}     ## Hamnens förråd: sort -> antal
var materials := {}   ## Material ombord: sort -> antal (förloras inte när skeppet sjunker)
var hp := MAX_HP
var invulnerable_time := 0.0  ## Skyddstid efter att man börjat om
## Skeppets delsystem (Pace 10): plats (ShipSlotData.id) -> nivå 1–4. Sparas i sparfilen.
var ship_slots := {}
## Vilken sorts del som sitter på platser med flera sorter (Pace 10 steg 3–4):
## plats -> ShipPartData.id, t.ex. {"tires": "tires_sand"}. Sparas i sparfilen.
var ship_parts := {}
## Kaptenens utseende (Pace 19 steg 4): {"color": id, "size": id}, se CAPTAIN_COLORS/SIZES i
## dumpling_crew.gd. Bara utseende – nollställs inte av en ny omgång (det är ett eget val).
var captain := {"color": "dough", "size": "medium"}
var player_in_harbor := false  ## Vid bryggan (inlämning och hamnmeny)
var player_on_island := false  ## Någonstans på hamnön (Pace 20)
var using_gamepad := false    ## true om senaste inmatningen kom från en handkontroll
## Mål-systemet (Pace 21 steg 1): ett valt mål i taget, t.ex. ett fäst uppdrag eller nästa fyr.
## Tomt = inget valt – då visar mål-rutan närmaste skatt (eller hamnön när lastrummet är fullt).
## Nycklar: "id", "icon" (UiTheme.ICONS), "color", "text" och antingen "target" (Vector2, x/z)
## eller "node" (Node3D som rör sig, t.ex. en pirat).
var goal := {}
## Uppdrag (Pace 22 steg 1). Ett aktivt uppdrag är {"id", "target": [x, z] (tom = inte
## utplacerat än), "pinned": bool, "progress": int}. Klara uppdrag är en lista med id.
var quests_active: Array = []
var quests_done: Array = []
var lighthouses_lit: Array = []  ## Tända fyrar (LighthouseData.id), Pace 25
var harbor_level := 1            ## Hamnens nivå 1–3 (Pace 6: skatter läggs på hamnen)
var dream_shards := 0            ## Hittade drömskärvor (fyller pusslet i loggboken), Pace 25
## Eftersökt 0–1 (Pace 21 steg 3): stiger med antalet skatter i lasten.
var wanted := 0.0


func _ready() -> void:
	inventory_changed.connect(_update_wanted)
	process_mode = Node.PROCESS_MODE_ALWAYS  # ska fungera även när spelet är pausat
	_add_gamepad_menu_controls()
	using_gamepad = not Input.get_connected_joypads().is_empty()
	reset()
	# Fortsätt där man slutade (testerna startar med "-- --no-save" för en ren omgång)
	if not OS.get_cmdline_user_args().has("--no-save"):
		load_save()


func _process(delta: float) -> void:
	if not get_tree().paused:
		invulnerable_time = maxf(invulnerable_time - delta, 0.0)


# --- Uppdrag (Pace 22) ------------------------------------------------------------

## Det aktiva uppdraget med ett visst id, eller tomt.
func active_quest(id: String) -> Dictionary:
	for q in quests_active:
		if q.id == id:
			return q
	return {}


## Tar ett uppdrag (från anslagstavlan eller en Dumpling). Högst Balance.QUEST_MAX_ACTIVE.
func accept_quest(id: String) -> bool:
	if GameData.quest(id) == null or not active_quest(id).is_empty() \
			or quests_active.size() >= Balance.QUEST_MAX_ACTIVE:
		return false
	# Har man inget fäst uppdrag fästs det nya direkt (det blir målet)
	var pin := quests_active.all(func(q: Dictionary) -> bool: return not q.pinned)
	quests_active.append({"id": id, "target": [], "pinned": pin, "progress": 0})
	quests_changed.emit()
	return true


## Fäster ett aktivt uppdrag (Pace 22 steg 3): det blir målet. Bara ett åt gången;
## fäster man det redan fästa lossnar det.
func pin_quest(id: String) -> void:
	var q := active_quest(id)
	if q.is_empty():
		return
	var on: bool = not q.pinned
	for other in quests_active:
		other.pinned = false
	q.pinned = on
	quests_changed.emit()


## Leverera-uppdragens last ombord (Pace 22 steg 6). Den tar plats i lastrummet men
## lämnas inte in i hamnen – den ska till uppdragets Dumpling. progress = antal ombord.
func quest_cargo_total() -> int:
	var total := 0
	for q in quests_active:
		var data := GameData.quest(q.id)
		if data and data.type == "deliver":
			total += int(q.progress)
	return total


## Lastar ett Leverera-uppdrags last (i hamnen). false om den inte får plats.
func load_quest_cargo(id: String) -> bool:
	var q := active_quest(id)
	var data := GameData.quest(id)
	if q.is_empty() or data.type != "deliver" or int(q.progress) > 0:
		return false
	if cargo_space_left() < data.amount:
		cargo_full.emit()
		return false
	q.progress = data.amount
	inventory_changed.emit()
	quests_changed.emit()
	return true


## Kanske en drömskärva (sällsynt) när man grävt/fiskat upp en skatt. Seedad slump.
## Returnerar true om en hittades.
func roll_dream_shard() -> bool:
	if dream_shards >= Balance.DREAM_SHARD_COUNT:
		return false
	if SeededRandom.stream("dream_shards").randf() >= Balance.DREAM_SHARD_CHANCE:
		return false
	dream_shards += 1
	dream_shard_found.emit()
	return true


## Hur mycket dimglas en fyr kostar att tända (Balance.LIGHTHOUSE_DIMGLASS).
func lighthouse_cost(id: String) -> int:
	var lh := GameData.lighthouse(id)
	return Balance.LIGHTHOUSE_DIMGLASS[clampi(lh.cost_step, 0, Balance.LIGHTHOUSE_DIMGLASS.size() - 1)]


## Tänder en fyr (Pace 25 steg 4) och drar dimglaset. false om det inte räcker.
## `free` = utan kostnad (tester och sparfiler).
func light_lighthouse(id: String, free := true) -> bool:
	if GameData.lighthouse(id) == null or lighthouses_lit.has(id):
		return false
	if not free:
		var cost := lighthouse_cost(id)
		if materials.dimglass < cost:
			return false
		materials.dimglass -= cost
		inventory_changed.emit()
	lighthouses_lit.append(id)
	lighthouses_changed.emit()
	if not free:
		lighthouse_lit.emit(id)
	if not free and not OS.get_cmdline_user_args().has("--no-save"):
		SaveGame.save(self)
	return true


## Ett aktivt uppdrag är klart: det flyttas till de klara, och var det fäst fästs nästa
## aktiva uppdrag i stället. Belöningen (Pace 22 steg 8) ges direkt: skatter till hamnens
## förråd (de kan inte tappas) och material till materialen.
func complete_quest(id: String) -> void:
	var q := active_quest(id)
	if q.is_empty():
		return
	quests_active.erase(q)
	q.progress = 0
	inventory_changed.emit()  # Leverera: lasten är lämnad
	if not quests_done.has(id):
		quests_done.append(id)
	clear_goal("quest:" + id)
	if q.pinned and not quests_active.is_empty():
		quests_active[0].pinned = true
	var data := GameData.quest(id)
	for kind in data.reward:
		var n := int(data.reward[kind])
		if materials.has(kind):
			materials[kind] += n
		elif storage.has(kind):
			storage[kind] += n
	inventory_changed.emit()
	quest_completed.emit(id)
	quests_changed.emit()
	if not OS.get_cmdline_user_args().has("--no-save"):
		SaveGame.save(self)


## Släpper ett aktivt uppdrag utan belöning.
func abandon_quest(id: String) -> void:
	var q := active_quest(id)
	if q.is_empty():
		return
	quests_active.erase(q)
	clear_goal("quest:" + id)
	inventory_changed.emit()  # Leverera: lasten lämnas kvar i hamnen
	quests_changed.emit()


## Väljer ett mål (ersätter det förra).
func set_goal(g: Dictionary) -> void:
	goal = g
	goal_changed.emit()


## Tar bort det valda målet, eller bara om det har ett visst id.
func clear_goal(id: String = "") -> void:
	if goal.is_empty() or (id != "" and goal.get("id", "") != id):
		return
	goal = {}
	goal_changed.emit()


## Målets plats just nu (x, z), eller Vector2.INF.
func goal_target() -> Vector2:
	var node: Node3D = goal.get("node")
	if node != null and is_instance_valid(node):
		return Vector2(node.global_position.x, node.global_position.z)
	return goal.get("target", Vector2.INF)


## Nollställer allt inför en ny omgång (slumpen börjar om från världsfröet).
func reset() -> void:
	SeededRandom.reset()
	for kind in cargo_kinds():
		onboard[kind] = 0
		storage[kind] = 0
	for kind in GameData.item_ids("material"):
		materials[kind] = 0
	ship_slots.clear()
	for slot: ShipSlotData in GameData.ship_slots():
		ship_slots[slot.id] = Balance.SHIP_SLOT_START_LEVEL
	ship_parts = GameData.default_ship_parts()
	quests_active.clear()
	quests_done.clear()
	lighthouses_lit.clear()
	dream_shards = 0
	harbor_level = 1
	hp = max_hp()
	invulnerable_time = 0.0
	player_in_harbor = false
	player_on_island = false
	inventory_changed.emit()
	health_changed.emit(hp, max_hp())
	upgrades_changed.emit()


## Ny omgång (pausmenyn): nollställer allt och skriver över sparfilen. Samma frö ger
## samma omgång; utan argument behålls det nuvarande fröet.
func new_game(world_seed: int = SeededRandom.world_seed) -> void:
	SeededRandom.reset(world_seed)
	reset()
	SaveGame.save(self)


## Laddar sparfilen (uppgraderad till nuvarande version) och lägger in den i spelet.
## Returnerar false om det inte fanns någon användbar sparfil.
func load_save() -> bool:
	var data := SaveGame.load_migrated()
	if data.is_empty():
		return false
	SeededRandom.reset(int(data.get("world_seed", SeededRandom.DEFAULT_SEED)))
	reset()
	SaveGame.apply(self, data)
	captain_changed.emit()
	inventory_changed.emit()
	upgrades_changed.emit()
	return true


## Väljer kaptenens färg och storlek (från startskärmen).
func set_captain(color_id: String, size_id: String) -> void:
	captain = {"color": color_id, "size": size_id}
	captain_changed.emit()


## Svensk benämning, t.ex. "3 tunnor" eller "1 planka".
static func describe(kind: String, amount: int) -> String:
	var it := GameData.item(kind)
	if it == null:
		return "%d %s" % [amount, kind]
	return "%d %s" % [amount, it.singular if amount == 1 else it.plural]


## Sorter som tar plats i lastrummet: skatter och cargo (inte material).
static func cargo_kinds() -> Array[String]:
	return GameData.item_ids("treasure") + GameData.item_ids("cargo")


# --- Last och förråd ----------------------------------------------------------

## Räknar om eftersökt efter skatterna i lasten (anropas när lasten ändras).
func _update_wanted() -> void:
	var w := clampf(float(onboard.get("treasure", 0)) / Balance.WANTED_FULL, 0.0, 1.0)
	if w != wanted:
		wanted = w
		wanted_changed.emit(wanted)


## Platser i lastrummet efter lastrummets nivå (Pace 10 steg 5).
func capacity() -> int:
	return int(slot_value("cargo_hold", "capacity", Balance.BASE_CAPACITY))


func onboard_total() -> int:
	var total := quest_cargo_total()
	for kind in onboard:
		total += onboard[kind]
	return total


func cargo_space_left() -> int:
	return capacity() - onboard_total()


## Försöker lägga något i lastrummet (skatt eller cargo) eller bland materialen.
## Returnerar false om lastrummet är fullt. Material tar ingen plats.
func pick_up(kind: String, amount: int = 1) -> bool:
	if materials.has(kind):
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
	var total := onboard_total() - quest_cargo_total()  # uppdragens last stannar ombord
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
	SaveGame.save(self)  # autosparning vid inlämning i hamnen
	return total


## Allt ombord går förlorat (när skeppet sjunker) – även uppdragens last, som då får
## hämtas i hamnen igen.
func lose_cargo() -> void:
	for kind in onboard:
		onboard[kind] = 0
	for q in quests_active:
		if GameData.quest(q.id).type == "deliver":
			q.progress = 0
	quests_changed.emit()
	inventory_changed.emit()


func set_on_island(inside: bool) -> void:
	player_on_island = inside


## true i den säkra zonen: hela hamnön (och hamnen). Ingen skada, och fiender ger upp.
func is_player_safe() -> bool:
	return player_in_harbor or player_on_island


func set_in_harbor(inside: bool) -> void:
	if inside != player_in_harbor:
		player_in_harbor = inside
		harbor_changed.emit(inside)


# --- Liv och reparation -------------------------------------------------------

## true om spelarens skepp kan ta skada just nu (inte i säker zon eller skyddstid).
func can_take_damage() -> bool:
	return hp > 0.0 and invulnerable_time <= 0.0 and not is_player_safe()


func damage(amount: float) -> void:
	if not can_take_damage():
		return
	hp = maxf(hp - amount, 0.0)
	health_changed.emit(hp, max_hp())
	if hp <= 0.0:
		ship_sunk.emit()


func heal_full() -> void:
	hp = max_hp()
	health_changed.emit(hp, max_hp())


## Skrovets fulla liv: pansret ger mer (Pace 10 steg 5, Balance.SHIP_SLOT_LEVELS.armor).
func max_hp() -> float:
	return slot_value("armor", "max_hp", MAX_HP)


## Lagar skeppet med en planka (eller en vrakdel om plankorna är slut).
## Lagar skeppet med en planka (eller en vrakdel om plankorna är slut), Pace 17 steg 9:
## först byggs delar som har skjutits av, sedan lagas den mest skadade delen (skrovet räknas
## som en del – dess liv är Game.hp).
func repair_with_material() -> void:
	var ship := get_tree().get_first_node_in_group("player")
	var part: String = "hull" if ship == null else ship.most_needed_repair()
	if part == "":
		message.emit("Skeppet är redan helt")
		return
	var kind := "plank" if materials.plank > 0 else ("wreck" if materials.wreck > 0 else "")
	if kind == "":
		message.emit("Inga plankor eller vrakdelar att laga med")
		return
	materials[kind] -= 1
	var amount := Balance.REPAIR_PLANK if kind == "plank" else Balance.REPAIR_WRECK
	var text := "Lagade skrovet med %s" % describe(kind, 1)
	if part == "hull":
		hp = minf(hp + amount, max_hp())
		health_changed.emit(hp, max_hp())
	else:
		var was_gone: bool = ship.parts.is_gone(part)
		ship.repair_part(part, amount)
		var name: String = Balance.SHIP_PARTS[part].name.to_lower()
		text = ("Byggde upp %s igen med %s" if was_gone else "Lagade %s med %s") % [name, describe(kind, 1)]
	inventory_changed.emit()
	message.emit(text)
	rumble(0.5, 0.2, 0.25)


## I hamnen repareras allt (Pace 17 steg 9). Returnerar true om något behövde lagas.
func repair_all_in_harbor() -> bool:
	var ship := get_tree().get_first_node_in_group("player")
	var needed: bool = hp < max_hp() or (ship != null and ship.most_needed_repair() != "")
	if not needed:
		return false
	if ship:
		ship.restore_all_parts()
	heal_full()
	message.emit("Skeppet lagades i hamnen")
	return true


# --- Skeppets delar (Pace 10) ------------------------------------------------

## Ett värde för en del på dess nuvarande nivå (Balance.SHIP_SLOT_LEVELS), t.ex.
## slot_value("drivetrain", "land_speed") = 1.25 på nivå 3. `fallback` om värdet saknas.
func slot_value(slot: String, key: String, fallback := 1.0) -> float:
	var levels: Array = Balance.SHIP_SLOT_LEVELS.get(slot, {}).get(key, [])
	if levels.is_empty():
		return fallback
	var level := int(ship_slots.get(slot, Balance.SHIP_SLOT_START_LEVEL))
	return float(levels[clampi(level - 1, 0, levels.size() - 1)])


## Sätter en dels nivå (1–4) och låter skeppet räkna om sina värden.
func set_slot_level(slot: String, level: int) -> void:
	if not ship_slots.has(slot):
		return
	var old_max := max_hp()
	ship_slots[slot] = clampi(level, Balance.SHIP_SLOT_START_LEVEL, Balance.SHIP_SLOT_MAX_LEVEL)
	if max_hp() != old_max:  # pansret: livet växer (eller krymper) i samma andel
		hp = hp / old_max * max_hp()
		health_changed.emit(hp, max_hp())
	upgrades_changed.emit()
	inventory_changed.emit()  # lastrummet kan ha fått fler platser


## Byter sort på en plats (t.ex. sanddäck). false om sorten inte passar platsen.
func set_ship_part(slot: String, id: String) -> bool:
	var p := GameData.ship_part(id)
	if p == null or p.slot != slot:
		return false
	ship_parts[slot] = id
	upgrades_changed.emit()
	return true


## Hur bra delen på en plats passar ett underlag eller vatten (Balance.SHIP_PART_FIT):
## t.ex. {"grip": 1.45, "speed": 1.35} för sanddäck i öken. Tom = lagom.
func part_fit(slot: String, ground: String) -> Dictionary:
	return Balance.SHIP_PART_FIT.get(ship_parts.get(slot, ""), {}).get(ground, {})


## Flera delar tillsammans (t.ex. segel och skrov på vatten): värdena gångras ihop.
func parts_fit(slots: Array, ground: String) -> Dictionary:
	var fit := {}
	for slot in slots:
		var f := part_fit(slot, ground)
		for key in f:
			fit[key] = float(fit.get(key, 1.0)) * float(f[key])
	return fit


## Hur bra det passar på det hela (1.0 = lagom): medel av grepp, sväng och motstånd, med
## farten dubbelt. Motstånd räknas omvänt (mindre motstånd = bättre).
static func fit_score(fit: Dictionary) -> float:
	var sum := 2.0 * float(fit.get("speed", 1.0)) + float(fit.get("grip", 1.0)) + float(fit.get("turn", 1.0))
	sum += 1.0 / float(fit.get("drag", 1.0))
	return sum / 5.0


# --- Uppgraderingar i hamnen (Pace 10 steg 6) -----------------------------------

## Vad nästa nivå på en del kostar: {"treasure", "plank", "wreck"}. Tom på högsta nivån.
func slot_cost(slot: String) -> Dictionary:
	var level := int(ship_slots.get(slot, Balance.SHIP_SLOT_MAX_LEVEL))
	if level >= Balance.SHIP_SLOT_MAX_LEVEL:
		return {}
	var i := level - Balance.SHIP_SLOT_START_LEVEL
	return {"treasure": Balance.SHIP_SLOT_COST_TREASURE[i], "plank": Balance.SHIP_SLOT_COST_PLANK[i],
			"wreck": Balance.SHIP_SLOT_COST_WRECK[i]}


## Skatter betalas från förrådet, material från det man har ombord.
func can_afford_slot(slot: String) -> bool:
	var cost := slot_cost(slot)
	if cost.is_empty():
		return false
	return storage.treasure >= cost.treasure and materials.plank >= cost.plank \
			and materials.wreck >= cost.wreck


## Uppgraderar en del en nivå. false om det inte räcker eller delen redan har högsta nivån.
func buy_slot(slot: String) -> bool:
	if not can_afford_slot(slot):
		return false
	var cost := slot_cost(slot)
	storage.treasure -= cost.treasure
	materials.plank -= cost.plank
	materials.wreck -= cost.wreck
	set_slot_level(slot, ship_slots[slot] + 1)
	if slot == "armor":
		heal_full()  # i hamnen lagas skeppet ändå – nytt pansar = fullt liv
	SaveGame.save(self)  # köpet sparas direkt, så att det inte går förlorat
	return true


# --- Hamnen växer (Pace 6) -------------------------------------------------

## Skatter för att bygga ut hamnen en nivå till, eller -1 när den är fullt utbyggd.
func harbor_cost() -> int:
	if harbor_level >= Balance.HARBOR_MAX_LEVEL:
		return -1
	return Balance.HARBOR_LEVEL_COST[harbor_level - 1]


func can_afford_harbor() -> bool:
	var cost := harbor_cost()
	return cost >= 0 and storage.treasure >= cost


## Bygger ut hamnen med skatter från förrådet. false om det inte räcker.
func buy_harbor_level() -> bool:
	if not can_afford_harbor():
		return false
	storage.treasure -= harbor_cost()
	harbor_level += 1
	inventory_changed.emit()
	harbor_level_changed.emit()
	harbor_built.emit()
	SaveGame.save(self)  # utbyggnaden sparas direkt (Pace 6 steg 2)
	return true


# --- Handel med handlarna i hamnen (Pace 6 steg 4) --------------------------

## Hur många man har av en sak: cargo och skatter i förrådet, material ombord.
func owned(kind: String) -> int:
	if materials.has(kind):
		return materials[kind]
	return storage.get(kind, 0)


func can_sell(kind: String) -> bool:
	return Balance.TRADE_SELL_PRICE.has(kind) and owned(kind) > 0


func can_buy(kind: String) -> bool:
	return Balance.TRADE_BUY_PRICE.has(kind) and storage.treasure >= Balance.TRADE_BUY_PRICE[kind]


## Säljer en sak till en handlare för skatter. false om man inte har någon.
func sell(kind: String) -> bool:
	if not can_sell(kind):
		return false
	if materials.has(kind):
		materials[kind] -= 1
	else:
		storage[kind] -= 1
	storage.treasure += Balance.TRADE_SELL_PRICE[kind]
	inventory_changed.emit()
	SaveGame.save(self)
	return true


## Köper en sak av en handlare för skatter. false om skatterna inte räcker.
func buy(kind: String) -> bool:
	if not can_buy(kind):
		return false
	storage.treasure -= Balance.TRADE_BUY_PRICE[kind]
	if materials.has(kind):
		materials[kind] += 1
	else:
		storage[kind] = storage.get(kind, 0) + 1
	inventory_changed.emit()
	SaveGame.save(self)
	return true


# --- Styrning: tangentbord eller handkontroll -------------------------------

func _input(event: InputEvent) -> void:
	var gamepad := using_gamepad
	if event is InputEventJoypadButton:
		gamepad = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		gamepad = true  # bara tydliga spakrörelser, inte brus
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] \
			and event.axis_value > 0.05:
		gamepad = true  # avtryckarna (siktet) räknas redan vid ett lätt tryck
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
