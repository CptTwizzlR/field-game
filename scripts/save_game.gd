class_name SaveGame
## Sparfilen (Pace 14 steg 6): en JSON-fil i user://, som fungerar även på webben
## (där sparas den i webbläsarens lagring).
##
## Innehåll: versionsnummer, världsfrö, hamnens förråd, material och uppgraderingar.
## Ändras formatet: höj VERSION och lägg till en migrering från den förra versionen.

const VERSION := 1
const DEFAULT_PATH := "user://save.json"
## Var sparfilen ligger (testerna byter till en egen fil så att den riktiga inte rörs).
static var path := DEFAULT_PATH


## Gör en sparfil av spelets tillstånd.
static func make(game: Node) -> Dictionary:
	return {
		"save_version": VERSION,
		"world_seed": SeededRandom.world_seed,
		"storage": game.storage.duplicate(),
		"materials": game.materials.duplicate(),
		"upgrades": game.upgrade_levels.duplicate(),
	}


## Sparar spelet. Returnerar true om det gick.
static func save(game: Node, to: String = "") -> bool:
	var file := FileAccess.open(to if to != "" else path, FileAccess.WRITE)
	if file == null:
		push_warning("Kunde inte spara: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(make(game), "\t"))
	file.close()
	return true


## Läser en sparfil som den ligger på disk (utan migrering). Tom om ingen finns.
static func read(from: String = "") -> Dictionary:
	var p := from if from != "" else path
	if not FileAccess.file_exists(p):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(p))
	return data if data is Dictionary else {}


static func delete(from: String = "") -> void:
	var p := from if from != "" else path
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)
