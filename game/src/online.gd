extends RefCounted
## Google sign-in, cloud save, play events, ratings and the online board, through web/online.js.
## Only the web build with a filled online.json goes online. Desktop, headless runs and an empty
## config never touch the network, and every call here is then a quiet no-op.
## Play events only read the game. They never use the fight's random source or change a rule.

const CONFIG := "res://online.json"
const SCRIPT := "res://web/online.js"
## This device's own choices: analytics consent, finished runs, whether the rating was offered,
## and the account whose cloud save this device has merged before.
const PREFS := "user://online.json"
const PRIVACY := "privacy.html"
const PRIVACY_FULL := "https://potatoism-games.github.io/toy-dash/privacy.html"
const VERSION := "web-2026.12"
## Uploads wait this long after the last save, so a burst of saves sends one write.
const SAVE_WAIT := 4.0
const RATE_AFTER := 3
const TEXT_MAX := 100
## Rows read from the top of an online list, and how long a list read stays fresh.
const BOARD_TOP := 50
const BOARD_FRESH := 30.0

## Online pieces loaded and working.
var ready := false
var signed_in := false
var user_name := ""
## Play events may be sent. Saved on this device.
var consent := true
var runs := 0
var asked := false
## The run count when the rating was asked, so the lobby's sign-in nudge waits for another run (screens.gd nudge_due).
var rate_plays := -1
## The last sign-in failure, shown under the sign-in row while the settings stay open.
var sign_note := ""
var game: Node2D

## web/online.js on the web, src/rest.gd on Android. Both answer the same calls.
var _js: Object
var _uid := ""
var _linked := ""
## The cloud copy for this session is merged, so uploads may start.
var _synced := false
var _cloud: Dictionary = {}
var _upload := ""
var _upload_at := -1.0
var _clock := 0.0
var _poll := 0.0
var _lost_at := -1.0
var _layer: CanvasLayer
var _panel := ""
var _stars := 0
var _sent := false
## Android only: the player deleted the backup and has not turned it on again (src/rest.gd).
var backup_off := false
## 계정 삭제: "" not asked, "ask", "busy", then "done", "half" (records gone, account left) or "failed".
var _delete := ""
## The Android settings (backup, no Google sign-in). A test may set it on a desktop.
var android := OS.has_feature("android")
## The online lists, "all" and "week": {"state": "wait" | "ok" | "failed", "rows": [...], "mine": {} or a row with
## its rank, "at": when it was asked}. Rows are cleaned by board.gd board_clean; "me" marks this account's.
var boards := {}


func setup(owner: Node2D) -> void:
	game = owner
	var prefs: Variant = _read(PREFS)
	if prefs is Dictionary:
		consent = not is_same(prefs.get("consent"), false)
		runs = int(prefs.get("runs", 0)) if prefs.get("runs") is float else 0
		asked = is_same(prefs.get("asked"), true)
		_linked = prefs.get("linked") if prefs.get("linked") is String else ""
	if not OS.has_feature("web") and not OS.has_feature("android"):
		return
	var config: Variant = _read(CONFIG)
	if not config is Dictionary or not config.get("apiKey") is String or (config.apiKey as String).is_empty():
		return
	if OS.has_feature("android"):
		_js = preload("res://src/rest.gd").new(owner)
	else:
		JavaScriptBridge.eval(FileAccess.get_file_as_string(SCRIPT), true)
		_js = JavaScriptBridge.get_interface("toyOnline")
	if _js:
		_js.call("start", JSON.stringify(config), consent)


## Called every frame by main.gd.
func tick(dt: float) -> void:
	if not _js:
		return
	_clock += dt
	_poll -= dt
	if _poll <= 0:
		_poll = .3
		_read_events()
	if _upload and _clock >= _upload_at and _delete != "busy":
		_js.call("save", _upload)
		_upload = ""
	if _cloud.size() and game.mode == "home":
		_apply_cloud()
	# The rating is offered once, a moment into the result screen of the third finished run.
	if game.mode == "lost":
		if _lost_at < 0:
			_lost_at = _clock
		if ready and not asked and runs >= RATE_AFTER and not game.name_box and _clock - _lost_at > 1.4:
			asked = true
			rate_plays = game.plays
			_store()
			open("rate")
	else:
		_lost_at = -1.0


func _read_events() -> void:
	var text: Variant = _js.call("poll")
	if not text is String:
		return
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return
	var s: Dictionary = json.data
	var was_ready := ready
	var was_in := signed_in
	ready = is_same(s.get("ready"), true)
	backup_off = is_same(s.get("off"), true)
	var user: Variant = s.get("user")
	# An anonymous Android account backs up the save but is not a sign-in.
	signed_in = user is Dictionary and not is_same(user.get("anon"), true)
	user_name = (user.get("name", "") as String) if signed_in else ""
	var uid: String = (user.get("uid", "") as String) if user is Dictionary else ""
	if uid != _uid:
		_uid = uid
		_synced = false
		_cloud = {}
		boards = {}
		if uid:
			_js.call("load")
		# Records made before signing in: the best one under this device's name goes to the all-time list.
		# Android's anonymous backup account never posts to the boards.
		if uid and signed_in:
			var best: Dictionary = game.board_best()
			if best.size():
				_js.call("submitScore", JSON.stringify(_versioned(game.board_payload(best))), false)
	for e in s.get("events", []):
		if e is Dictionary and e.get("kind") == "board":
			take_board(e)
		elif e is Dictionary and e.get("kind") == "scored":
			# A new record is in: the next look reads the lists again.
			for k in boards:
				boards[k].at = -INF
			if game.mode == "board":
				board_fetch(game.board_net)
		if e is Dictionary and e.get("kind") == "cloud" and e.get("uid") == _uid:
			_cloud = e
			# A new account waits for the home screen; with nothing in the cloud, the local save goes up now.
			if not e.get("save"):
				_cloud = {}
				_synced = true
				_link()
				game.save()
				_gift()
		elif e is Dictionary and e.get("kind") == "deleted":
			_delete = ("done" if is_same(e.get("auth"), true) else "half") if is_same(e.get("ok"), true) else "failed"
			if _delete != "failed":
				# The device's save is a guest's again: a later sign-in joins it as a first link.
				_linked = ""
				_upload = ""
				_store()
			if _panel == "delete":
				open("delete")
		elif e is Dictionary and e.get("kind") == "error" and str(e.get("code", "")).begins_with("auth/"):
			_sign_failed(str(e.code))
		elif e is Dictionary and e.get("kind") == "feedback":
			_sent = true
			if _panel == "rate":
				open("rate")
	if _layer and is_instance_valid(_layer) and (was_ready != ready or was_in != signed_in):
		open(_panel)


