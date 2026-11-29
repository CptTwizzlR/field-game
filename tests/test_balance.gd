extends SceneTree
## Automatiskt test av balansfilen (Pace 14). Körs med:
##   godot --headless -s res://tests/test_balance.gd
## Skriver "RESULTAT: 0 fel" när allt stämmer.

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
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
