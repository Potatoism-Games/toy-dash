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
		var player := AudioStreamPlayer.new()
		var tune: AudioStreamOggVorbis = load("res://audio/music_%s.ogg" % title)
		tune.loop = true
		player.stream = tune
		player.bus = "Music"
		add_child(player)
		lanes[title] = {"player": player, "gain": Fade.new(0)}
	_add_voices("Mix", 48)
	master.value = .63 if sound else 0.0
	score_gate.value = 1.0 if music else 0.0
	_warming = WorkerThreadPool.add_task(_warm_notes)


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


## Every note fades from and to the same near silence, so a louder one rings longer.
func _note(hz: float, d: float, type: String, delay: float, end: float, g: float) -> AudioStreamWAV:
	var key := "%s %.1f %.1f %.3f %.3f %.4f" % [type, hz, end, d, delay, g]
	_lock.lock()
	var ready: AudioStreamWAV = notes.get(key)
	_lock.unlock()
	if ready:
		return ready
	var lead := int(delay * RATE)
	var n := int(d * RATE)
	var bytes := PackedByteArray()
	bytes.resize((lead + n) * 2)
	var turn := 0.0
	var pitch := hz
	var bend := pow(end / hz, 1.0 / n)
	var rise := int(.008 * RATE)
	var level := .00001 / g
	var up := pow(1 / level, 1.0 / rise)
	var down := pow(level, 1.0 / maxi(1, n - rise))
	for i in n:
		var v := sin(TAU * turn) if type == "sine" else (1.0 - 4.0 * absf(fposmod(turn + .25, 1.0) - .5)) if type == "triangle" else (1.0 if turn < .5 else -1.0)
		bytes.encode_s16((lead + i) * 2, int(clampf(v * level, -1, 1) * 32000))
		turn += pitch / RATE
		turn -= floorf(turn)
		pitch *= bend
		level *= up if i < rise else down
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	_lock.lock()
	notes[key] = wav
	_lock.unlock()
	return wav


func _play(title: String, volume: float, pitch: float, pan: float) -> void:
	var i := PANS
	if pan:
		i = clampi(roundi(pan / .4 * (PANS / 2)) + PANS / 2, 0, PANS - 1)
		volume *= pan_level[i]
	voices[i].play_stream(samples[title], 0, linear_to_db(volume), pitch)


func pluck(hz: float, d := .25, g := .05, type := "sine", delay := 0.0, end := -1.0) -> void:
	if not sound or not audible:
		return
	voices[-1].play_stream(_note(hz, d, type, delay, hz if end < 0 else end, g), 0, linear_to_db(g))


func sample(title: String, volume := .15, pitch := 1.0, limit := .044, channel := "", pan := 0.0, delay := 0.0) -> void:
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
		sample("error_001", .14)
		return
	if a == 170 and b == 50:
		sample("spell_fire_02", .145, 1.08, .17)
	if a == 610:
		duck()
		sample("dash", .55)
		return
	if a == 180:
		duck()
		sample("hurt", .6)
		return
	if a == 730:
		return
	pluck(a, d, g, "sine", 0, b)


func chime(tones: Array, step := .068, vol := .055) -> void:
	for j in tones.size():
		pluck(tones[j], .48, vol, "triangle", j * step)
		pluck(tones[j] * 2, .25, vol * .4, "sine", j * step)


## A short buzz on phones that can. It follows the sound switch, so turning sound off stops it too.
var buzzes := 0


func buzz(ms: int) -> void:
	if not sound or not vibe:
		return
	buzzes += 1
	if audible:
		Input.vibrate_handheld(ms)


## On the last heart a low double beat plays about once a second.
var beat_at := 0.0
var beats := 0


func step_sound(dt: float) -> void:
	now += dt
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
		if o.player.playing and level <= 0 and title != lane:
			o.player.stop()


func play_tune(title: String, level: float) -> void:
	if lane != title:
		if lane:
			lanes[lane].gain.to(0, .6)
		lane = title
		lanes[title].gain.value = 0.0
		lanes[title].level = 0.0
		lanes[title].player.play()
	if lanes[title].get("level", 0.0) == level:
		return
	lanes[title].gain.to(level, .12 if lanes[title].level else .6)
	lanes[title].level = level


func soundtrack() -> void:
	if not sound or not audible:
		return
	if mode != last_music:
		var quiet := mode in QUIET
		score_gate.to(1 if music and not quiet else 0, .055 if quiet else .16)
		# The defeat sequence has already played its own cue.
		if mode == "lost" and last_music != "dying" and last_music != "revive":
			chime([659, 523, 440, 330], .14, .042)
		if mode == "pause":
			pluck(440, .24, .032, "sine", 0, 294)
		if mode == "rest":
			var next := (room + 1) % 5
			if next == 0 or daily_rule() == "boss":
				chime([294, 294, 147], .16, .088)
			elif next == 3:
				chime([392, 262], .14, .072)
			else:
				chime([523, 659, 784, 1046])
		last_music = mode
	if not music or mode in QUIET:
		return
	# Aiming freezes the field, so the music steps back with it. A pick screen keeps it going, a little lower.
	play_tune("main" if mode in ["home", "ready", "shop", "board"] else "boss" if boss else "battle",
		TUNE_LEVEL * (.4 if drag else .7 if mode == "pick" else 1.0))


## One cue per special arrival.
func arrival(k: int) -> void:
	if k < 5 or now - last_arrival < .32:
		return
	last_arrival = now
	var o: Array = ARRIVALS[k - 5]
	sample(o[0], o[1], o[2], .12, "arrival")


func ui_press(kind: String, row: int) -> void:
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
	sample("kill" if dead else "bounce", .5 if dead else .26, .9 + mini(count, 5) * .06, .05, "impact", (x - 210) / 540)
	duck()


## Each contact in one dash plays a little higher. power is the hit number.
func bump_sound(kind: String, power: int, x: float) -> void:
	var step := mini(power, 8) - 1
	var pan := (x - 210) / 540
	if kind == "shield":
		sample("thud3", .25, .95, .065, "shield", pan)
		sample("metal_01", .10, 1.12, .065, "clank", pan)
		pluck(330, .12, .05, "triangle", 0, 165)
	elif kind == "kill":
		sample("kill", .7, 1 + step * .04, .045, "bumpKill", pan)
		# A body thump and a short snap under the sample.
		pluck(168, .13, .13, "sine", 0, 46)
		pluck(1500, .028, .022, "square", 0, 320)
	else:
		sample("bounce", .36 if kind == "wall" else .5, 1 + step * .07, .045, "bump", pan)
		if kind == "enemy":
			pluck(142, .085, .095, "sine", 0, 58)
	if kind != "wall":
		duck()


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
	if boss:
		sample("impact_4", .42, .7, .06, "blowBoss", pan)
		sample("thud3", .3, .6, .06, "blowThud", pan)
		pluck(72, .34, .15, "sine", 0, 30)


func finish_sound() -> void:
	pluck(98, .55, .15, "sine", 0, 36)
	pluck(392, .5, .03, "triangle", .05, 784)


func cast_sound(e: Foe) -> void:
	sample("cloth1", .12 if e.type == 4 else .07, .7 if e.type == 4 else .95, .16, "windup", (e.x - 210) / 600)


func warp_sound(into: bool) -> void:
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


func haptic(ms: int) -> void:
	var at := Time.get_ticks_msec()
	if at - buzz_at < 45:
		return
	buzz_at = at
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)