## The cloud copy merged into this device's save, then the result goes back up.
func _apply_cloud() -> void:
	var json := JSON.new()
	var cloud: Variant = json.data if json.parse(_cloud.get("save", "")) == OK else null
	var cloud_at: float = _cloud.get("at", 0.0) / 1000.0
	_cloud = {}
	_synced = true
	var was := _linked
	_link()
	if not cloud is Dictionary:
		game.save()
		_gift()
		return
	var mine: Variant = _read(game.save_path)
	var local_at := float(FileAccess.get_modified_time(game.save_path)) if mine is Dictionary else 0.0
	# This device's save belongs to another account: it is kept aside, not merged (see combine).
	if was and was != _uid and mine is Dictionary:
		game.write_json("user://save_%s.json" % was.sha256_text().left(8), mine)
	var merged := combine(mine if mine is Dictionary else {}, cloud, cloud_at > local_at, was, _uid)
	game.write_json(game.save_path, merged)
	game.load_save()
	game.save()
	_gift()


## A Google sign-in that did not go through, in a short line: in the settings under the sign-in row when they are
## open, otherwise over the screen (screens.gd say). Other errors (a save, a list) retry by themselves and say nothing.
func _sign_failed(code: String) -> void:
	sign_note = sign_text(code)
	if _panel == "settings" and _layer and is_instance_valid(_layer):
		open("settings")
	else:
		game.say(sign_note)


static func sign_text(code: String) -> String:
	if code in ["auth/popup-closed-by-user", "auth/cancelled-popup-request", "auth/user-cancelled"]:
		return "로그인을 취소했어요"
	if code == "auth/network-request-failed":
		return "인터넷 연결을 확인해 주세요"
	return "로그인하지 못했어요. 잠시 뒤 다시 해 주세요"


## The first sign-in gift (core.gd signin_gift), once this account's cloud save is in. Android's anonymous backup
## account is not a sign-in and gets none.
func _gift() -> void:
	if signed_in and _uid:
		if game.signin_gift(_uid):
			game.cue("ui_claim")


## A real sign-in can be offered here: the web build with its online pieces working. Android has no Google
## sign-in yet (src/rest.gd).
func can_sign_in() -> bool:
	return ready and not android and not signed_in


func _link() -> void:
	if _linked != _uid:
		_linked = _uid
		_store()


## The save this device keeps when account uid's cloud copy arrives. linked: the account this device's save was last
## joined with ("" when it never was). The same account merges as usual; a guest save joins an account once, with
## money taking the larger side. A save that belongs to another account gives way to the cloud copy whole: merging
## it, money taking the larger side, let two accounts on one phone copy diamonds and coins back and forth forever.
static func combine(mine: Dictionary, cloud: Dictionary, cloud_newer: bool, linked: String, uid: String) -> Dictionary:
	if linked and linked != uid and cloud.size():
		return cloud.duplicate(true)
	return merge(mine, cloud, cloud_newer, linked != uid)


