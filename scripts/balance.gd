class_name Balance
## Alla balanssiffror samlade på ett ställe (Pace 14 steg 1).
## Ändra här för att göra spelet lättare eller svårare – inga balanssiffror ska stå
## direkt i andra skript. (Fysikens känsla – fjädring, flytkraft, grepp – ligger kvar i
## ship.gd, och skalvärden för världen i world_scale.gd.)


# --- Spelarens skepp ----------------------------------------------------------

## Startfart (Pace 18 steg 1): toppfart ca 15 km/h utan uppgraderingar.
const PLAYER_LAND_MAX_SPEED := 4.2       ## Toppfart framåt på land (m/s) ≈ 15 km/h
const PLAYER_LAND_ENGINE_FORCE := 2250.0 ## Dragkraft på land (N) – ca 2 s upp till toppfart
const PLAYER_LAND_TURN_RATE := 1.6       ## Svänghastighet på land (rad/s)
const PLAYER_BRAKE_FORCE := 3750.0       ## Bromskraft på land (N)
const PLAYER_WATER_MAX_SPEED := 4.2      ## Toppfart på vatten (m/s) ≈ 15 km/h
const PLAYER_WATER_ENGINE_FORCE := 2700.0
const PLAYER_WATER_TURN_RATE := 1.1

const MAX_HP := 100.0          ## Skrovets liv
const LAVA_DPS := 25.0         ## Skada per sekund i lava

## Bredsidan (gäller både spelaren och fiender som skjuter)
const BROADSIDE_COOLDOWN := 1.4   ## Omladdning: sekunder mellan två salvor per sida
const CANNONBALL_SPEED := 48.0    ## Skotthastighet (m/s)
const CANNONBALL_DAMAGE := 20.0   ## Skada per träff

## Siktet för bredsidan (Pace 16): räckvidd i meter från skeppets sida.
const AIM_LIFT := 2.0                ## Kulans fart uppåt när den skjuts utan sikte (m/s)
## Spridning (±m/s) i sidled, höjdled och framåt – liten i höjdled, annars hamnar kulorna
## långt från siktet (höjden avgör hur länge de flyger)
const BROADSIDE_SPREAD := Vector3(0.4, 0.08, 0.4)
const AIM_DOTS := 14                 ## Prickar längs banan
const AIM_MIN_RANGE := 5.0           ## Siktet närmast skeppet (lätt tryck på L2/R2), m
const AIM_MAX_RANGE := 35.0          ## Siktet längst ut (helt intryckt), m
const AIM_DEFAULT_RANGE := 21.0      ## Räckvidd när siktet inte styrs (t.ex. skott utan sikte)
const AIM_KEY_GROW_SECONDS := 1.5    ## Q/E: så lång tid tar det att hålla siktet från närmast till längst ut
const AIM_SMOOTH := 8.0              ## Hur snabbt siktet följer trycket (högre = snabbare)
const AIM_COLOR := Color(1.0, 0.85, 0.35, 0.85)   ## Bana och landningsring

## Reparation: liv som ett material lagar
const REPAIR_PLANK := 20.0
const REPAIR_WRECK := 35.0


# --- Skeppets delar (Pace 17) -------------------------------------------------

## Varje skepp byggs av delar med eget liv. hp = liv för spelarens skepp (MAX_HP 100);
## fiendernas delar skalas efter fiendens liv. Skrovets två halvor delar på skeppets liv –
## när skrovet tar slut sjunker skeppet. Träffar på andra delar skadar delen, och
## PART_HULL_SHARE av skadan går också in i skrovet.
const SHIP_PARTS := {
	"hull_front": {"name": "Skrov fram", "hp": 50.0},
	"hull_back": {"name": "Skrov bak", "hp": 50.0},
	"mast_lower": {"name": "Nedre mast", "hp": 45.0},
	"mast_upper": {"name": "Övre mast", "hp": 30.0},
	"sail": {"name": "Segel", "hp": 35.0},
	"wheel_left": {"name": "Hjul vänster", "hp": 35.0},
	"wheel_right": {"name": "Hjul höger", "hp": 35.0},
	"rudder": {"name": "Roder", "hp": 30.0},
	"cannons_left": {"name": "Kanoner vänster", "hp": 40.0},
	"cannons_right": {"name": "Kanoner höger", "hp": 40.0},
}
const PART_HULL_SHARE := 0.4     ## Andel av skadan på andra delar som också går in i skrovet
const PART_DAMAGED_AT := 0.6     ## Under så här stor andel liv räknas en del som skadad

