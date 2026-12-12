class_name GameData
## Läser spelets datafiler i data/ (Pace 14 steg 3) och håller dem i minnet.
## Lägg till en ny del, sak, fiendetyp eller Faction genom att lägga en
## .tres-fil i rätt mapp – koden hittar den själv.

static var _cache := {}


## Alla resurser i en mapp, sorterade efter `order` (om fältet finns) och sedan id.
static func all(folder: String) -> Array:
	if not _cache.has(folder):
		var list: Array = []
		var dir := "res://data/%s/" % folder
		for file in ResourceLoader.list_directory(dir):
			if file.ends_with(".tres"):
				list.append(load(dir + file))
		list.sort_custom(func(a: Resource, b: Resource) -> bool:
			var oa: int = a.get("order") if a.get("order") != null else 0
			var ob: int = b.get("order") if b.get("order") != null else 0
			return oa < ob if oa != ob else a.id < b.id)
		_cache[folder] = list
	return _cache[folder]


## En resurs efter id, eller null.
static func find(folder: String, id: String) -> Resource:
	for r in all(folder):
		if r.id == id:
			return r
	return null


static func item(id: String) -> ItemData:
	return find("items", id)


## Id för alla saker i en kategori ("treasure", "cargo" eller "material").
static func item_ids(category: String) -> Array[String]:
	var ids: Array[String] = []
	for it: ItemData in all("items"):
		if it.category == category:
			ids.append(it.id)
	return ids


static func enemy_type(id: String) -> EnemyTypeData:
	return find("enemies", id)


## Piratsorterna (Pace 23): fiendetyperna med pirate = true – Dumplings, Katter, Måsar, Grodor.
static func pirate_kinds() -> Array:
	return all("enemies").filter(func(t: EnemyTypeData) -> bool: return t.pirate)


static func factions() -> Array:
	return all("factions")


## Main questens fyrar (Pace 25): data/lighthouses/*.tres.
static func lighthouses() -> Array:
	return all("lighthouses")


static func lighthouse(id: String) -> LighthouseData:
	return find("lighthouses", id)


static func faction(id: String) -> FactionData:
	return find("factions", id)


## Uppdragen (Pace 22): data/quests/*.tres.
static func quests() -> Array:
	return all("quests")


static func quest(id: String) -> QuestData:
	return find("quests", id)


## Sorterna av delar (Pace 10 steg 3–4), alla eller bara de som sitter på en viss plats.
static func traders() -> Array:
	return all("traders")


static func trader(id: String) -> TraderData:
	return find("traders", id)


static func ship_parts(slot: String = "") -> Array:
	return all("ship_parts").filter(func(p: ShipPartData) -> bool: return slot == "" or p.slot == slot)


static func ship_part(id: String) -> ShipPartData:
	return find("ship_parts", id)


## Standardsorten på varje plats som har sorter (den första i data/ship_parts/).
static func default_ship_parts() -> Dictionary:
	var parts := {}
	for p: ShipPartData in ship_parts():
		if not parts.has(p.slot):
			parts[p.slot] = p.id
	return parts


## Skeppets platser för delar (Pace 10): däck, drivlina, segel, skrov, roder, pansar, ramm, lastrum.
static func ship_slots() -> Array:
	return all("ship_slots")
