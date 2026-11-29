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
	game.upgrade_levels.cargo = 2
	SeededRandom.world_seed = 4242
	check("Sparar till user://", SaveGame.save(game, TEST_PATH))
	var data := SaveGame.read(TEST_PATH)
	check("save_version = %s" % data.get("save_version"), data.get("save_version") == 1)
	check("Världsfröet sparat", int(data.get("world_seed", 0)) == 4242)
	check("Förrådet sparat", int(data.storage.treasure) == 7 and int(data.storage.barrel) == 2)
	check("Materialen sparade", int(data.materials.plank) == 3)
	check("Uppgraderingarna sparade", int(data.upgrades.cargo) == 2)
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
	SeededRandom.reset(SeededRandom.DEFAULT_SEED)
	game.reset()
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
