class_name ShipPartData
extends Resource
## En sorts del som kan sitta på en plats på skeppet (Pace 10 steg 3–4, data/ship_parts/*.tres),
## t.ex. sanddäck eller dubbdäck på platsen "tires". Man väljer en sort per plats
## (Game.ship_parts); platsens nivå (Game.ship_slots) gäller vilken sort som än sitter där.
## Hur bra sorten passar varje underlag och vatten står i Balance.SHIP_PART_FIT.

@export var id := ""            ## Nyckel i koden, t.ex. "tires_sand"
@export var slot := "tires"     ## Platsen den sitter på (ShipSlotData.id)
@export var name := ""          ## "Sanddäck"
@export var color := Color.WHITE  ## Färg på skeppet och i hamnmenyn
@export var order := 0          ## Ordning i listor – den första på varje plats är standard
