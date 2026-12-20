extends "res://src/screens.gd"
## Entry point: the frame loop, touch input and the picture of the fight.

## Where the 420 x 820 screen sits in the window.
var origin := Vector2.ZERO
var _backdrop: Texture2D
var toon_panel: Window


func _ready() -> void:
	pen = Pen.new(get_canvas_item())
	# Adding ?ui=toy to the page address tries the rendered toy UI. Nothing is sent anywhere.
	if OS.has_feature("web"):
		var query: Variant = JavaScriptBridge.eval("window.location.search", true)
		if query is String and (query as String).contains("ui=toy"):
			ui_skin = "toy"
	load_art()
	# A Japanese or Chinese face comes in a pack of its own on the web; English shows until it is here.
	if OS.has_feature("web"):
		Words.fetcher = func(pack: String) -> void:
			_fetch_pack(pack, 0, func() -> void: Words.use(Words.wanted), func() -> void: pass)
	load_save()
	board_seed()
	online.setup(self)
	store.setup(self)
	ads.setup(self)
	feats_check(true)
	setup_sound()
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color.html("#30493e"), Color.html("#101c19")])
	var disc := GradientTexture2D.new()
	disc.gradient = ramp
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(.5, .5)
	disc.fill_to = Vector2(1.2, .5)
	_backdrop = disc
	get_viewport().size_changed.connect(_place)
	_place()
	start()
	mode = "title" if show_title else "home"
	if OS.is_debug_build() and OS.has_feature("pc"):
		_debug_panel()
	if OS.has_feature("web"):
		# A 120 Hz phone would otherwise draw every frame twice as often and run hot. 60 is smooth for this game.
		Engine.max_fps = 60
		_fetch_more_art()


## Enemies and effects are most of the game's pictures and none of them is on the title or in the lobby, so on the
## web they are left out of the first download (tools/publish.cjs) and fetched from the same folder while the player
## is still there. A run that is asked for before they arrive waits for them (screens.gd). The capsule show comes
## after them in show.pck; the capsule screen draws plain shapes until it is there. Between the two come the heroes
## other than the duck (heroes.pck); a hero shows its face until then, and a run with it waits.
## All go to the browser's memory, not user:// (that is copied into the browser's storage, slow on a phone).
func _fetch_more_art(tries := 0) -> void:
	more_ready = false
	_fetch_pack("more.pck", tries, func() -> void:
		more_arrived()
		# more.pck carries the first arena's tune.
		scan_tunes()
		_fetch_pack("heroes.pck", 0, func() -> void:
			pack_arrived()
			# Last the new music (sound.gd TUNES). Without sound.pck today's three tunes simply stay.
			_fetch_pack("show.pck", 0, func() -> void: _fetch_sound(), func() -> void: _fetch_sound()),
			func() -> void: more_failed = true),
		func() -> void:
			if tries < 5:
				get_tree().create_timer(2.0 + tries * 2).timeout.connect(_fetch_more_art.bind(tries + 1))
			else:
				more_failed = true)


## Asked once, never again: a build without sound.pck plays the tunes in its first download.
func _fetch_sound() -> void:
	_fetch_pack("sound.pck", 3, scan_tunes, func() -> void: pass)


## Downloads pack name next to the page and mounts it, then calls done, or failed.
func _fetch_pack(name: String, tries: int, done: Callable, failed: Callable) -> void:
	var page: Variant = JavaScriptBridge.eval("location.href.split('?')[0].split('#')[0].replace(/[^/]*$/, '')", true)
	if not page is String:
		more_ready = true
		return
	var file := "/tmp/" + name
	var fetch := HTTPRequest.new()
	fetch.download_file = file
	# It reads one piece a frame, 64 KB unless told otherwise, which made 16 MB take minutes on a slow phone.
	fetch.download_chunk_size = 1 << 22
	# GitHub Pages sends the file gzipped and the browser already unpacks it; unpacking it again failed every time,
	# so the fight never got its pictures on the live site.
	fetch.accept_gzip = false
	add_child(fetch)
	# The progress bar follows the downloads a run can wait for.
	if name == "more.pck" or name == "heroes.pck":
		more_get = fetch
	fetch.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
		if more_get == fetch:
			more_get = null
		fetch.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and code == 200 and ProjectSettings.load_resource_pack(file, false):
			done.call()
		elif name != "more.pck" and tries < 3:
			get_tree().create_timer(3.0).timeout.connect(_fetch_pack.bind(name, tries + 1, done, failed))
		else:
			failed.call())
	if fetch.request((page as String) + name) != OK:
		failed.call()


## The sliders for the cartoon light get a real window next to the game.
func _debug_panel() -> void:
	get_viewport().gui_embed_subwindows = false
	toon_panel = preload("res://src/toon_panel.gd").new(self)
	add_child(toon_panel)
	if OS.get_cmdline_user_args().has("toon"):
		toon_panel.open.call_deferred()


func _unhandled_key_input(event: InputEvent) -> void:
	if toon_panel and event.pressed and not event.is_echo() and event.keycode == KEY_F1:
		toon_panel.open()


func _exit_tree() -> void:
	WorkerThreadPool.wait_for_task_completion(_warming)
	_warm_ready(true)
	pen.free_items()


func _place() -> void:
	var view := get_viewport_rect().size
	var screen := Vector2(DisplayServer.window_get_size())
	pen.sharp = maxf(1, screen.x / view.x)
	origin = ((view - Vector2(W, H)) / 2).round()
	if OS.has_feature("mobile"):
		# Keep the score bar clear of a camera hole.
		origin.y = clampf(DisplayServer.get_display_safe_area().position.y / pen.sharp, origin.y, maxf(origin.y, view.y - H))


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			if pen:
				_leave()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_go_back()


## Another app came to the front.
func _leave() -> void:
	pause()


## The Android back button.
func _go_back() -> void:
	if name_box:
		if online.showing():
			online.back()
		else:
			name_box.queue_free()
			name_box = null
		return
	match mode:
		"play", "rest": pause()
		"pause": _resume()
		"shop": _cancel_buy() if buying >= 0 else close_shop()
		"capsule": capsule_back()
		"treasure": treasure_back()
		"title": title_back()
		"intro": intro_show.finish()
		"profile", "workshop": go_home()
		"board": board_back()
		"feats": feats_back()
		"lost": close_result_more() if result_more else go_home()
		# The popup asks a question; back answers it with 그만하기, as a closed popup would.
		"revive": give_up()
		"ready", "daily", "missions", "stamps", "nudge": go_home()
		"pass": pass_close()
		"home": quit_twice()


func _unhandled_input(event: InputEvent) -> void:
	if name_box:
		if event.is_action_pressed("ui_cancel"):
			_go_back()
		return
	if event is InputEventScreenTouch:
		var at := Pt.new(event.position.x - origin.x, event.position.y - origin.y)
		if event.canceled:
			touch_cancel(event.index)
		elif event.pressed:
			touch_down(event.index, at)
		else:
			touch_up(event.index, at)
	elif event is InputEventScreenDrag:
		touch_move(event.index, Pt.new(event.position.x - origin.x, event.position.y - origin.y))


func _process(delta: float) -> void:
	frame(minf(.06, delta))
	online.tick(delta)
	store.tick(delta)
	ads.tick(delta)
	warm_step()

## Set once the lobby's list of enemies and effects is queued (toys.gd warm_list).
var warm_queued := false


## The mode warm_step last saw. The frame a mode starts in (a wave won, a bend begun) reads nothing more.
var warm_mode := ""
const FIGHT_MODES := ["play", "rest", "pick", "dying", "revive", "pause", "lost"]


## Reads one waiting picture while nothing is fighting. On the web this waits for more.pck.
## In the rest it first lets go of what the fight is done with (art.gd release_for), and back in the lobby of the run's.
## Text the fight and its pick screens draw big. A new distance field glyph takes about 2 ms on a PC.
## On a phone the level up, chest, merchant, revive, boon and pause titles are big too (over 25 px at sharp 2.6).
const BIG_GLYPHS := ["01234", "56789", "콤보", "웨이브", "보스중간", "연타킬", "강화선택", "유물하나", "고르기", "상자열", "떠돌이인",
	"다시일어날까요?", "잠멈춤", "탐험종료", "번판보너스", "점", " ,", "좋아멋져최고싹쓸이!", "원투쿠션"]


## The wave whose pick or pause screen has queued the next wave's pictures.
var warm_ahead := 0


func warm_step() -> void:
	warm_frame = Engine.get_process_frames()
	# With threads a picture is read beside the fight, so a read begun in the rest may finish in the next wave.
	if not more_ready or mode in ["play", "dying"] and not (load_threads and (warm_job or warm_list.size())):
		warm_mode = mode
		return
	if mode != warm_mode:
		warm_mode = mode
		return
	# Once a rest: letting go every frame freed the hero's lobby sheet and read it back each frame if anything drew it.
	# The arena bend (morph) keeps the old backdrop, so the rest tries again once it is over.
	if mode == "rest":
		if released_for != room + 1 and release_for(room + 1) and morph.is_empty():
			released_for = room + 1
	elif fight_sheets and not (mode in FIGHT_MODES):
		release_fight()
		warm_queued = false
		warm_ahead = 0
		warm_list.clear()
		# A read still under way is for the run: it is let go of once it is done.
		if warm_job:
			warm_job = "-"
	if not warm_queued:
		warm_queued = true
		# Only what the first two waves show (the first rest has no pick screen before it to read the second's in).
		# Later enemies come on a pick screen or in the rest before the wave that brings them (warm_big), so a phone
		# never holds every sheet at once.
		for type: int in wave_types(2):
			_warm_mob(type)
		# Hearts and magnets drop in the middle of a fight.
		for id: String in PROPS:
			if not (id in FIELD_PROPS[4] or id in FIELD_PROPS[5]):
				warm_list += ["prop:" + id, "props/" + id]
		for id: String in VFX:
			warm_list.append("vfx:" + id)
		for id: String in EXTRA:
			warm_list.append("extra:" + id)
		for id: String in TG:
			warm_list.append("tg:" + id)
			if TG[id].light:
				warm_list.append("vfx/telegraph/" + id)
		# The hero and the first arena's rail, so the first frame of a run reads nothing.
		var toy_id: String = toy_art(CAST[hero][1])
		if ResourceLoader.exists("res://art/toys/%s.webp" % toy_id):
			warm_list += ["toy:" + toy_id, "toys/" + toy_id]
		# The cards of the first level up.
		warm_list.append("cards:")
		var rail: String = RAIL_SHEETS[index_for(1)]
		warm_list += ["rail:" + rail, "props/rail_%s#ink" % rail, "props/rail_" + rail]
		# What the fight writes big (combo, hit count, wave banner, pick titles) comes from distance fields made here.
		# One glyph a frame: a new one costs about 2 ms on a PC and several times that on a phone.
		for part: String in BIG_GLYPHS + [Words.big_glyphs()]:
			for letter in part:
				if not warm_list.has("glyphs:" + letter):
					warm_list.append("glyphs:" + letter)
	if warm_job:
		if not _warm_ready():
			return
	elif warm_list.is_empty():
		# A pick or pause screen stands still once it is up, so the next wave's new enemies and arena are read there
		# and the rest before that wave has little left to read: in a browser a boss sheet took 70 to 150 ms on a PC.
		if mode in ["pick", "pause"] and warm_ahead != room:
			if not _warm_quiet():
				return
			warm_ahead = room
			# The tune the next wave turns to first, if it has never played (about 90 ms in a browser).
			_warm_tune(true)
			warm_big(room + 1)
			if index_for(room + 1) != field:
				warm_field(index_for(room + 1))
			return
		# Then the tunes not started yet, where nothing moves. The notes not made at launch are made a slice a frame
		# (sound.gd bake_notes).
		if not (mode in ["play", "rest", "dying"]) and _warm_quiet():
			_warm_tune()
		return
	var job: String = warm_job if warm_job else warm_list.pop_front()
	if not warm_job and _warm_wait(job):
		return
	warm_job = ""
	if job == "-":
		_warm_held.clear()
		return
	var id := job.get_slice(":", 1)
	match job.get_slice(":", 0):
		"mob":
			mob_sheet(id)
		"prop":
			prop_sheet(id)
		"vfx":
			var pair := vfx_sheet(id)
			# The line look of an edged effect too, so its first shot in a fight makes nothing.
			if pair.size() and (EDGED.has(id) or DANGER.has(id)):
				_edge_look(id, VFX[id].game, (pair[0] as Texture2D).get_height())
		"extra":
			if extra_sheet(id) and (EXTRA_EDGED.has(id) or DANGER.has("extra_" + id)):
				_edge_look("extra_" + id, EXTRA[id].w / 2, EXTRA[id].w)
		"arena":
			arena_picture(int(id))
		"rail":
			if not rail_sheets.has(id):
				rail_sheets[id] = load("res://art/props/rail_%s.webp" % id)
		"toy":
			toy_sheet(id, false)
		"cards":
			if card_frames == null:
				card_frames = load("res://art/ui/cards/frames.webp")
				card_icons = load("res://art/ui/cards/icons.webp")
		"tg":
			tg_sheet(id)
		"glyphs":
			pen.big.get_string_size(id, HORIZONTAL_ALIGNMENT_LEFT, -1, 48)
		_:
			toon_look(job)
	_warm_held.clear()


