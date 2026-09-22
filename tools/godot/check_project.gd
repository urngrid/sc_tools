extends SceneTree
## Defer loading until autoloads exist, unlike the skill dispatcher's _init pass.
var checked := 0
var failed: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_scan("res://app")
	_scan("res://game/scripts")
	_scan("res://game/scenes")
	_scan("res://tools/godot")
	print(JSON.stringify({"checked":checked, "failed":failed, "ok":failed.is_empty()}))
	quit(0 if failed.is_empty() else 1)

func _scan(path: String) -> void:
	var dir := DirAccess.open(path)
	for file in dir.get_files():
		if file.get_extension() not in ["gd", "tscn", "tres", "gdshader"]:
			continue
		if file == "check_project.gd":
			continue
		checked += 1
		var resource := load(path.path_join(file))
		if resource == null or (resource is GDScript and not resource.can_instantiate()):
			failed.append(path.path_join(file))
	for folder in dir.get_directories():
		if not folder.begins_with("."):
			_scan(path.path_join(folder))