## Vad avskjutna delar gör (gånger det vanliga):
const MAST_TOP_LOST_WATER_SPEED := 0.7   ## Övre masten knäckt: mindre segel, långsammare på vatten
const NO_SAIL_WATER_SPEED := 0.4         ## Seglet sönder (masten kvar)
const NO_MAST_WATER_SPEED := 0.3         ## Hela masten borta: inget segel, mycket långsamt på vatten
const WHEEL_LOST_LAND_SPEED := 0.7       ## Hjulen på ena sidan borta: långsammare på land …
const WHEEL_LOST_PULL := 0.45            ## … och drar åt den sidan (rad/s vid full fart)
const RUDDER_LOST_TURN := 0.35           ## Rodret borta: svänger mycket sämre

## Avskjutna delar flyger av och blir till material att plocka upp (Pace 17 steg 6).
const PART_DROPS := {
	"mast_lower": "plank", "mast_upper": "plank", "rudder": "plank",
	"sail": "wreck", "wheel_left": "wreck", "wheel_right": "wreck",
	"cannons_left": "wreck", "cannons_right": "wreck",
}
const DEBRIS_SECONDS := 2.5     ## Så länge en avskjuten del flyger innan den blir en drop


# --- Skeppets delsystem (Pace 10) ---------------------------------------------

const SHIP_SLOT_START_LEVEL := 1   ## Nivå på alla delar från början
const SHIP_SLOT_MAX_LEVEL := 4     ## Högsta nivån
## Vad nästa nivå kostar i hamnen (Pace 10 steg 6) – index 0 = från nivå 1 till 2.
## Skatter tas från förrådet, plankor och vrakdelar från materialen.
const SHIP_SLOT_COST_TREASURE := [2, 6, 12]
const SHIP_SLOT_COST_PLANK := [0, 2, 4]
const SHIP_SLOT_COST_WRECK := [0, 1, 3]

# --- Hamnen växer (Pace 6) -----------------------------------------------------

const HARBOR_MAX_LEVEL := 3            ## Hamnens nivåer 1–3
const HARBOR_LEVEL_COST := [10, 25]    ## Skatter för att bygga ut till nivå 2 och 3
const TRADER_REACH := 4.0              ## Så nära (m) handlaren man måste köra för att handla
## Skatter man får när man säljer en sak till en handlare (Pace 6 steg 4)
const TRADE_SELL_PRICE := {"barrel": 2, "crate": 2, "sack": 1, "wreck": 1, "plank": 1}
## Skatter en sak kostar att köpa av en handlare
const TRADE_BUY_PRICE := {"plank": 2, "wreck": 3, "dimglass": 5}