## Two saves become one. The newer one decides settings, the chosen hero, today's missions and money;
## progress that only grows (records, owned things, lifetime counts) takes the best of both.
## The first time an account meets this device, money takes the larger side too, so nothing is lost.
static func merge(mine: Dictionary, theirs: Dictionary, theirs_newer: bool, first_link: bool) -> Dictionary:
	if mine.is_empty():
		return theirs.duplicate(true)
	if theirs.is_empty():
		return mine.duplicate(true)
	var out: Dictionary = (theirs if theirs_newer else mine).duplicate(true)
	var other: Dictionary = mine if theirs_newer else theirs
	var peaks := ["best", "high", "attend", "boss_dia", "stamps", "tutor", "pass_end", "pass_day"]
	if first_link:
		peaks.append_array(["bank", "dia"])
	for k in peaks:
		if other.get(k) is float or other.get(k) is int:
			out[k] = maxf(float(out.get(k, 0)) if out.get(k) is float or out.get(k) is int else 0.0, float(other[k]))
	for k in ["owned", "trails", "feats", "paid", "bought", "signin"]:
		if other.get(k) is Array:
			var list: Array = out.get(k) if out.get(k) is Array else []
			for v in other[k]:
				if not list.has(v):
					list.append(v)
			out[k] = list
	if other.get("heroes") is Array:
		var a: Array = out.get("heroes") if out.get("heroes") is Array else []
		for i in other.heroes.size():
			if i >= a.size():
				a.append(other.heroes[i])
			elif (other.heroes[i] is float or other.heroes[i] is int) and (a[i] is float or a[i] is int):
				a[i] = maxf(a[i], other.heroes[i])
		out.heroes = a
	if other.get("stats") is Dictionary:
		var st: Dictionary = out.get("stats") if out.get("stats") is Dictionary else {}
		for k in other.stats:
			var v: Variant = other.stats[k]
			if v is float or v is int:
				st[k] = maxf(float(st.get(k, 0)) if st.get(k) is float or st.get(k) is int else 0.0, float(v))
		out.stats = st
	# Chapter stars only light up, so both sides' stars are kept.
	if other.get("stars") is Array:
		var lit: Array = out.get("stars") if out.get("stars") is Array else []
		for i in other.stars.size():
			while lit.size() <= i:
				lit.append(0)
			lit[i] = _bits(lit[i]) | _bits(other.stars[i])
		out.stars = lit
	# Hero mastery only grows, so each hero keeps the larger XP.
	if other.get("mastery") is Dictionary:
		var xp: Dictionary = out.get("mastery") if out.get("mastery") is Dictionary else {}
		for k in other.mastery:
			var v: Variant = other.mastery[k]
			if v is float or v is int:
				xp[k] = maxf(float(xp.get(k, 0)) if xp.get(k) is float or xp.get(k) is int else 0.0, float(v))
		out.mastery = xp
	# Hero levels only grow, so each hero keeps the higher one. Shards are spent like money: the newer side's,
	# or the larger the first time an account meets this device.
	for key in (["hero_lv", "shards"] if first_link else ["hero_lv"]):
		if other.get(key) is Dictionary:
			var lv: Dictionary = out.get(key) if out.get(key) is Dictionary else {}
			for k in other[key]:
				var v: Variant = other[key][k]
				if v is float or v is int:
					lv[k] = maxf(float(lv.get(k, 0)) if lv.get(k) is float or lv.get(k) is int else 0.0, float(v))
			out[key] = lv
	# Achievement steps are only ever claimed up, so each ladder keeps the higher step: a step paid on one side
	# is never paid again on the other.
	if other.get("tiers") is Dictionary:
		var st: Dictionary = out.get("tiers") if out.get("tiers") is Dictionary else {}
		for k in other.tiers:
			var v: Variant = other.tiers[k]
			if v is float or v is int:
				st[k] = maxf(float(st.get(k, 0)) if st.get(k) is float or st.get(k) is int else 0.0, float(v))
		out.tiers = st
	# Workshop talents are only ever bought up, so each keeps the higher level; the coins spent on them are gone.
	if other.get("talents") is Dictionary:
		var lv: Dictionary = out.get("talents") if out.get("talents") is Dictionary else {}
		for k in other.talents:
			var v: Variant = other.talents[k]
			if v is float or v is int:
				lv[k] = maxf(float(lv.get(k, 0)) if lv.get(k) is float or lv.get(k) is int else 0.0, float(v))
		out.talents = lv
	# Treasure copies are only ever gained, so each keeps the larger count; star gifts taken stay taken on both sides.
	# What is worn and the draw's pity come from the newer save.
	if other.get("treasure") is Dictionary:
		var tr: Dictionary = out.get("treasure") if out.get("treasure") is Dictionary else {}
		if other.treasure.get("have") is Dictionary:
			var have: Dictionary = tr.get("have") if tr.get("have") is Dictionary else {}
			for k in other.treasure.have:
				var v: Variant = other.treasure.have[k]
				if v is float or v is int:
					have[k] = maxf(float(have.get(k, 0)) if have.get(k) is float or have.get(k) is int else 0.0, float(v))
			tr.have = have
		if other.treasure.get("gifts") is Array:
			var gifts: Array = tr.get("gifts") if tr.get("gifts") is Array else []
			for v in other.treasure.gifts:
				if not gifts.has(v):
					gifts.append(v)
			tr.gifts = gifts
		out.treasure = tr
	# Hints shown and items looked at stay seen on both sides.
	if other.get("hints") is Dictionary:
		var h: Dictionary = out.get("hints") if out.get("hints") is Dictionary else {}
		for k in other.hints:
			if other.hints[k] is Array:
				var list: Array = h.get(k) if h.get(k) is Array else []
				for v in other.hints[k]:
					if not list.has(v):
						list.append(v)
				h[k] = list
		out.hints = h
	if other.get("capsule") is Dictionary and out.get("capsule") is Dictionary:
		var d: Variant = other.capsule.get("draws")
		if d is float or d is int:
			out.capsule.draws = maxf(float(out.capsule.get("draws", 0)), float(d))
	# Money from the ledgers (core.gd ledger): each device's gained and spent totals take their larger side, and
	# each balance is gained minus spent. A side written by an older build counts its balances as gained on device
	# "old", as core.gd read_ledger does. With no ledger on either side the rules above stand.
	var a: Variant = mine.get("ledger")
	var b: Variant = theirs.get("ledger")
	if a is Dictionary or b is Dictionary:
		join_money(out, a if a is Dictionary else old_ledger(mine), b if b is Dictionary else old_ledger(theirs))
	return out


## The ledger of a save from before ledgers: each balance gained on device "old".
static func old_ledger(save: Dictionary) -> Dictionary:
	var out := {}
	var now := {"bank": save.get("bank"), "dia": save.get("dia")}
	if save.get("shards") is Dictionary:
		for k in save.shards:
			now["shard." + str(k)] = save.shards[k]
	for name in now:
		var n: Variant = now[name]
		if (n is float or n is int) and n > 0:
			out[name] = {"in": {"old": int(n)}, "out": {}}
	return out


