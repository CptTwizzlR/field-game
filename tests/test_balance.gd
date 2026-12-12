extends SceneTree
## Automatiskt test av balansfilen och datafilerna (Pace 14). Körs med:
##   godot --headless -s res://tests/test_balance.gd
## Skriver "RESULTAT: 0 fel" när allt stämmer.

const GameState := preload("res://scripts/game_state.gd")

var _errors := 0


func check(text: String, ok: bool) -> void:
	print(("OK   " if ok else "FEL  ") + text)
	if not ok:
		_errors += 1


func _initialize() -> void:
	# Steg 2: fiendenivå 1–10 finns, med alla fält, och blir svårare för varje nivå
	var levels: Array = Balance.ENEMY_LEVELS
	check("Fiendenivåer: 10 st (%d)" % levels.size(), levels.size() == 10)
	var keys := ["hp", "shot_speed", "reload", "size", "length", "treasure", "cargo", "plank", "wreck"]
	var complete := true
	var harder := true
	for i in levels.size():
		for k in keys:
			complete = complete and levels[i].has(k)
		if i > 0:
			var a: Dictionary = levels[i - 1]
			var b: Dictionary = levels[i]
			harder = harder and b.hp > a.hp and b.shot_speed >= a.shot_speed and b.reload <= a.reload \
					and b.size >= a.size and b.treasure.y >= a.treasure.y
	check("Varje nivå har alla fält", complete)
	check("Högre nivå = mer liv, snabbare skott, större skepp och bättre drops", harder)
	check("enemy_level(1) och (10) ger första och sista raden", Balance.enemy_level(1) == levels[0] and Balance.enemy_level(10) == levels[9])
	check("Nivåer utanför 1–10 hamnar på närmaste", Balance.enemy_level(0) == levels[0] and Balance.enemy_level(42) == levels[9])
	# Steg 3: datafilerna i data/ läses in
	check("Skeppets delar från data/ship_slots/: 8 st", GameData.ship_slots().size() == 8)
	var steps := Balance.SHIP_SLOT_MAX_LEVEL - Balance.SHIP_SLOT_START_LEVEL
	var costs := [Balance.SHIP_SLOT_COST_TREASURE, Balance.SHIP_SLOT_COST_PLANK, Balance.SHIP_SLOT_COST_WRECK]
	check("En kostnad per nivå att köpa", costs.all(func(c): return c.size() == steps))
	check("Nästa nivå kostar mer skatter", Balance.SHIP_SLOT_COST_TREASURE[0] < Balance.SHIP_SLOT_COST_TREASURE[1]
			and Balance.SHIP_SLOT_COST_TREASURE[1] < Balance.SHIP_SLOT_COST_TREASURE[2])
	check("Saker: skatt, 3 cargo, 3 material (med dimglas)", GameData.item_ids("treasure") == ["treasure"]
			and GameData.item_ids("cargo") == ["barrel", "crate", "sack"] and GameData.item_ids("material") == ["plank", "wreck", "dimglass"])
	check("Svenska namn från datafilerna", GameState.describe("crate", 2) == "2 lådor" and GameState.describe("plank", 1) == "1 planka")
	check("Fiendetypen \"raider\" finns", GameData.enemy_type("raider") != null)
	# Pace 23 steg 1: fyra piratsorter som data, värdena i balansfilen
	var kinds := GameData.pirate_kinds()
	var kind_ids := kinds.map(func(k): return k.id)
	check("Fyra piratsorter: %s" % ", ".join(kind_ids), kind_ids == ["raider", "cat", "gull", "frog"])
	var has_values := true
	for k in kind_ids:
		has_values = has_values and Balance.PIRATE_KINDS.has(k) and Balance.PIRATE_KINDS[k].has_all(["hp", "speed", "turn", "size", "flock"])
	check("Varje sort har värden i balansfilen", has_values)
	var plain: Dictionary = Balance.PIRATE_KINDS.raider.duplicate()
	plain.erase("weave")
	plain.erase("hop")
	check("Dumplings är som förut (allt 1, ingen sicksack, hoppar inte)", plain.values().all(func(v): return is_equal_approx(float(v), 1.0))
			and Balance.PIRATE_KINDS.raider.weave == 0.0 and Balance.PIRATE_KINDS.raider.hop == 0.0)
	check("Olika beteenden", kinds.map(func(k): return k.behavior) == ["allround", "fast", "flock", "tough"])
	check("Katter snabbast, grodor tåligast, måsar minst och i flock",
			Balance.PIRATE_KINDS.cat.speed > 1.0 and Balance.PIRATE_KINDS.frog.hp > 1.0
			and Balance.PIRATE_KINDS.gull.size < 1.0 and Balance.PIRATE_KINDS.gull.flock > 1)
	check("Smörskeppet är ingen piratsort", not GameData.enemy_type("smor").pirate)
	var factions := GameData.factions()
	var colors := factions.map(func(f): return f.id)
	check("Fyra Factions: %s" % ", ".join(colors), factions.size() == 4)
	# Main questens fyra områden (Pace 25): Smör, Pingviner, Tvättbjörnar och Krokodiler
	check("Den gula Factionen är Smör", GameData.faction("yellow").animal == "Smör")
	# Pace 10 steg 1: skeppets delsystem
	var slots := GameData.ship_slots()
	var ids := slots.map(func(x): return x.id)
	check("Åtta delsystem: %s" % ", ".join(ids), ids == ["tires", "drivetrain", "sail", "hull", "rudder", "armor", "ram", "cargo_hold"])
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
