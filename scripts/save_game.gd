class_name SaveGame
## Sparfilen (Pace 14 steg 6): en JSON-fil i user://, som fungerar även på webben
## (där sparas den i webbläsarens lagring).
##
## Innehåll: versionsnummer, världsfrö, hamnens förråd, material och uppgraderingar.
##
## Ändras formatet (Pace 14 steg 7):
##   1. Höj VERSION.
##   2. Lägg till en funktion _migrate_from_N i MIGRATIONS som gör om en fil från
##      version N till N + 1 (t.ex. ger ett nytt fält ett startvärde).
##   3. Spara en exempelfil för den nya versionen i tests/saves/save_vN.json.
## En gammal sparfil uppgraderas då steg för steg (1 → 2 → 3 …) i stället för att kastas.

const VERSION := 1

## Migreringar: version -> funktion som gör om en fil från den versionen till nästa.
## Version 1 är den första, så än så länge finns inga.
const MIGRATIONS := {}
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


## Läser sparfilen och uppgraderar den till nuvarande version. Tom om ingen finns,
## om den är trasig eller om den kommer från en nyare version av spelet.
static func load_migrated(from: String = "") -> Dictionary:
	return migrate(read(from))


## Uppgraderar en sparfil steg för steg till VERSION.
static func migrate(data: Dictionary) -> Dictionary:
	if data.is_empty() or not data.has("save_version"):
		return {}
	var version := int(data.save_version)
	if version > VERSION:
		push_warning("Sparfilen är från en nyare version (%d) – startar en ny omgång" % version)
		return {}
	while version < VERSION:
		if not MIGRATIONS.has(version):
			push_warning("Ingen migrering från version %d – startar en ny omgång" % version)
			return {}
		data = MIGRATIONS[version].call(data)
		version += 1
		data.save_version = version
	return data


## Lägger in en (migrerad) sparfil i spelet. Okända sorter hoppas över och saknade
## blir 0, så att filen fungerar även om sakerna eller uppgraderingarna ändras.
static func apply(game: Node, data: Dictionary) -> void:
	for kind in game.storage:
		game.storage[kind] = int(data.get("storage", {}).get(kind, 0))
	for kind in game.materials:
		game.materials[kind] = int(data.get("materials", {}).get(kind, 0))
	for id in game.upgrade_levels:
		game.upgrade_levels[id] = clampi(int(data.get("upgrades", {}).get(id, 0)), 0, Balance.UPGRADE_MAX_LEVEL)