## Starts one fight tune that has never played and holds it paused (sound.gd play_tune), on a frame where nothing
## moves: setting up an Ogg decoder took about 100 ms on the web, at every turn of arena and boss. The new tunes come
## last (sound.pck), so the ones that miss the lobby are started on the next pick screen or back in the lobby.
func _warm_tune(next_only := false) -> bool:
	var next: String = "bgm_boss" if boss_wave(room + 1) else FIELD_TUNES[clampi(index_for(room + 1), 0, FIELD_TUNES.size() - 1)]
	# bgm_fever comes with the fever patch; until then it is never ready and is passed over.
	for name: String in [next] if next_only else [next] + FIELD_TUNES + ["bgm_boss", "bgm_fever", "battle", "boss"]:
		if name != lane and tune_ready(name):
			var player: AudioStreamPlayer = lanes[name].player
			if not player.playing:
				player.volume_db = -80
				player.play()
				player.stream_paused = true
				return true
	return false


## Paths being read on another thread for warm_job, and the pictures read, held until the job puts them in place.
var _warm_reading: Array[String] = []
var _warm_held: Array[Resource] = []


## The picture files a warm_list entry reads that are not in memory yet.
func _warm_paths(job: String) -> Array[String]:
	var id := job.get_slice(":", 1)
	var out: Array[String] = []
	match job.get_slice(":", 0):
		"mob":
			if not mob_sheets.has(id):
				out.append("res://art/foes/%s.webp" % id)
		"prop":
			if not prop_sheets.has(id):
				out.append("res://art/props/%s.webp" % id)
		"vfx":
			if not vfx_sheets.has(id):
				out += ["res://art/vfx/toy/%s.webp" % id, "res://art/vfx/toy/%s_light.webp" % id]
		"extra":
			if not extra_sheets.has(id):
				out.append("res://art/vfx/extra/%s.webp" % id)
		"arena":
			if not arenas.has(int(id)):
				for ext in [".webp", ".png"]:
					if ResourceLoader.exists("res://art/arenas/" + MAPS[int(id)] + ext):
						out.append("res://art/arenas/" + MAPS[int(id)] + ext)
						break
		"rail":
			if not rail_sheets.has(id):
				out.append("res://art/props/rail_%s.webp" % id)
		"toy":
			if not toy_sheets.has(id):
				out.append("res://art/toys/%s.webp" % id)
		"cards":
			if card_frames == null:
				out += ["res://art/ui/cards/frames.webp", "res://art/ui/cards/icons.webp"]
		"tg":
			if not tg_sheets.has(id):
				out.append("res://art/vfx/telegraph/%s.webp" % id)
		"glyphs":
			pass
		_:
			if not toons.has(job):
				out.append("res://art/%s_light.webp" % job.get_slice("#", 0))
	return out.filter(func(path: String) -> bool: return ResourceLoader.exists(path) and not ResourceLoader.has_cached(path))


## Holds job back when it would read a picture now: with threads its pictures start reading and it is done once they
## are in (_warm_ready). Without threads it goes back to the front of the list until a quiet frame.
func _warm_wait(job: String) -> bool:
	var paths := _warm_paths(job)
	if paths.is_empty():
		# In a fight only reads go on (with threads). Anything else waits for the rest, as it always did.
		if mode in ["play", "dying"]:
			warm_list.push_front(job)
			return true
		return false
	if not load_threads:
		if _warm_quiet():
			return false
		warm_list.push_front(job)
		return true
	for path in paths:
		ResourceLoader.load_threaded_request(path)
	warm_job = job
	_warm_reading = paths
	return true


## Whether warm_job's pictures are all read. Then they are held for it. all waits for them (leaving the game).
func _warm_ready(all := false) -> bool:
	for path in _warm_reading:
		if not all and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	for path in _warm_reading:
		var got := ResourceLoader.load_threaded_get(path)
		if got:
			_warm_held.append(got)
	_warm_reading = []
	return true


## A frame in which a picture read whole is felt least (no threads): on a pick screen, once its cards are in; in the
## rest, never while the player aims (the rest's clock waits then too), and not while the hero dashes until the rest
## left is about what the list needs, so the wave never reads one itself.
func _warm_quiet() -> bool:
	if mode == "pick":
		return ui_time - reveal > .45
	if mode != "rest":
		return true
	if drag:
		return false
	# The job at hand has left the list already.
	return not dash or rest < .3 + (warm_list.size() + 1) * .03


func frame(dt: float) -> void:
	ui_time += dt
	if drag:
		aim_follow(dt)
	step_sound(dt)
	step_card_out()
	if finale.size() and mode != "pause":
		finale.t += dt
		if finale.t >= FINALE_TIME:
			finale = {}
	if drag or mode == "pick" or mode == "pause":
		dt = 0
	clock += dt
	step_bumps(dt)
	if mode == "dying":
		shake = maxf(0, shake - dt * 12)
		flash = maxf(0, flash - dt)
		if ui_time - demise.t >= DEATH_TIME:
			end_death()
	if not drag and mode == "rest":
		rest = maxf(.01, rest - dt)
		if rest <= .01 and not dash and morph.is_empty():
			rest = 0
			next_wave()
	while dt > 0:
		var q := minf(1 / 120.0, dt)
		update(q)
		dt -= q
	flush_tone()
	paint()


func paint() -> void:
	pen.begin(Vector2.ZERO)
	var view := get_viewport_rect().size
	if view.x > W + 1 or view.y > H + 1:
		pen.picture(_backdrop, 0, 0, view.x, view.y)
	pen.save()
	pen.translate(origin.x, origin.y)
	pen.clip(0, 0, W, H)
	var guide := path(pull(), p, true)
	buttons = []
	match mode:
		"home": home_ui()
		"ready": ready_ui()
		"daily": daily_ui()
		"feats": feats_ui()
		"missions": missions_ui()
		"stamps": stamps_ui()
		"nudge": nudge_ui()
		"pass": pass_ui()
		"shop": shop_ui()
		"capsule": capsule_ui()
		"treasure": treasure_ui()
		"title": title_ui()
		"intro": intro_show.draw()
		"profile": profile_ui()
		"workshop": workshop_ui()
		"board": board_ui()
		"pause":
			# The fight stays in view, still, under the popup; its own buttons do not take taps.
			_fight(guide)
			buttons = []
			camp_menu()
		"lost": camp_menu()
		_: _fight(guide)
	tutor_ui()
	touch_art()
	more_card()
	pen.restore()
	pen.finish()


# Aiming

## Show only the start of the dash. The player reads the rest from the angle.
func _glimpse(route: Array[Seg]) -> Array[Seg]:
	if first or route.is_empty():
		return route
	var total := 0.0
	for s in route:
		total += s.d
	# The guide springs out when the pull starts.
	var u := clampf((ui_time - drag.t) / .18, 0, 1) if drag else 1.0
	var left := clampf(total * .9, 160, 340) * (1 + 2.7 * (u - 1) ** 3 + 1.7 * (u - 1) ** 2)
	var out: Array[Seg] = []
	for s in route:
		if s.d <= left:
			out.append(s)
			left -= s.d
			if s.exit or left < 1:
				break
			continue
		var k := left / s.d
		var o := Seg.new()
		o.a = s.a
		o.b = Pt.new(s.a.x + (s.b.x - s.a.x) * k, s.a.y + (s.b.y - s.a.y) * k)
		o.d = left
		o.tail = true
		if left > .01:
			out.append(o)
		break
	return out


## The band a dash sweeps. Where it crosses itself the earlier pass wins, so overlaps never get brighter.
func _ribbon(route: Array[Seg], r: float, color: String) -> void:
	if route.is_empty():
		return
	var tone := Color.html(color)
	var shade := func(n: float) -> float: return maxf(.2, pow(.72, n)) * 72 / 255
	var taken: Array[PackedVector2Array] = []
	var n := 0
	for s in route:
		var a := Vector2(s.a.x, s.a.y)
		var b := Vector2(s.b.x, s.b.y)
		var way := (b - a) / s.d
		var side := way.orthogonal() * r
		var mid := .28 if n else .72
		var from: float = shade.call(maxf(0, n - .5))
		var middle: float = shade.call(n)
		var to: float = 0.0 if s.tail else shade.call(n + .5 if s.bounced else float(n))
		var caps := [PackedVector2Array(), PackedVector2Array()]
		for i in 9:
			caps[0].append(a + way.rotated(PI / 2 + PI * i / 8) * r)
			caps[1].append(b + way.rotated(-PI / 2 + PI * i / 8) * r)
		var m := a.lerp(b, mid)
		for band in [[caps[0], from, from, 0.0, 1.0], [PackedVector2Array([a + side, m + side, m - side, a - side]), from, middle, 0.0, mid],
			[PackedVector2Array([m + side, b + side, b - side, m - side]), middle, to, mid, 1.0], [caps[1], to, to, 0.0, 1.0]]:
			var pieces: Array[PackedVector2Array] = [band[0]]
			for old in taken:
				var rest: Array[PackedVector2Array] = []
				for piece in pieces:
					rest.append_array(Geometry2D.clip_polygons(piece, old))
				pieces = rest
			for piece in pieces:
				var colors := PackedColorArray()
				for q in piece:
					var t := clampf(((q - a).dot(way) / s.d - band[3]) / (band[4] - band[3]), 0, 1)
					colors.append(Color(tone, lerpf(band[1], band[2], t) * pen.alpha))
				pen.shaded(piece, colors)
		taken.append(pen.capsule(a, b, r))
		if s.bounced:
			n += 1
	pen.save()
	n = 0
	for i in route.size():
		var s := route[i]
		pen.alpha = maxf(.52, pow(.72, n * .65))
		_arrow_lane(s.a, s.b, r, color, false, route[i - 1] if i else null, true)
		pen.alpha = 1
		if s.bounced and s.next:
			n += 1
			var nx := (s.b.x - s.a.x) / s.d - s.next.x
			var ny := (s.b.y - s.a.y) / s.d - s.next.y
			var k := hypot(nx, ny)
			k = 12 / k if k else 12.0
			pen.line(s.b.x - nx * k, s.b.y - ny * k, s.b.x + nx * k, s.b.y + ny * k, color, 3)
	pen.restore()


func _arrow_lane(a: Pt, b: Pt, r: float, color: String, stop := false, previous: Seg = null, arrows_only := false) -> void:
	var d := span(a, b)
	if not d:
		return
	pen.save()
	pen.translate(a.x, a.y)
	pen.rotate(atan2(b.y - a.y, b.x - a.x))
	if not arrows_only:
		pen.rect(0, -r, d, 2 * r, color + "40")
	var h := minf(12, r)
	var n := (1 if d < 230 else 2) if arrows_only else maxi(1, roundi(d / 74))
	if d >= 38:
		for j in n:
			var x := (j + .5) * d / n + 4
			# Keep the outgoing arrow readable when a rebound retraces it.
			if previous and previous.b == a and x < previous.d + 10:
				var k := minf(x / previous.d, 1)
				if hypot((b.x - a.x) * x / d + (a.x - previous.a.x) * k, (b.y - a.y) * x / d + (a.y - previous.a.y) * k) < 26:
					continue
			pen.poly([x - 9, -h, x, 0, x - 9, h, x - 5, 0], color)
	if stop:
		pen.line(d, -r, d, r, color, 3)
	pen.restore()


