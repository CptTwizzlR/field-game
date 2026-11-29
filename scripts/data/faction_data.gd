class_name FactionData
extends Resource
## En Faction (data/factions/*.tres). Används från Pace 7, då fienderna delas in i Factions.

@export var id := ""
@export var name := ""
@export var sail_color := Color.WHITE
@export var animal := ""                      ## Djurart i besättningen
@export var special_drops: Array[String] = []  ## Sorter (ItemData.id) bara den här Factionen släpper
