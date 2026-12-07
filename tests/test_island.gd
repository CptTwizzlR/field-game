extends SceneTree
## Test av hamnön (Pace 20 steg 5): skatter, fiender, start och sparfiler fungerar med
## hamnen på ön. Körs med:
##   godot --headless -s res://tests/test_island.gd -- --no-save
## Skriver "RESULTAT: 0 fel" när allt stämmer. Rör inte spelarens riktiga sparfil.

var _errors := 0
var game: Node


func check(text: String, ok: bool) -> void:
	print(("OK   " if ok else "FEL  ") + text)
	if not ok:
		_errors += 1


func _initialize() -> void:
	_run.call_deferred()


func _start_world() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.world.build_all_now()
	await create_timer(1.0).timeout
	return main


func _run() -> void:
	game = root.get_node("Game")
	# Gamla sparfiler (version 1 och 2) laddas, och man startar på hamnön
	for f in ["save_v1.json", "save_v2.json"]:
		SaveGame.path = "res://tests/saves/" + f
		check("%s laddas" % f, game.load_save())
		var m: Node = await _start_world()
		var ship: Node3D = m.get_node("Ship")
		var sp := Vector2(ship.global_position.x, ship.global_position.z)
		check("%s: skeppet startar på hamnön, i hamnen (%s)" % [f, sp.snapped(Vector2.ONE * 0.1)],
				m.world.on_home_island(sp.x, sp.y) and game.player_in_harbor and game.is_player_safe())
		m.queue_free()
		await process_frame
		await process_frame
	SaveGame.path = SaveGame.DEFAULT_PATH
	SeededRandom.reset(SeededRandom.DEFAULT_SEED)
	game.reset()

	var main: Node = await _start_world()
	var world: Node = main.world
	var ship: RigidBody3D = main.get_node("Ship")
	var c: Vector2 = world.HOME_ISLAND.center
	# Hamnen ligger på ön
	check("Hamnen ligger på ön", world.on_home_island(main.HARBOR_POS.x, main.HARBOR_POS.y))
	# Skatter: alla finns, inga på eller runt ön
	var sites := get_nodes_in_group("treasure_site")
	var on_island := sites.filter(func(s): return world.on_home_island(s.position.x, s.position.z, 12.0))
	check("Skatterna finns (%d st)" % sites.size(), sites.size() == Balance.TREASURE_COUNT + 1)  # + första skatten (mjuk start)
	check("Inga skatter på eller runt ön (%d)" % on_island.size(), on_island.is_empty())
	# Fiender: ingen nära ön, alla minst ENEMY_MIN_DIST_HARBOR från hamnen
	var enemies := get_nodes_in_group("enemy")
	var nearest := INF
	for e in enemies:
		nearest = minf(nearest, Vector2(e.position.x, e.position.z).distance_to(main.HARBOR_POS))
	check("Fienderna skapas långt från hamnen (närmast %.0f m)" % nearest, nearest >= main.ENEMY_MIN_DIST_HARBOR - 1.0)
	# En fiende som jagar ger upp när spelaren kommer upp på ön
	for e in enemies.slice(1):
		e.queue_free()
	var enemy: Node3D = enemies[0]
	ship.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(c.x, 0.3, c.y + 40)))
	enemy.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(c.x + 4, 0.3, c.y + 55)))
	await create_timer(1.0).timeout
	check("Fienden jagar i sundet", enemy.state == enemy.State.CHASE)
	ship.teleport(Transform3D(Basis.IDENTITY, Vector3(c.x, 3.0, c.y)))
	var closest := INF
	for i in 40:
		await create_timer(0.25).timeout
		closest = minf(closest, Vector2(enemy.global_position.x, enemy.global_position.z).distance_to(c))
	check("Fienden ger upp när spelaren är på ön", enemy.state != enemy.State.CHASE and game.is_player_safe())
	check("Fienden kommer inte upp på ön (närmast %.0f m från mitten)" % closest, closest > world.HOME_ISLAND.radius + 5.0)
	# Sjunker skeppet kommer man tillbaka till hamnön
	game.player_on_island = false
	game.player_in_harbor = false
	game.invulnerable_time = 0.0
	ship.teleport(Transform3D(Basis.IDENTITY, Vector3(c.x, 0.3, c.y + 45)))
	await create_timer(0.5).timeout
	game.damage(1000.0)
	await create_timer(0.5).timeout
	var sp := Vector2(ship.global_position.x, ship.global_position.z)
	check("Efter att ha sjunkit är skeppet tillbaka på hamnön", world.on_home_island(sp.x, sp.y))
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