## A shot leaves from the middle of e and hits within TG_SHOT of its path. It flies on to a wall; the lane shows
## the first d of the way.
func _shot_lane(e: Foe, a: float, d: float) -> void:
	tg_lane(Pt.new(e.x - TG_SHOT * cos(a), e.y - TG_SHOT * sin(a)), Pt.new(e.x + d * cos(a), e.y + d * sin(a)), TG_SHOT, tg_clock(e))


func _sling() -> void:
	var dx := drag.b.x - drag.a.x
	var dy := drag.b.y - drag.a.y
	var d := hypot(dx, dy)
	if d < CANCEL_R:
		return
	var r := dash_radius()
	var draw := minf(1, d / full_pull())
	var tail := r + 11 + draw * 45
	var eased := eased_turn()
	pen.save()
	pen.translate(p.x, p.y)
	pen.rotate(atan2(dy, dx) if is_nan(eased) else eased + PI)
	var band := PackedVector2Array([Vector2(r * .52, -r * .85)])
	for i in 9:
		var t := i / 8.0
		var from := Vector2(tail - 6, -8)
		var mid := Vector2(tail + 5, 0)
		var to := Vector2(tail - 6, 8)
		band.append(from.lerp(mid, t).lerp(mid.lerp(to, t), t))
	band.append(Vector2(r * .52, r * .85))
	for layer in [[DARK, 6.0], ["#ffdf96", 3.0]]:
		pen.stroke(band, layer[0], layer[1])
	if draw >= 1:
		pen.glow(tail - 2, 0, 18 + 2 * sin(ui_time * 20), "#ffd35b99")
	pen.ring(tail - 2, 0, 7, DARK)
	pen.ring(tail - 2, 0, 4, GOLD)
	pen.restore()


## The hero stretches toward the pull and trembles at full power.
func _lean() -> Array:
	var dx := drag.b.x - drag.a.x
	var dy := drag.b.y - drag.a.y
	var d := hypot(dx, dy)
	if d < CANCEL_R:
		return squash()
	var draw := minf(1, d / full_pull())
	var k := .018 * sin(ui_time * 55) if draw >= 1 else 0.0
	var eased := eased_turn()
	return [atan2(dy, dx) if is_nan(eased) else eased + PI, 1 + .13 * draw + k, 1 - .09 * draw - k]


## Where the finger came down, once it has pulled away: a soft spot as wide as the cancel reach (CANCEL_R). Back
## inside it, letting go gives the aim up, so the spot brightens and says so above the finger.
func _cancel_mark() -> void:
	if not drag.out:
		return
	var back := span(drag.a, drag.b) < CANCEL_R
	pen.disc(drag.a.x, drag.a.y, CANCEL_R, "#fff4dc59" if back else "#fff4dc24")
	pen.disc(drag.a.x, drag.a.y, 4, CREAM if back else "#fff4dc99")
	if back:
		var y := maxf(118, drag.a.y - CANCEL_R - 34)
		var w := pen.measure("놓으면 취소", 16) + 28
		pen.box(clampf(drag.a.x, w / 2 + 8, W - w / 2 - 8) - w / 2, y - 16, w, 32, 16, "#102620e6")
		pen.text("놓으면 취소", clampf(drag.a.x, w / 2 + 8, W - w / 2 - 8), y, 16, CREAM)


## Easy aim's mark: the reticle closes round the enemy the leaning line hits first, breathing a little.
func _easy_mark(e: Foe) -> void:
	var k := maxf(1, e.r / 19.0) * (1 + .05 * sin(ui_time * 8))
	pen.save()
	pen.translate(e.x, e.y)
	pen.scale(k, k)
	_reticle(0, 0, GOLD)
	pen.restore()


func _reticle(x: float, y: float, color: String) -> void:
	pen.save()
	pen.translate(x, y)
	pen.ring(0, 0, 23, "#071f2b60")
	for i in 4:
		pen.rotate(PI / 2)
		pen.arc(0, 0, 22, .28, PI / 2 - .28, DARK, 7)
		pen.arc(0, 0, 22, .28, PI / 2 - .28, color, 4)
		pen.poly([-7, -21, 0, -33, 7, -21, 0, -16], DARK)
		pen.poly([-5, -22, 0, -30, 5, -22, 0, -18], color)
	pen.restore()


# Around the hero

func _dash_ring() -> void:
	# A segmented ring lying flat on the ground round the feet, one piece per dash, filling clockwise from the front.
	var n := slots()
	var r := dash_radius() + 2
	var gap := 7.0 / r
	var cx := p.x
	var cy := p.y + 14
	for i in n:
		_dash_piece(n, r, gap, i, 1, RING_SHADOW, RING_SHADOW, cx, cy, 1.5)
		_dash_piece(n, r, gap, i, 1, RING_DIM, RING_DIM_IN, cx, cy)
		if i < charges:
			_dash_piece(n, r, gap, i, 1, RING_ON, RING_ON_IN, cx, cy)
			if i == charges - 1 and charge_pulse > 0:
				var w := Color(1, 1, 1, .85 * charge_pulse / .16)
				_dash_piece(n, r, gap, i, 1, w, w, cx, cy)
		elif i == charges and refill > 0:
			_dash_piece(n, r, gap, i, minf(1, refill / delay()), RING_FILL, RING_FILL_IN, cx, cy)
	if relic(RELIC_BEAT):
		_beat_pips(cx, cy + (r + 4) * DEPTH + 9)


## 박자 돌진: one pip per dash of the beat under the ring. The last pip, gold, is the dash that comes back.
func _beat_pips(cx: float, y: float) -> void:
	var done := swipes % RELIC_BEAT_EVERY
	for i in RELIC_BEAT_EVERY:
		var x := cx + (i - (RELIC_BEAT_EVERY - 1) / 2.0) * 10
		var last := i == RELIC_BEAT_EVERY - 1
		if last and done == RELIC_BEAT_EVERY - 1:
			# The next dash is free: the gold pip beats.
			var s := 1 + .25 * absf(sin(ui_time * 6))
			pen.disc(x, y, 4.6 * s, "#4a2418")
			pen.disc(x, y, 3.4 * s, GOLD)
		elif last:
			pen.disc(x, y, 4, "#4a2418")
			pen.ring(x, y, 2.6, GOLD, 1.4)
		else:
			pen.disc(x, y, 4, "#16302a")
			pen.disc(x, y, 2.8, RING_ON_IN if i < done else "#46645a")


const RING_SHADOW := Color(.03, .1, .13, .2)
const RING_DIM := Color(.03, .1, .13, .42)
const RING_DIM_IN := Color(.1, .2, .22, .3)
const RING_ON := Color("#33cfa6")
const RING_ON_IN := Color("#c8fff0")
const RING_FILL := Color(.47, .72, .7, .75)
const RING_FILL_IN := Color(.75, .92, .9, .75)


## One piece of the dash ring, outer colour on its rim and inner on its inside. A whole piece never changes shape, so
## it is kept as a mesh round the middle (one colour: white, tinted when drawn) and only moved with the hero.
func _dash_piece(n: int, r: float, gap: float, i: int, fill: float, outer: Color, inner: Color, cx: float, cy: float, lift := 0.0) -> void:
	var step := TAU / n
	var a0 := PI / 2 + i * step + gap / 2
	var a1 := a0 + (step - gap) * fill
	var k := maxi(3, ceili(24 * (a1 - a0) / step))
	var one := outer == inner
	if fill == 1:
		var key := [n, r, gap, i, lift, Color.WHITE if one else outer, Color.WHITE if one else inner]
		var mesh := pen.kept_mesh(key)
		if not mesh.is_valid():
			var points := PackedVector2Array()
			var colors := PackedColorArray()
			for j in k + 1:
				var a := a0 + (a1 - a0) * j / k
				points.append(Vector2(cos(a) * (r + 4), lift + sin(a) * (r + 4) * DEPTH))
				points.append(Vector2(cos(a) * (r - 4), lift + sin(a) * (r - 4) * DEPTH))
				colors.append(Color.WHITE if one else outer)
				colors.append(Color.WHITE if one else inner)
			var index := PackedInt32Array()
			for j in range(0, points.size() - 2, 2):
				index.append_array([j, j + 1, j + 2, j + 1, j + 3, j + 2])
			mesh = pen.keep_mesh(key, index, points, colors)
		pen.mesh_raw(mesh, Transform2D(0, Vector2(cx, cy)), outer if one else Color.WHITE)
		return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for j in k + 1:
		var a := a0 + (a1 - a0) * j / k
		points.append(Vector2(cx + cos(a) * (r + 4), cy + lift + sin(a) * (r + 4) * DEPTH))
		points.append(Vector2(cx + cos(a) * (r - 4), cy + lift + sin(a) * (r - 4) * DEPTH))
		colors.append(outer)
		colors.append(inner)
	pen.strip(points, colors)


const BLADE := [Vector2(39, 0), Vector2(18, 22), Vector2(-18, 30), Vector2(-48, 21), Vector2(-10, 20), Vector2(11, 15)]
const BLADE_LIT := [Vector2(39, 0), Vector2(16, 18), Vector2(-17, 26), Vector2(-38, 23), Vector2(-10, 22), Vector2(14, 15)]


func _blade_fan(col: String) -> void:
	if not dash and phase <= 0:
		return
	var a := -PI / 2
	if dash and dash.path.size():
		var s := dash.path[0]
		a = atan2(s.b.y - s.a.y, s.b.x - s.a.x)
	pen.save()
	pen.translate(p.x, p.y)
	pen.rotate(a)
	for side in [-1, 1]:
		pen.save()
		pen.scale(1, side)
		if dash:
			pen.kept_shape("blade", BLADE, Transform2D.IDENTITY, col)
			pen.kept_shape("blade_lit", BLADE_LIT, Transform2D.IDENTITY, WHITE)
			pen.poly([0, 17, -41, 14, -59, 8, -26, 10], GOLD)
		else:
			glint(0, 27, 6, CREAM)
		pen.restore()
	pen.restore()


func _hit_bar() -> void:
	if hp <= 0 or hp_time <= 0 and hp > 1:
		return
	# Past 5 hearts (코끼리, workshop, boons, relics, chests) the bar grows to the right, and the cells narrow past 12.
	var step := minf(10.0, 120.0 / maxf(1, cap))
	var extra := maxf(0, cap * step - 50)
	var x := clampf(p.x - extra / 2, 49, 371 - extra)
	var y := p.y + (1 if p.y < 199 else -1) * (dash_radius() + 14)
	pen.save()
	pen.alpha = 1.0 if hp == 1 else minf(1, hp_time * 5)
	pen.box(x - 35, y - 8, 70 + extra, 16, 7, "#07141ef5")
	pen.text("♥", x - 26, y, 11, "#ff6376")
	for i in cap:
		pen.box(x - 17 + i * step, y - 3.5, step - 2, 7, 1.6, "#ff6376" if i < hp else "#483642")
	pen.restore()


func _draw_hero(aim: Pt, col: String) -> void:
	pen.glow(p.x, p.y, 50, "#ffe39460")
	fever_glow()
	footing(p.x, p.y, 22, true)
	_blade_fan(col)
	if locked > 0 and hp_time <= 0:
		pen.text("충전 중", clampf(p.x, 40, 380), p.y + (1 if p.y < 190 else -1) * (dash_radius() + 15), 14, CREAM)
	var press := _lean() if drag else squash()
	pen.save()
	pen.alpha = .55 + .4 * cos(time * 28) if inv > 0 else 1.0
	pen.translate(p.x, p.y - 7)
	pen.rotate(press[0])
	pen.scale(press[1], press[2])
	pen.rotate(-press[0])
	var look := 210.0
	if dash and dash.path.size():
		look = dash.path[0].b.x
	elif aim:
		look = aim.x
	# A cast turns the hero to what its skill hits, and bounces it (drawing only).
	var bob := cast_bob(CAST[hero][1])
	if cast_on() and not is_nan(cast_look):
		look = cast_look
	var feet := hero_size() * FOOT_LINE
	pen.translate((1 if look < p.x else -1) * bob[3], feet - bob[0])
	pen.scale(bob[1], bob[2])
	pen.translate(0, -feet)
	# Thrown back by the hit: tip away from it, then recover.
	if shove.size() and not drag:
		pen.rotate(clampf(shove.x / 520, -1, 1) * .5)
	if look < p.x:
		pen.scale(-1, 1)
	hero_art(0, 0, hero_size())
	fever_sheen()
	if hero_flash > 0:
		pen.alpha = 1
		shade_hero("#fff7e6" if hero_flash > .09 else "#ff3b34", .95 if hero_flash > .09 else .6, hero_size())
	pen.restore()
	hero_cast_art(look < p.x)


