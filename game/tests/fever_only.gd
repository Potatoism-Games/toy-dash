extends "res://tests/checks.gd"
## Only the fever checks (tests/checks.gd _fever). Run: godot --headless --path . res://tests/fever_only.tscn


func _ready() -> void:
	_fever()
	print("failed ", failed)
	get_tree().quit(failed)
