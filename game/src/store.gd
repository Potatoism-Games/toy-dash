extends RefCounted
## Diamond packs through Google Play Billing, on the Android build only.
## Talks to the GodotGooglePlayBilling plugin's singleton directly, so this file parses without the plugin
## and the web and desktop builds never touch billing (shop buttons say so instead).
## A purchase counts only after its signature checks out against the app's Play licence key (a public key,
## safe to ship) and its package and product match. Each purchase is granted once, by its token, then
## consumed (diamond packs and the pass) or acknowledged (one-time packs) so Play does not refund it after 3 days.

const CONFIG := "res://android.json"
const PLUGIN := "GodotGooglePlayBilling"
## id, diamonds, coins, kind ("dia" can be bought again, "once" only once per account, "pass" can be bought again and
## adds PASS_DAYS days of daily diamonds, board.gd pass_add), and how many percent
## more diamonds per won than dia_s at PRICE_HINT (shown in the shop, so keep it true when prices change).
## Prices come from Play. PRICE_HINT is shown only until Play answers, and in checks.
const PRODUCTS := [
	["dia_s", 60, 0, "dia", 0],
	["dia_m", 330, 0, "dia", 12],
	["dia_l", 700, 0, "dia", 17],
	["dia_xl", 1500, 0, "dia", 20],
	["starter", 300, 500, "once", 0],
	["pass30", 300, 0, "pass", 0],
	["noads", 0, 0, "once", 0]]
const PRICE_HINT := {"dia_s": "₩1,200", "dia_m": "₩5,900", "dia_l": "₩12,000", "dia_xl": "₩25,000",
	"starter": "₩3,300", "pass30": "₩5,900", "noads": "₩7,900"}
## Purchase tokens remembered (as short hashes) so one purchase never pays twice.
const KEEP_PAID := 60
## Play's purchase states.
const PURCHASED := 1
const PENDING := 2

var game: Node
## Connected to Play and ready to sell.
var on := false
## Prices as Play formats them for this player, by product id.
var prices := {}
## The product whose payment sheet is open, or "".
var busy := ""
## A short line for the shop: thanks, pending, failed.
var note := ""
var note_at := -9.0

var _bill: Object
var _key: CryptoKey
var _package := ""
## Seconds until the next try to reconnect.
var _retry := 0.0


func setup(owner: Node) -> void:
	game = owner
	if not OS.has_feature("android") or not Engine.has_singleton(PLUGIN):
		return
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG)) if FileAccess.file_exists(CONFIG) else null
	if config is Dictionary:
		set_key(str(config.get("play_key", "")))
		_package = str(config.get("package", ""))
	var bill: Object = Engine.get_singleton(PLUGIN)
	bill.call("initPlugin")
	attach(bill)


## The billing object: the plugin's singleton, or a stand-in in checks.
func attach(bill: Object) -> void:
	_bill = bill
	for pair in [["connected", _connected], ["disconnected", _disconnected], ["connect_error", _connect_error],
			["query_product_details_response", _details], ["query_purchases_response", _owned],
			["on_purchase_updated", _updated], ["consume_purchase_response", _settled],
			["acknowledge_purchase_response", _settled]]:
		if bill.has_signal(pair[0]) and not bill.is_connected(pair[0], pair[1]):
			bill.connect(pair[0], pair[1])
	_bill.call("startConnection")


## The base64 public key from Play Console > Monetisation setup. Empty leaves every purchase unpaid.
func set_key(text: String) -> void:
	_key = null
	text = text.strip_edges()
	if text.is_empty():
		return
	var pem := "-----BEGIN PUBLIC KEY-----\n"
	for i in range(0, text.length(), 64):
		pem += text.substr(i, 64) + "\n"
	pem += "-----END PUBLIC KEY-----\n"
	var key := CryptoKey.new()
	if key.load_from_string(pem, true) == OK:
		_key = key


## Called every frame by main.gd.
func tick(dt: float) -> void:
	if not _bill or on:
		return
	_retry -= dt
	if _retry <= 0:
		_retry = 15.0
		_bill.call("startConnection")


## The shop can sell right now.
func can_buy() -> bool:
	return _bill != null and on and busy.is_empty()


static func product(id: String) -> Array:
	for p in PRODUCTS:
		if p[0] == id:
			return p
	return []


func price(id: String) -> String:
	return prices.get(id, PRICE_HINT.get(id, ""))


## A one-time pack this account already has.
func owned(id: String) -> bool:
	return game.bought.has(id)


