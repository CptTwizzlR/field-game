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
	check("Helt utzoomat: nästan rakt uppifrån (%.0f°)" % far, is_equal_approx(far, c.tilt_far) and far <= 10.0)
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
	print("RESULTAT: %d fel" % _errors)
	quit(1 if _errors > 0 else 0)
