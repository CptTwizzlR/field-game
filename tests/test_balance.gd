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
	var ups := GameData.upgrades()
	check("Uppgraderingar från data/upgrades/: %d st" % ups.size(), ups.size() == 4)
	var descs := []
	for u: UpgradeData in ups:
		descs.append(u.description(Balance.UPGRADE_BONUS[u.id]))
	check("Beskrivningarna som förut (%s)" % ", ".join(descs), descs == ["+20 % toppfart på land och vatten",
			"+15 % dragkraft", "+12 % svänghastighet och grepp", "+3 platser i lastrummet"])
	check("Varje uppgradering har en bonus i balansfilen", ups.all(func(u): return Balance.UPGRADE_BONUS.has(u.id)))
	check("Saker: skatt, 3 cargo, 3 material (med dimglas)", GameData.item_ids("treasure") == ["treasure"]
			and GameData.item_ids("cargo") == ["barrel", "crate", "sack"] and GameData.item_ids("material") == ["plank", "wreck", "dimglass"])
	check("Svenska namn från datafilerna", GameState.describe("crate", 2) == "2 lådor" and GameState.describe("plank", 1) == "1 planka")
	check("Fiendetypen \"raider\" finns", GameData.enemy_type("raider") != null)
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
