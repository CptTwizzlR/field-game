class_name WorldScale
## Alla skalvärden för världen samlade på ett ställe (Pace 9).
## Ändra här för att göra skeppet mindre/större eller världen större/mindre.
## Skeppets fysik (fjädring, flytkraft, svängkraft) räknas om automatiskt efter SHIP_SCALE.

## Skeppets storlek. 1.0 = ursprungliga ca 2,4 × 6,4 m.
const SHIP_SCALE := 0.2

## Världens storlek i meter (kant till kant). Osynliga väggar ligger vid ± WORLD_SIZE / 2.
const WORLD_SIZE := 2000.0

## Hur många öar som finns i världen.
const ISLAND_COUNT := 24

## Siktavstånd: där avståndsdimman blir helt tät. Allt (terräng, växtlighet, ruiner,
## bosättningar) slutar ritas här, så att webben inte ritar sådant som ändå inte syns.
## Dimman (atmosphere.gd) och alla ritavstånd utgår från den här konstanten.
const FOG_END := 350.0

## Avstånd i meter mellan terrängens punkter (lägre = finare, men tyngre för webben).
const TERRAIN_SPACING := 2.0


static func world_limit() -> float:
	return WORLD_SIZE / 2.0