# Enemies

func _threat(e: Foe, hit: bool) -> void:
	if hit:
		for d in [-1, 1]:
			var r := e.r
			pen.poly([e.x + d * (r + 10), e.y - 9, e.x + d * (r + 2), e.y, e.x + d * (r + 10), e.y + 9, e.x + d * (r + 7), e.y], GOLD)
	elif (e.t < shot_warn(e) or e.aim or e.rush or e.rounds) and not first:
		var x := e.x + e.r * (1.5 if MOBS.has(foe_sprite(e)) else 1.1)
		var y := e.y - e.r * .83 - 2 * sin(time * 24)
		# The pop-in is held at its fullest frame while the threat lasts.
		vfx("alert", x, y + 10, 2.5 / VFX_FPS, 0, .9)


## Two red pulses at the edge of the screen as a boss flies into a rage. Time runs on as normal.
func rage_glow() -> float:
	var u := (ui_time - rage_at) / RAGE_GLOW
	if u < 0 or u >= 1:
		return 0.0
	return (1 - u) * (.55 + .45 * absf(sin(u * PI * 2)))


## A big crown in the elite's colour pops up over a newly arrived elite, then fades.
func _crown_pop(e: Foe, bar_y: float) -> void:
	var age := clock - e.born
	if age < 0 or age >= CROWN_POP:
		return
	var grow := minf(1, age / .18)
	pen.save()
	pen.alpha = clampf((CROWN_POP - age) / .3, 0, 1)
	pen.translate(e.x, bar_y - 20 - 12 * smooth(age / CROWN_POP))
	var k := 2.4 * (grow + .25 * sin(grow * PI))
	pen.scale(k, k)
	_crown(0, 0, e.rank)
	pen.restore()


## A small crown beside an elite's life bar: gold, blue for fast, purple for tough, green splits, orange burns (CROWN_INK).

func _crown(x: float, y: float, rank := 0) -> void:
	# Green splits, orange leaves embers. Their sheet is shot 28 px wide; shown as wide as the others, foot on theirs.
	if rank >= 3:
		extra(["crown_green", "crown_orange"][rank - 3], 0, x, y - .7, 0, .625)
		return
	vfx(["crown_gold", "crown_blue", "crown_purple"][rank], x, y + 4, 0, 0, .62)


func _life_bar(e: Foe, x: float, y: float, w: float) -> void:
	var hit := float(base_damage())
	var n := ceili(e.full / hit)
	var left := ceili(e.h / hit)
	if n > int(w / 4):
		pen.box(x, y, w, 10, 3, DARK)
		pen.box(x + 2, y + 2, (w - 4) * e.h / e.full, 6, 1, RED)
		return
	var step := (w - 2) / n
	pen.box(x, y, w, 10, 4, "#231c26")
	# A row of segments of one colour is one mesh (pen.box_row). They do not overlap, so the order does not show.
	pen.box_row(x + 2, y + 2, step - 2, 6, 1, left, step, "#ff645e")
	pen.box_row(x + 2 + left * step, y + 2, step - 2, 6, 1, n - left, step, "#503944")
	pen.box_row(x + 2, y + 2, step - 2, 2, 1, left, step, "#ffaaa0")


func _marks(e: Foe) -> void:
	# The music box guards every foe whose middle is nearer than 126 (field.gd ward).
	if e.type == 10:
		tg_ring(e.x, e.y, 126)
		for o in foes:
			if ward(o) == e:
				tg_link(e, o)
	# The yoyo pair is one link, drawn once.
	elif e.type == 12 and e.twin and e.twin.h > 0:
		if foes.find(e) < foes.find(e.twin):
			tg_link(e, e.twin)
	# Popped, the puffer hurts every foe nearer than 98 (combat.gd).
	elif e.type == 11 and drag:
		tg_ring(e.x, e.y, 98)
	elif e.type == 13:
		pen.ring(e.x, e.y, 31, "#cde6a3", 2)


## Attack warnings from art/vfx/telegraph (tools/pack_telegraph.cjs). Circle, fan and lane come coloured and lit, so
## they are drawn as they are; slam, ring and link get the map cartoon light. No outline on any. The edge of the art
## is the edge of the hit.
const TG := preload("res://art/vfx/telegraph/list.gd").LIST
## The last part of a wind-up, when the warning turns red and pops.
const TG_RED := .25
## A shot hits the player within this much of its middle (combat.gd _step_shots).
const TG_SHOT := 18.0
var tg_sheets := {}
var tg_look: ShaderMaterial
## Each warning's whole wind-up, kept from the frame it first shows: foe -> [whole, last t].
var tg_wait := {}


func tg_sheet(id: String) -> Texture2D:
	if not tg_sheets.has(id):
		tg_sheets[id] = load("res://art/vfx/telegraph/%s.webp" % id)
	return tg_sheets[id]


## How far foe e is into its warning: 0 to 1 while it fills, then 1 to 2 through the red part.
## No foe: the attack is already under way, so the warning stays fully red.
## The drawing helpers below take this clock, so a floor trap can pass tg_count instead.
func tg_clock(e: Foe) -> float:
	if not e:
		return 2.0
	var t := maxf(0, e.t)
	var seen: Array = tg_wait.get(e, [])
	# A fresh wind-up starts from whatever time is left, so a short second leg plays the whole fill too.
	if seen.is_empty() or t > seen[1] + .0001:
		for o: Foe in tg_wait.keys():
			if not foes.has(o):
				tg_wait.erase(o)
		seen = [maxf(t, .001), t]
		tg_wait[e] = seen
	seen[1] = t
	return tg_count(t, seen[0])


## The same for anything that counts t down from whole, such as a floor trap.
func tg_count(t: float, whole: float) -> float:
	t = maxf(0, t)
	whole = maxf(whole, .001)
	if whole <= TG_RED:
		return 1 + (whole - t) / whole
	if t > TG_RED:
		return (whole - t) / (whole - TG_RED)
	return 1 + (TG_RED - t) / TG_RED


## Cell of a 12 fill + 6 snap sheet for a clock from tg_clock.
func tg_cell(c: float) -> int:
	return clampi(floori(c * 12), 0, 11) if c < 1 else 12 + mini(5, floori((c - 1) * 6))


func tg_part(id: String, cell: int) -> Rect2:
	var o: Dictionary = TG[id]
	var w: float = o.w
	var h: float = o.h
	var pad: float = o.pad
	var across: int = o.across
	# The sheets were shrunk for phone memory after list.gd was written, so the cell is scaled to the real sheet.
	var k: float = tg_sheet(id).get_width() / (across * (w + 2 * pad))
	@warning_ignore("integer_division")
	return Rect2(Vector2(cell % across * (w + 2 * pad) + pad, cell / across * (h + 2 * pad) + pad) * k, Vector2(w, h) * k)


## A landing, a bomb or a puddle: every spot within r of x, y is hit.
func tg_circle(x: float, y: float, r: float, c: float) -> void:
	pen.part(tg_sheet("circle"), tg_part("circle", tg_cell(c)), x - r, y - r, 2 * r, 2 * r)


## A 120 degree fan of radius r from x, y facing a. It fills from the monster outwards.
func tg_fan(x: float, y: float, r: float, a: float, c: float) -> void:
	var o: Dictionary = TG.fan
	var w: float = r * o.w / o.h
	pen.save()
	pen.translate(x, y)
	pen.rotate(a + PI / 2)
	pen.part(tg_sheet("fan"), tg_part("fan", tg_cell(c)), -w / 2, -r, w, r)
	pen.restore()


## A lane from a to b, half wide on each side: a is the near edge of the hit, under the monster, b the far edge.
## The narrow start grows out of the monster and the arrowhead tip is the farthest point the hit reaches.
## The middle repeats a tile twice as long as the lane is wide; the colour fills in from a to b as the wind-up runs.
func tg_lane(a: Pt, b: Pt, half: float, c: float) -> void:
	var d := span(a, b)
	if d < 1:
		return
	if not tg_look:
		tg_look = ShaderMaterial.new()
		tg_look.shader = load("res://shaders/telegraph.gdshader")
	var red := c >= 1
	var cell := 8 + mini(5, floori((c - 1) * 6)) if red else posmod(floori(time * 24), 8)
	var q := 2.0 if red else c
	var wide := 2 * half
	# A short lane squeezes both ends alike and has no middle.
	var k := minf(1, d / (1.75 * wide))
	var near := wide * k
	var far := .75 * wide * k
	var tile := 2 * wide
	pen.save()
	pen.translate(a.x, a.y)
	pen.rotate(atan2(b.y - a.y, b.x - a.x))
	pen.shader(tg_look.get_rid())
	_tg_strip("lane_start", cell, PackedFloat64Array([0.0, near]), 0, near, d, half, q, false)
	if d - far > near:
		var cuts := PackedFloat64Array([near, d - far])
		for v: float in [near + .25 * wide, d - far - .25 * wide, (near + d - far) / 2]:
			if v >= near and v <= d - far:
				cuts.append(v)
		var x := near + tile
		while x < d - far:
			cuts.append(x)
			x += tile
		cuts.sort()
		_tg_strip("lane", cell, cuts, near, tile, d, half, q, true)
	_tg_strip("lane_end", cell, PackedFloat64Array([d - far, d]), d - far, far, d, half, q, false)
	pen.shader(RID())
	pen.restore()


## One piece of a lane as quads between the cuts. The piece's art starts again every `length` from `from`,
## bottom of the cell at the near end, top at the far end. Arrows on a middle tile fade where the tiles are cut.
func _tg_strip(id: String, cell: int, cuts: PackedFloat64Array, from: float, length: float, d: float, half: float, q: float, cut: bool) -> void:
	var sheet := tg_sheet(id)
	var size := Vector2(sheet.get_width(), sheet.get_height())
	var box := tg_part(id, cell)
	var oh: float = box.size.y
	var left := box.position.x / size.x
	var right := (box.position.x + box.size.x) / size.x
	var fade: float = .25 * 2 * half
	var first := cuts[0]
	var last := cuts[cuts.size() - 1]
	var alpha := pen.alpha
	for i in cuts.size() - 1:
		var x0 := cuts[i]
		var x1 := cuts[i + 1]
		if x1 - x0 < .01:
			continue
		var n := floorf(((x0 + x1) / 2 - from) / length)
		# Four corners: near and far on the left side, then far and near on the right.
		var points := PackedVector2Array([Vector2(x0, -half), Vector2(x1, -half), Vector2(x1, half), Vector2(x0, half)])
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		uvs.resize(4)
		colors.resize(4)
		for j in 4:
			var x := x0 if j == 0 or j == 3 else x1
			var v: float = box.position.y + oh * (1 - (x - from - n * length) / length)
			uvs[j] = Vector2(left if j < 2 else right, v / size.y)
			var show := clampf(minf(x - first, last - x) / fade, 0, 1) if cut else 1.0
			colors[j] = Color(x / d, q, show, alpha)
		pen.quad(points, uvs, colors, sheet)


## The second delivery (slam, ring, link) comes with a light sheet. It gets the map cartoon light, which has no outline.
func _tg_lit(id: String) -> void:
	toon("vfx/telegraph/" + id)


## The slam's snap is 8 cells long; only its last 6 are red, so it turns red for the last 0.25 s like the rest.
const TG_SLAM_SNAP := 8 / 24.0


## The king's slam: hits within r of x, y when t, counting down from whole, runs out. Then it is gone.
func tg_slam(x: float, y: float, r: float, t: float, whole: float) -> void:
	t = maxf(0, t)
	var snap := minf(TG_SLAM_SNAP, whole)
	var cell := clampi(floori((whole - t) / maxf(.001, whole - snap) * 12), 0, 11) if t > snap \
		else 12 + clampi(floori((snap - t) / maxf(.001, snap) * 8), 0, 7)
	_tg_lit("slam")
	pen.part(tg_sheet("slam"), tg_part("slam", cell), x - r, y - r, 2 * r, 2 * r)
	pen.shader(RID())


## How far out the ring art reaches in its widest cell, and where its line runs in its brightest cell (cell 6).
const TG_RING_OUT := 252.0 / 256
const TG_RING_MID := 220.5 / 256


## A range: the ring pulses outwards and its widest cell ends exactly at r.
func tg_ring(x: float, y: float, r: float) -> void:
	_tg_ring_cell(x, y, r / TG_RING_OUT, posmod(floori(time * 24), 12))


