extends SceneTree
## Test (Pace 18-rättning): kameran ska aldrig fastna under marken, t.ex. när skeppet
## ligger i vattnet vid stranden och man zoomar ut (då blev hela bilden blå). Körs med:
##   godot --headless -s res://tests/test_camera_ground.gd -- --no-save
## Skriver "RESULTAT: 0 fel" när allt stämmer.

var _errors := 0


func check(text: String, ok: bool) -> void:
	print(("OK   " if ok else "FEL  ") + text)
	if not ok:
		_errors += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.world.build_all_now()
	for e in get_nodes_in_group("enemy"):
		e.queue_free()
	var cam: Node3D = main.get_node("FollowCamera")
	var ship: RigidBody3D = main.get_node("Ship")
	# Platsen där felet syntes: i vattnet strax nedanför stranden vid hamnen, med land framför
	var spot := Vector3(main.HARBOR_POS.x + 30, 2.0, main.HARBOR_POS.y + 20)
	ship.teleport(Transform3D(Basis.IDENTITY, spot))
	await create_timer(1.0).timeout
	for h in [10.0, 20.0, cam.CAMERA.zoom_max]:
		cam.set_zoom_now(h)
		for i in 20:
			await physics_frame
		var arm: SpringArm3D = cam._arm
		var pivot_ground: float = main.height_at(cam.global_position.x, cam.global_position.z)
		check("Zoom %.0f m: vridpunkten över marken (%.2f m över)" % [h, cam.global_position.y - pivot_ground],
				cam.global_position.y > pivot_ground)
		check("Zoom %.0f m: kameran kommer hela vägen ut (%.0f av %.0f m)" % [h, arm.get_hit_length(), arm.spring_length],
				arm.get_hit_length() > arm.spring_length * 0.9)
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
