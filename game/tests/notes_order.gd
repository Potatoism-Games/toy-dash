extends "res://src/main.gd"
## The notes the fight plays from plain numbers (combat.gd: wave won, tutorial steps, unlocks) and the combo climb, as
## Notes keys in the order called, so Notes.MORE can make them before the menus' ones on the web.
## godot --headless --path . res://tests/notes_order.tscn

var _n := 0
var _miss := {}
var _done := false
var _keys := []


func _note(hz: float, d: float, type: String, delay: float, end: float, g: float) -> AudioStreamWAV:
	var key := "%s %.1f %.1f %.3f %.3f %.4f" % [type, hz, end, d, delay, g]
	if _done and not _keys.has(key):
		_keys.append(key)
		print("ROW\t%s" % key)
	if false:
		_miss[key] = true
		print('MISS\t["%s", %s, %s, %s, %s, %s],' % [type, hz, end, d, delay, g])
	return super(hz, d, type, delay, end, g)


func _play(_title: String, _volume: float, _pitch: float, _pan: float) -> void:
	pass


func _process(_delta: float) -> void:
	_n += 1
	if _n != 3:
		return
	WorkerThreadPool.wait_for_task_completion(_warming)
	_done = true
	sound = true
	audible = true
	var call := RegEx.create_from_string("\\b(chime|pluck|beep)\\(([^()]*)\\)")
	var plain := RegEx.create_from_string("^[-\\d., \\[\\]]*(\"(sine|triangle|square)\"[-\\d., ]*)?$")
	var lead := RegEx.create_from_string("(?<![\\d\\w])\\.(\\d)")
	var calls := {}
	for file in DirAccess.get_files_at("res://src"):
		if file != "combat.gd":
			continue
		var text := FileAccess.get_file_as_string("res://src/" + file)
		for m in call.search_all(text):
			var args := m.get_string(2)
			if args.strip_edges().is_empty() or not plain.search(args):
				continue
			calls["%s(%s)" % [m.get_string(1), lead.sub(args, "0.$1", true)]] = true
	var ran := 0
	for c: String in calls:
		var e := Expression.new()
		if e.parse(c) == OK:
			e.execute([], self)
			ran += 1
	for n in range(1, 21):
		pending_tone = {"n": n, "x": 210.0}
		last_tone = -9.0
		flush_tone()
	print("CALLS %d of %d, MISSES %d" % [ran, calls.size(), _miss.size()])
	get_tree().quit()