## A shock wave at radius r: one bright cell with its line on r, so the moving wave is drawn where it hurts.
func tg_wave(x: float, y: float, r: float) -> void:
	_tg_ring_cell(x, y, r / TG_RING_MID, 6)


func _tg_ring_cell(x: float, y: float, half: float, cell: int) -> void:
	_tg_lit("ring")
	pen.part(tg_sheet("ring"), tg_part("ring", cell), x - half, y - half, 2 * half, 2 * half)
	pen.shader(RID())


## A run of beads from a to b: 32 px a link, flowing towards b, the last link cut to what is left.
func tg_link(a: Pt, b: Pt) -> void:
	var d := span(a, b)
	if d < 1:
		return
	var o: Dictionary = TG.link
	var h: float = o.h
	var box := tg_part("link", posmod(floori(time * 24), 8))
	h = box.size.y
	var sheet := tg_sheet("link")
	_tg_lit("link")
	pen.save()
	pen.translate(a.x, a.y)
	pen.rotate(atan2(b.y - a.y, b.x - a.x) + PI / 2)
	var at := 0.0
	while at < d:
		var k := minf(32, d - at) / 32
		pen.part(sheet, Rect2(box.position.x, box.position.y + h * (1 - k), box.size.x, h * k), -16, -at - 32 * k, 32, 32 * k)
		at += 32
	pen.restore()
	pen.shader(RID())


func _warnings(e: Foe) -> void:
	var k := e.type
	var q := e.aim
	var col: String = KINDS[k][1] if KINDS.has(k) else GOLD
	if shield(e):
		weak_spot(e.x - (e.r + 15) * cos(e.angle), e.y - (e.r + 15) * sin(e.angle))
		# Chevrons run ahead of the shield towards the side it will cover next.
		if e.guard and e.turning:
			var gap := atan2(sin(e.turn - e.angle), cos(e.turn - e.angle))
			for j in 3:
				if absf(gap) < .25 + j * .3:
					break
				pen.save()
				pen.translate(e.x, e.y)
				pen.rotate(e.angle + signf(gap) * (.95 + j * .3))
				pen.translate(62, 0)
				pen.scale(1, signf(gap))
				pen.alpha = .9 - .25 * j
				pen.poly([-6, -5, 0, 4, 6, -5, 0, -1], col)
				pen.restore()
	if _plan_warning(e):
		return
	if MELEE[k]:
		if not e.swing:
			return
		tg_fan(e.x, e.y, MELEE[k], e.angle, tg_clock(e))
		if k == 3:
			tg_ring(e.x, e.y, QUAKE_REACH + QUAKE_BAND)
		return
	if e.guard or not q and not e.rounds and not e.rush:
		return
	if k == 7 or k == 8 or k == 4 and e.bomb:
		if not q:
			return
		var r := 58.0 if k == 8 else 82.0
		for o: Pt in [q, e.echo] if e.echo else [q]:
			tg_circle(o.x, o.y, r, tg_clock(e))
		# The hop itself does no harm: a thin lane only shows where it comes down.
		tg_lane(e, q, 8, tg_clock(e))
	elif k == 5:
		var u: Aim = q if q else e.rush
		var h := e.r + 13
		tg_lane(Pt.new(e.x - u.dx * h, e.y - u.dy * h), Pt.new(e.x + u.dx * (u.left + h), e.y + u.dy * (u.left + h)), h, tg_clock(null if e.rush else e))
	else:
		var n := 2 if k == 4 else 1 if e.mini else 0
		for j in range(-n, n + 1):
			_shot_lane(e, e.angle + j * .27, 210)


## Warnings for the boss moves and the tin can. Every shape is one the warning brief can map to:
## circle, 120 degree fan, lane or ring. Floor traps draw themselves in _draw_hazards.
func _plan_warning(e: Foe) -> bool:
	if e.form:
		_form_warning(e)
		return true
	if e.guard and (e.aim or e.rush):
		var u: Aim = e.rush if e.rush else e.aim
		var h := e.r + 13
		tg_lane(Pt.new(e.x - u.dx * h, e.y - u.dy * h), Pt.new(e.x + u.dx * (u.left + h), e.y + u.dy * (u.left + h)), h, tg_clock(null if e.rush else e))
		return true
	if e.type == 14 and e.aim:
		# The lid flies out its reach and then turns for home.
		var u: Aim = e.aim
		tg_lane(Pt.new(e.x - u.dx * TG_SHOT, e.y - u.dy * TG_SHOT), Pt.new(e.x + u.dx * (u.left + TG_SHOT), e.y + u.dy * (u.left + TG_SHOT)), TG_SHOT, tg_clock(e))
		_arrow_lane(e.aim, e, 6, "#9fc4f0", false, null, true)
		return true
	if e.type == 7 and e.mini:
		return true
	if e.type == 4 and not e.guard and e.aim and (e.plan == "spit" or e.plan == "ring"):
		return true
	if e.type == 9 and e.mini and e.aim:
		if e.plan == "fan":
			tg_fan(e.x, e.y, 230, e.angle, tg_clock(e))
			return true
		if e.plan == "whirl":
			for j in 12:
				_shot_lane(e, e.angle + TAU * j / 12, 148)
			return true
		return e.plan == "row"
	return false


## A new boss kind's warning (combat.gd _form_marks): the lanes of a run, red while it runs; a claw fan; a ground
## ring; a circle it swells to; or the paths of its shots. Its marks on the floor draw themselves in _draw_hazards.
func _form_warning(e: Foe) -> void:
	var h := e.r + 13
	if e.marks.size() and (e.aim or e.rush or e.rounds):
		var c := 2.0 if e.rush else tg_clock(e)
		for i in e.marks.size():
			var a: Pt = e.marks[i][0] if i or not e.rush else Pt.new(e.x, e.y)
			var b: Pt = e.marks[i][1]
			var d := span(a, b)
			if d < 1:
				continue
			var ux := (b.x - a.x) / d
			var uy := (b.y - a.y) / d
			tg_lane(Pt.new(a.x - ux * h, a.y - uy * h), Pt.new(b.x + ux * h, b.y + uy * h), h, c)
		return
	var again := e.rounds > 0 and e.t > 0 and (e.plan == "snap" and e.second or e.plan == "burst")
	if not e.aim and not again:
		return
	match e.plan:
		"spin":
			var n := 10 if e.rage else 8
			for j in n:
				_shot_lane(e, e.angle + TAU * j / n, 130)
		"spiral", "duet":
			for j in 4:
				_shot_lane(e, e.angle + PI / 2 * j, 150)
				if e.plan == "duet":
					_shot_lane(e, e.angle + PI / 4 + PI / 2 * j, 150)
		"quake":
			tg_ring(e.x, e.y, QUAKE_REACH + QUAKE_BAND)
		"pinch", "snap":
			tg_fan(e.x, e.y, PINCH_R, e.angle, tg_clock(e))
		"lids", "lids5":
			var n := 5 if e.plan == "lids5" else 3
			for j in n:
				var a := e.angle + (j - (n - 1) / 2.0) * .38
				tg_lane(Pt.new(e.x - TG_SHOT * cos(a), e.y - TG_SHOT * sin(a)), Pt.new(e.x + (LID_REACH + TG_SHOT) * cos(a), e.y + (LID_REACH + TG_SHOT) * sin(a)), TG_SHOT, tg_clock(e))
		"puff", "burst":
			tg_circle(e.x, e.y, PUFF_R, tg_clock(e))


## Boss marks and laid track on the floor. A mark fills as its time runs out, then goes off.
func _draw_hazards() -> void:
	for o in tracks:
		pen.save()
		# Track and embers shrink away in their own last cells, so they never fade out.
		pen.alpha = .5 if o.arm > 0 and not o.ember else 1.0
		if o.ember:
			# Embers catch half a second after they fall (combat.gd _embers), then burn within w of the spot.
			if o.arm > 0:
				tg_circle(o.x + 1, o.y, o.w, tg_count(o.arm, .5))
			_ember_heap(o)
		else:
			_track(o)
		pen.restore()
	for o in traps:
		if o.kind == "lane":
			_card_row(o)
			continue
		tg_circle(o.x, o.y, o.r, tg_count(o.t, o.span))
		if o.kind == "spit" and o.t < SPIT_FLIGHT:
			_spit_flight(o)


## Where the last cells of a laid hazard start: they play out as its time runs down to nothing.
const HAZARD_END := 6 / 24.0


## The cell a laid track or ember heap shows: burning round and round, then six cells dying down at the end.
func _burn_cell(id: String, o: Track, phase: float) -> int:
	if o.t < HAZARD_END:
		return mini(13, 8 + floori((HAZARD_END - o.t) * 24))
	return extra_cell(id, time + phase, 0, 7, true)


## The orange crown's embers: one heap in the middle and six round it reach w, where they burn. While they catch,
## the dying-down cells play backwards, so the coals light up.
func _ember_heap(o: Track) -> void:
	var heaps := []
	for j in 7:
		var a := TAU * j / 6.0 + .3
		var r := 0.0 if j == 6 else o.w - 17
		heaps.append([o.x + cos(a) * r, o.y + sin(a) * r, j])
	heaps.sort_custom(func(p: Array, q: Array) -> bool: return p[1] < q[1])
	var catching := 13 - mini(5, floori((.5 - o.arm) / .5 * 6))
	# One shadow under the whole heap, as small as the coals are in the dying-down cells.
	var f := catching if o.arm > 0 else _burn_cell("ember", o, 0)
	ground_shadow(o.x, o.y + 4, (o.w - 3) * clampf((13 - f) / 5.0, 0, 1))
	for h in heaps:
		extra("ember", catching if o.arm > 0 else _burn_cell("ember", o, h[2] * .13), h[0], h[1])


## The big train's track, red-hot toy rails 2 w wide that hurt within w of the laid stretch (art.gd track_art).
func _track(o: Track) -> void:
	if hypot(o.bx - o.x, o.by - o.y) < 2:
		return
	track_art(o.x, o.y, o.bx, o.by, _burn_cell("track", o, 0), o.w)


## The card king's row: a lane of cards standing on the floor that fills, then pops. It hurts within r of the
## stretch between its ends, so the lane reaches r past each end. The cards spring up one after another down the
## row, then wobble; effects.gd "cards" bursts them when the row goes off.
func _card_row(o: Trap) -> void:
	var d := maxf(1, hypot(o.bx - o.x, o.by - o.y))
	var ux := (o.bx - o.x) / d
	var uy := (o.by - o.y) / d
	tg_lane(Pt.new(o.x - ux * o.r, o.y - uy * o.r), Pt.new(o.bx + ux * o.r, o.by + uy * o.r), o.r, tg_count(o.t, o.span))
	var n := maxi(2, roundi(d / 46))
	var cards := []
	for j in n + 1:
		cards.append([o.x + (o.bx - o.x) * j / n, o.y + (o.by - o.y) * j / n, j])
	cards.sort_custom(func(p: Array, q: Array) -> bool: return p[1] < q[1])
	for c in cards:
		var age: float = o.span - o.t - c[2] * .04
		var f := extra_cell("card_stand", age, 0, 5, false) if age < 6 / 16.0 else extra_cell("card_stand", age - 6 / 16.0, 6, 13, true)
		ground_shadow(c[0], c[1], 12)
		extra("card_stand", f, c[0], c[1])


## How long a spat teeth is in the air before it lands on its mark.
const SPIT_FLIGHT := .35


## A spat teeth arcs from the toy box onto its mark, a trail of little clouds behind it turned along its flight.
## effects.gd "spit_land" puffs where it lands. With no box left it drops straight in.
func _spit_flight(o: Trap) -> void:
	var from := Pt.new(o.x, o.y - 150)
	var lift := 0.0
	for e in foes:
		if e.type == 4 and not e.guard and e.h > 0:
			from = Pt.new(e.x, e.y - e.r * .5)
			lift = 70.0
			break
	var s := 1 - o.t / SPIT_FLIGHT
	var gx := lerpf(from.x, o.x, s)
	var gy := lerpf(from.y, o.y, s)
	var up := 4 * lift * s * (1 - s)
	var vx := o.x - from.x
	var vy := o.y - from.y - 4 * lift * (1 - 2 * s)
	ground_shadow(gx, gy + 15, 26, up)
	# The trail starts just behind the body, so its biggest cloud shows.
	var a := atan2(vy, vx)
	extra("spit_trail", extra_cell("spit_trail", time, 0, 7, true), gx - cos(a) * 9, gy - up - sin(a) * 9, a)
	mob("teeth", 0, gx, gy - up + 15, 19)


