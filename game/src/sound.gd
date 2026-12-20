extends "res://src/core.gd"
## Samples, short synthesized notes and the music mix.
## Notes are rendered once into memory, then played like any other sample.

const Notes := preload("res://src/notes.gd")
const RATE := 32000
const QUIET := ["pause", "lost", "dying", "revive"]
const TUNE_LEVEL := .5
const PANS := 7
const ARRIVALS := [["wood_02", .13, .74], ["metal_01", .105, .85], ["lock_01", .095, 1.22], ["creature_slime_02", .095, 1.36], ["cloth1", .12, 1.72],
	["spell_02", .076, 1.5], ["creature_slime_02", .11, 1.28], ["pluck_001", .105, 1.55], ["wood_02", .118, .86]]


## A volume that moves to its target in a straight line.
class Fade:
	var value := 1.0
	var points: Array = []

	func _init(v := 1.0) -> void:
		value = v

	func to(target: float, duration: float) -> void:
		points = [[target, maxf(.001, duration)]]

	func step(dt: float) -> float:
		while dt > 0 and points.size():
			var next: Array = points[0]
			if next[1] <= dt:
				dt -= next[1]
				value = next[0]
				points.pop_front()
			else:
				value += (next[0] - value) * dt / next[1]
				next[1] -= dt
				dt = 0
		return value


var audible := true
var master := Fade.new(.63)
var score_gate := Fade.new()
var duck_gate := Fade.new()
var lanes := {}
var lane := ""
var last_music := ""
var last_zap := -1.0
var last_tone := -1.0
var last_arrival := -1.0
var pending_tone: Dictionary = {}
var fired := {}
var samples := {}
var notes := {}
var _lock := Mutex.new()
var _warming := -1
var waiting: Array = []
## One set of voices per stereo position. A voice cannot pick its own bus.
var voices: Array[AudioStreamPlaybackPolyphonic] = []
var pan_level := PackedFloat32Array()
var buzz_at := 0
var now := 0.0

## Recorded sounds from the sound brief (release/사운드_작업지시서.md). A name plays its file from SFX_DIR once one is
## there: name.wav, and name_2, name_3 ... as variants (.ogg and .mp3 work too). Until then the caller plays the
## sound it always did, so nothing goes quiet while the files come in one by one.
## [volume, pitch spread either way, most copies sounding at once, least seconds between two]
const SFX_DIR := "res://audio/sfx/"
const SFX := {
	# The hero and its hits
	"hero_dash": [.5, .03, 2, .05], "hero_land": [.22, .08, 1, .14], "hero_hurt": [.55, .03, 1, .1],
	"hero_down": [.6, 0.0, 1, .5], "hero_revive": [.5, 0.0, 1, .5], "hero_level": [.3, 0.0, 1, .2],
	"hit_wall": [.34, .06, 3, .045], "hit_enemy": [.55, .07, 4, .045], "hit_kill": [.6, .06, 4, .045],
	"hit_shield": [.3, .05, 2, .065], "hit_boss": [.45, .05, 2, .06], "hit_shot": [.3, .06, 3, .05],
	"bump_boing": [.26, .05, 3, .04], "ball_clack": [.3, .08, 3, .04], "fence_boing": [.24, .06, 2, .06],
	"boss_down": [.6, 0.0, 1, .3], "pickup_gem": [.12, .02, 3, .035], "pickup_heart": [.3, .03, 1, .2],
	# Skills: the button, the ready gauge, then one or two per hero
	"skill_ready": [.25, 0.0, 1, .3], "skill_button": [.3, .02, 1, .1],
	"skill_duck": [.35, .06, 3, .08], "skill_bear": [.45, .03, 1, .2], "skill_bear_slam": [.5, .03, 1, .2],
	"skill_plane": [.4, .07, 3, .06], "skill_robot": [.45, .03, 1, .2], "skill_dino": [.55, .03, 1, .2],
	"skill_elephant": [.45, .03, 1, .2], "skill_soldier": [.4, .03, 1, .2], "skill_truck": [.4, .03, 1, .2],
	"skill_truck_block": [.3, .08, 3, .05], "skill_penguin": [.45, .03, 1, .2], "skill_bunny": [.4, .03, 1, .2],
	"skill_turtle": [.4, .03, 1, .2], "skill_turtle_burst": [.5, .03, 1, .2], "skill_kangaroo": [.5, .03, 1, .2],
	"skill_kangaroo_wall": [.35, .06, 3, .06], "skill_octopus": [.45, .03, 1, .2], "skill_horse": [.3, .03, 1, .2],
	"skill_horse_hit": [.2, .08, 3, .08], "skill_doll": [.4, .03, 1, .2], "skill_doll_land": [.4, .06, 3, .06],
	"hero_kick": [.3, .06, 2, .1], "hero_ink": [.3, .06, 2, .1],
	# Enemy attacks
	"foe_windup": [.1, .08, 3, .16], "foe_swing": [.1, .08, 3, .06], "foe_claw": [.1, .06, 2, .06],
	"foe_cymbal": [.18, .05, 2, .1], "foe_card": [.1, .08, 3, .07], "foe_shot": [.1, .08, 3, .07],
	"foe_rapid": [.08, .1, 3, .07], "foe_lid": [.12, .06, 2, .1], "foe_charge": [.2, .05, 2, .15],
	"foe_frog": [.3, .05, 2, .15], "foe_water": [.2, .06, 2, .15], "foe_trap": [.18, .06, 2, .1],
	# Bosses
	"boss_intro": [.2, 0.0, 1, .5], "boss_warn": [.35, 0.0, 1, .5], "mini_warn": [.3, 0.0, 1, .5], "boss_tell": [.14, .04, 1, .3], "boss_rage": [.2, .03, 1, .5],
	"boss_volley": [.14, .04, 1, .2], "boss_spread": [.14, .04, 1, .2], "boss_bomb": [.3, .04, 2, .2],
	"boss_charge": [.22, .04, 1, .2], "boss_bonk": [.15, .05, 1, .2], "boss_slam": [.3, .04, 1, .2],
	"boss_warp_out": [.14, .03, 1, .1], "boss_warp_in": [.16, .03, 1, .1], "boss_steam": [.14, .04, 1, .2],
	"boss_ring": [.12, .04, 1, .1], "boss_spiral": [.05, .05, 2, .05], "boss_quake": [.25, .04, 1, .2],
	"boss_pinch": [.14, .05, 1, .15], "boss_lids": [.14, .04, 1, .15], "boss_puff": [.14, .04, 1, .15],
	"boss_run": [.14, .06, 2, .1], "field_barrier": [.2, .04, 1, .2], "field_morph": [.2, 0.0, 1, .5],
	# Screens
	"ui_tap": [.12, .04, 2, .035], "ui_page": [.14, .03, 1, .08], "ui_error": [.1, .04, 1, .1],
	"ui_coin": [.15, .03, 2, .044], "ui_buy": [.3, 0.0, 1, .2], "ui_level": [.3, 0.0, 1, .2],
	"ui_claim": [.3, 0.0, 1, .2], "ui_stamp": [.3, .03, 1, .1], "ui_card": [.15, .03, 1, .1],
	"ui_cards": [.3, 0.0, 1, .2], "ui_chest": [.35, 0.0, 1, .3], "ui_wave": [.3, 0.0, 1, .5],
	"ui_record": [.35, 0.0, 1, .5], "ui_lost": [.35, 0.0, 1, .5], "ui_mission": [.3, 0.0, 1, .3],
	"cap_turn": [.12, .03, 1, .044], "cap_clack": [.1, .03, 1, .044], "cap_shake": [.11, .04, 2, .044],
	"cap_open": [.18, 0.0, 1, .1], "cap_rare": [.35, 0.0, 1, .3], "cap_epic": [.4, 0.0, 1, .3],
	"cap_legend": [.45, 0.0, 1, .3],
	"fever_start": [.5, 0.0, 1, .5], "fever_end": [.35, 0.0, 1, .5], "fever_tick": [.16, .02, 1, .2]}
