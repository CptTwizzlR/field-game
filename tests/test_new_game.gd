extends SceneTree
## Test av "Ny omgång" (Pace 14 steg 8): allt nollställs (även sparfilen), och två nya
## omgångar med samma frö blir likadana. Körs med:
##   godot --headless -s res://tests/test_new_game.gd -- --no-save
## Skriver "RESULTAT: 0 fel" när allt stämmer. Rör inte spelarens riktiga sparfil.

const TEST_PATH := "user://test_new_game.json"
var _errors := 0
var game: Node


func check(text: String, ok: bool) -> void:
	print(("OK   " if ok else "FEL  ") + text)
	if not ok:
		_errors += 1


func _initialize() -> void:
	_run.call_deferred()


## Spelar lite (lämnar in last, köper en uppgradering, sänker två fiender) och
## returnerar en ögonblicksbild av omgången.
func _play_round() -> Dictionary:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var start := {
		"storage": game.storage.duplicate(), "materials": game.materials.duplicate(),
		"upgrades": game.upgrade_levels.duplicate(), "offers": game.offers.duplicate(),
		"hp": game.hp,
	}
	var treasures: Array[String] = []
	for s in get_nodes_in_group("treasure_site"):
		treasures.append(str(s.position.snapped(Vector3.ONE * 0.01)))
	var enemies := get_nodes_in_group("enemy")
	# Sortera efter hemplats (nodnamnen kan skilja mellan omgångarna)
	enemies.sort_custom(func(a: Node, b: Node) -> bool: return str(a.home) < str(b.home))
	var enemy_spots: Array[String] = []
	for e in enemies:
		enemy_spots.append("%s/%s" % [e.home.snapped(Vector3.ONE * 0.01), e._waypoint.snapped(Vector3.ONE * 0.01)])
	# Spela lite: lämna in en skatt, köp något, sänk två fiender
	game.storage.treasure = 10
	game.pick_up("treasure")
	game.deposit_cargo()
	game.buy_upgrade(game.offers[0])
	var offers_after: Array = game.offers.duplicate()
	var drops: Array[String] = []
	for e in enemies.slice(0, 2):
		var at: Vector3 = e.global_position
		e.take_damage(10000.0)
		drops.append(str(at.snapped(Vector3.ONE * 0.01)))
	await process_frame
	for c in main.get_children():
		if c is Area3D and c.get("lifetime") == Balance.DROP_LIFETIME:
			drops.append(c.kind)
	main.queue_free()
	await process_frame
	await process_frame
	return {"start": start, "treasures": treasures, "enemies": enemy_spots,
			"offers_after": offers_after, "drops": drops}


func _run() -> void:
	game = root.get_node("Game")
	SaveGame.path = TEST_PATH
	# En omgång med lite framsteg som sparas
	game.new_game(2026)
	await _play_round()
	var saved := SaveGame.read()
	check("Framsteg sparat innan ny omgång (skatter i förrådet: %s)" % saved.storage.treasure, int(saved.storage.treasure) > 0)
	# Två nya omgångar med samma frö
	game.new_game(2026)
	saved = SaveGame.read()
	check("Ny omgång nollställer sparfilen", int(saved.storage.treasure) == 0
			and saved.upgrades.values().all(func(v): return int(v) == 0) and int(saved.save_version) == SaveGame.VERSION)
	check("Ny omgång nollställer spelet", game.storage.treasure == 0 and game.hp == Balance.MAX_HP
			and game.upgrade_levels.values().all(func(v): return v == 0))
	var first := await _play_round()
	game.new_game(2026)
	var second := await _play_round()
	check("Samma start (förråd, material, uppgraderingar, erbjudanden)", first.start == second.start)
	check("Samma skatter (%d st)" % first.treasures.size(), first.treasures == second.treasures)
	check("Samma fiender och patrullmål (%d st)" % first.enemies.size(), first.enemies == second.enemies)
	check("Samma erbjudanden efter ett köp", first.offers_after == second.offers_after)
	check("Samma drops", first.drops == second.drops)
	# Ett annat frö ger en annan omgång
	game.new_game(99)
	var other := await _play_round()
	check("Ett annat frö ger andra skatter", other.treasures != first.treasures)
	SaveGame.delete()
	SaveGame.path = SaveGame.DEFAULT_PATH
	SeededRandom.reset(SeededRandom.DEFAULT_SEED)
	game.reset()
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
