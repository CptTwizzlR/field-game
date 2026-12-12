extends SceneTree
## Test av sparfilen (Pace 14 steg 6–7). Körs med:
##   godot --headless -s res://tests/test_save.gd
## Skriver "RESULTAT: 0 fel" när allt stämmer. Rör inte spelarens riktiga sparfil.

const TEST_PATH := "user://test_save.json"
var _errors := 0


func check(text: String, ok: bool) -> void:
	print(("OK   " if ok else "FEL  ") + text)
	if not ok:
		_errors += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := root.get_node("Game")
	game.reset()
	# Steg 6: sparfilen har versionsnummer och innehåller förråd, material, uppgraderingar och frö
	game.storage.treasure = 7
	game.storage.barrel = 2
	game.materials.plank = 3
	game.ship_slots.cargo_hold = 3
	SeededRandom.world_seed = 4242
	check("Sparar till user://", SaveGame.save(game, TEST_PATH))
	var data := SaveGame.read(TEST_PATH)
	check("save_version = %s" % data.get("save_version"), int(data.get("save_version")) == SaveGame.VERSION)
	check("Kaptenens val sparas", data.has("captain"))
	check("Världsfröet sparat", int(data.get("world_seed", 0)) == 4242)
	check("Förrådet sparat", int(data.storage.treasure) == 7 and int(data.storage.barrel) == 2)
	check("Materialen sparade", int(data.materials.plank) == 3)
	check("Delarnas nivåer sparade", int(data.ship_slots.cargo_hold) == 3 and not data.has("upgrades"))
	SaveGame.delete(TEST_PATH)
	check("Testfilen borttagen", not FileAccess.file_exists(TEST_PATH))
	# Autosparning när lasten lämnas in i hamnen
	SaveGame.path = TEST_PATH
	game.onboard.crate = 1
	game.deposit_cargo()
	data = SaveGame.read()
	check("Inlämning i hamnen sparar automatiskt (lådor i förrådet: %s)" % data.get("storage", {}).get("crate"),
			int(data.get("storage", {}).get("crate", 0)) == 1)
	SaveGame.delete()
	SaveGame.path = SaveGame.DEFAULT_PATH
	# Steg 7: alla exempelfiler i tests/saves/ laddas och uppgraderas till nuvarande version
	var files := Array(DirAccess.get_files_at("res://tests/saves/")).filter(func(f): return f.ends_with(".json"))
	check("Exempelfil för varje version 1–%d" % SaveGame.VERSION, files.size() >= SaveGame.VERSION)
	for f in files:
		var migrated := SaveGame.load_migrated("res://tests/saves/" + f)
		check("%s laddas och blir version %d" % [f, SaveGame.VERSION],
				not migrated.is_empty() and int(migrated.save_version) == SaveGame.VERSION)
	# Version 1 (före Dumplings) får standardkaptenen vid migreringen
	var v1 := SaveGame.load_migrated("res://tests/saves/save_v1.json")
	check("Version 1 → 2 ger kaptenen standardutseende", v1.get("captain", {}) == {"color": "dough", "size": "medium"})
	SaveGame.path = "res://tests/saves/save_v2.json"
	check("Version 2 laddar kaptenens val (taro, liten)", game.load_save() and game.captain == {"color": "taro", "size": "small"})
	# Version 2 → 3 ger skeppets delsystem startnivån; version 3 laddar nivåerna
	var v2 := SaveGame._migrate_from(2, SaveGame.read("res://tests/saves/save_v2.json"))
	check("Version 2 → 3 ger alla delsystem nivå 1 (%d st)" % v2.get("ship_slots", {}).size(),
			v2.get("ship_slots", {}).size() == 8 and v2.ship_slots.values().all(func(v): return int(v) == 1))
	SaveGame.path = "res://tests/saves/save_v3.json"
	# Segel 2 i filen, men den gamla toppfartsuppgraderingen (nivå 3) blir segel 3 i version 8
	check("Version 3 laddar delsystemens nivåer (segel 3, däck 1)", game.load_save() and game.ship_slots.sail == 3 and game.ship_slots.tires == 1)
	# Version 3 → 4 (Pace 22): inga uppdrag; version 4 laddar aktiva och klara uppdrag
	var v3 := SaveGame.load_migrated("res://tests/saves/save_v3.json")
	check("Version 3 → 4 ger tomma uppdrag", v3.get("quests", {}) == {"active": [], "done": []})
	SaveGame.path = "res://tests/saves/save_v4.json"
	check("Version 4 laddar uppdragen (1 aktivt, fäst, med mål; 1 klart)", game.load_save()
			and game.quests_active.size() == 1 and game.quests_active[0].id == "hunt_raider"
			and game.quests_active[0].pinned and game.quests_active[0].target == [120.5, -80.0]
			and game.quests_done == ["find_old_chest"])
	check("Okänt uppdrag i sparfilen hoppas över", game.active_quest("finns_inte_langre").is_empty())
	# Version 4 → 5 (Pace 25): inga tända fyrar; version 5 laddar de tända (okända hoppas över)
	var v4 := SaveGame.load_migrated("res://tests/saves/save_v4.json")
	check("Version 4 → 5 ger inga tända fyrar", v4.get("lighthouses", {}) == {"lit": []})
	SaveGame.path = "res://tests/saves/save_v5.json"
	check("Version 5 laddar tända fyrar (smor_1)", game.load_save() and game.lighthouses_lit == ["smor_1"])
	# Version 5 → 6 (Pace 25 steg 7): inga drömskärvor; version 6 laddar dem
	var v5 := SaveGame.load_migrated("res://tests/saves/save_v5.json")
	check("Version 5 → 6 ger 0 drömskärvor", int(v5.get("dream_shards", -1)) == 0)
	SaveGame.path = "res://tests/saves/save_v6.json"
	check("Version 6 laddar drömskärvorna (5)", game.load_save() and game.dream_shards == 5)
	var v6 := SaveGame.load_migrated("res://tests/saves/save_v6.json")
	check("Version 6 → 7 ger vanliga däck", v6.get("ship_parts", {}).get("tires", "") == "tires_standard")
	SaveGame.path = "res://tests/saves/save_v7.json"
	check("Version 7 laddar sanddäcken", game.load_save() and game.ship_parts.tires == "tires_sand")
	var v7 := SaveGame.load_migrated("res://tests/saves/save_v7.json")
	var s7: Dictionary = v7.get("ship_slots", {})
	check("Version 7 → 8: gamla uppgraderingar blir delarnas nivåer (%s)" % str(s7),
			int(s7.drivetrain) == 3 and int(s7.sail) == 3 and int(s7.hull) == 2 and int(s7.cargo_hold) == 3
			and int(s7.rudder) == 1 and not v7.has("upgrades"))
	var v8 := SaveGame.load_migrated("res://tests/saves/save_v8.json")
	check("Version 8 → 9: hamnen på nivå 1", int(v8.get("harbor_level", 0)) == 1)
	SaveGame.path = "res://tests/saves/save_v9.json"
	check("Version 9 laddar hamnens nivå 2", game.load_save() and game.harbor_level == 2)
	SaveGame.path = "res://tests/saves/save_v8.json"
	check("Version 8 laddar delarna (pansar 2 = mer liv)", game.load_save() and game.ship_slots.armor == 2
			and game.hp == game.max_hp() and game.max_hp() > Balance.MAX_HP)
	# Hela laddningen in i spelet, med exempelfilen för version 1
	SaveGame.path = "res://tests/saves/save_v1.json"
	check("load_save() hittar sparfilen", game.load_save())
	check("Förrådet laddat (12 skatter, 2 tunnor)", game.storage.treasure == 12 and game.storage.barrel == 2)
	check("Materialen laddade (3 plankor, 1 vrakdel)", game.materials.plank == 3 and game.materials.wreck == 1)
	check("Uppgraderingarna blev delar (drivlina 3, segel 3, lastrum 3)", game.ship_slots.drivetrain == 3
			and game.ship_slots.sail == 3 and game.ship_slots.cargo_hold == 3)
	check("Lastrummet följer nivån (%d platser)" % game.capacity(), game.capacity() == Balance.SHIP_SLOT_LEVELS.cargo_hold.capacity[2])
	check("Världsfröet laddat", SeededRandom.world_seed == 2026)
	SaveGame.path = SaveGame.DEFAULT_PATH
	# Trasiga och för nya filer kastas inte in i spelet
	check("Fil från en nyare version laddas inte", SaveGame.migrate({"save_version": SaveGame.VERSION + 1}).is_empty())
	check("Fil utan versionsnummer laddas inte", SaveGame.migrate({"storage": {}}).is_empty())
	check("Saknad sparfil = ny omgång", SaveGame.load_migrated("user://finns_inte.json").is_empty())
	SeededRandom.reset(SeededRandom.DEFAULT_SEED)
	game.reset()
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
