extends Node
## Runs tests/soak.gd, see there.

func _ready() -> void:
	var script: Variant = load("res://tests/notes_static.gd")
	if not script:
		get_tree().quit(1)
		return
	var game: Node2D = script.new()
	add_child(game)
