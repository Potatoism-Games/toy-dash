extends RefCounted
## Firebase over plain HTTPS for the Android build, where the web build's JavaScript SDK cannot run.
## It answers the same calls as web/online.js (start, poll, save, load, feedback, ...), so online.gd can use either.
## The player gets an anonymous Firebase account on first start: the cloud save then backs up this device.
## Only the public web API key from online.json is used. No server key is ever needed or shipped.
## Every call fails quietly: the game never waits on the network.

const AUTH := "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=%s"
const TOKEN := "https://securetoken.googleapis.com/v1/token?key=%s"
const DOCS := "https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents"
## Where this device keeps its anonymous account between starts.
const DELETE := "https://identitytoolkit.googleapis.com/v1/accounts:delete?key=%s"
const KEEP := "user://cloud_account.json"
## A token is renewed this many seconds before Google says it runs out.
const EARLY := 120.0

var _key := ""
var _project := ""
var _uid := ""
var _refresh := ""
var _token := ""
## Time.get_ticks_msec() / 1000 when the token runs out.
var _until := 0.0
var _ready := false
## Backups are off after 계정 삭제 until the player turns them on again. Kept in KEEP as {"off": true}.
var _off := false
var _events: Array = []
var _http: HTTPRequest
## Waiting requests, one at a time: [method, url, headers, body, on_done(code, data)].
var _queue: Array = []
var _busy := false
var _ids := RandomNumberGenerator.new()


func _init(owner: Node) -> void:
	_http = HTTPRequest.new()
	_http.timeout = 20.0
	_http.request_completed.connect(_done)
	owner.add_child(_http)
	_ids.randomize()


func start(config_text: String, _consent: bool) -> void:
	var config: Variant = JSON.parse_string(config_text)
	if not config is Dictionary:
		return
	_key = str(config.get("apiKey", ""))
	_project = str(config.get("projectId", ""))
	if _key.is_empty() or _project.is_empty():
		return
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(KEEP)) if FileAccess.file_exists(KEEP) else null
	if kept is Dictionary and is_same(kept.get("off"), true):
		_off = true
		_ready_now()
	elif kept is Dictionary and kept.get("uid") is String and kept.get("refresh") is String:
		_uid = kept.uid
		_refresh = kept.refresh
		_renew(func() -> void: _ready_now())
	else:
		_sign_up()


## The state and the events since the last call, as one JSON text, like web/online.js.
func poll() -> String:
	var user: Variant = {"uid": _uid, "name": "", "anon": true} if _uid and _token else null
	var out := JSON.stringify({"ready": _ready, "user": user, "events": _events, "off": _off})
	_events = []
	return out


## Google sign-in on Android needs a native plugin, which this build does not have yet.
func signIn() -> void:
	pass


func signOut() -> void:
	pass


func setConsent(_on: bool) -> void:
	pass


## Analytics stays web-only: sending it from here would need a secret.
func log(_name: String, _params: String) -> void:
	pass


func save(save_text: String) -> void:
	if not _uid:
		return
	var fields := {"save": {"stringValue": save_text}, "at": {"integerValue": str(int(Time.get_unix_time_from_system() * 1000))}}
	_commit("users/" + _uid, fields, func(ok: bool) -> void:
		if ok:
			_tell("saved"))


func load() -> void:
	if not _uid:
		return
	var uid := _uid
	_authed("GET", DOCS % _project + "/users/" + uid, "", func(code: int, data: Variant) -> void:
		if code == 404:
			_tell("cloud", {"uid": uid, "save": "", "at": 0})
		elif code == 200 and data is Dictionary:
			var f: Dictionary = data.get("fields", {})
			var text: String = f.get("save", {}).get("stringValue", "")
			var at := float(f.get("at", {}).get("integerValue", "0"))
			_tell("cloud", {"uid": uid, "save": text, "at": at})
		else:
			_tell("error", {"code": "load %d" % code}))


func feedback(text: String) -> void:
	var f: Variant = JSON.parse_string(text)
	if not f is Dictionary or not _uid:
		return
	var fields := {
		"stars": {"integerValue": str(int(f.get("stars", 5)))},
		"text": {"stringValue": str(f.get("text", ""))},
		"version": {"stringValue": str(f.get("version", ""))},
		"hero": {"integerValue": str(int(f.get("hero", 0)))},
		"wave": {"integerValue": str(int(f.get("wave", 0)))},
		"uid": {"stringValue": _uid},
	}
	# One rating per account, under its own id (firestore.rules feedback).
	_commit("feedback/" + _uid, fields, func(ok: bool) -> void:
		if ok:
			_tell("feedback"), "at")


# Account

