extends SceneTree
## Test av seedad slump (Pace 14 steg 5): samma världsfrö ger samma drops två gånger
## i rad, och ett annat frö ger andra. Körs med:
##   godot --headless -s res://tests/test_seed.gd
## Skriver "RESULTAT: 0 fel" när allt stämmer.

var _errors := 0


func check(text: String, ok: bool) -> void:
	print(("OK   " if ok else "FEL  ") + text)
	if not ok:
		_errors += 1


func _initialize() -> void:
	_run.call_deferred()


## Startar en ny omgång med ett visst frö, sänker tre fiender och returnerar
## alla drops (sort och plats) samt skatternas platser.
func _play(world_seed: int) -> Dictionary:
	var game := root.get_node("Game")
	SeededRandom.reset(world_seed)
	game.reset()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	# Skepp utan flock (Måsarnas flockar ligger tätt, då blir det svårt att säga vems drops är vems)
	var enemies := get_nodes_in_group("enemy").filter(func(e: Node) -> bool: return e.flock.is_empty())
	enemies.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	var drops: Array[String] = []
	var spots: Array[Vector3] = []
	for e in enemies.slice(0, 3):
		spots.append(e.global_position)
		e.take_damage(10000.0)
	await process_frame  # drops läggs ut i slutet av bildrutan
	# Fienderna hinner falla olika långt beroende på bildrutornas längd, så dropsens
	# plats jämförs i sidled från platsen där fienden sjönk.
	for c in main.get_children():
		if c is Area3D and c.get("lifetime") == Balance.DROP_LIFETIME:
			var spot: Vector3 = spots[0]
			for sp in spots:
				if Vector2(sp.x - c.position.x, sp.z - c.position.z).length() < Vector2(spot.x - c.position.x, spot.z - c.position.z).length():
					spot = sp
			var off := Vector2(c.position.x - spot.x, c.position.z - spot.z).snapped(Vector2.ONE * 0.01)
			drops.append("%s@%s" % [c.kind, off])
	var treasures: Array[String] = []
	for s in get_nodes_in_group("treasure_site"):
		treasures.append(str(s.position.snapped(Vector3.ONE * 0.01)))
	main.queue_free()
	await process_frame
	await process_frame
	return {"drops": drops, "treasures": treasures}


func _run() -> void:
	var first := await _play(2026)
	var second := await _play(2026)
	var other := await _play(777)
	check("Fiender släppte drops (%d st)" % first.drops.size(), first.drops.size() >= 3)
	check("Samma frö ger samma drops två gånger i rad", first.drops == second.drops)
	check("Samma frö ger samma skatter", first.treasures == second.treasures)
	check("Ett annat frö ger andra drops", first.drops != other.drops)
	SeededRandom.reset(SeededRandom.DEFAULT_SEED)
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
