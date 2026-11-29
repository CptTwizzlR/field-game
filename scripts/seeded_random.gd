class_name SeededRandom
## Seedad slump för allt som påverkar spelet (Pace 14 steg 4).
##
## Ett gemensamt världsfrö (world_seed). Varje slags slumpslag har en egen generator
## ("ström"), så att en ny sorts slump inte ändrar det som redan slumpas: samma frö ger
## samma drops, skatter, fiender och patrullvägar varje gång.
##
## Rent utseende (guppande, bubblor, rök, kattbesättningens skutt) får använda vanlig
## randf() – det påverkar inte spelet.
##
## Strömmar som används:
##   "treasure_spawn" – var nya skatter dyker upp
##   "enemy_spawn"    – var fiender dyker upp och åt vilket håll de tittar
##   "patrol"         – fröet till varje fiendes egen patrullgenerator
##   "drops"          – hur många drops och var de hamnar
##   "cargo"          – vilken sorts cargo som släpps
##   "offers"         – vilka uppgraderingar hamnen erbjuder
##   "cannon"         – kanonkulornas spridning

const DEFAULT_SEED := 2026

static var world_seed := DEFAULT_SEED
static var _streams := {}


## Generatorn för ett slags slump. Samma namn ger samma generator tills reset().
static func stream(name: String) -> RandomNumberGenerator:
	if not _streams.has(name):
		_streams[name] = make(name)
	return _streams[name]


## En ny generator vars frö bara beror på världsfröet och namnet.
static func make(name: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%s" % [world_seed, name])
	return rng


## Börjar om alla strömmar från början (ny omgång), eventuellt med ett nytt frö.
static func reset(new_seed: int = world_seed) -> void:
	world_seed = new_seed
	_streams.clear()


## Blandar en lista med en given generator (ersätter Array.shuffle(), som inte är seedad).
static func shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = list[i]
		list[i] = list[j]
		list[j] = tmp