## Värdena för varje del på nivå 1–4 (Pace 10 steg 2) – index 0 = nivå 1.
## Fartvärden är gånger grundvärdet (1.0 = skeppet som det är från början). Liv, skada och
## lastplatser är riktiga tal; nivå 1 ger samma som MAX_HP och BASE_CAPACITY.
const SHIP_SLOT_LEVELS := {
	"tires":      {"grip": [1.0, 1.15, 1.3, 1.5]},                              ## Grepp på land
	"drivetrain": {"land_speed": [1.0, 1.12, 1.25, 1.4],                        ## Toppfart på land
			"land_accel": [1.0, 1.15, 1.32, 1.5]},                              ## Acceleration på land
	"sail":       {"water_speed": [1.0, 1.12, 1.25, 1.4]},                      ## Toppfart på vatten
	"hull":       {"water_accel": [1.0, 1.1, 1.2, 1.32],                        ## Acceleration på vatten
			"heavy_water": [1.0, 1.15, 1.3, 1.45]},                             ## Fart i tjockt vatten
	"rudder":     {"turn": [1.0, 1.1, 1.2, 1.32]},                              ## Svängar (land och vatten)
	"armor":      {"max_hp": [100.0, 120.0, 145.0, 175.0],                      ## Liv (används i steg 5)
			"damage_taken": [1.0, 0.92, 0.84, 0.75]},                           ## Andel av skadan man tar
	"ram":        {"ram_damage": [6.0, 12.0, 20.0, 30.0],                       ## Skada på fienden vid krock (steg 5)
			"ram_self": [1.0, 0.8, 0.6, 0.4]},                                  ## Andel egen skada vid krock
	"cargo_hold": {"capacity": [5, 7, 9, 12]},                                  ## Platser i lastrummet (steg 5)
}

## Hur bra varje sorts del passar olika underlag och vatten (Pace 10 steg 3–4), gånger
## underlagets vanliga värden (World.SURFACES / WATER_TYPES). Saknas ett underlag = 1.0.
## Däck: "grip" och "speed" på land. Segel och skrov: "speed", "drag", "turn" och "grip"
## på vatten (lätt vatten "light" och tjockt vatten "heavy").
const SHIP_PART_FIT := {
	"tires_standard": {},  # lagom överallt
	"tires_sand": {        # bra i sand, öken och träsk – sämre i snö och på hårt underlag
		"sand": {"grip": 1.35, "speed": 1.25}, "desert": {"grip": 1.45, "speed": 1.35},
		"swamp": {"grip": 1.3, "speed": 1.3}, "snow": {"grip": 0.8, "speed": 0.85},
		"road": {"speed": 0.92}, "grass": {"speed": 0.95}, "mountain": {"grip": 0.9, "speed": 0.9},
	},
	"tires_spike": {       # bra i snö och på berg – sämre i sand och öken
		"snow": {"grip": 2.4, "speed": 1.15}, "mountain": {"grip": 1.2, "speed": 1.1},
		"volcano": {"grip": 1.15}, "sand": {"grip": 0.85, "speed": 0.85},
		"desert": {"grip": 0.8, "speed": 0.8}, "swamp": {"speed": 0.9}, "road": {"speed": 0.95},
	},
	"sail_standard": {},   # lagom överallt
	"sail_big": {          # snabbt i lätt vatten – tungt att svänga, sämre i tjockt vatten
		"light": {"speed": 1.25, "turn": 0.9}, "heavy": {"speed": 0.85, "turn": 0.8},
	},
	"sail_storm": {        # litet och starkt segel: svänger bra och drar i tjockt vatten
		"light": {"speed": 0.92, "turn": 1.2}, "heavy": {"speed": 1.3, "turn": 1.15},
	},
	"hull_standard": {},   # lagom överallt
	"hull_flat": {         # glider ovanpå tjockt vatten – men sladdar i lätt vatten
		"light": {"grip": 0.65}, "heavy": {"speed": 1.4, "drag": 0.6},
	},
	"hull_keel": {         # djup köl: stadig och snabb i lätt vatten – fastnar i tjockt vatten
		"light": {"grip": 1.4, "speed": 1.1}, "heavy": {"speed": 0.8, "drag": 1.3},
	},
}
## Ramm (Pace 10 steg 5): en smäll räknas som ramning om en fiende ligger framför fören,
## inom så många halva skeppslängder (spelarens + fiendens, mitt till mitt) och inom den
## här vinkeln (cos) från fören.
const RAM_REACH_SHIPS := 1.2
const RAM_CONE := 0.5
const RAM_MIN_SPEED := 1.0   ## Spelaren kör mot fienden minst så fort (m/s) = rammar (mindre egen skada)

