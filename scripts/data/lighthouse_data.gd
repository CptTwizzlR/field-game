class_name LighthouseData
extends Resource
## En fyr i main questen (Pace 25, data/lighthouses/*.tres). 16 fyrar, 4 per område.
## Ett område hör till en Faction (FactionData.id): gul = Smör, blå = Pingviner,
## röd = Tvättbjörnar, grön = Krokodiler. Platsen anges som riktning och avstånd från
## hamnön, och fyren ställs sedan på närmaste bra kustplats (världen är seedad).

@export var id := ""
@export var area := "yellow"     ## Område = Factionens id
@export var number := 1          ## 1–4 inom området (i den ordning man tänder dem)
@export var angle := 0.0         ## Riktning (rad) inom områdets sektor, 0 = mitt i sektorn
@export var distance := 300.0    ## Avstånd (m) från hamnön
@export var cost_step := 0       ## Hur mycket dimglas: index i Balance.LIGHTHOUSE_DIMGLASS
@export var order := 0           ## Ordning i listor (lägst först)
## Drömsynen när fyren tänds (steg 6): riktiga bilder när de finns, annars ritade
## platshållare efter motiven ("boat", "bear", "notes", "top", "moon", "star").
@export var dream_images: Array[Texture2D] = []
@export var dream_motifs: Array[String] = []
