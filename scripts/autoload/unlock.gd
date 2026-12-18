extends Node
## Free game versus the one "Full game" purchase. This file is the only place that says what is free.
## The checks are used by the menus (padlocks and the unlock card) and by Main._start_race as a last guard.
## Billing: Android purchases go through the Google Play Billing plugin once it is added to the export (see
## docs/monetisation.md). Until then purchase() only works from the hidden debug menu, so no test build can
## give the full game away by accident.

signal changed

## Free cars, by Catalog car id.
const FREE_CARS: Array[String] = ["ventura", "marten", "sandhopper"]
## Free locations (Catalog location id). Only their Sprint stage is free, and never reversed.
const FREE_LOCATIONS: Array[String] = ["meadow", "canyon", "alpine"]
## Free stage lengths: index into Catalog.VARIANTS (0 = Sprint).
const FREE_VARIANTS: Array[int] = [0]

const PATH := "user://entitlements.cfg"

## Automatic tests (and dev screenshots) need every car and stage: Main sets this while one runs.
var force_full := false
var _full := false


func _ready() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		_full = bool(cf.get_value("store", "full_game", false))


func is_full() -> bool:
	return _full or force_full


## Grants or removes the full game. Used by the verified purchase and by the debug menu's test switch.
func set_full(on: bool) -> void:
	if _full == on:
		return
	_full = on
	var cf := ConfigFile.new()
	cf.set_value("store", "full_game", on)
	cf.save(PATH)
	changed.emit()


func car_open(index: int) -> bool:
	if is_full():
		return true
	var cars := Catalog.cars()
	return index >= 0 and index < cars.size() and str((cars[index] as Dictionary).get("id", "")) in FREE_CARS


func stage_open(stage_index: int) -> bool:
	if is_full():
		return true
	var stages := Catalog.stages()
	if stage_index < 0 or stage_index >= stages.size():
		return false
	var st: Dictionary = stages[stage_index]
	if st.get("circuit", false) or st.get("reverse", false):
		return false
	return str(st.get("loc_id", "")) in FREE_LOCATIONS and int(st.get("variant", 0)) in FREE_VARIANTS


func location_open(location_id: String) -> bool:
	return is_full() or location_id in FREE_LOCATIONS


func variant_open(variant: int) -> bool:
	return is_full() or variant in FREE_VARIANTS


func mode_open(mode: int) -> bool:
	return is_full() or mode != Game.Mode.CHAMPIONSHIP


## True while the purchase can really be made (the billing plugin is present).
func can_purchase() -> bool:
	return Engine.has_singleton("GodotGooglePlayBilling")


## Starts the purchase. Returns a short message for the player when nothing was bought.
func purchase(allow_test_grant := false) -> String:
	if can_purchase():
		return "Purchases are not connected yet."
	if allow_test_grant:
		set_full(true)
		return ""
	return "Purchases aren't available in this version yet."
