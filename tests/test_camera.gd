extends SceneTree
## Test av kameran (Pace 18): zoomen styr vinkeln och hur långt fram man ser. Körs med:
##   godot --headless -s res://tests/test_camera.gd -- --no-save
## Skriver "RESULTAT: 0 fel" när allt stämmer.

const CameraScript := preload("res://scripts/follow_camera.gd")
var _errors := 0


func check(text: String, ok: bool) -> void:
	print(("OK   " if ok else "FEL  ") + text)
	if not ok:
		_errors += 1


func _initialize() -> void:
	var cam := CameraScript.new()
	var c: Dictionary = CameraScript.CAMERA
	# Steg 2: vinkeln följer zoomen
	cam._height = c.zoom_min
	var close: float = cam.zoom_tilt()
	cam._height = c.zoom_max
	var far: float = cam.zoom_tilt()
	check("Helt inzoomat: lågt bakifrån (%.0f°)" % close, is_equal_approx(close, c.tilt_close) and close >= 45.0)
	check("Helt utzoomat: brantare uppifrån än inzoomat (%.0f°)" % far, is_equal_approx(far, c.tilt_far) and far < close)
	var smooth := true
	var last := close
	for i in 21:
		cam._height = c.zoom_min * pow(c.zoom_max / c.zoom_min, i / 20.0)
		var t: float = cam.zoom_tilt()
		smooth = smooth and t <= last and last - t < 6.0  # jämnt avtagande, inga hopp
		last = t
	check("Mjuk övergång däremellan", smooth)
	# Steg 3: inzoomat ligger skeppet lågt i bilden (ser mer framåt), utzoomat nära mitten
	cam._height = c.zoom_min
	var y_close: float = cam.ship_screen_y()
	cam._height = c.zoom_max
	var y_far: float = cam.ship_screen_y()
	check("Skeppet lägre i bilden inzoomat (%.0f %%) än utzoomat (%.0f %%)" % [y_close * 100, y_far * 100],
			y_close < y_far and y_far <= 0.5 and y_close >= 0.15)
	cam.free()
	_mouse_tests.call_deferred()


## Musen: låsning till ett håll och mjuk zoom (behöver en kamera i scenträdet med ett mål).
func _mouse_tests() -> void:
	var c: Dictionary = CameraScript.CAMERA
	var target := Node3D.new()
	root.add_child(target)
	var rig := CameraScript.new()
	rig.target = target
	root.add_child(rig)
	await process_frame
	rig.set_zoom_now(c.height)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	rig._unhandled_input(right)
	for i in 20:  # mest i sidled, lite upp/ned
		var mm := InputEventMouseMotion.new()
		mm.relative = Vector2(8, -3)
		rig._unhandled_input(mm)
	check("Drag i sidled vrider men tiltar inte (egen tilt %.1f°)" % rig._tilt_extra, rig._tilt_extra == 0.0 and rig._look_yaw != 0.0)
	right.pressed = false
	rig._unhandled_input(right)
	right.pressed = true
	rig._unhandled_input(right)
	var yaw_before: float = rig._look_yaw
	for i in 20:  # mest uppåt
		var mm := InputEventMouseMotion.new()
		mm.relative = Vector2(1, -6)
		rig._unhandled_input(mm)
	check("Drag uppåt tiltar men vrider inte (egen tilt %.1f°)" % rig._tilt_extra, rig._tilt_extra < 0.0 and rig._look_yaw == yaw_before)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	var h0: float = rig._height
	rig._unhandled_input(wheel)
	check("Ett hack på hjulet hoppar inte direkt (glider dit)", rig._height == h0 and rig._zoom_goal > h0)
	for i in 120:
		rig._physics_process(1.0 / 60.0)
	check("Zoomen har glidit fram och egen tilt har släppt (%.1f m, %.1f°)" % [rig._height, rig._tilt_extra],
			is_equal_approx(rig._height, rig._zoom_goal) and absf(rig._tilt_extra) < 0.5)
	rig.free()
	target.free()
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