## The tin can's lid spins as it flies.
func _lid(o: Shot) -> void:
	ground_shadow(o.x + 2, o.y + 16, 11, 16)
	extra("tin_lid", extra_cell("tin_lid", time, 0, 7, true), o.x, o.y)


func _draw_enemy(e: Foe, route: Array[Seg]) -> void:
	if e.volley:
		pen.ring(e.volley.x, e.volley.y, 14 + e.volley.t * 90, RED, 3)
	if e.slam:
		_slam_mark(e.slam)
	var hit := false
	var deflect := false
	for s in route:
		if s.foe == e:
			hit = hit or s.kind == "enemy"
			deflect = deflect or s.kind == "shield"
	if hit:
		pen.glow(e.x, e.y, e.r * 2.2, "#ffdc7aaa")
	# Who is an enemy shows on the ground, not on the toy.
	# The toy casts a soft shadow away from the sun, under the red ring.
	# A knocked toy (effects.gd jolt) springs off its spot; its shadow goes with it, the red ring stays put.
	var knock := jolt_of(e)
	var kx0: float = knock[0] if knock.size() else 0.0
	var ky0: float = knock[1] if knock.size() else 0.0
	ground_shadow(e.x + kx0 + e.r * .3, e.y + ky0 + e.r * .95, e.r * 1.75)
	# A card king or big train leading a boss wave stands on a gold rim.
	if e.lord:
		pen.oval(e.x, e.y + e.r * .84, e.r * 1.3 + 9, e.r * .62 + 6, "#7a4c14")
		pen.oval(e.x, e.y + e.r * .84, e.r * 1.3 + 7, e.r * .62 + 4.5, GOLD)
	pen.oval(e.x, e.y + e.r * .84, e.r * 1.3, e.r * .62, "#e8433a")
	pen.oval(e.x, e.y + e.r * .84, e.r * 1.3 - 3, e.r * .62 - 2.4, "#7a2233b0")
	var recoil := maxf(0, e.blink / .13)
	pen.save()
	if knock.size():
		# Off along the blow, flat against it then stretched past round, tipped about its feet.
		var foot0 := e.y + e.r * .8
		var ka: float = knock[3]
		pen.translate(e.x + kx0, foot0 + ky0)
		pen.rotate(knock[4])
		pen.translate(0, -e.r * .8)
		pen.rotate(ka)
		pen.scale(1 - knock[2], 1 + knock[2] * .8)
		pen.rotate(-ka)
		pen.translate(-e.x, -e.y)
	elif recoil:
		# Knocked back along the blow and squashed flat against it, then it springs back.
		var kx: float = e.kick.x if e.kick else 0.0
		var ky: float = e.kick.y if e.kick else -1.0
		var push := 16 * pow(recoil, .6) * (.55 if e.r >= 30 else 1.0)
		var ka := atan2(ky, kx)
		var flat := (.3 if e.r < 30 else .18) * recoil
		pen.translate(e.x + kx * push, e.y + ky * push)
		pen.rotate(ka)
		pen.scale(1 - flat, 1 + flat * .8)
		pen.rotate(-ka)
		pen.translate(-e.x, -e.y)
	if e.stride and e.dazed <= 0 and not e.aim and not e.rush and not e.rounds and e.t > (.9 if e.type >= 5 else .58):
		pen.translate(0, -1.8 * absf(sin(9 * e.stride)))
	cast_art(e)
	var o := pose(e)
	var foot := e.y + e.r * .8
	pen.alpha = o.a
	pen.translate(e.x + o.x, foot + o.y)
	pen.scale(maxf(.02, o.sx), maxf(.02, o.sy))
	pen.translate(-e.x, -foot)
	if e.lord:
		pen.translate(e.x, foot)
		pen.scale(LORD_SIZE, LORD_SIZE)
		pen.translate(-e.x, -foot)
	if shield(e):
		shield_art(e, false)
	elif e.guard and e.dazed > 0:
		_dropped_shield(e)
	draw_foe(e, p.x < e.x)
	if shield(e):
		shield_art(e, true)
	if e.type == 6 and shield(e):
		_crab_guard(e)
	pen.restore()
	if e.guard and e.dazed > 0:
		_dizzy(e)
	cast_glint(e)
	_threat(e, hit)
	if e.lord and e.type != 9:
		_lord_crown(e)
	if e.full > 1 and (not leads(e) or drag):
		var w := 102.0 if leads(e) else 68.0 if e.mini else 44.0
		# A tall boss carries its bar over its crown.
		var top := e.y - e.r * (2.75 if TALL.has(foe_sheet(e)) else 1.6 if MOBS.has(foe_sprite(e)) else 1.0) * (LORD_SIZE if e.lord else 1.0) - (40 if e.lord else 18)
		var bar_x := clampf(e.x - w / 2, 16, W - w - 16)
		var bar_y := e.y + e.r + 9 if top < 96 else top
		_life_bar(e, bar_x, bar_y, w)
		if e.elite:
			_crown(bar_x - 9, bar_y + 4, e.rank)
			_crown_pop(e, bar_y)
	if e.shell:
		# The toy shell is made for a reach of 20.
		vfx("shell", e.x, e.y, time, 0, (e.r + 12) / 20.0)
	if ward(e):
		pen.ring(e.x, e.y, e.r + 4, "#e5baff", 2)
	if e.type == 12 and drag and hit and e.twin and not route.any(func(s: Seg) -> bool: return s.foe == e.twin and s.kind == "enemy"):
		pen.text("함께", e.x, e.y - 45, 13, GOLD)
	if deflect:
		pen.text("반사", e.x, e.y - e.r - ((62 if e.guard else 42) if sin(e.angle) < -.3 else 23), 14, GOLD)
	if hit:
		var h := e.y - e.r - (26 if e.full > 1 else 14)
		pen.poly([e.x - 7, h - 6, e.x + 7, h - 6, e.x, h + 5], "#533329")
		pen.poly([e.x - 5, h - 5, e.x + 5, h - 5, e.x, h + 3], GOLD)


## A card king or big train leading a boss wave is drawn this much bigger than its mini boss self. Only the picture:
## its reach stays e.r.
const LORD_SIZE := 1.25


## The lord's gold crown over its head, the elites' crown art at boss size. The card king wears its own already.
func _lord_crown(e: Foe) -> void:
	var k := 2.75 if TALL.has(foe_sheet(e)) else 1.6 if MOBS.has(foe_sprite(e)) else 1.0
	var y := maxf(112, e.y - e.r * k * LORD_SIZE - 8 + 2 * sin(ui_time * 3))
	pen.save()
	pen.translate(e.x, y)
	pen.scale(2.2, 2.2)
	_crown(0, 0, 0)
	pen.restore()


## The spot the king will slam fills, then turns red and is gone when he lands.
func _slam_mark(q: Timed) -> void:
	tg_slam(q.x, q.y, SLAM_R, q.t, SLAM_TIME)


## The crab robot's guard: a see-through blue bar just past its claws, over exactly the side that bounces a dash
## back (field.gd guard_span), so the claws read as a shield and the bar is the whole of it.
func _crab_guard(e: Foe) -> void:
	var s := guard_span(e)
	var k := e.r / 19.0
	var r := (CRAB_REACH + 24) * k
	var y := e.y - CRAB_LIFT * k
	pen.arc(e.x, y, r, e.angle - s, e.angle + s, "#1d3f6a55", 11)
	pen.arc(e.x, y, r, e.angle - s, e.angle + s, "#bfe8ffaa", 6)
	pen.arc(e.x, y, r + 1.5, e.angle - s * .7, e.angle + s * .7, "#ffffffcc", 1.5)


## While dizzy the king's shield lies on the ground beside him.
func _dropped_shield(e: Foe) -> void:
	var keep_alpha := pen.alpha
	pen.alpha = keep_alpha * .55
	var side := posmod(roundi(e.angle / TAU * SHIELD_TURNS), SHIELD_TURNS)
	mob("king_giant_shield", side, e.x + 52 * cos(e.angle), e.y + 52 * sin(e.angle) * .72 + 22, e.r)
	pen.alpha = keep_alpha


func _dizzy(e: Foe) -> void:
	var top := e.y - e.r * 1.9 - 6
	vfx("dizzy", e.x, top + 8, time, 0, 1.1)
	pen.box(e.x - 28, top - 33, 56, 24, 11, "#0a1828e0")
	pen.text("빈틈!", e.x, top - 21, 15, GOLD)


# Things on the ground and in the air

func _draw_gems() -> void:
	# Every shadow first, in one draw call (art.gd ground_shadows), then the gems in two layers (art.gd shards): one gem
	# after another took three layers and a draw call for its shadow.
	var shadows := []
	var list := []
	for g in gems:
		var t := clampf((time - g.at) / g.span, 0, 1)
		var u := (1 - t) ** 2
		var x := g.x + (g.ox - g.x) * u
		var y := g.y + (g.oy - g.y) * u
		var lift := 4 * t * (1 - t) * g.lift
		shadows.append([x, y + 8, 8 * (1 - .42 * u), lift])
		list.append([g, x, y - lift, 1 - .42 * u])
	for o in pulls:
		var t := clampf((time - o.start) / o.span, 0, 1)
		list.append([o.g, o.g.x + (p.x - o.g.x) * t * t, o.g.y + (p.y - o.g.y) * t * t - 14 * sin(t * PI), 1 - .78 * t * t])
	ground_shadows(shadows)
	shards(list)


func _targeted(o: Item, route: Array[Seg]) -> bool:
	return route.any(func(s: Seg) -> bool: return near(o, s.a, s.b, s.d) <= width() + 16)


func _draw_items(route: Array[Seg]) -> void:
	for o in items:
		var t := clampf((time - o.at) / .3, 0, 1)
		var u := (1 - t) ** 2
		var x := o.x + (o.ox - o.x) * u
		var y := o.y + (o.oy - o.y) * u
		# The hop when it drops; the toy bobs by itself after that.
		var h := 4 * t * (1 - t) * 22
		var cell := (int(time * 8) + int(o.x)) % 8
		pen.glow(x, y, 26, "#ff647e66" if o.value else "#73caff66")
		ground_shadow(x, y + 15, 14, h + 6)
		if usable(o) and _targeted(o, route):
			pen.ring(x, y - 1, 21, WHITE, 2)
		# A boss leaves a pair of hearts, worth two.
		if o.value == 2:
			prop("heart", (cell + 3) % 8, x + 8, y + 6 - h, .8)
			prop("heart", cell, x - 4, y + 13 - h)
		else:
			prop("heart" if o.value else "magnet", cell, x, y + 12 - h)


func _item_preview(route: Array[Seg]) -> void:
	for o in items:
		if _targeted(o, route):
			var t := ("체력 가득" if hp == cap else "체력 +%d" % mini(o.value, cap - hp)) if o.value else "경험치 모두 흡수" if gems.size() else "수집할 경험치 없음"
			pen.text(t, 210, 792 if combo.size() and combo.n >= 2 else 754, 16, "#ff96ab" if o.value else "#73caff")
			return


func _draw_quakes() -> void:
	for q in quakes:
		pen.save()
		pen.alpha = 1 - q.t / QUAKE_REACH * .6
		tg_wave(q.x, q.y, q.t)
		pen.restore()


func _draw_pools() -> void:
	for z in pools:
		pen.save()
		pen.alpha = minf(1, z.t * 3)
		vfx("puddle", z.x, z.y, time)
		if z.tick > 0:
			pen.ring(z.x, z.y, 54, WHITE, 3, z.tick / .6)
		pen.restore()


func _draw_shots() -> void:
	for o in shots:
		if o.ink:
			# The octopus's ink: a dark purple blob with a shine.
			pen.glow(o.x, o.y, 22, "#b88cf0aa")
			pen.oval(o.x, o.y, 9, 8, "#4a2d6e")
			pen.oval(o.x - 3, o.y - 3, 3, 2.4, "#e6d4ff")
			continue
		if o.own:
			pen.glow(o.x, o.y, 26, "#70aeffee" if o.magic else "#ffdb78ee")
			pen.line(o.x, o.y, o.x - o.vx * .04, o.y - o.vy * .04, "#85b7ff" if o.magic else GOLD, 6)
			pen.ring(o.x, o.y, 6, WHITE)
			continue
		if o.owner and o.owner.type == 14:
			_lid(o)
			continue
		# Shots fly a little above the floor, so their shadow lies under and behind them.
		ground_shadow(o.x + 3, o.y + 20, 10, 18)
		vfx(_shot_look(o), o.x, o.y + 6, time, atan2(o.vy, o.vx), 1.15)