## Device totals from a save: whole numbers from 0 up, by short names. Anything else is dropped.
static func tally(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			var n: Variant = v[k]
			if k is String and k.length() <= 16 and (n is float or n is int) and n >= 0 and n == floorf(n) and n < 1e12:
				out[k] = int(n)
	return out


static func ledger_balance(entry: Dictionary) -> int:
	var total := 0
	for k in entry.get("in", {}):
		total += int(entry["in"][k])
	for k in entry.get("out", {}):
		total -= int(entry["out"][k])
	return total


## Two ledgers become one in out, and out's balances follow it. Balances never go below 0.
static func join_money(out: Dictionary, a: Dictionary, b: Dictionary) -> void:
	var joined := {}
	for name in a.keys() + b.keys():
		if joined.has(name) or not name is String:
			continue
		var ea: Variant = a.get(name)
		var eb: Variant = b.get(name)
		var entry := {}
		for side in ["in", "out"]:
			var t: Dictionary = tally(ea.get(side) if ea is Dictionary else null)
			var u: Dictionary = tally(eb.get(side) if eb is Dictionary else null)
			for k in u:
				t[k] = maxi(int(t.get(k, 0)), int(u[k]))
			entry[side] = t
		joined[name] = entry
		var balance := maxi(0, ledger_balance(entry))
		if name == "bank" or name == "dia":
			out[name] = balance
		elif name.begins_with("shard."):
			var bag: Dictionary = out.get("shards") if out.get("shards") is Dictionary else {}
			bag[name.trim_prefix("shard.")] = balance
			out.shards = bag
	out.ledger = joined


## A chapter's star bits from a save, 0 when broken.
static func _bits(v: Variant) -> int:
	return int(v) & 7 if (v is float or v is int) and v >= 0 and v < 8 and v == floorf(v) else 0


# The API the game calls

func sign_in_google() -> void:
	if ready and not signed_in and _js:
		_js.call("signIn")


func sign_out() -> void:
	if ready and signed_in:
		_js.call("signOut")


## One play event for analytics. Does nothing offline, without consent or outside the web build.
func log_event(name: String, params := {}) -> void:
	if not _js:
		return
	if name == "run_end":
		runs += 1
		_store()
	if not consent:
		return
	_js.call("log", name, JSON.stringify(params))


## Called after every local save. The latest copy goes up a few seconds later while signed in.
func save_cloud(data: Dictionary) -> void:
	if not _js or _uid.is_empty() or not _synced:
		return
	_upload = JSON.stringify(data)
	_upload_at = _clock + SAVE_WAIT


## Asks for the cloud copy again. It is merged on the home screen.
func load_cloud() -> void:
	if _js and _uid:
		_js.call("load")


## A finished run (board.gd board_payload) goes to the all-time and this week's lists while signed in.
func submit_score(payload: Dictionary) -> void:
	if _js and ready and signed_in:
		_js.call("submitScore", JSON.stringify(_versioned(payload)), true)


## The game version goes with a run's stats, so tools/review_board.cjs can tell builds apart.
static func _versioned(payload: Dictionary) -> Dictionary:
	if payload.get("run") is Dictionary:
		payload.run.ver = VERSION
	return payload


## The player's new name, on their records already on the lists.
func rename_score(title: String) -> void:
	if _js and ready and signed_in:
		_js.call("renameScore", title)


## Reads a list, "all" or "week", unless a fresh copy is here or a read is under way.
func board_fetch(list: String) -> void:
	if not _js or not ready or not list in ["all", "week"]:
		return
	var b: Dictionary = boards.get(list, {})
	# A read under way or one that failed waits 15 seconds before the next try.
	if b.size() and _clock - b.at < (BOARD_FRESH if b.state == "ok" else 15.0):
		return
	boards[list] = {"state": "wait", "rows": b.get("rows", []), "mine": b.get("mine", {}), "at": _clock}
	_js.call("board", list, BOARD_TOP)


## A list as web/online.js read it. Rows the game cannot show are dropped; a broken event changes nothing.
func take_board(e: Dictionary) -> void:
	var list: Variant = e.get("list")
	if not list in ["all", "week"]:
		return
	var b: Dictionary = boards.get(list, {"rows": [], "mine": {}, "at": _clock})
	if e.get("failed"):
		b.state = "failed"
		boards[list] = b
		return
	var rows := []
	for r in (e.rows if e.get("rows") is Array else []):
		var row: Dictionary = game.board_clean(r)
		if row.size() and rows.size() < BOARD_TOP:
			row.me = is_same(r.get("me"), true)
			rows.append(row)
	var mine: Dictionary = game.board_clean(e.get("mine"))
	if mine.size():
		mine.me = true
		mine.rank = maxi(1, game.whole(e.mine.get("rank")))
	b.state = "ok"
	b.rows = rows
	b.mine = mine
	boards[list] = b


func send_feedback(stars: int, text: String) -> void:
	if not ready:
		return
	var hero: int = game.hero
	_js.call("feedback", JSON.stringify({"stars": clampi(stars, 1, 5), "text": text.strip_edges().left(TEXT_MAX),
		"version": VERSION, "hero": hero, "wave": game.best}))


func set_consent(on: bool) -> void:
	consent = on
	_store()
	if _js:
		_js.call("setConsent", on)


func _store() -> void:
	var file := FileAccess.open(PREFS, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"consent": consent, "runs": runs, "asked": asked, "linked": _linked}))


static func _read(path: String) -> Variant:
	var json := JSON.new()
	return json.data if FileAccess.file_exists(path) and json.parse(FileAccess.get_file_as_string(path)) == OK else null


# Screens

## The gear beside the sound switches. Opens the settings.
func draw_switch(x: float, y := 15.0) -> void:
	game.icon_button(x - 1, y, "gear", open.bind("settings"))


## "settings" or "rate". Built from plain controls, like the name box, so the phone keyboard works.
func open(kind: String) -> void:
	var was := _panel
	close()
	if game.name_box:
		return
	# A sign-in failure stays under its row only while the same panel is rebuilt.
	if kind != was:
		sign_note = ""
	_panel = kind
	if kind == "rate" and was != "rate":
		_stars = 0
	_layer = CanvasLayer.new()
	var shade := ColorRect.new()
	shade.color = Color.html("#040c0ee6")
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(centre)
	var box := PanelContainer.new()
	var face: StyleBoxFlat = game._panel("#163a32", "#ffffff38")
	face.set_content_margin_all(0)
	face.set_corner_radius_all(18)
	face.set_border_width_all(1)
	box.add_theme_stylebox_override("panel", face)
	box.custom_minimum_size = Vector2(376, 0)
	centre.add_child(box)
	var whole := VBoxContainer.new()
	whole.add_theme_constant_override("separation", 0)
	box.add_child(whole)
	whole.add_child(_head({"settings": "설정", "delete": "계정 삭제", "rate": "평가하기", "lang": "언어"}.get(kind, "")))
	var body := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		# Settings keeps 10 above, so every state fits a 360 x 640 phone whole. Below, the privacy link's own tap
		# area (57 high, its text at the top) already leaves room.
		body.add_theme_constant_override("margin_" + side, {"top": 10, "bottom": 0}.get(side, 14) if kind == "settings" else 14)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10 if kind != "settings" else 4)
	if kind == "settings":
		_settings(column)
		# The privacy link stays under the scrolling rows, always in view.
		var foot := column.get_child(column.get_child_count() - 1)
		column.remove_child(foot)
		# Taller than the screen allows, it scrolls inside the panel.
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(348, 640)
		# Measured once the rows are on screen: as tall as they are, up to what the screen leaves under the title
		# bar and above the link, 8 clear at the top and bottom. On a 360 x 640 phone every state fits whole.
		(func() -> void:
			if is_instance_valid(scroll) and is_instance_valid(game) and game.is_inside_tree():
				var rest := box.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
				var room := maxf(300, game.get_viewport().get_visible_rect().size.y - rest - 16)
				scroll.custom_minimum_size.y = minf(column.get_combined_minimum_size().y, room)).call_deferred()
		# A thin light bar shows there is more below.
		var bar := scroll.get_v_scroll_bar()
		bar.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
		var grab := StyleBoxFlat.new()
		grab.bg_color = Color.html("#ffffff55")
		grab.set_corner_radius_all(3)
		grab.content_margin_left = 3
		grab.content_margin_right = 3
		for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
			bar.add_theme_stylebox_override(state, grab)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(column)
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 2)
		stack.add_child(scroll)
		stack.add_child(foot)
		body.add_child(stack)
	else:
		body.add_child(column)
		if kind == "delete":
			_delete_panel(column)
		elif kind == "lang":
			_languages(column)
		else:
			_rate(column)
	whole.add_child(body)
	# A tap on the veil outside the panel closes it, except while an account is being deleted. A finger comes as a
	# screen touch (the project does not turn touches into mouse clicks), a mouse as a click.
	shade.gui_input.connect(func(ev: InputEvent) -> void:
		var tap: bool = ev is InputEventScreenTouch and ev.pressed or ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT
		if tap and not box.get_global_rect().has_point(ev.position) and _delete != "busy":
			close())
	fit_taps(_layer)
	game.name_box = _layer
	game.add_child(_layer)
	if was != kind:
		_spring_open(shade, box)


