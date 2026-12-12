class_name TraderData
extends Resource
## En handlare i hamnen (Pace 6, data/traders/*.tres): en Dumpling vid ett stånd som dyker
## upp när hamnen når `unlock_level`.

@export var id := ""                 ## Nyckel i koden, t.ex. "salvager"
@export var name := ""               ## "Vrakhandlaren"
@export var color := Color.WHITE     ## Dumplingens färg (och färgen i handelsmenyn)
@export var unlock_level := 2        ## Hamnens nivå då handlaren kommer
## Var Dumplingen står, i hamnmodellens mått (som i harbor.gd, MODEL_SCALE) – vid sitt stånd
@export var stand := Vector3.ZERO
@export var order := 0               ## Ordning i listor (lägst först)
