extends Node
## godot --headless --path . res://tests/settings_fit.tscn [-- <language code>]
## The settings popup's height in each account state, against the 820-high screen of a 360 x 640 phone.

func _ready() -> void:
	var lang := OS.get_cmdline_user_args()
	if lang.size():
		Words.pinned = lang[0]
	var g: Node2D = load("res://tests/replay.gd").new()
	g.prepare({"seed": 3})
	add_child(g)
	g.go_home()
	var states := [["guest, web not ready", false, false, false], ["guest, web ready", true, false, false],
		["signed in", true, true, false], ["android backup", true, false, true]]
	for s in states:
		g.online.ready = s[1]
		g.online.signed_in = s[2]
		g.online.android = s[3]
		g.online.backup_off = false
		g.online._uid = "abcdef123456" if s[3] else ""
		g.online.user_name = "탐험가"
		g.online.open("settings")
		for i in 4:
			await get_tree().process_frame
		var box: Control = _find(g.online._layer, "PanelContainer")
		var scroll: ScrollContainer = _find(g.online._layer, "ScrollContainer")
		var column: Control = scroll.get_child(0) if scroll else null
		print("FIT|%s|panel %d|scroll %d of %d|fits %s" % [s[0], box.size.y, scroll.size.y if scroll else 0,
			column.get_combined_minimum_size().y if column else 0, str(scroll.size.y >= column.get_combined_minimum_size().y - .5 if scroll else true)])
	get_tree().quit()


func _find(n: Node, cls: String) -> Control:
	for c in n.get_children():
		if c.get_class() == cls:
			return c
		var f := _find(c, cls)
		if f:
			return f
	return null