## Whether the panel on screen is one of these (main.gd sends it the back key).
func showing() -> bool:
	return _layer != null and is_instance_valid(_layer) and game.name_box == _layer


## The Android back key over a panel: 계정 삭제 goes back to the settings, anything else closes. Not while deleting.
func back() -> void:
	if _delete == "busy":
		return
	if _panel == "delete" and _delete in ["", "ask"] or _panel == "lang":
		open("settings")
	else:
		close()


func close() -> void:
	if _layer:
		if is_instance_valid(_layer):
			_layer.queue_free()
		if game.name_box == _layer:
			game.name_box = null
	_layer = null
	_panel = ""


## Four groups: sound and view (tiles), controls, account, info; then the privacy policy as a link.
func _settings(column: VBoxContainer) -> void:
	# The four on/off settings as two rows of tiles, so the whole popup fits a 360 x 640 phone without scrolling.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	grid.add_child(_tile("sound", "효과음", game.sound, func() -> void:
		game.toggle_sound()
		open("settings")))
	grid.add_child(_tile("music", "배경 음악", game.music, func() -> void:
		game.toggle_music()
		open("settings")))
	grid.add_child(_tile("vibe", "진동", game.vibe, func() -> void:
		game.vibe = not game.vibe
		game.save()
		if game.vibe:
			game.buzz(25)
		open("settings")))
	grid.add_child(_tile("shake", "화면 흔들림", not game.calm_view, func() -> void:
		game.calm_view = not game.calm_view
		game.save()
		open("settings")))
	_group(column, "소리와 화면", [grid], 8)
	_controls(column)
	var account: Array[Control] = []
	if not ready:
		account.append(_row("profile", "Google 로그인", _value("준비 중")))
	elif android:
		# Android backs up under an anonymous account (src/rest.gd); Google sign-in is web only for now.
		if backup_off:
			account.append(_row("cloud", "클라우드 백업", _small("켜기", true, func() -> void:
				_js.call("backupOn")
				open("settings"))))
		else:
			# The backup number is the note under this row, not a row of its own.
			account.append(_row("cloud", "클라우드 백업", _value("켜짐"), "백업 번호 %s" % _uid.left(8) if _uid else ""))
			if _uid:
				account.append(_action("trash", "계정 삭제", _ask_delete, "#ff9a8f"))
	elif signed_in:
		account.append(_row("profile", "Google 계정", _value(user_name.left(10) if user_name else "로그인됨")))
		account.append(_pair(_action("out", "로그아웃", func() -> void: sign_out()), _action("trash", "계정 삭제", _ask_delete, "#ff9a8f")))
	else:
		account.append(_row("profile", "게스트", _small("Google 로그인", true, func() -> void:
			sign_note = ""
			sign_in_google())))
		if sign_note:
			account.append(_label(sign_note, 15, game.ICE))
	_group(column, "계정", account)
	var info: Array[Control] = [_row("chart", "플레이 기록 보내기", _switch(consent, func() -> void:
		set_consent(not consent)
		open("settings")))]
	# The tutorial and the story share one row, so the panel stays as tall as before.
	var again := HBoxContainer.new()
	again.add_theme_constant_override("separation", 6)
	again.add_child(_small("튜토리얼", false, func() -> void:
		close()
		game.tutor_again()))
	again.add_child(_small("인트로", false, func() -> void:
		close()
		game.play_intro(func() -> void: pass)))
	info.append(_row("play", "다시 보기", again))
	# The language, in its own name after a globe. It shares 평가하기's line, so the panel is no taller.
	var tongue := _action("globe", Words.NAMES[Words.wanted], open.bind("lang"))
	tongue.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	info.append(_pair(_action("star", "평가하기", open.bind("rate")), tongue) if ready else tongue)
	_group(column, "정보", info)
	# The policy is an underlined link under the groups, not a full button.
	var link := LinkButton.new()
	link.text = "개인정보처리방침"
	link.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	link.add_theme_font_override("font", game.pen.font)
	link.add_theme_font_size_override("font_size", 16)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		link.add_theme_color_override(state, Color.html("#d6e8e0"))
	link.custom_minimum_size = Vector2(0, 44)
	link.pressed.connect(func() -> void:
		OS.shell_open(PRIVACY if OS.has_feature("web") else PRIVACY_FULL))
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 6)
	var shield := _glyph("shield")
	# The link draws its line at its top, and its tap area reaches below it (fit_taps), so the shield sits at the top too.
	shield.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	foot.add_child(shield)
	foot.add_child(link)
	column.add_child(foot)


## The languages as tiles, two a row, each in its own name; the one in use is mint. A tap switches and goes back.
func _languages(column: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	for code in Words.LANGS:
		var on := code == Words.wanted
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 57)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state in ["normal", "hover", "pressed", "focus"]:
			var face: StyleBoxFlat = game._panel(("#8fd8c2" if state == "pressed" else game.ICE) if on else ("#2a5a4e" if state == "pressed" else "#163a32"))
			face.set_corner_radius_all(12)
			b.add_theme_stylebox_override(state, face)
		var name := _label(Words.NAMES[code], 18, "#10302a" if on else game.CREAM)
		name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		name.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(name)
		b.pressed.connect(func() -> void:
			Words.use(code)
			game.save()
			open("settings"))
		_boing(b)
		grid.add_child(b)
	column.add_child(grid)


func _ask_delete() -> void:
	_delete = "ask"
	open("delete")


