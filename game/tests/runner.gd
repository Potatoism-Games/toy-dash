extends Node
## godot --path . res://tests/replay.tscn -- job.json output_folder

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var out := args[1]
	DirAccess.make_dir_recursive_absolute(out)
	var view := SubViewport.new()
	# "view": [w, h] in game pixels tries another screen shape (default 420 x 820); shots are twice that.
	var shape: Array = job.get("view", [420, 820])
	view.size = Vector2i(int(shape[0]) * 2, int(shape[1]) * 2)
	view.size_2d_override = Vector2i(int(shape[0]), int(shape[1]))
	view.size_2d_override_stretch = true
	view.msaa_2d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var game: Node2D = load("res://tests/replay.gd").new()
	game.prepare(job)
	view.add_child(game)
	game.pen.sharp = 2
	var log: Array = []
	for step in job.steps:
		if step.has("gd"):
			var code := GDScript.new()
			code.source_code = "extends RefCounted\nconst Core := preload(\"res://src/core.gd\")\nfunc run(g) -> void:\n\t" + "\n\t".join(step.gd.split("\n"))
			code.reload()
			code.new().run(game)
		if step.has("frames"):
			log.append_array(game.play(int(step.frames), step.get("play", false), step.get("tap"), step.get("pull")))
		if step.has("shot") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			view.get_texture().get_image().save_png(out + "/" + step.shot + ".png")
	var file := FileAccess.open(out + "/log.txt", FileAccess.WRITE)
	file.store_string("\n".join(log))
	print("frames ", log.size(), " ", log[-1] if log.size() else "")
	DirAccess.remove_absolute(game.save_path)
	DirAccess.remove_absolute(game.board_path)
	get_tree().quit()