## Cards from the card soldiers and the card king, rubber balls from the jack-in-the-box, blocks from the toy box.
func _shot_look(o: Shot) -> String:
	if not o.owner:
		return "shot_ball"
	if o.owner.type == 4:
		return "shot_block"
	if o.owner.type == 2 or o.owner.mini:
		return "shot_card"
	return "shot_ball"


func _draw_fx() -> void:
	pen.save()
	for o in fx:
		pen.alpha = maxf(0, o.t / .4) * (.12 if drag else 1.0)
		match o.kind:
			# 0 a landing, 1 a hit that did not kill, 2 a beaten enemy going up in smoke.
			"sheet":
				pen.alpha = .12 if drag else 1.0
				match o.sheet:
					0: vfx("land", o.x, o.y, .4 - o.t, 0, o.size / 80.0)
					1: vfx("hit_enemy", o.x, o.y, .4 - o.t, -PI / 2, o.size / 90.0)
					_: vfx("poof_boss" if o.size > 120 else "poof", o.x, o.y + o.size * .2, .4 - o.t, 0, o.size / (150.0 if o.size > 120 else 90.0))
			"xp": pen.text("+%s XP" % num(o.amount), clampf(o.x + 42, 44, 376), o.y - 40, 15, "#bcff8d")
			"bolt": bolt_art(o)
			"spark": pen.line(o.x, o.y, o.x - o.vx * .07, o.y - o.vy * .07, o.col, 2.4)
			# The old ring is a burst of chips now.
			"ring": chips(o.x, o.y, o.r, o.col, 1 - o.t / .4, o.x * .37 + o.y * .11)
			_: diamond(o.x, o.y, 3, o.col)
	pen.restore()


## A long combo warms both sides of the field. It fades with the combo timer.
func _combo_glow() -> void:
	# A fever lights the edges in drifting colours instead (effects.gd fever_edge).
	if fever > 0:
		fever_edge()
		return
	if combo.is_empty() or combo.n < BIG_COMBO or drag:
		return
	var a := minf(1, combo.left / WINDOW_TIME * 2) * (.6 + .15 * sin(time * 8))
	var col := Color("#ffc95a")
	pen.side_fade(0, 100, 44, 600, Color(col, a), Color(col, 0))
	pen.side_fade(W - 44, 100, 44, 600, Color(col, 0), Color(col, a))


func _flare() -> void:
	if fever > 0:
		fever_bar()
		return
	if combo.is_empty() or combo.n < 2:
		if combo_sum.size() and not drag:
			var fade := minf(1, combo_sum.t / .4)
			# Left of centre, so the hero skill button keeps the bottom right corner.
			pen.box(-150 + 184, 749 - 22, 300, 44, 13, Color("#102823", .96 * fade))
			pen.text("%d 콤보 끝   +%d" % [combo_sum.n, combo_sum.gain], 184, 749, 19, Color(GOLD, fade) if combo_sum.n >= 5 else Color(1, 1, 1, fade))
			return
		if pierce.size():
			pen.text("%d 연타   +%d" % [pierce.n, pierce.gain], 210, 723, 14, GOLD)
		return
	var t := 1 - stamp_time / .32
	# Its beat swells from the right end, which stays clear of the skill button (x 335), like the fever bar.
	var s := 1.0 if drag else 1 + .1 * sin(t * TAU) * (1 - t)
	pen.save()
	pen.translate(334, 749)
	pen.scale(s, s)
	pen.translate(-150, 0)
	pen.box(-150, -29, 300, 58, 13, "#102823f5")
	pen.text("%d 콤보" % combo.n, -132, -2, 25, GOLD if combo.n >= 5 else WHITE, "left")
	pen.text("한 번에 %d킬" % combo.multi if combo.multi > 1 else "연속 처치", 132, -2, 15, ICE, "right")
	pen.box(-132, 17, 264, 3, 1.5, "#3b5348")
	pen.box(-132, 17, 264 * combo.left / WINDOW_TIME, 3, 1.5, GOLD)
	pen.restore()


# The whole fight, back to front

func _finale_zoom() -> float:
	if finale.is_empty():
		return 0
	var u: float = finale.t / FINALE_TIME
	return finale.n * (smooth(u / .24) - smooth((u - .4) / .6))


func _dim_for_aim() -> void:
	pen.rect(0, 92, W, 728, "#03131c83")


func _fight(guide: Array[Seg]) -> void:
	var aim: Pt = null
	if guide.size():
		aim = guide[-1].exit if guide[-1].exit else guide[-1].b
	var route := _glimpse(guide)
	# The camera moves the whole field. A still copy underneath hides the seam at the edges.
	var cam := not drag and (shake > 0 or zoom > .001 or absf(punch_x) + absf(punch_y) > .05)
	var close := _finale_zoom()
	# The hit feel push has its own switch, so the shared shake keeps drawing its random numbers exactly as before.
	var feel := not drag and (absf(feel_x) + absf(feel_y) > .1 or feel_zoom > .001 or quake > .05)
	if cam or close or feel:
		# The arena it stands on: during a bend the new one is still being read (art.gd board_floor).
		draw_map(field if morph.is_empty() else morph.from)
	pen.save()
	if close:
		pen.translate(finale.x, finale.y)
		pen.scale(1 + close, 1 + close)
		pen.translate(-finale.x, -finale.y)
	if cam:
		pen.translate(p.x, p.y)
		pen.scale(1 + zoom, 1 + zoom)
		pen.translate(-p.x, -p.y)
		# 화면 흔들림 off keeps the two random draws (the fight log depends on them) and drops the motion.
		var still := 0.0 if calm_view else 1.0
		var sx: float = (rnd.call() - .5) * shake
		var sy: float = (rnd.call() - .5) * shake
		pen.translate((sx + punch_x) * still, (sy + punch_y) * still)
	if feel:
		pen.translate(p.x, p.y)
		pen.scale(1 + feel_zoom, 1 + feel_zoom)
		var q := quake_offset()
		var push := Vector2.ZERO if calm_view else Vector2(feel_x, feel_y)
		pen.translate(-p.x + push.x + q.x, -p.y + push.y + q.y)
	board_floor()
	if drag:
		_dim_for_aim()
	board_things()
	draw_fire()
	if barrier:
		draw_barrier()
	if ghost:
		pen.save()
		pen.alpha = .64
		hero_art(ghost.x, ghost.y - 7, hero_size(), ghost.seg.b.x < ghost.x)
		pen.restore()
	for e in foes:
		_marks(e)
	var col := tint()
	if combo.size() and combo.n >= 2:
		col = "#ff91a0" if combo.n >= 5 else "#ffbc50"
	pen.save()
	pen.clip(13, 100, 394, 600)
	rush_art(col)
	_draw_pools()
	_draw_quakes()
	_draw_hazards()
	for e in foes:
		if e.leap:
			warp_mark(e)
		if e.type != 2:
			_warnings(e)
	pen.restore()
	# Where an enemy is about to come out: a toy lid that widens from 40 px, then pops open.
	for o in portals:
		var k := clampf(1 - o.t / .58, 0, 1)
		var size := lerpf(1, 2.25 if o.type == 4 or o.mini else 1.6, k * (2 - k))
		prop("spawn", int(time * 8) % 8 if o.t > .25 else 8 + mini(7, int((.25 - o.t) * 32)), o.x, o.y + 4, size)
	_draw_gems()
	_draw_items(route)
	for i in 26:
		pen.ring(28 + 73 * i % 360, 120 + fmod(i * 177 + time * 9, 564), 1 + i % 2 * .6, "#d4ffad55")
	for e in foes:
		if (e.type == 2 or e.guard and e.plan != "charge" and not e.rush) and e.t < shot_warn(e):
			var fan := (10 if e.h <= e.full / 2.0 else 7) if e.guard else 3
			for i in fan:
				_shot_lane(e, (e.fan if e.fan_set else e.angle) + TAU * i / fan if e.guard else e.angle + (i - (fan - 1) / 2.0) * .29, 148)
	_draw_shots()
	draw_piles()
	draw_skill()
	# The first dash's guide only for a new player's first runs (first_look); the wave itself is the same for all.
	if first_look() and not drag:
		pen.box(14, 101, 392, 598, 20, "#10231827")
		pen.dash = 3
		pen.gap = 10
		pen.line(p.x, p.y, 210, 490, ICE, 2)
		pen.line(210, 490, 137, 496, GOLD, 3)
		pen.dash = 0
		star(210, 490, 8, 0, GOLD)
	_ribbon(_glimpse(clone_path()), 9, "#d9b3ff")
	_ribbon(route, width(), "#aaffec")
	if drag:
		_sling()
	if hp > 0:
		_dash_ring()
	# Toys, the hero and the pillars stand in depth order: whatever is further up the screen is behind.
	var stand: Array = []
	stand.append_array(foes)
	for r in rocks:
		if r.hw and not r.barrier:
			stand.append(r)
	if hp > 0:
		stand.append(p)
	stand.sort_custom(func(a: Pt, b: Pt) -> bool: return a.y < b.y)
	if aim and first_look():
		_reticle(aim.x, aim.y, GOLD)
	for o: Pt in stand:
		rail_upto(o.y)
		if o is Foe:
			_draw_enemy(o, route)
		elif o is Rock:
			pillar_art(o)
		else:
			_draw_hero(aim, col)
	rail_upto(INF)
	draw_treasure()
	if drag and drag.lock:
		_easy_mark(drag.lock)
	for e in foes:
		if e.aim and (e.type == 7 or e.type == 8 or e.type == 4 and e.bomb):
			lob_art(e)
			if e.echo:
				lob_art(e, e.echo)
	corpse_art()
	bump_art()
	act_art()
	_draw_fx()
	fever_art()
	shout_art()
	if dash and dash.contacts >= 2:
		count_seen = {"n": dash.contacts, "x": p.x, "y": p.y}
		count_hold = {}
		_hit_count(dash.contacts)
	else:
		if count_seen.size():
			count_hold = count_seen
			count_hold.t = ui_time
			count_seen = {}
		_held_count()
	pen.restore()
	if feel_edge > 0 and not drag:
		# Five or more knocked out in one dash: a warm light runs down both edges.
		var glow := Color("#ffd166", .62 * feel_edge * feel_edge)
		pen.side_fade(0, 92, 60, 728, glow, Color(glow, 0))
		pen.side_fade(W - 60, 92, 60, 728, Color(glow, 0), glow)
		pen.fade_rect(0, 92, W, 46, glow, Color(glow, 0))
	if hp > 0 or flash > 0:
		var last := .3 + .13 * sin(ui_time * 5) if hp == 1 else 0.0
		vignette(maxf(maxf(last, rage_glow()), pow(clampf(flash / HURT_TIME, 0, 1), .7)) * (.4 if drag else 1.0))
	_hud(route)


## The count of the dash being drawn, {n, x, y}, and the one that lingers after it lands, {n, x, y, t}.
var count_seen := {}
var count_hold := {}
const COUNT_HOLD := .55


## After a dash of two hits or more lands, its count stays where it ended and stamps once more, bigger, then lifts
## away: the judgement of a rhythm game holding after the last note. Not while aiming the next dash.
func _held_count() -> void:
	if count_hold.is_empty():
		return
	var age: float = ui_time - count_hold.t
	if age >= COUNT_HOLD or drag:
		count_hold = {}
		return
	var out := clampf((COUNT_HOLD - age) / .2, 0, 1)
	var stamp := maxf(0, 1 - age / .2)
	_hit_count(count_hold.n, Vector2(count_hold.x, count_hold.y - 16 * (1 - out)), 1 + .5 * stamp * stamp, out, true)