## 계정 삭제 asks once, then deletes this account's save, rating and board records, and the account itself.
## The device's own save stays.
func _delete_panel(column: VBoxContainer) -> void:
	match _delete:
		"busy":
			column.add_child(_label("지우는 중이에요", 17, game.ICE))
		"done":
			column.add_child(_label("서버 기록과 계정을 지웠어요", 17, game.WHITE))
			column.add_child(_button("닫기", true, close))
		"half":
			column.add_child(_label("서버 기록을 지웠어요", 17, game.WHITE))
			column.add_child(_label("다시 로그인한 뒤 한 번 더 눌러 주세요", 15, game.ICE))
			column.add_child(_button("닫기", true, close))
		"failed":
			column.add_child(_label("지우지 못했어요. 잠시 뒤 다시 해 주세요", 15, game.ICE))
			column.add_child(_button("닫기", true, close))
		_:
			column.add_child(_label("서버 저장, 랭킹 기록, 평가를 지워요", 15, game.ICE))
			column.add_child(_label("이 기기의 기록은 남아요", 15, game.ICE))
			column.add_child(_button("지우기", true, func() -> void:
				delete_account()
				open("delete")))
			column.add_child(_button("취소", false, open.bind("settings")))


func delete_account() -> void:
	if _js and ready and _uid and _delete != "busy":
		_delete = "busy"
		_upload = ""
		_js.call("deleteAccount")


## Aim sensitivity in three steps (core.gd SENSE) on one segmented track, and the easy aim switch. Both save at once.
func _controls(column: VBoxContainer) -> void:
	var track := PanelContainer.new()
	var back: StyleBoxFlat = game._panel("#0f2a24")
	back.set_corner_radius_all(12)
	back.set_content_margin_all(3)
	track.add_theme_stylebox_override("panel", back)
	var steps := HBoxContainer.new()
	steps.add_theme_constant_override("separation", 2)
	track.add_child(steps)
	for i in game.SENSE.size():
		var on: bool = i == game.sense
		var b := _button(game.SENSE[i][0], on, func() -> void:
			game.sense = i
			game.save()
			open("settings"))
		b.custom_minimum_size = Vector2(58, 42)
		b.add_theme_font_size_override("font_size", 17)
		if not on:
			for state in ["normal", "hover", "focus"]:
				b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		steps.add_child(b)
	_group(column, "조작", [_row("aim", "조준 감도", track), _row("easy", "쉬운 조작", _switch(game.easy, func() -> void:
		game.easy = not game.easy
		game.save()
		open("settings")), "조준선이 가까운 적에 붙어요")])


## A group: its name, then its rows on one lighter card. pad: the card's inner margin, more around tiles.
func _group(column: VBoxContainer, title: String, rows: Array, pad := 2) -> void:
	var name := _label(title, 16, game.ICE)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(name)
	var card := PanelContainer.new()
	var face: StyleBoxFlat = game._panel("#1f4a40")
	face.set_corner_radius_all(14)
	face.content_margin_left = 14
	face.content_margin_right = 12
	face.content_margin_top = pad
	face.content_margin_bottom = pad
	if pad > 2:
		face.content_margin_left = pad
		face.content_margin_right = pad
	card.add_theme_stylebox_override("panel", face)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	for r: Control in rows:
		list.add_child(r)
	card.add_child(list)
	column.add_child(card)


## One setting: its name on the left and its control on the right, 50 high, with an optional note under them.
func _row(glyph: String, text: String, control: Control, note := "") -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	var line := HBoxContainer.new()
	line.custom_minimum_size = Vector2(0, 46)
	line.add_theme_constant_override("separation", 10)
	var mark := _glyph(glyph)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(mark)
	var name := _label(text, 18, game.WHITE)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if note:
		# The note sits under the name in the same line, so the row stays one tap high.
		var names := VBoxContainer.new()
		names.add_theme_constant_override("separation", 0)
		names.alignment = BoxContainer.ALIGNMENT_CENTER
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.add_child(name)
		var small := _label(note, 14, "#cfe3da")
		small.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		names.add_child(small)
		line.add_child(names)
	else:
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(control)
	col.add_child(line)
	return col


## An on/off tile, half a row wide: its icon, name and 켜짐 or 꺼짐. Mint when on, dark when off. 57 high to tap.
func _tile(glyph: String, text: String, on: bool, go: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 57)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state in ["normal", "hover", "pressed", "focus"]:
		var face: StyleBoxFlat = game._panel(("#8fd8c2" if state == "pressed" else game.ICE) if on else ("#2a5a4e" if state == "pressed" else "#163a32"))
		face.set_corner_radius_all(12)
		b.add_theme_stylebox_override(state, face)
	var ink: String = "#10302a" if on else game.CREAM
	var inside := HBoxContainer.new()
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 12
	inside.add_theme_constant_override("separation", 8)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mark := _glyph(glyph, ink)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.add_child(mark)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name := _label(text, 16, ink)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	words.add_child(name)
	var state_word := _label("켜짐" if on else "꺼짐", 13, "#1f5a4b" if on else "#9fb8ae")
	state_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	words.add_child(state_word)
	inside.add_child(words)
	b.add_child(inside)
	b.pressed.connect(go)
	_boing(b)
	return b


## Two whole-row buttons side by side on one line.
func _pair(a: Control, b: Control) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	for c in [a, b]:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(c)
	return line


## The value side of a row that only shows something.
func _value(text: String) -> Label:
	var l := _label(text, 17, game.ICE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.custom_minimum_size = Vector2(0, 44)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_SHRINK_END
	return l


## A small button on the right of a row, 44 high.
func _small(text: String, lit: bool, go: Callable) -> Button:
	var b := _button(text, lit, go)
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 16)
	for state in ["normal", "hover", "pressed", "focus"]:
		var face: StyleBoxFlat = b.get_theme_stylebox(state)
		face.content_margin_left = 14
		face.content_margin_right = 14
	return b


## A whole row that is one button: its name on the left, in color.
func _action(glyph: String, text: String, go: Callable, color := "#ffffff") -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var mark := _glyph(glyph, color if color != "#ffffff" else "")
	mark.position = Vector2(0, 9)
	b.add_child(mark)
	b.resized.connect(func() -> void: mark.position.y = (b.size.y - 28) / 2)
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_override("font", game.pen.font)
	b.add_theme_font_size_override("font_size", 18)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, Color.html(color))
	var clear := StyleBoxEmpty.new()
	clear.content_margin_left = 38
	for state in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(state, clear)
	var held: StyleBoxFlat = game._panel("#2a5a4e")
	held.set_corner_radius_all(10)
	held.content_margin_left = 38
	b.add_theme_stylebox_override("pressed", held)
	b.pressed.connect(go)
	_boing(b)
	return b


## A flat 28px icon at the start of a settings row, drawn here in one colour: cream, or color.
func _glyph(id: String, color := "") -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(28, 28)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ink := Color.html(color if color else game.CREAM)
	c.draw.connect(_draw_glyph.bind(c, id, ink))
	return c


