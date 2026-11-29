extends Node
## Spelets tillstånd (autoload med namnet "Game"): skatter ombord och i förrådet.
## Andra skript lyssnar på signalerna i stället för att leta upp varandra.

signal cargo_changed(amount: int)     ## Skatter ombord ändrades
signal storage_changed(amount: int)   ## Skatter i förrådet ändrades
signal deposited(amount: int)         ## Skatter lämnades in vid hamnen

var cargo := 0     ## Skatter ombord på skeppet
var storage := 0   ## Skatter i hamnens förråd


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
