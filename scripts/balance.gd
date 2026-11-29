class_name Balance
## Alla balanssiffror samlade på ett ställe (Pace 14 steg 1).
## Ändra här för att göra spelet lättare eller svårare – inga balanssiffror ska stå
## direkt i andra skript. (Fysikens känsla – fjädring, flytkraft, grepp – ligger kvar i
## ship.gd, och skalvärden för världen i world_scale.gd.)


# --- Spelarens skepp ----------------------------------------------------------

## Kattfart (Pace 13 steg 8): toppfart ca 10 km/h utan uppgraderingar.
const PLAYER_LAND_MAX_SPEED := 2.8       ## Toppfart framåt på land (m/s) ≈ 10 km/h
const PLAYER_LAND_ENGINE_FORCE := 1500.0 ## Dragkraft på land (N) – ca 2 s upp till toppfart
const PLAYER_LAND_TURN_RATE := 1.6       ## Svänghastighet på land (rad/s)
const PLAYER_BRAKE_FORCE := 2500.0       ## Bromskraft på land (N)
const PLAYER_WATER_MAX_SPEED := 2.8      ## Toppfart på vatten (m/s)
const PLAYER_WATER_ENGINE_FORCE := 1800.0
const PLAYER_WATER_TURN_RATE := 1.1

const MAX_HP := 100.0          ## Skrovets liv
const LAVA_DPS := 25.0         ## Skada per sekund i lava

## Bredsidan (gäller både spelaren och fiender som skjuter)
const BROADSIDE_COOLDOWN := 1.4   ## Omladdning: sekunder mellan två salvor per sida
const CANNONBALL_SPEED := 48.0    ## Skotthastighet (m/s)
const CANNONBALL_DAMAGE := 20.0   ## Skada per träff

## Reparation: liv som ett material lagar
const REPAIR_PLANK := 20.0
const REPAIR_WRECK := 35.0


# --- Last och uppgraderingar --------------------------------------------------

const BASE_CAPACITY := 5   ## Platser i lastrummet utan uppgradering

## Uppgraderingar: bonus per nivå och beskrivning. Max UPGRADE_MAX_LEVEL nivåer.
const UPGRADES := {
	"top_speed": {"name": "Toppfart", "bonus": 0.2, "desc": "+20 % toppfart på land och vatten"},
	"acceleration": {"name": "Acceleration", "bonus": 0.15, "desc": "+15 % dragkraft"},
	"turning": {"name": "Svängförmåga", "bonus": 0.12, "desc": "+12 % svänghastighet och grepp"},
	"cargo": {"name": "Lastutrymme", "bonus": 3, "desc": "+3 platser i lastrummet"},
}
const UPGRADE_MAX_LEVEL := 5
## Kostnad för att köpa nivå 1, 2, 3 … (index = nuvarande nivå).
const UPGRADE_COST_TREASURE := [3, 5, 8, 12, 16]
const UPGRADE_COST_PLANK := [0, 1, 2, 3, 5]
const UPGRADE_COST_WRECK := [0, 0, 1, 1, 2]
const UPGRADE_OFFER_COUNT := 3   ## Hur många uppgraderingar hamnen erbjuder åt gången


# --- Skatter ------------------------------------------------------------------

const TREASURE_COUNT := 60             ## Så många skatter finns ute i världen samtidigt
const TREASURE_RESPAWN_SECONDS := 4.0  ## Tid innan en ny skatt dyker upp
const TREASURE_ON_LAND_CHANCE := 0.5   ## Andel nedgrävda på land (resten i vrak i vattnet)
const TREASURE_VALUE := 1              ## Skatter per skattplats
const HUNT_DURATION := {"dig": 2.5, "fish": 3.0}  ## Sekunder man måste hålla in för att gräva/fiska


# --- Fiender ------------------------------------------------------------------

const ENEMY_COUNT := 16
const ENEMY_RESPAWN_SECONDS := 20.0
const ENEMY_NEAR_COUNT := 4          ## Så många fiender startar nära hamnen …
const ENEMY_NEAR_RADIUS := 400.0     ## … inom det här avståndet (m)

## Svårigheten växer med avståndet från hamnen: 0 vid EASY_RADIUS, 1 vid HARD_RADIUS.
const ENEMY_EASY_RADIUS := 150.0
const ENEMY_HARD_RADIUS := 850.0

## Grundfart före svårighet (multipliceras med ENEMY_SPEED_MULT nedan):
## lätta fiender ca 8 km/h, de svåraste strax under spelarens 10 km/h.
const ENEMY_LAND_MAX_SPEED := 2.6
const ENEMY_WATER_MAX_SPEED := 2.6
const ENEMY_LAND_ENGINE_FORCE := 1400.0
const ENEMY_WATER_ENGINE_FORCE := 1650.0

## Värden från lättast (svårighet 0) till svårast (svårighet 1), blandas linjärt.
const ENEMY_HP := Vector2(60.0, 160.0)
const ENEMY_CONTACT_DPS := Vector2(10.0, 28.0)   ## Skada per sekund när fienden är ikapp
const ENEMY_DETECT_RANGE := Vector2(28.0, 45.0)  ## Börjar jaga inom det här avståndet (m)
const ENEMY_GIVE_UP_EXTRA := 25.0                ## Ger upp så här mycket längre bort än den upptäcker
const ENEMY_SPEED_MULT := Vector2(0.85, 1.05)    ## Gånger grundfarten


# --- Fiendenivåer 1–10 (Pace 14 steg 2, används från Pace 7) ------------------

## En rad per nivå (index 0 = nivå 1). Används inte i spelet ännu – Pace 7 byter
## svårighetsskalan ovan mot de här nivåerna.
## hp           = liv
## shot_speed   = kanonkulornas fart (m/s)
## reload       = sekunder mellan två salvor
## size         = skeppets storlek gånger spelarens (1,0 = lika stort)
## length       = skrovets längd i meter (i kattskala, spelarens är ca 1,3 m)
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
const CARGO_KINDS := ["barrel", "crate", "sack"]


## Blandar ett värdepar (lätt, svår) efter svårigheten 0–1.
static func by_difficulty(range_: Vector2, d: float) -> float:
	return lerpf(range_.x, range_.y, d)
