class_name ShipParts
extends RefCounted
## Skeppets delar (Pace 17): varje del har eget liv och ett skick – hel, skadad eller borta.
## Delarna och deras liv står i Balance.SHIP_PARTS. Skrovets två halvor (hull_front,
## hull_back) är skeppets liv: när de tillsammans tar slut sjunker skeppet.
##
## Den här klassen räknar bara liv och skick; skeppet (ship.gd) bestämmer vad det betyder
## (sämre fart, inget segel …) och hur det syns.

const HULL := ["hull_front", "hull_back"]

var hp := {}       ## del -> nuvarande liv
var max_hp := {}   ## del -> fullt liv


## scale = hur mycket starkare än spelarens skepp delarna är (fiendens liv / spelarens).
func _init(scale: float = 1.0) -> void:
	for id in Balance.SHIP_PARTS:
		max_hp[id] = Balance.SHIP_PARTS[id].hp * scale
		hp[id] = max_hp[id]


## "ok", "damaged" eller "gone".
func state(id: String) -> String:
	if hp[id] <= 0.0:
		return "gone"
	if hp[id] < max_hp[id] * Balance.PART_DAMAGED_AT:
		return "damaged"
	return "ok"


func is_gone(id: String) -> bool:
	return hp[id] <= 0.0


## Skrovets liv (båda halvorna tillsammans).
func hull_hp() -> float:
	return hp.hull_front + hp.hull_back


func hull_max() -> float:
	return max_hp.hull_front + max_hp.hull_back


## Skadar en del. Returnerar hur mycket som ska dras från skrovet (skeppets liv): hela
## skadan för skrovet, annars en andel – plus det som blev över när delen gick sönder.
## `lost` fylls med delar som just gick sönder.
func damage(id: String, amount: float, lost: Array = []) -> float:
	if id in HULL:
		return amount
	var before: float = hp[id]
	hp[id] = maxf(before - amount, 0.0)
	if before > 0.0 and hp[id] <= 0.0:
		lost.append(id)
		# Går den nedre masten blir hela masten borta (och seglet med den)
		if id == "mast_lower":
			for dep in ["mast_upper", "sail"]:
				if hp[dep] > 0.0:
					hp[dep] = 0.0
					lost.append(dep)
		elif id == "mast_upper" and hp.sail > 0.0:
			hp.sail = minf(hp.sail, max_hp.sail * 0.5)  # seglet blir mindre när toppen knäcks
	var overflow := maxf(amount - before, 0.0)
	return amount * Balance.PART_HULL_SHARE + overflow


## Lägger in skrovets liv efter skeppets liv (som räknas på annat håll), fördelat på
## halvorna efter var skadan tog.
func set_hull(total: float, hit: String = "") -> void:
	var missing := hull_max() - clampf(total, 0.0, hull_max())
	var front_share := 0.5 if hit == "" else (0.7 if hit == "hull_front" else 0.3)
	hp.hull_front = maxf(max_hp.hull_front - missing * front_share, 0.0)
	hp.hull_back = maxf(max_hp.hull_back - missing * (1.0 - front_share), 0.0)


## Lagar en del (eller bygger en ny om den var borta). Returnerar hur mycket som lagades.
func repair(id: String, amount: float) -> float:
	var before: float = hp[id]
	hp[id] = minf(before + amount, max_hp[id])
	return hp[id] - before


func repair_all() -> void:
	for id in hp:
		hp[id] = max_hp[id]
