extends "res://tests/replay.gd"
## Times the game's own work in the frames of a wave change, part by part (no reading: every picture is read first).
## godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility res://tests/morph_cost.tscn

var _parts := {}
var _n := 0


func _part(key: String, t: int) -> void:
	_parts[key] = _parts.get(key, 0) + Time.get_ticks_usec() - t


func update(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("update", t)


func step_morph(dt: float) -> void:
	var t := Time.get_ticks_usec()
	super(dt)
	_part("step_morph", t)


func paint() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("paint", t)


func board_floor() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("board_floor", t)


func draw_rail() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("draw_rail", t)


func _rail_layout() -> Array:
	var t := Time.get_ticks_usec()
	var out := super()
	_part("rail_layout", t)
	return out


func floor_dress(f: int) -> void:
	var t := Time.get_ticks_usec()
	super(f)
	_part("floor_dress", t)


func draw_map(f: int) -> void:
	var t := Time.get_ticks_usec()
	super(f)
	_part("draw_map", t)


func wave_banner() -> void:
	var t := Time.get_ticks_usec()
	super()
	_part("banner", t)


func _hud(route: Array[Seg]) -> void:
	var t := Time.get_ticks_usec()
	super(route)
	_part("hud", t)


func rail_upto(y: float) -> void:
	var t := Time.get_ticks_usec()
	super(y)
	_part("rail_upto", t)


func _process(_delta: float) -> void:
	_n += 1
	if _n == 3:
		hero = 0
		start({})
		first = false
		more_ready = true
	if _n < 3:
		return
	if _n == 5:
		# Every picture of the next fields read now, so the frames below time only the game's own work.
		for f in 6:
			field = f
			paint()
		room = 1
		next_wave()
		foes.clear()
		rest_now()
	var t := Time.get_ticks_usec()
	_parts = {}
	virtual += 16
	frame(.016)
	var all := (Time.get_ticks_usec() - t) / 1000.0
	var line := "F %d %s rest %.2f morph %s all %.1f ms |" % [_n, mode, rest, "on" if morph.size() else "-", all]
	for k: String in _parts:
		line += " %s %.1f" % [k, _parts[k] / 1000.0]
	print(line)
	if mode == "play" and _n > 8 or _n > 400:
		get_tree().quit()