## From the second hit of a dash, a chunky outlined count beside the hero, off the dash line.
## It jumps on every new hit and warms up as the count climbs.
func _hit_count(n: int, spot_at := Vector2.INF, stamp := 1.0, fade := 1.0, held := false) -> void:
	var hx: float = p.x if spot_at == Vector2.INF else spot_at.x
	var hy: float = p.y if spot_at == Vector2.INF else spot_at.y
	var side := 1 if hx < 210 else -1
	var x := clampf(hx + side * 56, 56, 364)
	var y := clampf(hy - 26, 130, 680)
	var beat := 0.0 if held else maxf(0, 1 - (ui_time - hit_beat) / .16)
	var s := (1 + .06 * mini(n - 2, 8)) * (1 + .55 * beat * beat) * stamp
	var col: String = "#ff7f9c" if n >= 5 else "#ffb23d" if n >= 3 else GOLD
	pen.save()
	pen.alpha *= fade
	pen.translate(x, y)
	pen.scale(s, s)
	pen.rotate(-.08 * side + .14 * beat * (1 if n % 2 else -1))
	for part in [[str(n), -1.0, 27.0, "right"], ["연타", 1.0, 15.0, "left"]]:
		var at: float = part[1]
		var big: float = part[2]
		var y0 := 0.0 if big > 20 else 3.0
		# A brown outline and a drop shadow, like a sticker on a toy box.
		pen.text(part[0], at, y0 + 3, big, "#4a2418", part[3])
		for k in 8:
			var u := Vector2.from_angle(k * PI / 4) * 2.4
			pen.text(part[0], at + u.x, y0 + u.y, big, "#4a2418", part[3])
		pen.text(part[0], at, y0, big, col if big > 20 else CREAM, part[3])
	pen.restore()


## Score and gold puff up for a moment when they grow.
var hud_seen := {"score": 0, "bank": 0}
var hud_pop := {"score": -9.0, "bank": -9.0}


func _hud_puff(key: String, value: int) -> float:
	if value > hud_seen[key]:
		hud_pop[key] = ui_time
	hud_seen[key] = value
	return 1 + .24 * maxf(0, 1 - (ui_time - hud_pop[key]) / .28)


func _hud(route: Array[Seg]) -> void:
	if ui_skin == "toy":
		kit_panel("panel", -24, -40, W + 48, 138, 34)
	else:
		pen.rect(0, 0, W, 92, "#102620")
		# A darker step under the bar gives it a little thickness.
		pen.rect(0, 88, W, 4, "#0a1a15")
	var wave := room + 1 if rest > 0 else room
	# Score and coins each sit on a darker pill, so their numbers stand apart from the bar; the wave is in Korean.
	if first_look():
		fit(" ".join(TITLE), 18, 24, 22, 124, WHITE)
	else:
		var puff := _hud_puff("score", score)
		var sw := minf(92.0, pen.measure(commas(score), 21))
		pen.box(8, 8, sw + 46, 30, 15, "#0a1a15")
		pen.save()
		pen.translate(26, 23)
		pen.scale(.46 * puff, .46 * puff)
		icon("score", 0, 0, GOLD)
		pen.restore()
		pen.save()
		pen.translate(42, 23.5)
		pen.scale(puff, puff)
		fit(commas(score), 0, 0, 21, 92, WHITE)
		pen.restore()
	pen.text("웨이브 %d" % wave, 203, 22, 20, RED if boss_wave(wave) else WHITE)
	for i in 5:
		if ui_skin == "toy":
			kit_bar("pip_on" if i <= (wave - 1) % 5 else "pip_off", 161 + i * 16, 42, 15, 9)
		else:
			pen.box(162 + i * 16, 42, 13, 6, 3, GOLD if i <= (wave - 1) % 5 else "#4a6a5f")
	# A small coin after the dashes when this stretch ends with the merchant.
	if merchant_ahead(wave):
		pen.save()
		pen.translate(253, 47.5)
		pen.scale(.32, .32)
		icon("gold", 0, 0, GOLD)
		pen.restore()
	chapter_clock(273 if merchant_ahead(wave) else 256, 47.5)
	var coin := _hud_puff("bank", bank)
	# Five digits and more get a smaller size so the coins never run into the wave title.
	var gold_size := minf(19.0, 19.0 * 52.0 / maxf(1.0, pen.measure(commas(bank), 19)))
	var gold_w := pen.measure(commas(bank), gold_size)
	pen.box(344 - gold_w - 34, 8, gold_w + 46, 30, 15, "#0a1a15")
	pen.save()
	pen.translate(344, 23.5)
	pen.scale(coin, coin)
	pen.text(commas(bank), 0, 0, gold_size, GOLD, "right")
	pen.restore()
	pen.save()
	pen.translate(344 - gold_w * coin - 16, 23)
	pen.scale(.44 * coin, .44 * coin)
	icon("gold", 0, 0, GOLD)
	pen.restore()
	# Taps only count while the fight runs; menus drawn over it keep the button as a picture.
	var before := buttons.size()
	icon_button(364, 9, "pause", pause)
	if mode != "play" and mode != "rest":
		buttons.resize(before)
	elif buttons.size() > before:
		# 52 is 41 CSS px on a 360 x 640 phone (scale .78). The picture stays; the tap area grows to the corner,
		# 64 x 62 (50 x 48 CSS px there), clear of the coin pill to its left.
		var b: Hit = buttons[-1]
		b.x = 356
		b.y = 0
		b.w = 64
		b.h = 62
	var full := pool_now().is_empty()
	var part := 1.0 if full else clampf(xp / need(), 0, 1)
	# The level sits in a round badge at the head of a thicker bar.
	if ui_skin == "toy":
		kit_bar("track", 60, 62, 249, 22)
		if part > 0:
			kit_bar("fill", 60, 62, maxf(22, 249 * part), 22)
		var b := kit_part("badge")
		pen.part(b[0], b[1], 19, 50, 42, 44)
	else:
		pen.box(62, 64, 252, 15, 7.5, "#35544b")
		if part > 0:
			pen.box(62, 64, maxf(15, 252 * part), 15, 7.5, ICE)
			pen.box(68, 66, maxf(0, 252 * part - 14), 3, 1.5, "#d8fff3")
		# The level on a filled mint badge, dark figures on it.
		pen.disc(38, 71.5, 18, ICE)
	var on_badge := WHITE if ui_skin == "toy" else "#10302a"
	pen.text("Lv", 38, 64, 10, ICE if ui_skin == "toy" else on_badge)
	pen.text("%d" % (rank + 1), 38, 76, 16, on_badge if ui_skin != "toy" else WHITE)
	pen.text("최대" if full else "%s / %d" % [num(xp * 4), need() * 4], 402, 72, 16, CREAM, "right")
	var chief: Foe = null
	for e in foes:
		if leads(e):
			chief = e
			break
	if chief and not drag:
		var y := 661 if p.y < 177 else 110
		panel_box(72, y, 276, 27, 10, "#152121ef")
		pen.text("보스", 102, y + 13, 13, RED if chief.rage else GOLD)
		_life_bar(chief, 132, y + 8, 159)
		pen.text("%d/%d" % [chief.h, chief.full], 319, y + 13, 12, WHITE)
		# The next move hangs under the bar, with its wait running down.
		var next := boss_next(chief)
		var ny := y + 31
		panel_box(130, ny, 160, 21, 8, "#152121ef")
		pen.text("다음  " + next[0], 140, ny + 10.5, 12, ICE if next[0] == "빈틈!" else "#ffb277", "left")
		pen.box(236, ny + 8, 44, 5, 2.5, "#3b5348")
		pen.box(236, ny + 8, 44 * next[1], 5, 2.5, ICE if next[0] == "빈틈!" else "#ffb277")
	# The chapter's twist under the bar, or under the boss bar when that sits at the top.
	twist_tag(145.0 if chief and not drag and p.y >= 177 else 97.0)
	# The wave banner: text near the top of the field, nothing darkened.
	if rest > 0 and mode == "rest":
		wave_banner()
	if first_look() and not drag and mode != "pick":
		first_guide()
	# Not under the cards: the clock stands still while picking, so a note waits and shows after.
	if msg.size() and msg.end > clock and not drag and mode != "pick":
		# Notes sit under the twist tag when a chapter has one.
		var top := (167.0 if chief else 109.0) + (24.0 if twist_now() >= 0 else 0.0)
		if msg.get("line", ""):
			panel_box(63, top, 294, 62, 15, "#0a1828f2")
			pen.text(msg.t, 210, top + 20, 16, msg.col)
			pen.text(msg.line, 210, top + 43, 14, CREAM)
		else:
			panel_box(83, top, 254, 39, 15, "#0a1828f2")
			pen.text(msg.t, 210, top + 19, 16, msg.col)
	star_toast()
	for c in crowns:
		pen.save()
		pen.alpha = clampf((.8 - c.t) / .25, 0, 1)
		pen.translate(c.x, c.y)
		pen.rotate(c.t * 9 * signf(c.vx))
		pen.scale(2.0, 2.0)
		_crown(0, 0, c.get("rank", 0))
		pen.restore()
	_combo_glow()
	fever_banner()
	if not first_look() or drag:
		_flare()
	# Not behind the start boon cards: the line is about the fight, and the cards have their own.
	if first_look() and not drag and mode != "pick":
		pen.fade_rect(0, 687, W, 133, "#10262000", "#102620ee")
		# A guided run says one thing at a time, in first_guide.
		if not tut_run:
			pen.text("누르고 있으면 시간이 멈춰요", 210, 748, 16, WHITE)
	elif drag:
		_item_preview(route)
		_cancel_mark()
	if not first and mode != "rest" and prize.size() and prize.until > time and not drag:
		var y := 628 if p.y < 260 else 212
		panel_box(96, y - 17, 228, 34, 10, "#11291ef5")
		pen.text("%s   %s  +%d" % [prize.get("head", "완벽한 돌진"), prize.why, prize.get("n", 150)], 210, y, 15, GOLD if prize.get("head") != "아슬아슬" else ICE)
	_skill_button()
	_hit_bar()
	if mode == "dying" or mode == "revive":
		death_art()
	if mode == "revive":
		revive_ui()
	if mode == "pick":
		pick_ui()


## The hero skill button, bottom right under the field. Its ring fills with dash hits; full, a tap fires the skill.
## An armed skill (duck, plane, bunny: it fires with the next dash) wears a softly pulsing white rim and a soft light,
## and a second tap takes it back (combat.gd cancel_skill).
func _skill_button() -> void:
	if first or hp <= 0 or not mode in ["play", "rest", "pick", "pause"]:
		return
	var x := 368.0
	var y := 754.0
	var ready := skill_ready()
	var k := clampf(gauge / skill_need(), 0, 1)
	var ink: String = SKILL_INK[hero]
	var beat := maxf(0, 1 - (ui_time - skill_lit) / .3)
	pen.save()
	pen.alpha = .45 if drag else 1.0
	var held := down(x - 34, y - 34, 68, 68)
	if ready or armed:
		var s := 1 + .08 * beat + .025 * sin(ui_time * 5)
		pen.translate(x, y)
		pen.scale(s, s)
		pen.translate(-x, -y)
	var lit := .5 + .5 * sin(ui_time * 5)
	if armed:
		pen.glow(x, y, 54, Color(1, 1, 1, .16 + .12 * lit))
	pen.disc(x, y + 3, 33, "#0a1a15")
	pen.disc(x, y, 33, "#41675b" if held else "#294940" if ready or armed else "#102620")
	pen.ring(x, y, 28, "#35544b", 6)
	if armed:
		pen.ring(x, y, 28, ink, 6)
		# A thin dark edge under the white rim keeps it clear on a bright field (the beach).
		pen.ring(x, y, 36, Color("#0a1a15", .5), 6)
		pen.ring(x, y, 35.5, Color(1, 1, 1, .72 + .28 * lit), 3.5)
	elif k > 0:
		pen.arc(x, y, 28, -PI / 2, -PI / 2 + TAU * k, ink if ready else ICE, 6)
	pen.alpha *= 1.0 if ready or armed else .7
	# The fight sheet, not the lobby one: the rest lets the lobby sheet go every frame (release_for), and drawing it
	# here read it back each frame and drew a white square on the web.
	toy(CAST[hero][1], IDLE + int(ui_time * 8) % 12, x, y + 1, 42)
	pen.restore()
	var name: String = "눌러서 취소" if armed and not dash else SKILLS[hero][0]
	var w := pen.measure(name, 13) + 16
	pen.box(minf(x - w / 2, W - 4 - w), y + 33, w, 20, 10, "#102620")
	pen.text(name, minf(x, W - 4 - w / 2), y + 43, 13, WHITE if armed else GOLD if ready else CREAM)
	pen.restore()
	if ready and mode == "play" and not dash and not drag:
		button(x - 34, y - 34, 68, 68, use_skill)
	elif armed and mode == "play" and not dash and not drag:
		button(x - 34, y - 34, 68, 68, cancel_skill)