## HUD:en visar en pil vid underlaget när delen passar bra (över) eller dåligt (under).
const SHIP_PART_FIT_GOOD := 1.06
const SHIP_PART_FIT_BAD := 0.935


# --- Last ---------------------------------------------------------------------

const BASE_CAPACITY := 5   ## Platser i lastrummet på nivå 1 (se SHIP_SLOT_LEVELS.cargo_hold)


# --- Skatter ------------------------------------------------------------------

const TREASURE_COUNT := 60             ## Så många skatter finns ute i världen samtidigt
const TREASURE_RESPAWN_SECONDS := 4.0  ## Tid innan en ny skatt dyker upp
const TREASURE_ON_LAND_CHANCE := 0.5   ## Andel nedgrävda på land (resten i vrak i vattnet)
const TREASURE_VALUE := 1              ## Skatter per skattplats
const HUNT_DURATION := {"dig": 2.5, "fish": 3.0}  ## Sekunder man måste hålla in för att gräva/fiska
## Mjuk start (Pace 21 steg 2): en första skatt på fastlandet mitt emot hamnön, så nära
## att man hittar den direkt. Den är lite större, så att första inlämningen räcker till
## första uppgraderingen (SHIP_SLOT_COST_TREASURE[0]).
const START_TREASURE_DIST := Vector2(45.0, 85.0)  ## Från hamnen (m), från x till y
const START_TREASURE_VALUE := 2


# --- Fiender ------------------------------------------------------------------

const ENEMY_COUNT := 16
const ENEMY_RESPAWN_SECONDS := 20.0
const ENEMY_NEAR_COUNT := 4          ## Så många fiender startar nära hamnen …
const ENEMY_NEAR_RADIUS := 400.0     ## … inom det här avståndet (m)
## Mjuk start (Pace 21 steg 2): piraterna närmast hamnön är alltid de lättaste (nivå 1).
const ENEMY_NEAR_DIFFICULTY := 0.0

## Svårigheten växer med avståndet från hamnen: 0 vid EASY_RADIUS, 1 vid HARD_RADIUS.
const ENEMY_EASY_RADIUS := 150.0
const ENEMY_HARD_RADIUS := 850.0

## Grundfart före svårighet (multipliceras med ENEMY_SPEED_MULT nedan):
## lätta fiender ca 12 km/h, de svåraste strax under spelarens 15 km/h.
const ENEMY_LAND_MAX_SPEED := 3.9
const ENEMY_WATER_MAX_SPEED := 3.9
const ENEMY_LAND_ENGINE_FORCE := 2100.0
const ENEMY_WATER_ENGINE_FORCE := 2475.0

## Värden från lättast (svårighet 0) till svårast (svårighet 1), blandas linjärt.
const ENEMY_HP := Vector2(60.0, 160.0)
const ENEMY_CONTACT_DPS := Vector2(10.0, 28.0)   ## Skada per sekund när fienden är ikapp
const ENEMY_DETECT_RANGE := Vector2(28.0, 45.0)  ## Börjar jaga inom det här avståndet (m)
const ENEMY_GIVE_UP_EXTRA := 25.0                ## Ger upp så här mycket längre bort än den upptäcker
const ENEMY_SPEED_MULT := Vector2(0.85, 1.05)    ## Gånger grundfarten

## Piratsorterna (Pace 23, data/enemies/ med pirate = true): gånger värdena ovan.
## hp = liv, speed = fart, turn = svängar, size = skeppets storlek, flock = skepp per grupp,
## weave = hur långt (m) åt sidorna de sicksackar när de jagar (svårare att träffa),
## hop = sekunder mellan hoppen när de jagar (0 = hoppar inte). Grodor hoppar också direkt
## när de kommer från vatten upp på land eller tvärtom, och när de har fastnat.
const PIRATE_KINDS := {
	"raider": {"hp": 1.0, "speed": 1.0, "turn": 1.0, "size": 1.0, "flock": 1, "weave": 0.0, "hop": 0.0},   # Dumplings: allround
	"cat": {"hp": 0.75, "speed": 1.2, "turn": 1.6, "size": 0.95, "flock": 1, "weave": 7.0, "hop": 0.0},    # Katter: snabba och smidiga
	"gull": {"hp": 0.45, "speed": 1.1, "turn": 1.3, "size": 0.7, "flock": 3, "weave": 0.0, "hop": 0.0},    # Måsar: små, i flock
	"frog": {"hp": 1.7, "speed": 0.75, "turn": 0.8, "size": 1.1, "flock": 1, "weave": 0.0, "hop": 2.8},    # Grodor: långsamma men tåliga
}


