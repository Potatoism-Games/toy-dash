extends "res://src/main.gd"
## Every chime, pluck and beep written with plain numbers in src/ (menus, the board, the first run's steps too), and the
## combo climb (flush_tone) to its top: prints the notes they make that notes.gd lacks, as rows for Notes.MORE.
## godot --headless --path . res://tests/notes_static.tscn

var _n := 0
var _miss := {}
var _done := false


func _note(hz: float, d: float, type: String, delay: float, end: float, g: float) -> AudioStreamWAV:
	var key := "%s %.1f %.1f %.3f %.3f %.4f" % [type, hz, end, d, delay, g]
	if _done and not notes.has(key) and not _miss.has(key):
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
		if not file.ends_with(".gd"):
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
