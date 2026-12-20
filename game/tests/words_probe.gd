extends SceneTree
## Prints what the tables make of some lines: godot --headless -s res://tests/words_probe.gd -- <lang> <line> <line>...
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	Words.use(args[0])
	for t in args.slice(1):
		print(t, " => ", Words.say(t))
	quit()