const PIRATE_WEAVE_SPEED := 1.3  ## Sicksackens takt (rad/s)
## Utplacering (Pace 23 steg 5): hur vanlig varje sort är nära hamnön (near) och längst ut
## (far), och från vilken svårighet (from, 0–1 efter avståndet) den dyker upp alls.
## Svårare sorter (Katter, Grodor) finns bara en bit ut och blir vanligare längre bort.
const PIRATE_SPAWN := {
	"raider": {"near": 3.0, "far": 0.8, "from": 0.0},
	"gull": {"near": 1.2, "far": 1.0, "from": 0.0},
	"cat": {"near": 0.0, "far": 1.6, "from": 0.2},
	"frog": {"near": 0.0, "far": 2.0, "from": 0.45},
}
## Barnvänlig sjunkning (Pace 23 steg 6): besättningen ror iväg i en livbåt – ingen dör.
const LIFEBOAT_CREW := 3          ## Så många hoppar i livbåten
const LIFEBOAT_SPEED := 1.4       ## Hur fort de ror bort från spelaren (m/s)
const LIFEBOAT_SECONDS := 9.0     ## Efter så lång tid är de utom synhåll (båten krymper bort)
const PIRATE_NEAR_BIAS := 1.7       ## > 1 = fler pirater nära hamnön (avståndet slumpas som slump^bias)
const PIRATE_BORDER_CHANCE := 0.55  ## Andel som patrullerar vid gränserna mellan factions områden
const PIRATE_BORDER_SPREAD := 0.22  ## … inom så här många radianer från gränsen
const PIRATE_HOP_UP := 2.4        ## Grodornas hopp: fart uppåt (m/s)
const PIRATE_HOP_FORWARD := 2.6   ## … och framåt (m/s)
const PIRATE_HOP_MIN_GAP := 0.9   ## Minst så här många sekunder mellan två hopp
const PIRATE_FLOCK_SPREAD := 7.0  ## Måsar: så långt (m) från ledaren flygar de andra i flocken


## Värdena för en piratsort (okända sorter = Dumplings).
static func pirate_kind(id: String) -> Dictionary:
	return PIRATE_KINDS.get(id, PIRATE_KINDS.raider)


