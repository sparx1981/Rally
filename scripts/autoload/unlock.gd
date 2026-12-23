extends Node
## Free game versus the one "Full game" purchase. This file is the only place that says what is free, and it talks to
## Google Play Billing (the GodotGooglePlayBilling addon in addons/). See docs/monetisation.md.
## The checks are used by the menus (padlocks and the unlock card) and by Main._start_race as a last guard.
## Outside Google Play (desktop, test builds not installed from Play) there is no purchase: the full game can only be
## switched on from the hidden debug menu, so a test build can never give the game away by accident.

signal changed          ## the full-game flag changed
signal store_changed    ## price, status text or purchase progress changed: the unlock card repaints

## Free cars, by Catalog car id.
const FREE_CARS: Array[String] = ["ventura", "marten", "sandhopper"]
## Free locations (Catalog location id). Only their Sprint stage is free, and never reversed.
const FREE_LOCATIONS: Array[String] = ["meadow", "canyon", "alpine"]
## Free stage lengths: index into Catalog.VARIANTS (0 = Sprint).
const FREE_VARIANTS: Array[int] = [0]

## The in-app product (a one-time "managed product" in Play Console). It cannot be renamed once created.
const PRODUCT_ID := "paper_rally_full_game"
const PATH := "user://entitlements.cfg"

## Automatic tests (and dev screenshots) need every car and stage: Main sets this while one runs.
var force_full := false
## Text from Google Play for the unlock card: the local price ("" until Play has answered) and a short status line.
var price_text := ""
var status_text := ""
const PENDING_TEXT := "Your purchase is pending. The game unlocks when Google Play confirms it."

var _full := false
var _source := ""        # "purchase" (confirmed by Google Play) or "debug" (the hidden test switch)
var _billing: BillingClient
var _product_ready := false
var _buying := false
var _restoring := false      # the player pressed Restore and is waiting for an answer
var _may_revoke := false     # only the check at start-up may take a bought unlock away


func _ready() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		_full = bool(cf.get_value("store", "full_game", false))
		_source = str(cf.get_value("store", "source", "purchase" if _full else ""))
	if _full and _source == "debug" and not test_switch_allowed():
		_full = false      # a release build never honours the old debug switch
		_source = ""
	if OS.has_feature("android") and Engine.has_singleton("GodotGooglePlayBilling"):
		_start_billing()


## The free full-game test switch exists only in developer and test (debug-exported) builds, never in the release
## bundle that goes to Google Play, so nobody can unlock the game for free through the hidden debug menu.
func test_switch_allowed() -> bool:
	return OS.is_debug_build()


func is_full() -> bool:
	return _full or force_full


## Grants or removes the full game and remembers why (a confirmed purchase, or the debug switch).
func set_full(on: bool, source := "purchase") -> void:
	if _full == on and _source == (source if on else ""):
		return
	_full = on
	_source = source if on else ""
	var cf := ConfigFile.new()
	cf.set_value("store", "full_game", on)
	cf.set_value("store", "source", _source)
	cf.save(PATH)
	changed.emit()
	store_changed.emit()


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


## The stage "Next stage" leads to: the next one this player can drive (the free game skips the locked ones).
func next_stage(stage_index: int) -> int:
	var count := Catalog.stages().size()
	for step in range(1, count):
		var i := (stage_index + step) % count
		if stage_open(i):
			return i
	return stage_index


func location_open(location_id: String) -> bool:
	return is_full() or location_id in FREE_LOCATIONS


func variant_open(variant: int) -> bool:
	return is_full() or variant in FREE_VARIANTS


func mode_open(mode: int) -> bool:
	return is_full() or mode != Game.Mode.CHAMPIONSHIP


# --- Google Play Billing -------------------------------------------------------------------------

func _start_billing() -> void:
	_billing = BillingClient.new()
	add_child(_billing)
	_billing.connected.connect(_on_connected)
	_billing.disconnected.connect(func() -> void:
		_product_ready = false
		_buying = false)
	_billing.connect_error.connect(func(code: int, msg: String):
		_say("Google Play isn't available right now.")
		print("BILLING connect_error ", code, " ", msg))
	_billing.query_product_details_response.connect(_on_product_details)
	_billing.query_purchases_response.connect(_on_purchases)
	_billing.on_purchase_updated.connect(_on_purchase_updated)
	_billing.acknowledge_purchase_response.connect(func(r: Dictionary): print("BILLING acknowledge ", r.get("response_code"), " ", r.get("debug_message")))
	_billing.start_connection()