## Music from the brief in MUSIC_DIR, looped. Each falls back down its list, then to today's three tunes.
const MUSIC_DIR := "res://audio/music/"
## The fever tune plays while fever_tune is on (set by the fever time), over the arena or boss tune.
const TUNES := ["bgm_home", "bgm_shop", "bgm_forest", "bgm_desert", "bgm_sky", "bgm_sea", "bgm_boss", "bgm_result", "bgm_fever"]
## By arena (field.gd FIELDS): 숲, 사막, 하늘, 바다, 가을 숲, 밤하늘.
const FIELD_TUNES := ["bgm_forest", "bgm_desert", "bgm_sky", "bgm_sea", "bgm_forest", "bgm_sky"]
const SHOP_MODES := ["shop", "capsule", "treasure", "workshop"]
const MENU_MODES := ["home", "ready", "board", "title", "daily", "feats", "missions", "profile", "stamps", "intro"]
const SOUND_EXT := ["wav", "ogg", "mp3"]
## Samples that mean one thing wherever they play: their recorded sound takes over inside sample().
const SAMPLE_CUES := {"bookFlip1": "ui_page", "click_001": "ui_tap", "error_001": "ui_error", "handleCoins": "ui_coin"}

## Name > its variants, and what each name has sounding now. Its own random source: the fight's rnd and the
## global one stay untouched, so a replay with sound on and one with sound off take the same rolls.
var cues := {}
var cue_live := {}
var cue_at := {}
var cue_last := {}
var cues_played := 0
var last_cue: Array = []
var sound_rng := RandomNumberGenerator.new()
var tune_wait := {}
var fever_tune := false


