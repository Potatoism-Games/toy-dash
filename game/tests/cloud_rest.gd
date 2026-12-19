extends SceneTree
## Live check of src/rest.gd against the real Firebase project in online.json:
## anonymous sign-up (or the kept account), save, load back, and a second save over it.
## It makes one anonymous account the first time and keeps it in user://cloud_account.json.
## Run: godot --headless --path . --script res://tests/cloud_rest.gd

var rest: RefCounted
var step := 0
var clock := 0.0
var mark := ""
var failed := 0


func _initialize() -> void:
	var holder := Node.new()
	root.add_child(holder)
	rest = load("res://src/rest.gd").new(holder)
	rest.start(FileAccess.get_file_as_string("res://online.json"), false)
	mark = "check-%d" % Time.get_unix_time_from_system()


func _process(dt: float) -> bool:
	clock += dt
	if clock > 40:
		print("FAIL  timed out at step ", step)
		quit(1)
		return true
	var state: Dictionary = JSON.parse_string(rest.poll())
	for e in state.events:
		print("event ", e.kind, " ", str(e).left(160))
		if e.kind == "error":
			failed += 1
		if e.kind == "saved" and step == 1:
			step = 2
			rest.load()
		elif e.kind == "cloud" and step == 2:
			var ok: bool = str(e.get("save", "")).contains(mark)
			print("ok    " if ok else "FAIL  ", "the save read back matches what was written")
			failed += 0 if ok else 1
			step = 3
			rest.feedback(JSON.stringify({"stars": 5, "text": "rest check", "version": "android-check", "hero": 0, "wave": 0}))
		elif e.kind == "feedback" and step == 3:
			print("ok    a rating was added")
			print("failed ", failed)
			quit(failed)
			return true
	if step == 0 and state.ready and state.user is Dictionary:
		print("ok    signed in anonymously as ", str(state.user.uid).left(6), "...")
		step = 1
		rest.save(JSON.stringify({"bank": 1, "note": mark}))
	return false
