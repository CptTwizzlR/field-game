class_name EnemyTypeData
extends Resource
## En sorts fiendeskepp (data/enemies/*.tres). Liv, fart och skada står i balansfilen –
## piratsorternas skillnader (Pace 23) i Balance.PIRATE_KINDS, efter sortens id.

@export var id := ""
@export var name := ""
@export var sail_color := Color(0.22, 0.2, 0.2)
@export var hull_color := Color(0.3, 0.24, 0.2)
## Besättningen: Dumplings, smörpaket (Pace 25) eller piratsorternas djur (Pace 23)
@export_enum("dumpling", "butter", "cat", "gull", "frog") var crew := "dumpling"
@export var faction := ""        ## Factionens id (tomt = vanliga pirater)
## Piratsort (Pace 23): vanliga pirater av fyra sorter som spelar olika
@export var pirate := false
## Hur sorten beter sig: allround (Dumplings), fast (Katter), flock (Måsar), tough (Grodor)
@export_enum("allround", "fast", "flock", "tough") var behavior := "allround"
@export var icon := ""           ## Ikon i UiTheme (t.ex. på kartor och kort)
## Besättningens färger (en färgsättning per skepp). Tomt = Dumplings-piraternas färger.
@export var crew_colors: Array[Color] = []
@export var order := 0