func _draw_glyph(c: Control, id: String, ink: Color) -> void:
	match id:
		"play":
			c.draw_colored_polygon(PackedVector2Array([Vector2(8, 5), Vector2(23, 14), Vector2(8, 23)]), ink)
		"sound":
			c.draw_colored_polygon(PackedVector2Array([Vector2(4, 10), Vector2(9, 10), Vector2(15, 5), Vector2(15, 23), Vector2(9, 18), Vector2(4, 18)]), ink)
			c.draw_line(Vector2(19, 10), Vector2(19, 18), ink, 3)
			c.draw_line(Vector2(24, 7), Vector2(24, 21), ink, 3)
		"music":
			c.draw_colored_polygon(PackedVector2Array([Vector2(10, 6), Vector2(24, 3), Vector2(24, 8), Vector2(10, 11)]), ink)
			c.draw_rect(Rect2(10, 6, 3, 15), ink)
			c.draw_rect(Rect2(21, 3, 3, 15), ink)
			c.draw_circle(Vector2(8, 21), 4.5, ink)
			c.draw_circle(Vector2(19, 18), 4.5, ink)
		"vibe":
			var body := StyleBoxFlat.new()
			body.bg_color = ink
			body.set_corner_radius_all(3)
			c.draw_style_box(body, Rect2(9, 3, 10, 22))
			c.draw_rect(Rect2(12, 20, 4, 2), Color.html("#1f4a40"))
			for x: float in [4.0, 24.0]:
				c.draw_line(Vector2(x, 9), Vector2(x, 19), ink, 2.5)
		"shake":
			# A little screen with motion marks either side.
			var screen := StyleBoxFlat.new()
			screen.bg_color = ink
			screen.set_corner_radius_all(3)
			c.draw_style_box(screen, Rect2(8, 6, 12, 16))
			c.draw_rect(Rect2(10.5, 8.5, 7, 9), Color.html("#1f4a40"))
			for x: float in [3.0, 25.0]:
				c.draw_line(Vector2(x, 8), Vector2(x + (2.0 if x < 14 else -2.0), 14), ink, 2.5)
				c.draw_line(Vector2(x + (2.0 if x < 14 else -2.0), 14), Vector2(x, 20), ink, 2.5)
		"aim":
			c.draw_line(Vector2(5, 23), Vector2(19, 9), ink, 3.5)
			c.draw_colored_polygon(PackedVector2Array([Vector2(24, 4), Vector2(21.5, 15), Vector2(13, 6.5)]), ink)
		"easy":
			for i in 4:
				c.draw_circle(Vector2(5 + i * 3.6, 23 - i * 3.6), 1.8, ink)
			c.draw_circle(Vector2(20.5, 7.5), 5.5, Color.html(game.ICE))
		"profile":
			c.draw_circle(Vector2(14, 9.5), 5.5, ink)
			var arc := PackedVector2Array()
			for i in 13:
				var a := PI + PI * i / 12.0
				arc.append(Vector2(14 + cos(a) * 10, 25 + sin(a) * 9))
			c.draw_colored_polygon(arc, ink)
		"out":
			c.draw_rect(Rect2(4, 4, 11, 20), ink)
			c.draw_rect(Rect2(7, 7, 5, 14), Color.html("#1f4a40"))
			c.draw_line(Vector2(11, 14), Vector2(20, 14), ink, 3)
			c.draw_colored_polygon(PackedVector2Array([Vector2(25, 14), Vector2(19, 8.5), Vector2(19, 19.5)]), ink)
		"cloud":
			c.draw_circle(Vector2(9, 17), 5, ink)
			c.draw_circle(Vector2(15, 12), 6.5, ink)
			c.draw_circle(Vector2(20.5, 16.5), 5, ink)
			c.draw_rect(Rect2(9, 16, 12, 6), ink)
		"key":
			c.draw_circle(Vector2(9, 14), 5.5, ink)
			c.draw_rect(Rect2(13, 12.5, 12, 3.5), ink)
			c.draw_rect(Rect2(19, 15, 2.5, 4), ink)
			c.draw_rect(Rect2(23, 15, 2.5, 5), ink)
		"trash":
			c.draw_rect(Rect2(5, 7, 18, 3), ink)
			c.draw_rect(Rect2(11, 4, 6, 3), ink)
			c.draw_colored_polygon(PackedVector2Array([Vector2(7, 11), Vector2(21, 11), Vector2(19.5, 25), Vector2(8.5, 25)]), ink)
		"chart":
			c.draw_rect(Rect2(5, 15, 4.5, 9), ink)
			c.draw_rect(Rect2(11.75, 10, 4.5, 14), ink)
			c.draw_rect(Rect2(18.5, 5, 4.5, 19), ink)
		"globe":
			c.draw_arc(Vector2(14, 14), 10, 0, TAU, 32, ink, 2.5)
			c.draw_line(Vector2(4.5, 14), Vector2(23.5, 14), ink, 2)
			var ring := PackedVector2Array()
			for i in 25:
				var a := TAU * i / 24.0
				ring.append(Vector2(14 + cos(a) * 4.5, 14 + sin(a) * 10))
			c.draw_polyline(ring, ink, 2)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2 + PI * i / 5.0
				var r := 11.5 if i % 2 == 0 else 5.0
				pts.append(Vector2(14 + cos(a) * r, 15 + sin(a) * r))
			c.draw_colored_polygon(pts, Color.html(game.GOLD))
		"shield":
			c.draw_colored_polygon(PackedVector2Array([Vector2(14, 3), Vector2(23, 6.5), Vector2(22, 16), Vector2(14, 25), Vector2(6, 16), Vector2(5, 6.5)]), Color.html("#d6e8e0"))


## An on/off switch like a phone's: a rounded track, mint when on, and a round knob at that end. 64 x 44 to tap.
func _switch(on: bool, go: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(64, 44)
	var clear := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, clear)
	b.draw.connect(func() -> void:
		var c := b.size / 2
		var track := StyleBoxFlat.new()
		track.bg_color = Color.html(game.ICE if on else "#0f2a24")
		track.set_corner_radius_all(15)
		b.draw_style_box(track, Rect2(c.x - 26, c.y - 15, 52, 30))
		b.draw_circle(Vector2(c.x + (11.0 if on else -11.0), c.y), 12, Color.html("#ffffff" if on else "#9fb8ae")))
	b.pressed.connect(go)
	_boing(b)
	return b