## Coming back to the game: a slow payment may have cleared, or a promo code been redeemed in the Play Store, meanwhile.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and _billing != null and not _full and _billing.is_ready():
		_billing.query_purchases(BillingClient.ProductType.INAPP)


func _on_connected() -> void:
	_may_revoke = true
	_billing.query_product_details([PRODUCT_ID], BillingClient.ProductType.INAPP)
	_billing.query_purchases(BillingClient.ProductType.INAPP)


func _on_product_details(r: Dictionary) -> void:
	if int(r.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		print("BILLING product query failed ", r.get("response_code"), " ", r.get("debug_message"))
		return
	for d: Dictionary in r.get("product_details", []):
		if str(d.get("product_id", "")) != PRODUCT_ID:
			continue
		var offers: Array = d.get("one_time_purchase_offer_details_list", []) if d.get("one_time_purchase_offer_details_list") != null else []
		if not offers.is_empty():
			price_text = str((offers[0] as Dictionary).get("formatted_price", ""))
		_product_ready = true
	store_changed.emit()


## Google Play's list of what this account owns. Owning the product (re)grants the full game, which is also how a
## reinstall or a new phone restores it. If Play answers and the product is gone (a refund), a bought unlock is removed.
func _on_purchases(r: Dictionary) -> void:
	var asked := _restoring
	_restoring = false
	if int(r.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		if asked:
			_say("Google Play could not check your purchases. Please try again.")
		return
	var owned := false
	var pending := false
	for p: Dictionary in r.get("purchases", []):
		if _process_purchase(p):
			owned = true
		elif int(p.get("purchase_state", 0)) == BillingClient.PurchaseState.PENDING:
			pending = true
	if not owned and _may_revoke and _full and _source == "purchase":
		set_full(false)
	_may_revoke = false
	if asked and not owned and not pending:
		_say("No purchase was found on this Google account.")


func _on_purchase_updated(r: Dictionary) -> void:
	_buying = false
	var code := int(r.get("response_code", -1))
	if code == BillingClient.BillingResponseCode.OK:
		for p: Dictionary in r.get("purchases", []):
			_process_purchase(p)
	elif code == BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED:
		_say("You already own it: restoring.")
		_billing.query_purchases(BillingClient.ProductType.INAPP)
	elif code == BillingClient.BillingResponseCode.USER_CANCELED:
		_say("")
	else:
		_say("The purchase did not go through. You have not been charged.")
		print("BILLING purchase failed ", code, " ", r.get("debug_message"))
	store_changed.emit()


## True when the purchase is the paid-for unlock. A purchase still pending (for example a slow payment method) gives
## nothing until Google Play says it is complete. A completed one must be acknowledged within three days or it is refunded.
func _process_purchase(p: Dictionary) -> bool:
	if not (PRODUCT_ID in p.get("product_ids", [])):
		return false
	var state := int(p.get("purchase_state", 0))
	if state == BillingClient.PurchaseState.PENDING:
		_say(PENDING_TEXT)
		return false
	if state != BillingClient.PurchaseState.PURCHASED:
		return false
	set_full(true, "purchase")
	if not bool(p.get("is_acknowledged", false)):
		_billing.acknowledge_purchase(str(p.get("purchase_token", "")))
	_say("")
	return true


func _say(text: String) -> void:
	status_text = text
	store_changed.emit()


## The unlock card is being opened afresh: an old answer ("No purchase was found") no longer applies, a pending payment does.
func forget_answer() -> void:
	if status_text != PENDING_TEXT:
		status_text = ""


## Starts the purchase. Returns a short message for the player when it could not start ("" when Google Play's own
## purchase screen opened).
func purchase() -> String:
	if _billing == null:
		return "Purchases are only available in the version installed from Google Play."
	if _buying:
		return ""
	if not _billing.is_ready():
		_billing.start_connection()
		return "Connecting to Google Play. Try again in a moment."
	if not _product_ready:
		_billing.query_product_details([PRODUCT_ID], BillingClient.ProductType.INAPP)
		return "Getting the price from Google Play. Try again in a moment."
	var res: Dictionary = _billing.purchase(PRODUCT_ID)
	if int(res.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		print("BILLING launch failed ", res)
		return "Google Play could not open the purchase. Please try again."
	_buying = true
	return ""


## "Restore purchase": asks Google Play what this account owns.
func restore() -> String:
	if _billing == null:
		return "Restoring is only available in the version installed from Google Play."
	if not _billing.is_ready():
		_billing.start_connection()
		return "Connecting to Google Play. Try again in a moment."
	_restoring = true
	_billing.query_purchases(BillingClient.ProductType.INAPP)
	return "Checking your purchases with Google Play."