func setup_sound() -> void:
	var add := func(title: String, send: String) -> int:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, title)
		AudioServer.set_bus_send(i, send)
		return i
	var mix: int = add.call("Mix", "Master")
	var limiter := AudioEffectCompressor.new()
	limiter.threshold = -8
	limiter.ratio = 10
	limiter.attack_us = 3000
	limiter.release_ms = 120
	limiter.gain = 3.5
	AudioServer.add_bus_effect(mix, limiter)
	for i in PANS:
		# Equal power: both sides drop a little, so a moving sound keeps its loudness.
		var pan := (i - PANS / 2) / float(PANS / 2) * .4
		var near_side := cos((1 - absf(pan)) * PI / 4)
		var panner := AudioEffectPanner.new()
		panner.pan = signf(pan) * (1 - sin((1 - absf(pan)) * PI / 4) / near_side)
		pan_level.append(near_side)
		AudioServer.add_bus_effect(add.call("Pan%d" % i, "Mix"), panner)
		_add_voices("Pan%d" % i, 16)
	add.call("Music", "Mix")
	for file in DirAccess.get_files_at("res://audio"):
		var title := file.trim_suffix(".import").trim_suffix(".remap")
		if title.ends_with(".wav"):
			samples[title.get_basename()] = load("res://audio/" + title)
	for title in ["main", "battle", "boss"]:
		# The web build leaves these three out (tools/publish.cjs): its first download carries the brief's home tune
		# and more.pck the first arena's, so the old ones would only be played until those are read.
		var file := "res://audio/music_%s.ogg" % title
		if not ResourceLoader.exists(file):
			continue
		var player := AudioStreamPlayer.new()
		var tune: AudioStreamOggVorbis = load(file)
		tune.loop = true
		player.stream = tune
		player.bus = "Music"
		add_child(player)
		lanes[title] = {"player": player, "gain": Fade.new(0)}
	_add_voices("Mix", 48)
	sound_rng.randomize()
	load_cues()
	scan_tunes()
	master.value = .63 if sound else 0.0
	score_gate.value = 1.0 if music else 0.0
	_warming = WorkerThreadPool.add_task(_warm_notes)


## The name a file in SFX_DIR plays under: hit_wall.wav and hit_wall_2.wav are both hit_wall. "" if none.
static func cue_name(file: String) -> String:
	var base := file.trim_suffix(".import").trim_suffix(".remap")
	if not base.get_extension().to_lower() in SOUND_EXT:
		return ""
	base = base.get_basename()
	if SFX.has(base):
		return base
	var cut := base.rfind("_")
	if cut > 0 and base.substr(cut + 1).is_valid_int() and SFX.has(base.substr(0, cut)):
		return base.substr(0, cut)
	return ""


## Reads every recorded sound there is, in name order so a variant keeps its number.
func load_cues() -> void:
	cues = {}
	if not DirAccess.dir_exists_absolute(SFX_DIR):
		return
	var files := DirAccess.get_files_at(SFX_DIR)
	files.sort()
	var seen := {}
	for file in files:
		var title := file.trim_suffix(".import").trim_suffix(".remap")
		var name := cue_name(title)
		if name.is_empty() or seen.has(title):
			continue
		seen[title] = true
		var stream := load(SFX_DIR + title) as AudioStream
		if stream:
			add_cue(name, stream)


func add_cue(name: String, stream: AudioStream) -> void:
	if not cues.has(name):
		cues[name] = []
	cues[name].append(stream)


func has_cue(name: String) -> bool:
	return cues.has(name)


## Which variant plays next: any but the one just heard, so a run of hits never repeats the same take.
func cue_pick(name: String) -> int:
	var n: int = cues[name].size()
	if n < 2:
		return 0
	var last: int = cue_last.get(name, -1)
	var i := sound_rng.randi_range(0, n - 2 if last >= 0 else n - 1)
	if last >= 0 and i >= last:
		i += 1
	return i


## Plays the recorded sound for name and says true, or says false when there is no file yet, so the caller plays
## its old sound. pitch and gain scale the table's, which a climbing combo uses. At most SFX[name][2] copies sound
## at once; one more is dropped, not cut, so a crowd of hits never clicks.
func cue(name: String, pan := 0.0, pitch := 1.0, gain := 1.0) -> bool:
	if not cues.has(name):
		return false
	if not sound or not audible:
		return true
	var o: Array = SFX[name]
	if now - cue_at.get(name, -1.0) < o[3]:
		return true
	var live: Array = cue_live.get(name, []).filter(func(v: Array) -> bool: return voices[v[0]].is_stream_playing(v[1]))
	cue_live[name] = live
	if live.size() >= o[2]:
		return true
	var i := cue_pick(name)
	cue_last[name] = i
	cue_at[name] = now
	var bend: float = pitch * (1.0 + sound_rng.randf_range(-o[1], o[1]))
	var volume: float = o[0] * gain
	var slot := PANS
	if pan:
		slot = clampi(roundi(pan / .4 * (PANS / 2)) + PANS / 2, 0, PANS - 1)
		volume *= pan_level[slot]
	var id := voices[slot].play_stream(cues[name][i], 0, linear_to_db(volume), bend)
	if id != AudioStreamPlaybackPolyphonic.INVALID_ID:
		live.append([slot, id])
	cues_played += 1
	last_cue = [name, i, bend]
	return true


## The file of a tune from the brief, or "" while there is none.
func tune_file(name: String) -> String:
	for ext in SOUND_EXT:
		if ResourceLoader.exists(MUSIC_DIR + name + "." + ext):
			return MUSIC_DIR + name + "." + ext
	return ""


## Starts reading the tunes there are in the background. Called again when the web's sound.pck arrives.
func scan_tunes() -> void:
	for name in TUNES:
		if lanes.has(name) or tune_wait.has(name):
			continue
		var path := tune_file(name)
		if path and ResourceLoader.load_threaded_request(path) == OK:
			tune_wait[name] = path


