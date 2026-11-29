class_name UpgradeData
extends Resource
## En uppgradering i hamnen (data/upgrades/*.tres). Bonusen per nivå är en
## balanssiffra och ligger i Balance.UPGRADE_BONUS.

@export var id := ""            ## Nyckel i koden, t.ex. "top_speed"
@export var name := ""          ## Namnet som visas i hamnen
## Beskrivning; %d byts mot bonusen (i procent om `percent` är på), %% blir ett procenttecken.
@export var desc_format := ""
@export var percent := true     ## Visa bonusen i procent (0,2 → 20)
@export var order := 0          ## Ordning i listor (lägst först)


## Beskrivningen med bonusen ifylld, t.ex. "+20 % toppfart på land och vatten".
func description(bonus: float) -> String:
	return desc_format % roundi(bonus * 100.0 if percent else bonus)