# --- Uppdrag (Pace 22) --------------------------------------------------------
## Uppdragen själva (typ, mål, belöning) ligger i data/quests/.
const QUEST_MAX_ACTIVE := 3   ## Högst så många aktiva uppdrag åt gången
const QUEST_FIND_FUZZ := 20.0  ## Hitta: skattkartans ring – kistan ligger någonstans inom så många meter
const QUEST_MAP_RADIUS := 70.0 ## Hitta: hur många meter åt varje håll skattkartan visar
const DIM_QUEST_UNLOCK := 2     ## Dimuppdrag (Pace 25 steg 9): syns på tavlan efter så många klara uppdrag
const DIM_QUEST_SHOWN := 1      ## Dimuppdrag: högst så många på tavlan åt gången
# --- Main quest: fyrarna (Pace 25) ---
const LIGHTHOUSE_DIMGLASS := [3, 4, 5, 6]  ## Dimglas för att tända fyr 1, 2, 3 och 4 i ett område
const LIGHTHOUSE_OPEN_AREAS := ["yellow"]  ## Områden vars fyrar finns ute i världen (Smör först)
const AREA_ORDER := ["yellow", "blue", "red", "green"]  ## Områdena medsols från fastlandsriktningen
const LIGHTHOUSE_REACH := 9.0          ## Så nära fyren (m) man måste vara för att tända den
const LIGHTHOUSE_HOLD_SECONDS := 1.6   ## Hur länge man håller in Interagera för att tända
const LIGHTHOUSE_SWEEP_SPEED := 0.6    ## Ljusets varv per … (rad/s) när fyren är tänd
const FOG_CLEAR_RADIUS := Vector2(70, 160)  ## Dimman runt en tänd fyr: helt tunn inom x m, vanlig bortom y m
const FOG_CLEAR_AMOUNT := 0.75     ## Hur mycket en tänd fyr lättar dimman (0–1)
const FOG_AREA_CLEAR := 0.6        ## Hela området när alla dess fyrar är tända (0–1)
const FOG_CLEAR_END := 1.7         ## Lättad dimma når så här mycket längre bort (gånger)
const DREAM_SHARD_CHANCE := 0.12  ## Chans att hitta en drömskärva när man gräver/fiskar upp en skatt
const DREAM_SHARD_COUNT := 12     ## Bitar i drömpusslet (loggboken)
const SMOR_GUARDS_PER_LIGHTHOUSE := 2   ## Smörets skepp som vaktar varje släckt fyr
const SMOR_DIFFICULTY := 0.15           ## Smör är lätt (0 = lätt, 1 = svår)
const SMOR_GUARD_RADIUS := 40.0         ## Hur långt från fyren de patrullerar (m)
const SMOR_GUARD_DIST := Vector2(18, 45)  ## Var vakterna dyker upp, från fyren (m)
const SMOR_RESPAWN_SECONDS := 45.0      ## En sänkt vakt ersätts efter så lång tid (om fyren är släckt)
const SMOR_DIMGLASS_DROP := Vector2i(1, 2)  ## Dimglas ett sänkt Smörskepp släpper
const QUEST_GIVER_REACH := 5.0    ## Uppdragsgivare: så nära (m) kan man prata med Dumplingen
const QUEST_DELIVER_REACH := 6.0  ## Leverera: så nära Dumplingen (m) lämnas lasten över


# --- Eftersökt (Pace 21 steg 3) ----------------------------------------------
## Ju fler skatter i lasten, desto mer eftersökt: 0 = ingen skatt, 1 = WANTED_FULL skatter.
## Pirater skickas då ut i jaktlag mot spelaren. Värdepar (x, y) blandas från eftersökt 0 till 1.
const WANTED_FULL := 6                             ## Skatter i lasten för full eftersökt
const WANTED_SPAWN_SECONDS := Vector2(40.0, 14.0)  ## Tid mellan två jaktlag
const WANTED_GROUP := Vector2(1.0, 3.0)            ## Skepp per jaktlag (avrundas)
const WANTED_MAX_HUNTERS := Vector2(2.0, 6.0)      ## Högst så många jägare ute samtidigt
const WANTED_SPAWN_DIST := Vector2(95.0, 130.0)    ## Jaktlagen dyker upp så här långt från spelaren (m)
const WANTED_DIFFICULTY_BONUS := 0.5               ## Extra svårighet för jägarna vid full eftersökt (högre nivå)
const WANTED_HUNTER_GIVE_UP := 170.0               ## Jägarna ger upp först så här långt bort (m)
const WANTED_LEAVE_DIST := 200.0                  ## Jägare som vänt om försvinner så här långt från spelaren (m)
const WANTED_GIVE_UP_BONUS := 45.0                 ## Alla pirater jagar så här mycket längre (m) vid full eftersökt


# --- Fiendenivåer 1–10 (Pace 14 steg 2, används från Pace 7) ------------------