func _rate(column: VBoxContainer) -> void:
	if _sent:
		column.add_child(_label("보내 주셔서 고마워요!", 22, game.CREAM))
		column.add_child(_button("닫기", true, close))
		return
	column.add_child(_label("게임이 어땠나요?", 24, game.CREAM))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	column.add_child(row)
	var star: String = "★" if (game.pen.font as Font).has_char(0x2605) else "*"
	var stars: Array[Button] = []
	var send := _button("보내기", false, func() -> void: pass)
	# Tapping a star only recolours, so a comment already typed stays.
	var paint := func() -> void:
		for k in stars.size():
			for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				stars[k].add_theme_color_override(state, Color.html(game.GOLD if k < _stars else "#5d7a70"))
		_restyle(send, _stars > 0)
	for i in 5:
		var b := _button(star, false, func() -> void:
			_stars = i + 1
			paint.call())
		b.custom_minimum_size = Vector2(54, 54)
		b.add_theme_font_size_override("font_size", 30)
		stars.append(b)
		row.add_child(b)
	var input := LineEdit.new()
	input.placeholder_text = "한 줄 의견 (안 써도 돼요)"
	input.max_length = TEXT_MAX
	input.custom_minimum_size = Vector2(296, 54)
	input.add_theme_font_override("font", game.pen.font)
	input.add_theme_font_size_override("font_size", 18)
	input.add_theme_color_override("font_color", Color.html(game.WHITE))
	for state in ["normal", "focus"]:
		input.add_theme_stylebox_override(state, game._panel("#12312b", game.ICE))
	column.add_child(input)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(buttons)
	var later := _button("나중에", false, close)
	later.custom_minimum_size = Vector2(140, 54)
	buttons.add_child(later)
	send.pressed.connect(func() -> void:
		if _stars > 0:
			send_feedback(_stars, input.text))
	paint.call()
	send.custom_minimum_size = Vector2(140, 54)
	buttons.add_child(send)


## The panel's title bar: a darker strip with the title on the left and a 48px close X on the right.
func _head(text: String) -> PanelContainer:
	var bar := PanelContainer.new()
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color.html("#0f2a24")
	strip.corner_radius_top_left = 17
	strip.corner_radius_top_right = 17
	strip.content_margin_left = 20
	strip.content_margin_right = 8
	strip.content_margin_top = 6
	strip.content_margin_bottom = 6
	bar.add_theme_stylebox_override("panel", strip)
	var row := HBoxContainer.new()
	bar.add_child(row)
	var title := _label(text, 24, game.CREAM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var x := Button.new()
	x.custom_minimum_size = Vector2(48, 48)
	var art := AtlasTexture.new()
	art.atlas = load("res://art/ui/icons.webp")
	var cell: int = game.ICON_CELLS["close"]
	@warning_ignore("integer_division")
	art.region = Rect2(cell % 8 * 192, cell / 8 * 192, 192, 192)
	x.icon = art
	x.expand_icon = true
	x.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	x.add_theme_constant_override("icon_max_width", 26)
	for state in ["normal", "hover", "pressed", "focus"]:
		var face: StyleBoxFlat = game._panel("#41675b" if state == "pressed" else "#1f4a40")
		face.set_corner_radius_all(24)
		face.set_content_margin_all(11)
		x.add_theme_stylebox_override(state, face)
	x.pressed.connect(func() -> void:
		if _delete != "busy":
			close())
	_boing(x)
	row.add_child(x)
	return bar


func _label(text: String, size: int, color: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", game.pen.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.html(color))
	return l


## A button gives the same soft press as the drawn ones: a little squash while held, a spring past full size and
## a wobble when let go. Only the look moves; the press itself is the button's own.
## Every button in a layer of controls gets at least game.MIN_TAP (44 CSS px on a 360 x 640 phone) to tap, in
## height, and in width where it has a set width. The boxes are drawn inset by what was added, so they look the same.
func fit_taps(n: Node) -> void:
	for c in n.get_children():
		fit_taps(c)
		if not c is BaseButton:
			continue
		var b: BaseButton = c
		var least: Vector2 = b.custom_minimum_size
		var add := Vector2(maxf(0, game.MIN_TAP - least.x) if least.x > 0 else 0.0, maxf(0, game.MIN_TAP - least.y))
		if add == Vector2.ZERO:
			continue
		b.custom_minimum_size = least + add
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			if b.has_theme_stylebox_override(state) and b.get_theme_stylebox(state) is StyleBoxFlat:
				var face: StyleBoxFlat = b.get_theme_stylebox(state).duplicate()
				face.expand_margin_left -= add.x / 2
				face.expand_margin_right -= add.x / 2
				face.expand_margin_top -= add.y / 2
				face.expand_margin_bottom -= add.y / 2
				b.add_theme_stylebox_override(state, face)


func _boing(b: BaseButton) -> void:
	b.resized.connect(func() -> void: b.pivot_offset = b.size / 2)
	b.button_down.connect(func() -> void:
		if is_instance_valid(game):
			game.ui_press("normal", 0)
		b.pivot_offset = b.size / 2
		b.create_tween().tween_property(b, "scale", Vector2(.96, .92), .07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))
	b.button_up.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, .28).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT))


## A popup springs open: small and faint, a touch too big, then still, while its veil fades in.
func _spring_open(shade: Control, box: Control) -> void:
	shade.self_modulate.a = 0
	box.scale = Vector2(.87, .87)
	box.modulate.a = .3
	box.resized.connect(func() -> void: box.pivot_offset = box.size / 2)
	var t := box.create_tween().set_parallel()
	t.tween_property(shade, "self_modulate:a", 1.0, .1)
	t.tween_property(box, "modulate:a", 1.0, .08)
	t.tween_property(box, "scale", Vector2.ONE, .24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _button(text: String, lit: bool, go: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(296, 54)
	b.add_theme_font_override("font", game.pen.font)
	b.add_theme_font_size_override("font_size", 19)
	_restyle(b, lit)
	b.pressed.connect(go)
	_boing(b)
	return b


## Gold for the main choice, green for the rest.
func _restyle(b: Button, lit: bool) -> void:
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, Color.html("#26221c" if lit else game.WHITE))
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, game._panel(("#edac54" if state == "pressed" else "#ffcb70") if lit else ("#41675b" if state == "pressed" else "#294940")))
