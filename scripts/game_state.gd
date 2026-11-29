extends Node
## Spelets tillstånd (autoload med namnet "Game"):
## - skatter ombord och i förrådet
## - vilken sorts styrning spelaren senast använde (tangentbord eller handkontroll)
## - vibration i handkontrollen
## Andra skript lyssnar på signalerna i stället för att leta upp varandra.

signal cargo_changed(amount: int)     ## Skatter ombord ändrades
signal storage_changed(amount: int)   ## Skatter i förrådet ändrades
signal deposited(amount: int)         ## Skatter lämnades in vid hamnen
signal input_device_changed(gamepad: bool)  ## Bytte mellan tangentbord och handkontroll

var cargo := 0     ## Skatter ombord på skeppet
var storage := 0   ## Skatter i hamnens förråd
var using_gamepad := false  ## true om senaste inmatningen kom från en handkontroll


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # ska fungera även när spelet är pausat
	_add_gamepad_menu_controls()
	using_gamepad = not Input.get_connected_joypads().is_empty()


func add_cargo(amount: int = 1) -> void:
	cargo += amount
	cargo_changed.emit(cargo)


## Flyttar allt ombord till förrådet. Returnerar hur många som lämnades in.
func deposit_cargo() -> int:
	var amount := cargo
	if amount <= 0:
		return 0
	cargo = 0
	storage += amount
	cargo_changed.emit(cargo)
	storage_changed.emit(storage)
	deposited.emit(amount)
	return amount


## Nollställer allt inför en ny omgång.
func reset() -> void:
	cargo = 0
	storage = 0
	cargo_changed.emit(cargo)
	storage_changed.emit(storage)


# --- Styrning: tangentbord eller handkontroll -------------------------------

func _input(event: InputEvent) -> void:
	var gamepad := using_gamepad
	if event is InputEventJoypadButton:
		gamepad = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		gamepad = true  # bara tydliga spakrörelser, inte brus
	elif event is InputEventKey or event is InputEventMouseButton:
		gamepad = false
	if gamepad != using_gamepad:
		using_gamepad = gamepad
		input_device_changed.emit(using_gamepad)


## Ser till att Godots menyhandlingar (ui_*) fungerar med handkontrollen:
## styrkors och vänster spak flyttar markeringen, ✕ väljer och ◯ går tillbaka.
func _add_gamepad_menu_controls() -> void:
	_ensure_event("ui_accept", _button(JOY_BUTTON_A))
	_ensure_event("ui_cancel", _button(JOY_BUTTON_B))
	_ensure_event("ui_up", _button(JOY_BUTTON_DPAD_UP))
	_ensure_event("ui_down", _button(JOY_BUTTON_DPAD_DOWN))
	_ensure_event("ui_left", _button(JOY_BUTTON_DPAD_LEFT))
	_ensure_event("ui_right", _button(JOY_BUTTON_DPAD_RIGHT))
	_ensure_event("ui_up", _axis(JOY_AXIS_LEFT_Y, -1.0))
	_ensure_event("ui_down", _axis(JOY_AXIS_LEFT_Y, 1.0))
	_ensure_event("ui_left", _axis(JOY_AXIS_LEFT_X, -1.0))
	_ensure_event("ui_right", _axis(JOY_AXIS_LEFT_X, 1.0))


func _ensure_event(action: StringName, event: InputEvent) -> void:
	if InputMap.has_action(action) and not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)


func _button(index: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	return e


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e


# --- Vibration --------------------------------------------------------------

## Vibrerar alla anslutna handkontroller. weak/strong = 0–1, duration i sekunder.
## På webben används även webbläsarens vibrations-API där det finns (t.ex. Chrome/Edge).
func rumble(weak: float, strong: float, duration: float) -> void:
	for id in Input.get_connected_joypads():
		Input.start_joy_vibration(id, weak, strong, duration)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("""
			(function () {
				var pads = navigator.getGamepads ? navigator.getGamepads() : [];
				for (var i = 0; i < pads.length; i++) {
					var p = pads[i];
					if (p && p.vibrationActuator && p.vibrationActuator.playEffect) {
						p.vibrationActuator.playEffect('dual-rumble', {
							duration: %d, weakMagnitude: %f, strongMagnitude: %f
						}).catch(function () {});
					}
				}
			})();
		""" % [int(duration * 1000.0), clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0)])
