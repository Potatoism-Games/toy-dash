extends "res://tests/replay.gd"
## Plays waves 1 to 30 with the replay bot (hero kept alive) and prints every synthesized note the boot list lacks,
## as notes.gd rows. godot --headless --path . res://tests/notes_scan.tscn

var _n := 0
var _miss := {}


func _note(hz: float, d: float, type: String, delay: float, end: float, g: float) -> AudioStreamWAV:
	var key := "%s %.1f %.1f %.3f %.3f %.4f" % [type, hz, end, d, delay, g]
	if _n > 2 and not notes.has(key) and not _miss.has(key):
		_miss[key] = '\t["%s", %s, %s, %s, %s, %s],' % [type, hz, end, d, delay, g]
		print("MISS", _miss[key])
	return super(hz, d, type, delay, end, g)


func _process(_delta: float) -> void:
	_n += 1
	if _n == 3:
		WorkerThreadPool.wait_for_task_completion(_warming)
		sound = true
		audible = true
		hero = 0
		start({})
		more_ready = true
	if _n < 3:
		return
	if hp > 0:
		hp = cap
	_auto(_n)
	virtual += 16
	frame(.016)
	if room > 16 or _n > 120000:
		print("MISSES %d" % _miss.size())
		get_tree().quit()


## Notes are only made here, not played: a headless run never mixes, so played streams would pile up.
func pluck(hz: float, d := .25, g := .05, type := "sine", delay := 0.0, end := -1.0) -> void:
	if sound and audible:
		_note(hz, d, type, delay, hz if end < 0 else end, g)


func _play(_title: String, _volume: float, _pitch: float, _pan: float) -> void:
	pass


func cue(name: String, _pan := 0.0, _pitch := 1.0, _gain := 1.0) -> bool:
	return sound and audible and has_cue(name)