func buy(id: String) -> void:
	var p := product(id)
	if p.is_empty() or not can_buy() or (p[3] == "once" and owned(id)):
		return
	busy = id
	var out: Variant = _bill.call("purchase", id, "", "", false)
	if out is Dictionary and int(out.get("response_code", 0)) != 0:
		busy = ""
		_say("결제를 열지 못했어요")


# Play's answers

func _connected() -> void:
	on = true
	_bill.call("queryProductDetails", PackedStringArray(PRODUCTS.map(func(p: Array) -> String: return p[0])), "inapp")
	# Anything paid while the game was closed or a grant that never finished.
	_bill.call("queryPurchases", "inapp", false)


func _disconnected() -> void:
	on = false
	busy = ""
	_retry = 5.0


func _connect_error(_code: int, _message: String) -> void:
	on = false
	_retry = 15.0


func _details(r: Dictionary) -> void:
	if int(r.get("response_code", -1)) != 0:
		return
	for d in r.get("product_details", []):
		if not d is Dictionary:
			continue
		var offer: Variant = d.get("one_time_purchase_offer_details")
		var list: Variant = d.get("one_time_purchase_offer_details_list")
		if not offer is Dictionary and list is Array and list.size():
			offer = list[0]
		if offer is Dictionary and offer.get("formatted_price") is String:
			prices[str(d.get("product_id", ""))] = offer.formatted_price


func _owned(r: Dictionary) -> void:
	if int(r.get("response_code", -1)) == 0:
		for p in r.get("purchases", []):
			if p is Dictionary:
				_handle(p, false)


func _updated(r: Dictionary) -> void:
	var code := int(r.get("response_code", -1))
	var was := busy
	busy = ""
	if code == 0:
		for p in r.get("purchases", []):
			if p is Dictionary:
				_handle(p, true)
	elif code == 1:
		_say("결제를 취소했어요")
	elif code == 7:
		# Already owned: Play still holds an unfinished one, so look again and finish it.
		_bill.call("queryPurchases", "inapp", false)
	elif was:
		_say("결제하지 못했어요")


func _settled(_r: Dictionary) -> void:
	pass


## One purchase from Play: checked, granted once, then consumed or acknowledged.
func _handle(p: Dictionary, fresh: bool) -> void:
	var state := int(p.get("purchase_state", 0))
	if state == PENDING:
		if fresh:
			_say("결제 확인을 기다리고 있어요")
		return
	if state != PURCHASED:
		return
	var json: String = p.get("original_json", "")
	var token: String = p.get("purchase_token", "")
	if not verify(json, p.get("signature", "")) or token.is_empty():
		_say("결제를 확인하지 못했어요")
		return
	var info: Variant = JSON.parse_string(json)
	if not info is Dictionary or (_package and info.get("packageName") != _package):
		return
	var ids: Array = p.get("product_ids", info.get("productIds", [info.get("productId", "")]))
	var mark := token.sha256_text().left(16)
	for id in ids:
		var item := product(str(id))
		if item.is_empty():
			continue
		if item[3] == "once" and (p.get("is_acknowledged", false) or game.bought.has(item[0])):
			# Play had this one-time pack finished before: after a reinstall or cleared data only the ownership
			# comes back, never its diamonds or coins again.
			if not game.bought.has(item[0]):
				game.bought.append(item[0])
				game.save()
		elif not game.paid.has(mark):
			grant(item, mark)
			if fresh:
				_say("고마워요! 다이아 +%d" % item[1] if item[1] else "고마워요!")
		if item[3] != "once":
			_bill.call("consumePurchase", token)
		elif not p.get("is_acknowledged", false):
			_bill.call("acknowledgePurchase", token)


## What a purchase gives, saved at once. mark keeps it from paying twice.
func grant(item: Array, mark: String) -> void:
	game.paid.append(mark)
	if game.paid.size() > KEEP_PAID:
		game.paid = game.paid.slice(-KEEP_PAID)
	game.dia += item[1]
	game.bank += item[2]
	if item[3] == "pass":
		game.pass_add()
	if item[3] == "once" and not game.bought.has(item[0]):
		game.bought.append(item[0])
	game.online.log_event("purchase", {"item": item[0]})
	game.save()


## Play signs the purchase JSON with SHA1withRSA. Without a key nothing passes.
func verify(json: String, signature: String) -> bool:
	if not _key or json.is_empty() or signature.is_empty():
		return false
	var sig := Marshalls.base64_to_raw(signature)
	if sig.is_empty():
		return false
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA1)
	ctx.update(json.to_utf8_buffer())
	return Crypto.new().verify(HashingContext.HASH_SHA1, ctx.finish(), sig, _key)


func _say(text: String) -> void:
	note = text
	note_at = game.ui_time
