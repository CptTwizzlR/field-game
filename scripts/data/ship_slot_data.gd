class_name ShipSlotData
extends Resource
## En plats för en del på skeppet (Pace 10, data/ship_slots/*.tres): däck, drivlina, segel,
## skrov, roder, pansar, ramm och lastrum. Varje plats har en nivå 1–4 (Game.ship_slots);
## värdena per nivå finns i Balance.SHIP_SLOT_LEVELS (Game.slot_value läser dem).

@export var id := ""           ## Nyckel i koden, t.ex. "tires"
@export var name := ""         ## "Däck"
@export_enum("Rörelse", "Försvar", "Övrigt") var group := "Rörelse"
@export var affects := ""      ## Vad delen påverkar (visas i hamnmenyn senare)
@export var order := 0         ## Ordning i listor
