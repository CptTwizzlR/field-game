class_name SaveGame
## Sparfilen (Pace 14 steg 6): en JSON-fil i user://, som fungerar även på webben
## (där sparas den i webbläsarens lagring).
##
## Innehåll: versionsnummer, världsfrö, hamnens förråd, material, skeppets delar och
## kaptenens utseende (från version 2).
##
## Ändras formatet (Pace 14 steg 7):
##   1. Höj VERSION.
##   2. Lägg till ett fall i _migrate_from() som gör om en fil från version N till
##      N + 1 (t.ex. ger ett nytt fält ett startvärde).
##   3. Spara en exempelfil för den nya versionen i tests/saves/save_vN.json.
## En gammal sparfil uppgraderas då steg för steg (1 → 2 → 3 …) i stället för att kastas.

## 1 = Pace 14. 2 = Pace 19: kaptenens utseende ("captain"). 3 = Pace 10: skeppets
## delsystem och deras nivåer ("ship_slots"). 4 = Pace 22: uppdragen ("quests").
## 5 = Pace 25: tända fyrar. 6 = Pace 25: drömskärvor. 7 = Pace 10 steg 3: vilken sorts
## del som sitter på platserna, t.ex. sanddäck ("ship_parts"). 8 = Pace 10 steg 6: de gamla
## uppgraderingarna ("upgrades") blir delarnas nivåer. 9 = Pace 6 steg 2: hamnens nivå
## ("harbor_level").
const VERSION := 9
const DEFAULT_PATH := "user://save.json"
## Version 7 → 8: vilka delar de gamla uppgraderingarna blir.
const OLD_UPGRADES := {"top_speed": ["drivetrain", "sail"], "acceleration": ["drivetrain", "hull"],
		"turning": ["rudder", "tires"], "cargo": ["cargo_hold"]}
## Var sparfilen ligger (testerna byter till en egen fil så att den riktiga inte rörs).
static var path := DEFAULT_PATH


## Gör en sparfil av spelets tillstånd.
static func make(game: Node) -> Dictionary:
	return {
		"save_version": VERSION,
		"world_seed": SeededRandom.world_seed,
		"storage": game.storage.duplicate(),
		"materials": game.materials.duplicate(),
		"captain": game.captain.duplicate(),
		"ship_slots": game.ship_slots.duplicate(),
		"ship_parts": game.ship_parts.duplicate(),
		"quests": {"active": game.quests_active.duplicate(true), "done": game.quests_done.duplicate()},
		"lighthouses": {"lit": game.lighthouses_lit.duplicate()},
		"dream_shards": game.dream_shards,
		"harbor_level": game.harbor_level,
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
		var next := _migrate_from(version, data)
		if next.is_empty():
			push_warning("Ingen migrering från version %d – startar en ny omgång" % version)
			return {}
		data = next
		version += 1
		data.save_version = version
	return data


## Gör om en sparfil från `version` till nästa version. Tom om det inte går.
static func _migrate_from(version: int, data: Dictionary) -> Dictionary:
	match version:
		1:  # Pace 19: kaptenen får standardutseendet (vanlig deg, mellanstorlek)
			data.captain = {"color": "dough", "size": "medium"}
			return data
		2:  # Pace 10: alla delar börjar på startnivån
			var slots := {}
			for slot: ShipSlotData in GameData.ship_slots():
				slots[slot.id] = Balance.SHIP_SLOT_START_LEVEL
			data.ship_slots = slots
			return data
		3:  # Pace 22: inga uppdrag tagna än
			data.quests = {"active": [], "done": []}
			return data
		4:  # Pace 25: inga fyrar tända än
			data.lighthouses = {"lit": []}
			return data
		5:  # Pace 25 steg 7: inga drömskärvor än
			data.dream_shards = 0
			return data
		7:  # Pace 10 steg 6: gamla uppgraderingar (nivå 0–5) blir delarnas nivåer (1–4)
			var slots: Dictionary = data.get("ship_slots", {})
			var old: Dictionary = data.get("upgrades", {})
			for id in OLD_UPGRADES:
				var level := 1 + ceili(int(old.get(id, 0)) * 3.0 / 5.0)
				for slot in OLD_UPGRADES[id]:
					slots[slot] = maxi(int(slots.get(slot, 1)), level)
			data.ship_slots = slots
			data.erase("upgrades")
			return data
		8:  # Pace 6 steg 2: hamnen är inte utbyggd än
			data.harbor_level = 1
			return data
		6:  # Pace 10 steg 3: standardsorten på alla platser
			data.ship_parts = GameData.default_ship_parts()
			return data
	return {}


## Lägger in en (migrerad) sparfil i spelet. Okända sorter hoppas över och saknade
## blir 0, så att filen fungerar även om sakerna eller uppgraderingarna ändras.
static func apply(game: Node, data: Dictionary) -> void:
	for kind in game.storage:
		game.storage[kind] = int(data.get("storage", {}).get(kind, 0))
	for kind in game.materials:
		game.materials[kind] = int(data.get("materials", {}).get(kind, 0))
	var cap: Dictionary = data.get("captain", {})
	game.captain = {"color": str(cap.get("color", "dough")), "size": str(cap.get("size", "medium"))}
	# Delarnas sorter: bara sådana som finns och passar platsen, annars standard
	game.ship_parts = GameData.default_ship_parts()
	var parts: Dictionary = data.get("ship_parts", {})
	for slot in parts:
		var p := GameData.ship_part(str(parts[slot]))
		if p != null and p.slot == str(slot):
			game.ship_parts[str(slot)] = p.id
	for id in game.ship_slots:
		game.ship_slots[id] = clampi(int(data.get("ship_slots", {}).get(id, Balance.SHIP_SLOT_START_LEVEL)),
				Balance.SHIP_SLOT_START_LEVEL, Balance.SHIP_SLOT_MAX_LEVEL)
	# Uppdrag: bara sådana som finns i data/quests/ (ett borttaget uppdrag hoppas över)
	var quests: Dictionary = data.get("quests", {})
	game.quests_active.clear()
	for q in quests.get("active", []):
		if q is Dictionary and GameData.quest(str(q.get("id", ""))) != null \
				and game.quests_active.size() < Balance.QUEST_MAX_ACTIVE:
			var target: Array = q.get("target", [])
			game.quests_active.append({"id": str(q.id), "pinned": bool(q.get("pinned", false)),
					"progress": int(q.get("progress", 0)),
					"target": [float(target[0]), float(target[1])] if target.size() == 2 else []})
	game.quests_done.clear()
	for id in quests.get("done", []):
		if GameData.quest(str(id)) != null and not game.quests_done.has(str(id)):
			game.quests_done.append(str(id))
	# Tända fyrar: bara sådana som finns i data/lighthouses/
	game.lighthouses_lit.clear()
	for id in data.get("lighthouses", {}).get("lit", []):
		if GameData.lighthouse(str(id)) != null and not game.lighthouses_lit.has(str(id)):
			game.lighthouses_lit.append(str(id))
	game.hp = game.max_hp()  # pansrets nivå kan ge mer liv
	game.dream_shards = clampi(int(data.get("dream_shards", 0)), 0, Balance.DREAM_SHARD_COUNT)
	game.harbor_level = clampi(int(data.get("harbor_level", 1)), 1, Balance.HARBOR_MAX_LEVEL)
	game.harbor_level_changed.emit()
