extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var assets = load("res://game/scripts/story/story_assets.gd").new()
	root.add_child(assets)
	var results: Array = []
	var failures := 0
	for id in ["1030010010", "2048040010"]:
		var loaded: Dictionary = assets.create_spine("spine/idols/stand/" + id)
		var success := not loaded.is_empty()
		results.append({"id":id,"loaded":success})
		if success:
			root.add_child(loaded.sprite)
			loaded.sprite.queue_free()
		else:
			failures += 1
	await process_frame
	assets.queue_free()
	await process_frame
	var file := FileAccess.open("res://logs/modified-runtime.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"  ") + "\n")
	file.close()
	print("MODIFIED SPINE: ",results)
	quit(1 if failures else 0)
