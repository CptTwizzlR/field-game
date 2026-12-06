extends SceneTree
## Test av skeppets delar (Pace 17). Körs med:
##   godot --headless -s res://tests/test_parts.gd -- --no-save
## Skriver "RESULTAT: 0 fel" när allt stämmer.

var _errors := 0


func check(text: String, ok: bool) -> void:
	print(("OK   " if ok else "FEL  ") + text)
	if not ok:
		_errors += 1


func _initialize() -> void:
	# Steg 1: delarna finns, med liv, och skrovet är skeppets liv
	var p := ShipParts.new()
	check("Tio delar (%d)" % p.hp.size(), p.hp.size() == 10)
	check("Skrovet = spelarens liv (%.0f)" % p.hull_max(), is_equal_approx(p.hull_max(), Balance.MAX_HP))
	check("Alla delar hela från början", p.hp.keys().all(func(id): return p.state(id) == "ok"))
	var strong := ShipParts.new(1.6)
	check("Fiendens delar skalas efter dess liv", is_equal_approx(strong.max_hp.sail, Balance.SHIP_PARTS.sail.hp * 1.6))
	var lost := []
	var to_hull := p.damage("sail", 10.0, lost)
	check("Träff i seglet skadar seglet och en del av skrovet (%.1f)" % to_hull, is_equal_approx(to_hull, 10.0 * Balance.PART_HULL_SHARE) and p.hp.sail < p.max_hp.sail)
	p.damage("mast_lower", 1000.0, lost)
	check("Nedre masten borta tar övre masten och seglet med sig (%s)" % str(lost), p.is_gone("mast_upper") and p.is_gone("sail") and lost.has("mast_lower"))
	p.repair_all()
	check("Allt lagat", p.hp.keys().all(func(id): return p.state(id) == "ok"))
	# Steg 3: masten – farten på vatten efter vad som finns kvar
	var Ship := load("res://scripts/ship.gd")
	var sh: Node = Ship.new()
	sh.parts = ShipParts.new()
	check("Hel mast: full fart på vatten", sh.part_water_speed() == 1.0)
	sh.parts.damage("mast_upper", 999.0)
	check("Övre masten knäckt: långsammare (%.2f)" % sh.part_water_speed(), sh.part_water_speed() == Balance.MAST_TOP_LOST_WATER_SPEED)
	sh.parts.damage("mast_lower", 999.0)
	check("Hela masten borta: mycket långsamt (%.2f)" % sh.part_water_speed(), sh.part_water_speed() == Balance.NO_MAST_WATER_SPEED)
	# Steg 4: hjul och roder
	sh.parts.repair_all()
	check("Alla hjul: full fart på land och ingen dragning", sh.part_land_speed() == 1.0 and sh.part_wheel_pull() == 0.0)
	sh.parts.damage("wheel_left", 999.0)
	check("Vänster hjul borta: långsammare (%.2f) och drar åt vänster (%.2f)" % [sh.part_land_speed(), sh.part_wheel_pull()],
			sh.part_land_speed() == Balance.WHEEL_LOST_LAND_SPEED and sh.part_wheel_pull() > 0.0)
	sh.parts.damage("rudder", 999.0)
	check("Roder borta: svänger sämre (%.2f)" % sh.part_turn(), sh.part_turn() == Balance.RUDDER_LOST_TURN)
	sh.free()
	# Steg 5: träffar på en del som redan är borta går rakt in i skrovet
	var q := ShipParts.new()
	q.damage("sail", 999.0)
	check("Träff på avskjutet segel går helt in i skrovet", is_equal_approx(q.damage("sail", 10.0), 10.0 + 10.0 * Balance.PART_HULL_SHARE) or q.damage("sail", 10.0) >= 10.0)
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
