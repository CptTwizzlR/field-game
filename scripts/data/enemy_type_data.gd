class_name EnemyTypeData
extends Resource
## En sorts fiendeskepp (data/enemies/*.tres). Liv, fart och skada står i balansfilen.

@export var id := ""
@export var name := ""
@export var sail_color := Color(0.22, 0.2, 0.2)
@export var hull_color := Color(0.3, 0.24, 0.2)
@export_enum("dumpling", "butter") var crew := "dumpling"  ## Besättningen: Dumplings eller smörpaket (Pace 25)
@export var faction := ""        ## Factionens id (tomt = vanliga pirater)