## True once the tune is read and ready to play.
func tune_ready(name: String) -> bool:
	if lanes.has(name):
		return true
	if not tune_wait.has(name):
		return false
	var path: String = tune_wait[name]
	var state := ResourceLoader.load_threaded_get_status(path)
	if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	tune_wait.erase(name)
	if state != ResourceLoader.THREAD_LOAD_LOADED:
		return false
	add_tune(name, ResourceLoader.load_threaded_get(path) as AudioStream)
	return lanes.has(name)


func add_tune(name: String, stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		stream.loop = true
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	else:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = "Music"
	add_child(player)
	lanes[name] = {"player": player, "gain": Fade.new(0)}


## The tune for this moment: the first of its list that is ready, else today's tune.
func tune_for() -> String:
	var want: Array = []
	if mode == "lost":
		want = ["bgm_result"]
	elif mode in SHOP_MODES:
		want = ["bgm_shop", "bgm_home"]
	elif mode in MENU_MODES:
		want = ["bgm_home"]
	elif fever_tune and tune_ready("bgm_fever"):
		want = ["bgm_fever"]
	elif boss:
		want = ["bgm_boss"]
	else:
		want = [FIELD_TUNES[clampi(field, 0, FIELD_TUNES.size() - 1)], "bgm_forest"]
	# In a browser a tune's first start stalls the game about 90 ms. In a fight one that has never played waits for a
	# pick screen (main.gd _warm_tune) and the fight keeps the tune it has: the new tunes come last (sound.pck).
	var held: bool = mode in ["play", "rest", "dying"] and not OS.has_feature("threads")
	for name in want:
		if tune_ready(name) and (not held or name == lane or lanes[name].player.playing):
			return name
	if mode == "lost":
		return ""
	var old := "main" if mode in ["home", "ready", "shop", "board", "intro"] else "boss" if boss else "battle"
	if lanes.has(old):
		return old
	# The web has no old tunes: a fight plays its arena's tune or the first arena's (in more.pck), a menu stays quiet.
	if not mode in MENU_MODES and not mode in SHOP_MODES:
		for name in [FIELD_TUNES[clampi(field, 0, FIELD_TUNES.size() - 1)], "bgm_forest"]:
			if tune_ready(name):
				return name
	return ""


func _add_voices(bus: String, count: int) -> void:
	var pool := AudioStreamPlayer.new()
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = count
	pool.stream = poly
	pool.bus = bus
	add_child(pool)
	pool.play()
	voices.append(pool.get_stream_playback())


## Render the notes that play in the heat of a fight before they are needed.
func _warm_notes() -> void:
	for o in Notes.LIST:
		_note(o[1], o[3], o[0], o[4], o[2], o[5])
	# The rarer ones (a chime climbing with the combo, a flush's run) beside the game too where there are threads.
	# Without them (the web) this ran whole at launch, so those are made a slice a frame (bake_notes).
	if OS.has_feature("threads"):
		for o in Notes.MORE:
			_note(o[1], o[3], o[0], o[4], o[2], o[5])


## Without threads (the web) a note is never made whole in the frame that asks for it: on a slow phone one took up to
## 150 ms, several in the frame a wave was won. Notes.MORE is made a slice at a time, a few ms a frame (bake_notes), and a
## note a frame asks for before it is made goes first: it plays when it is done if that is within LATE_NOTE, else that
## one time it is left out.
const LATE_NOTE := .12
## Of each frame, in microseconds: in a fight, and elsewhere.
const BAKE_FIGHT := 2000
const BAKE_CALM := 6000
## The next row of Notes.MORE to make, the note being made, and the ones asked for: [key, row, asked at (now)].
var more_notes := 0
var _baking := {}
var _asked: Array = []
## Asked-for notes made too late to play (the web test build counts them).
var late_notes := 0


static func _note_key(hz: float, d: float, type: String, delay: float, end: float, g: float) -> String:
	return "%s %.1f %.1f %.3f %.3f %.4f" % [type, hz, end, d, delay, g]


## Every note fades from and to the same near silence, so a louder one rings longer.
func _note(hz: float, d: float, type: String, delay: float, end: float, g: float) -> AudioStreamWAV:
	var key := _note_key(hz, d, type, delay, end, g)
	_lock.lock()
	var ready: AudioStreamWAV = notes.get(key)
	_lock.unlock()
	if ready:
		return ready
	var job := _note_job(key, hz, d, type, delay, end, g)
	_note_run(job, -1)
	return job.wav


func _note_job(key: String, hz: float, d: float, type: String, delay: float, end: float, g: float) -> Dictionary:
	var lead := int(delay * RATE)
	var n := int(d * RATE)
	var bytes := PackedByteArray()
	bytes.resize((lead + n) * 2)
	var rise := int(.008 * RATE)
	var level := .00001 / g
	return {"key": key, "type": type, "g": g, "bytes": bytes, "lead": lead, "n": n, "i": 0, "turn": 0.0, "pitch": hz,
		"bend": pow(end / hz, 1.0 / n), "rise": rise, "level": level, "up": pow(1 / level, 1.0 / rise),
		"down": pow(level, 1.0 / maxi(1, n - rise)), "asked": -1.0, "wav": null}


## Makes job's samples until it is done or the clock passes until (Time.get_ticks_usec; below 0, no limit).
## True once it is done: job.wav holds it and notes has it.
func _note_run(job: Dictionary, until: int) -> bool:
	var bytes: PackedByteArray = job.bytes
	var type: String = job.type
	var lead: int = job.lead
	var n: int = job.n
	var i: int = job.i
	var turn: float = job.turn
	var pitch: float = job.pitch
	var bend: float = job.bend
	var rise: int = job.rise
	var level: float = job.level
	var up: float = job.up
	var down: float = job.down
	while i < n:
		var v := sin(TAU * turn) if type == "sine" else (1.0 - 4.0 * absf(fposmod(turn + .25, 1.0) - .5)) if type == "triangle" else (1.0 if turn < .5 else -1.0)
		bytes.encode_s16((lead + i) * 2, int(clampf(v * level, -1, 1) * 32000))
		turn += pitch / RATE
		turn -= floorf(turn)
		pitch *= bend
		level *= up if i < rise else down
		i += 1
		if until >= 0 and i % 256 == 0 and Time.get_ticks_usec() > until:
			break
	job.bytes = bytes
	job.i = i
	job.turn = turn
	job.pitch = pitch
	job.level = level
	if i < n:
		return false
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	_lock.lock()
	notes[job.key] = wav
	_lock.unlock()
	job.wav = wav
	return true


## Without threads, every frame: goes on making notes for a few ms, first the ones asked for, then Notes.MORE in order.
func bake_notes() -> void:
	if OS.has_feature("threads"):
		return
	var until := Time.get_ticks_usec() + (BAKE_FIGHT if mode in ["play", "rest", "dying", "pick"] else BAKE_CALM)
	while Time.get_ticks_usec() < until:
		if _baking.is_empty():
			if _asked.size():
				var o: Array = _asked.pop_front()
				var r: Array = o[1]
				_baking = _note_job(o[0], r[1], r[3], r[0], r[4], r[2], r[5])
				_baking.asked = o[2]
			elif more_notes < Notes.MORE.size():
				var r: Array = Notes.MORE[more_notes]
				more_notes += 1
				var key := _note_key(r[1], r[3], r[0], r[4], r[2], r[5])
				if notes.has(key):
					continue
				_baking = _note_job(key, r[1], r[3], r[0], r[4], r[2], r[5])
			else:
				return
		if not _note_run(_baking, until):
			return
		if _baking.asked >= 0:
			if now - _baking.asked <= LATE_NOTE and sound and audible:
				voices[-1].play_stream(_baking.wav, 0, linear_to_db(_baking.g))
			else:
				late_notes += 1
		_baking = {}


func _play(title: String, volume: float, pitch: float, pan: float) -> void:
	var i := PANS
	if pan:
		i = clampi(roundi(pan / .4 * (PANS / 2)) + PANS / 2, 0, PANS - 1)
		volume *= pan_level[i]
	voices[i].play_stream(samples[title], 0, linear_to_db(volume), pitch)


func pluck(hz: float, d := .25, g := .05, type := "sine", delay := 0.0, end := -1.0) -> void:
	if not sound or not audible:
		return
	var to := hz if end < 0 else end
	if OS.has_feature("threads"):
		voices[-1].play_stream(_note(hz, d, type, delay, to, g), 0, linear_to_db(g))
		return
	var key := _note_key(hz, d, type, delay, to, g)
	var ready: AudioStreamWAV = notes.get(key)
	if ready:
		voices[-1].play_stream(ready, 0, linear_to_db(g))
		return
	# Not made yet: bake_notes makes it next, from the next frame on.
	if _baking.get("key") == key:
		return
	for o: Array in _asked:
		if o[0] == key:
			return
	_asked.append([key, [type, hz, to, d, delay, g], now])


func sample(title: String, volume := .15, pitch := 1.0, limit := .044, channel := "", pan := 0.0, delay := 0.0) -> void:
	if channel.is_empty() and SAMPLE_CUES.has(title) and cue(SAMPLE_CUES[title], pan, pitch):
		return
	if channel.is_empty():
		channel = title
	if not sound or not audible or now - fired.get(channel, -1.0) < limit:
		return
	fired[channel] = now
	if delay > 0:
		waiting.append([now + delay, title, volume, pitch, pan])
		return
	_play(title, volume, pitch, pan)


## a and b name the moment as well as the pitch, so each gets its own recorded sound.
func beep(a: float, b: float, d := .12, g := .045) -> void:
	if a == 260 or a == 230 or a == 310:
		if ui_time - last_zap < .07:
			return
		last_zap = ui_time
	if a == 760:
		sample("item_gem_01", .10, 1.35, .13)
		return
	if a == 540 and b == 940:
		sample("metal_01", .09, 1.25)
	if a == 840:
		sample("metal_01", .11, 1.5)
	if a == 520:
		sample("cloth1", .11, 1.15)
		pluck(587, .24, .036, "sine", 0, 294)
		return
	if a == 170 and b == 110:
		if not cue("ui_error"):
			sample("error_001", .14)
		return
	if a == 170 and b == 50:
		sample("spell_fire_02", .145, 1.08, .17)
	if a == 610:
		duck()
		if not cue("hero_dash"):
			sample("dash", .55)
		return
	if a == 180:
		duck()
		if not cue("hero_hurt"):
			sample("hurt", .6)
		return
	# The level up in a fight had no sound of its own; it gets one once the file is there.
	if a == 730:
		cue("hero_level")
		return
	pluck(a, d, g, "sine", 0, b)


func chime(tones: Array, step := .068, vol := .055) -> void:
	for j in tones.size():
		pluck(tones[j], .48, vol, "triangle", j * step)
		pluck(tones[j] * 2, .25, vol * .4, "sine", j * step)


## A long buzz on phones that can, at full strength (a hurt, a sweep, a boss down). Like every tap it follows the 진동
## switch only: 효과음 off keeps the phone buzzing.
var buzzes := 0


func buzz(ms: int) -> void:
	if _tap(ms, 1.0):
		buzzes += 1


## On the last heart a low double beat plays about once a second.
var beat_at := 0.0
var beats := 0


func step_sound(dt: float) -> void:
	now += dt
	bake_notes()
	if hp == 1 and mode == "play" and now >= beat_at:
		beat_at = now + .95
		beats += 1
		pluck(110, .14, .08, "sine", 0, 70)
		pluck(98, .12, .06, "sine", .17, 62)
	for o in waiting.duplicate():
		if o[0] <= now:
			waiting.erase(o)
			if sound and audible:
				_play(o[1], o[2], o[3], o[4])
	soundtrack()
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Mix"), linear_to_db(maxf(.00001, master.step(dt))))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(.00001, score_gate.step(dt) * duck_gate.step(dt))))
	for title in lanes:
		var o: Dictionary = lanes[title]
		var level: float = o.gain.step(dt)
		o.player.volume_db = linear_to_db(maxf(.00001, level))
		# A faded tune is paused, not stopped: starting an Ogg tune again sets up its decoder, about 100 ms on the web
		# (one thread), and the tune changes with the arena and the boss at the turn of a wave.
		if o.player.playing and level <= 0 and title != lane and not o.player.stream_paused:
			o.player.stream_paused = true


## Into and out of the fever tune the swap is quicker. Every faded tune is paused (step_sound), so the one it left picks up
## where it was.
const FEVER_FADE := .3


func play_tune(title: String, level: float) -> void:
	var fade := .6
	if lane != title:
		var quick := title == "bgm_fever" or lane == "bgm_fever"
		fade = FEVER_FADE if quick else .6
		if lane:
			lanes[lane].gain.to(0, fade)
		lane = title
		lanes[title].gain.value = 0.0
		lanes[title].level = 0.0
		var player: AudioStreamPlayer = lanes[title].player
		if player.stream_paused and player.playing:
			player.stream_paused = false
		else:
			player.stream_paused = false
			player.play()
	if lanes[title].get("level", 0.0) == level:
		return
	lanes[title].gain.to(level, .12 if lanes[title].level else fade)
	lanes[title].level = level


func soundtrack() -> void:
	if not sound or not audible:
		return
	# The result screen is quiet until its own tune is there.
	var quiet := mode in QUIET and not (mode == "lost" and music and tune_ready("bgm_result"))
	if mode != last_music:
		score_gate.to(1 if music and not quiet else 0, .055 if quiet else .16)
		# The defeat sequence has already played its own cue.
		if mode == "lost" and last_music != "dying" and last_music != "revive" and not cue("ui_lost"):
			chime([659, 523, 440, 330], .14, .042)
		if mode == "pause":
			pluck(440, .24, .032, "sine", 0, 294)
		if mode == "rest":
			var next := (room + 1) % 5
			if next == 0 or daily_rule() == "boss":
				if not cue("boss_warn"):
					chime([294, 294, 147], .16, .088)
			elif next == 3:
				if not cue("mini_warn"):
					chime([392, 262], .14, .072)
			elif not has_cue("ui_wave"):
				chime([523, 659, 784, 1046])
		last_music = mode
	if not music or quiet:
		return
	var title := tune_for()
	if title.is_empty():
		return
	# Aiming freezes the field, so the music steps back with it. A pick screen keeps it going, a little lower.
	play_tune(title, TUNE_LEVEL * (.4 if drag else .7 if mode == "pick" else 1.0))


## The recorded sound of an enemy's attack as it lets go, by kind. "" plays the old zap.
func attack_cue(e: Foe) -> String:
	match e.type:
		4:
			return "boss_bomb" if e.bomb else "" if e.plan == "ring" else "boss_spread"
		5:
			return "foe_charge"
		7:
			return "foe_frog"
		8:
			return "foe_water"
		9:
			return "boss_spread" if e.mini else "foe_rapid"
		10, 11, 12, 13:
			return "foe_shot"
		14:
			return "foe_lid"
	return ""


## One cue per special arrival.
func arrival(k: int) -> void:
	if k < 5 or now - last_arrival < .32:
		return
	last_arrival = now
	var o: Array = ARRIVALS[k - 5]
	sample(o[0], o[1], o[2], .12, "arrival")


func ui_press(kind: String, row: int) -> void:
	if not cue("ui_tap", 0, [1.0, 1.12, 1.26][row] if kind == "card" else .92 + row * .07 if kind == "hero" else 1.0):
		sample("click_001", .125, [1.0, 1.12, 1.26][row] if kind == "card" else .92 + row * .07 if kind == "hero" else 1.0, .035)
	if kind == "card":
		pluck([392, 494, 587][row], .14, .035, "triangle")


func ui_release(kind: String, success: bool) -> void:
	if not success:
		sample("cloth1", .065, 1.6, .08, "cancel")
	elif kind == "normal":
		sample("select_001", .105, 1.15)


## The music dips under a hit.
func duck() -> void:
	duck_gate.points = [[.4, .018], [.4, .054], [1.0, .188]]


## Damage that did not come from the body itself: shots, fire and blasts.
func strike(x: float, count: int, dead := false) -> void:
	if not cue("hit_kill" if dead else "hit_shot", (x - 210) / 540, .9 + mini(count, 5) * .06):
		sample("kill" if dead else "bounce", .5 if dead else .26, .9 + mini(count, 5) * .06, .05, "impact", (x - 210) / 540)
	duck()


## Hits in one dash climb a major pentatonic ladder (semitones) rather than even steps: every step sits in the key of
## the tunes and the combo chime (G major), the key sound of a rhythm game and the rising peg note of Peggle.
## Only recorded cues and samples follow it, whose pitch costs nothing; the made notes keep theirs (notes.gd).
const HIT_LADDER := [0, 2, 4, 7, 9, 12]


## The pitch of hit step (0 for the first) on the ladder, held at rung top.
static func hit_rung(step: int, top: int) -> float:
	return pow(2, HIT_LADDER[clampi(step, 0, mini(top, HIT_LADDER.size() - 1))] / 12.0)


## Each contact in one dash plays a little higher. power is the hit number.
func bump_sound(kind: String, power: int, x: float) -> void:
	var step := mini(power, 8) - 1
	var pan := (x - 210) / 540
	if kind == "shield":
		if not cue("hit_shield", pan):
			sample("thud3", .25, .95, .065, "shield", pan)
			sample("metal_01", .10, 1.12, .065, "clank", pan)
			pluck(330, .12, .05, "triangle", 0, 165)
	elif kind == "kill":
		if cue("hit_kill", pan, hit_rung(step, 3)):
			duck()
			return
		sample("kill", .7, hit_rung(step, 3), .045, "bumpKill", pan)
		# A body thump and a short snap under the sample.
		pluck(168, .13, .13, "sine", 0, 46)
		pluck(1500, .028, .022, "square", 0, 320)
	elif cue("hit_wall" if kind == "wall" else "hit_enemy", pan, hit_rung(step, 4)):
		pass
	else:
		sample("bounce", .36 if kind == "wall" else .5, hit_rung(step, 4), .045, "bump", pan)
		if kind == "enemy":
			pluck(142, .085, .095, "sine", 0, 58)
	if kind != "wall":
		duck()


## The bumper layer over every bounce: a rubber boing that climbs with the dash (power is the hit number) and
## sits a little lower and louder on a harder blow (strength .4 to 1.5), or a fence twang off the rail. Each plays
## its recorded cue once the file is there, else a short rising synth sweep.
func boing_sound(kind: String, power: int, strength: float, x: float) -> void:
	var pan := (x - 210) / 540
	var step := mini(power, 8) - 1
	var pitch := hit_rung(step, 4) * (1.1 - .15 * clampf(strength - .5, 0, 1))
	var gain := clampf(.55 + .35 * strength, .5, 1.1)
	if kind == "wall":
		if not cue("fence_boing", pan, pitch, gain):
			pluck(185 * pitch, .16, .03 * gain, "triangle", 0, 300 * pitch)
	elif kind == "shield":
		if not cue("bump_boing", pan, pitch * .8, gain * .8):
			pluck(250 * pitch, .1, .025 * gain, "sine", 0, 470 * pitch)
	elif not cue("bump_boing", pan, pitch, gain):
		pluck(230 * pitch, .13, .04 * gain, "sine", 0, 600 * pitch)


## A knocked-out toy rolling into another, or into the rail (n 0): a wooden billiard clack that climbs with each
## toy it hits in a row.
func clack_sound(strength: float, x: float, n: int) -> void:
	var pan := (x - 210) / 540
	if not cue("ball_clack", pan, 1 + .08 * n, clampf(.5 + .5 * strength, .4, 1.1)):
		sample("wood_02", .1 + .1 * strength, 1.3 + .08 * n, .035, "clack", pan)
		# Its loudness in steps of a twentieth: each loudness is a note of its own, kept for good (_note), and a
		# loudness that followed the hit exactly made a new one at nearly every clack.
		pluck(1200 + 120 * n, .03, .02 * maxf(.05, snappedf(strength, .05)), "triangle", 0, 850)


## Weight under a body blow: a low thump that deepens down the dash, a crack on a kill that climbs with each one,
## and a heavy boom on a boss.
func blow_sound(n: int, dead: bool, boss: bool, kos: int, x: float) -> void:
	var pan := (x - 210) / 540
	var step := mini(n, 8) - 1
	pluck(110 - step * 4, .15, .055 + .007 * step, "sine", 0, 38)
	if n >= 3:
		sample("impact_4", .1 + .02 * mini(n - 2, 6), .92 + .05 * mini(n, 8), .04, "blow", pan)
	if dead:
		var lift := mini(kos, 8) - 1
		pluck(1900 + 160 * lift, .04, .02, "square", 0, 520)
		pluck(523.25 * pow(2, lift * 2 / 12.0), .09, .022, "triangle", .012, 784 * pow(2, lift * 2 / 12.0))
	if boss and not cue("hit_boss", pan):
		sample("impact_4", .42, .7, .06, "blowBoss", pan)
		sample("thud3", .3, .6, .06, "blowThud", pan)
		pluck(72, .34, .15, "sine", 0, 30)


func finish_sound() -> void:
	if cue("boss_down"):
		return
	pluck(98, .55, .15, "sine", 0, 36)
	pluck(392, .5, .03, "triangle", .05, 784)


func cast_sound(e: Foe) -> void:
	if cue("boss_tell" if leads(e) or e.mini else "foe_windup", (e.x - 210) / 600):
		return
	sample("cloth1", .12 if e.type == 4 else .07, .7 if e.type == 4 else .95, .16, "windup", (e.x - 210) / 600)


func warp_sound(into: bool) -> void:
	if cue("boss_warp_in" if into else "boss_warp_out"):
		return
	sample("spell_02", .16 if into else .12, 1.35 if into else .72, .1, "warp")
	pluck(220 if into else 660, .3 if into else .5, .05, "triangle", 0, 880 if into else 165)


func tone(n: int, x: float) -> void:
	# Several eliminations in one frame resolve to the highest note.
	pending_tone = {"n": n, "x": x}


func flush_tone() -> void:
	if pending_tone.is_empty():
		return
	var n: int = pending_tone.n
	var x: float = pending_tone.x
	pending_tone = {}
	if now - last_tone < .033 and n != 3 and n % 5 != 0:
		return
	last_tone = now
	# Past the eighth note it keeps climbing a half step at a time, up to an octave.
	var hz: float = [392, 494, 587, 784, 988, 1175, 1319, 1568][mini(n - 1, 7)] * pow(2, clampi(n - 8, 0, 12) / 12.0)
	pluck(hz, .26, .063, "sine", .009, hz)
	pluck(hz * 2, .115, .016, "triangle", .012, hz * 2)
	if n == 3 or n % 5 == 0:
		sample("item_gem_01", .10, 1 if n == 3 else 1.28, .105, "milestone", (x - 210) / 600)
		pluck(hz * .5, .34, .051, "triangle", .032)
		if n >= 5:
			pluck(hz * .75, .31, .045, "sine", .079)


func pierce_sound(n: int) -> void:
	# A short low landing accent leaves room for the last note.
	if cue("hero_land"):
		return
	pluck(156, .18, .08, "sine", 0, 68)
	sample("cloth1", .08, 1.55, .14, "landing")
	if n >= 3:
		pluck(294, .21, .033, "triangle", .046, 196)


func toggle_music() -> void:
	music = not music
	save()
	score_gate.to(1 if music and not mode in QUIET else 0, .035)
	if music:
		chime([523, 659], .07, .031)


func toggle_sound() -> void:
	sound = not sound
	save()
	master.to(.63 if sound else 0.0, .022)
	if sound:
		pluck(659, .2, .045)


func resume_sound() -> void:
	if music:
		score_gate.to(1, .15)
	chime([392, 523], .065, .035)


## Phone taps, as [ms, strength 0 to 1]. Many Android phones drop a pulse under about 20 ms, so none is shorter
## (TAP_MIN). The strength needs Android 8 and a motor that can vary it; elsewhere every tap is full strength.
## Every contact of a dash taps; a kill harder with each one in the dash; a bank off the rail is a longer, softer
## knock, so it reads apart from a toy; a boss down or a fever start, long.
const TAP_MIN := 20
const TAP_GAP := 45
const TAPS := {
	"hit": [22, .45], "boss_hit": [30, .8], "wall": [28, .3], "shield": [30, .55],
	"launch": [20, .3], "aim": [20, .35], "skill": [30, .6], "fever": [60, .9],
}


## A kill's tap: kos kills so far in the dash. 28, 32, 36, 40 ms at .65 to .95.
static func kill_tap(kos: int) -> Array:
	var k := clampi(kos, 1, 4)
	return [24 + 4 * k, .55 + .1 * k]


## Taps closer than TAP_GAP merge into the first, but a stronger one (a kill right after a plain hit, a boss down
## under a fever chain) still gets through and takes over, so a fever chain stays rich without buzzing nonstop.
var tap_power := 0.0
var haptics := 0
## What the last tap asked the phone for [ms, strength] (checks read it).
var last_tap: Array = []


func haptic(ms: int, strength := 1.0) -> void:
	if _tap(ms, strength):
		haptics += 1


## One of TAPS by name.
func tap(kind: String) -> void:
	var t: Array = TAPS[kind]
	haptic(t[0], t[1])


## True when the tap went out (the switch is on and it was not merged).
func _tap(ms: int, strength: float) -> bool:
	if not vibe:
		return false
	ms = maxi(ms, TAP_MIN)
	strength = clampf(strength, .05, 1.0)
	var power := ms * strength
	var at := Time.get_ticks_msec()
	if at - buzz_at < TAP_GAP and power <= tap_power:
		return false
	buzz_at = at
	tap_power = power
	last_tap = [ms, strength]
	if audible:
		Input.vibrate_handheld(ms, strength)
	return true
