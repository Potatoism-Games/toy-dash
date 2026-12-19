extends "res://tests/replay.gd"
## The replay bot plays waves 1 to 8 with the hero kept alive; every rest frame and every frame over 4 ms of update
## prints its parts. godot --headless --path . res://tests/rest_cost.tscn

var _parts := {}
var _n := 0


func _part(key: String, t: int) -> void:
	_parts[key] = _parts.get(key, 0) + Time.get_ticks_usec() - t


func _process(_delta: float) -> void:
	_n += 1
	if _n == 3:
		hero = 0
		start({})
		more_ready = true
	if _n < 3:
		return
	if hp > 0:
		hp = cap
	_auto(_n)
	_parts = {}
	var t := Time.get_ticks_usec()
	virtual += 16
	frame(.016)
	var all := (Time.get_ticks_usec() - t) / 1000.0
	if _parts.get("update", 0) > 4000:
		var line := "F %d %s wave %d rest %.2f morph %s dash %s gems %d foes %d all %.1f |" % [_n, mode, room, rest, "on" if morph.size() else "-", "on" if dash else "-", gems.size(), foes.size(), all]
		for k: String in _parts:
			if _parts[k] > 300:
				line += " %s %.1f" % [k, _parts[k] / 1000.0]
		print(line, " calls ", _calls)
	_calls = {}
	if room > 3 or _n > 60000:
		get_tree().quit()

func update(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("update", t)

func step_morph(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("step_morph", t)

func _step_dash(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("_step_dash", t)

func _field_step(dt: float, moving: bool) -> void:
	var t := Time.get_ticks_usec()
	super(dt, moving)
	_part("_field_step", t)

func _hero_step(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("_hero_step", t)

func keep_all() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("keep_all", t)

func _step_puzzles(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("_step_puzzles", t)

func step_acts(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("step_acts", t)

func tick_chain(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("tick_chain", t)

func gain(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("gain", t)

func collect(a: Pt = null, d := 0.0) -> void:
	var t := Time.get_ticks_usec()
	super(a, d)
	_part("collect", t)

func _step_shots(dt: float, moving: bool) -> void:
	var t := Time.get_ticks_usec()
	super(dt, moving)
	_part("_step_shots", t)

func tre_step(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("tre_step", t)

func spawns(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("spawns", t)

func rest_now() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("rest_now", t)

func next_wave() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("next_wave", t)

func paint() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("paint", t)

var _calls := {}


func _squeeze_out(o: Pt, pad: float) -> void:
	var t := Time.get_ticks_usec()
	super(o, pad)
	_part("squeeze", t)
	_calls.squeeze = _calls.get("squeeze", 0) + 1


func _fence_in(o: Pt, pad: float) -> bool:
	_calls.fence = _calls.get("fence", 0) + 1
	return super(o, pad)

func warm_field(i: int) -> void:
	var t := Time.get_ticks_usec()
	super(i)
	_part("warm_field", t)

func warm_big(n: int) -> void:
	var t := Time.get_ticks_usec()
	super(n)
	_part("warm_big", t)

func chapter_clear() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("chapter_clear", t)

func begin_morph(to: int) -> void:
	var t := Time.get_ticks_usec()
	super(to)
	_part("begin_morph", t)

func cue(name: String, pan := 0.0, pitch := 1.0, gain := 1.0) -> bool:
	var t := Time.get_ticks_usec()
	var out := super(name, pan, pitch, gain)
	_part("cue", t)
	return out

func pluck(hz: float, d := .25, g := .05, type := "sine", delay := 0.0, end := -1.0) -> void:
	var t := Time.get_ticks_usec()
	super(hz, d, g, type, delay, end)
	_part("pluck", t)

func sample(title: String, volume := .15, pitch := 1.0, limit := .044, channel := "", pan := 0.0, delay := 0.0) -> void:
	var t := Time.get_ticks_usec()
	super(title, volume, pitch, limit, channel, pan, delay)
	_part("sample", t)

func beep(a: float, b: float, d := .12, g := .045) -> void:
	var t := Time.get_ticks_usec()
	super(a, b, d, g)
	_part("beep", t)

func chime(tones: Array, step := .068, vol := .055) -> void:
	var t := Time.get_ticks_usec()
	super(tones, step, vol)
	_part("chime", t)

func flush_tone() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("flush_tone", t)

func note(t: String, col := GOLD, line := "", hold := 1.0) -> void:
	var t := Time.get_ticks_usec()
	super(t, col, line, hold)
	_part("note", t)

func feats_check(quiet := false) -> void:
	var t := Time.get_ticks_usec()
	super(quiet)
	_part("feats_check", t)

func mission(kind: String, n: int, top := false) -> void:
	var t := Time.get_ticks_usec()
	super(kind, n, top)
	_part("mission", t)

func save() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("save", t)
