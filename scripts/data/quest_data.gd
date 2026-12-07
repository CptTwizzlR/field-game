class_name QuestData
extends Resource
## Ett uppdrag (data/quests/*.tres, Pace 22). Förstås utan att läsa: varje uppdrag har en
## ikon och ett bildkort. Var målet hamnar slumpas (seedat) när man tar uppdraget, inom
## avståndet `distance` från hamnen.
##
## Typer:
## - "find":    gräv upp en skatt som en skattkarta visar ungefär var den ligger
## - "hunt":    sänk en viss pirat som syns på kartan
## - "deliver": frakta cargo från hamnen till någon, t.ex. en Dumpling på en strand

@export var id := ""
@export var title := ""                      ## Kort namn, t.ex. "Den gamla kistan"
@export_enum("find", "hunt", "deliver") var type := "find"
@export var icon := "treasure"               ## Ikon (UiTheme.ICONS)
@export var color := Color("#F6C453")        ## Bildkortets färg
@export var picture: Texture2D               ## Bild på kortet (tom = ritad platshållare)
@export var distance := Vector2(80, 250)     ## Målets avstånd från hamnen (m), från x till y
@export var cargo := ""                      ## "deliver": vad som ska fraktas (ItemData.id)
@export var amount := 1                      ## "deliver": hur många
@export var hunt_difficulty := 0.3           ## "hunt": piratens svårighet 0–1
@export var giver := "board"                 ## "board" = anslagstavlan, annars en Dumpling på hamnön
@export var special := false                 ## Dimuppdrag (Pace 25): glödande kort, svårare
## Belöning när uppdraget är klart: sort (ItemData.id) -> antal
@export var reward := {"treasure": 3}
@export var order := 0