## En rad per nivå (index 0 = nivå 1). Används inte i spelet ännu – Pace 7 byter
## svårighetsskalan ovan mot de här nivåerna.
## hp           = liv
## shot_speed   = kanonkulornas fart (m/s)
## reload       = sekunder mellan två salvor
## size         = skeppets storlek gånger spelarens (1,0 = lika stort)
## length       = skrovets längd i meter (i dumplingskala, spelarens är ca 1,3 m)
## treasure / cargo / plank = antal drops (från x till y), wreck = chans för en vrakdel
const ENEMY_LEVELS := [
	{"hp": 50.0,  "shot_speed": 34.0, "reload": 2.4, "size": 0.9, "length": 1.15, "treasure": Vector2i(1, 1), "cargo": Vector2i(0, 1), "plank": Vector2i(1, 2), "wreck": 0.2},
	{"hp": 65.0,  "shot_speed": 36.0, "reload": 2.2, "size": 0.95, "length": 1.2, "treasure": Vector2i(1, 2), "cargo": Vector2i(0, 1), "plank": Vector2i(1, 2), "wreck": 0.25},
	{"hp": 80.0,  "shot_speed": 38.0, "reload": 2.1, "size": 1.0, "length": 1.3,  "treasure": Vector2i(1, 2), "cargo": Vector2i(0, 2), "plank": Vector2i(1, 3), "wreck": 0.3},
	{"hp": 95.0,  "shot_speed": 40.0, "reload": 2.0, "size": 1.05, "length": 1.35, "treasure": Vector2i(1, 3), "cargo": Vector2i(0, 2), "plank": Vector2i(1, 3), "wreck": 0.35},
	{"hp": 110.0, "shot_speed": 42.0, "reload": 1.9, "size": 1.1, "length": 1.45, "treasure": Vector2i(2, 3), "cargo": Vector2i(1, 2), "plank": Vector2i(2, 3), "wreck": 0.4},
	{"hp": 130.0, "shot_speed": 44.0, "reload": 1.8, "size": 1.2, "length": 1.55, "treasure": Vector2i(2, 4), "cargo": Vector2i(1, 2), "plank": Vector2i(2, 4), "wreck": 0.5},
	{"hp": 150.0, "shot_speed": 46.0, "reload": 1.7, "size": 1.3, "length": 1.7,  "treasure": Vector2i(2, 4), "cargo": Vector2i(1, 3), "plank": Vector2i(2, 4), "wreck": 0.55},
	{"hp": 175.0, "shot_speed": 48.0, "reload": 1.6, "size": 1.4, "length": 1.8,  "treasure": Vector2i(3, 5), "cargo": Vector2i(1, 3), "plank": Vector2i(3, 5), "wreck": 0.65},
	{"hp": 200.0, "shot_speed": 50.0, "reload": 1.5, "size": 1.55, "length": 2.0, "treasure": Vector2i(3, 5), "cargo": Vector2i(2, 3), "plank": Vector2i(3, 5), "wreck": 0.75},
	{"hp": 240.0, "shot_speed": 52.0, "reload": 1.4, "size": 1.7, "length": 2.2,  "treasure": Vector2i(4, 6), "cargo": Vector2i(2, 4), "plank": Vector2i(4, 6), "wreck": 0.9},
]


## Raden för en fiendenivå 1–10 (nivåer utanför spannet hamnar på närmaste).
static func enemy_level(level: int) -> Dictionary:
	return ENEMY_LEVELS[clampi(level, 1, ENEMY_LEVELS.size()) - 1]


# --- Drops när en fiende sjunker ----------------------------------------------

## Antal av varje sort: slumpas mellan x och y (båda inräknade).
const DROP_TREASURE := Vector2i(1, 3)
const DROP_CARGO := Vector2i(0, 2)
const DROP_PLANK := Vector2i(1, 3)
const DROP_WRECK_CHANCE := 0.5      ## Chans för en vrakdel
const DROP_LIFETIME := 45.0         ## Sekunder som drops ligger kvar


## Blandar ett värdepar (lätt, svår) efter svårigheten 0–1.
static func by_difficulty(range_: Vector2, d: float) -> float:
	return lerpf(range_.x, range_.y, d)