## 계정 삭제: the backup, the rating and any board record go, then the anonymous account itself. Backups stay off
## after, until backupOn. The records are gone even when the account itself could not be deleted.
func deleteAccount() -> void:
	if not _uid:
		return
	var writes := []
	for path in ["users/", "feedback/", "scores/"]:
		writes.append({"delete": "projects/%s/databases/(default)/documents/%s%s" % [_project, path, _uid]})
	_authed("POST", DOCS % _project + ":commit", JSON.stringify({"writes": writes}), func(code: int, data: Variant) -> void:
		if code != 200:
			_tell("deleted", {"ok": false, "code": "write %d %s" % [code, _reason(data)]})
			return
		_send("POST", DELETE % _key, ["Content-Type: application/json"], JSON.stringify({"idToken": _token}),
			func(gone: int, _data: Variant) -> void:
				_uid = ""
				_refresh = ""
				_token = ""
				_off = true
				_keep()
				_tell("user")
				_tell("deleted", {"ok": true, "auth": gone == 200})))


## Backups on again after 계정 삭제: a new anonymous account.
func backupOn() -> void:
	if _off and _key:
		_off = false
		_sign_up()


func _sign_up() -> void:
	_send("POST", AUTH % _key, ["Content-Type: application/json"], JSON.stringify({"returnSecureToken": true}),
		func(code: int, data: Variant) -> void:
			if code != 200 or not data is Dictionary:
				_tell("error", {"code": "signup %d %s" % [code, _reason(data)]})
				return
			_uid = str(data.get("localId", ""))
			_refresh = str(data.get("refreshToken", ""))
			_set_token(str(data.get("idToken", "")), float(data.get("expiresIn", "3600")))
			_keep()
			_ready_now())


## A fresh token from the kept refresh token, then then_do. A lost account (deleted in the console) starts over.
func _renew(then_do: Callable) -> void:
	_send("POST", TOKEN % _key, ["Content-Type: application/x-www-form-urlencoded"],
		"grant_type=refresh_token&refresh_token=" + _refresh.uri_encode(),
		func(code: int, data: Variant) -> void:
			if code == 200 and data is Dictionary:
				_refresh = str(data.get("refresh_token", _refresh))
				_set_token(str(data.get("id_token", "")), float(data.get("expires_in", "3600")))
				_keep()
				then_do.call()
			elif code == 400:
				_uid = ""
				_refresh = ""
				_sign_up()
			else:
				_tell("error", {"code": "token %d" % code}))


func _ready_now() -> void:
	if not _ready:
		_ready = true
		_tell("ready")
	_tell("user")


func _set_token(token: String, seconds: float) -> void:
	_token = token
	_until = Time.get_ticks_msec() / 1000.0 + seconds


func _keep() -> void:
	var file := FileAccess.open(KEEP, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"off": true} if _off else {"uid": _uid, "refresh": _refresh}))


# Firestore

## One document written whole, with "by" (and stamp_field when given) set to the server's time.
## The rules check that "by" equals the request time, so a plain PATCH would be refused.
func _commit(path: String, fields: Dictionary, on_done: Callable, stamp_field := "by") -> void:
	var name := "projects/%s/databases/(default)/documents/%s" % [_project, path]
	var write := {"update": {"name": name, "fields": fields},
		"updateTransforms": [{"fieldPath": stamp_field, "setToServerValue": "REQUEST_TIME"}]}
	_authed("POST", DOCS % _project + ":commit", JSON.stringify({"writes": [write]}), func(code: int, data: Variant) -> void:
		if code != 200:
			_tell("error", {"code": "write %d %s" % [code, _reason(data)]})
		on_done.call(code == 200))


func _authed(method: String, url: String, body: String, on_done: Callable) -> void:
	var go := func() -> void:
		_send(method, url, ["Content-Type: application/json", "Authorization: Bearer " + _token], body, on_done)
	if Time.get_ticks_msec() / 1000.0 > _until - EARLY:
		_renew(go)
	else:
		go.call()


# Plumbing

func _send(method: String, url: String, headers: Array, body: String, on_done: Callable) -> void:
	_queue.append([method, url, headers, body, on_done])
	_next()


func _next() -> void:
	if _busy or _queue.is_empty() or not is_instance_valid(_http):
		return
	# Made before the game's node joined the tree: try again next frame.
	if not _http.is_inside_tree():
		_next.call_deferred()
		return
	var job: Array = _queue[0]
	var how := HTTPClient.METHOD_POST if job[0] == "POST" else HTTPClient.METHOD_GET
	if _http.request(job[1], PackedStringArray(job[2]), how, job[3]) == OK:
		_busy = true
	else:
		_queue.pop_front()
		job[4].call(0, null)
		_next()


func _done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	var job: Array = _queue.pop_front()
	var data: Variant = JSON.parse_string(body.get_string_from_utf8()) if body.size() else null
	job[4].call(code if result == HTTPRequest.RESULT_SUCCESS else 0, data)
	_next()


func _tell(kind: String, more := {}) -> void:
	var e := {"kind": kind}
	e.merge(more)
	_events.append(e)


static func _reason(data: Variant) -> String:
	if data is Dictionary and data.get("error") is Dictionary:
		return str(data.error.get("message", ""))
	return ""


## A Firestore-style random document id. Uses its own generator, never the fight's.
func _new_id() -> String:
	const ABC := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
	var s := ""
	for i in 20:
		s += ABC[_ids.randi() % ABC.length()]
	return s
