class_name ItemData
extends Resource
## En sorts sak man kan plocka upp (data/items/*.tres): skatt, cargo eller material.

@export var id := ""                 ## Nyckel i koden, t.ex. "barrel"
@export var singular := ""           ## "tunna"
@export var plural := ""             ## "tunnor"
## "treasure" = skatt, "cargo" = tas hem till hamnen, "material" = reparation och uppgraderingar
@export_enum("treasure", "cargo", "material") var category := "cargo"
@export var beam_color := Color(1, 1, 1, 0.14)  ## Ljuspelaren som syns på håll
@export var order := 0               ## Ordning i listor (lägst först)
