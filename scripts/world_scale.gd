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

## Storlek på saker man plockar upp (kistor, last, plankor, skattplatser) i dumplingskala:
## en skattkista blir ungefär lika stor som en Dumpling.
const ITEM_SCALE := 0.35

## Kollisionslager: 1 = allt som skepp krockar med, 2 = bara för kameran
## (buskar, vass och annat man kör igenom, men som kameran inte ska klippa igenom).
const LAYER_SOLID := 1
const LAYER_CAMERA_ONLY := 2
## Lager 3 = marken (terräng och havsbotten). Kameran krockar bara med marken, så att
## den inte dras ned i trädkronor och tak (Pace 15).
const LAYER_GROUND := 3
## Lager 4 = skeppens träffzoner (mast, segel, hjul): osynliga ytor som bara kanonkulor
## letar efter, så att man kan skjuta av en mast utan att masten krockar med träd (Pace 17).
const LAYER_HITZONE := 4

## Siktavstånd i vanlig kamerahöjd: där avståndsdimman blir helt tät (används även för
## biomernas dimma och växtligheten).
const FOG_END := 350.0

## Längsta sikt (m) när man har zoomat ut helt (Pace 18). Dimman och kamerans
## ritavstånd växer med zoomen upp hit; terräng, ruiner och bosättningar ritas hit ut.
## Närmare in styr kamerans "far"-plan (följer dimman), så inget ritas i onödan.
const VIEW_MAX := 700.0

## Prestanda utzoomat (Pace 18 steg 6):
## Små detaljer (buskar, vass, småsten, staketstolpar) ritas bara så här nära kameran (m).
const DETAIL_DISTANCE := 170.0
## Terrängbitar längre bort än så här (m, till bitens mitt) ritas i en grövre version
## med hälften så många punkter åt varje håll (en fjärdedel av trianglarna).
const TERRAIN_LOD_DISTANCE := 230.0

## Avstånd i meter mellan terrängens punkter (lägre = finare, men tyngre för webben).
const TERRAIN_SPACING := 2.0


static func world_limit() -> float:
	return WORLD_SIZE / 2.0
