extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var base := "res://logs/review_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(base + "/assets/produce_events")
	var store = load("res://game/scripts/story/story_catalog_store.gd").new()
	store.path = base + "/catalog.json"
	store.load_file()
	var existing := FileAccess.open(base + "/assets/produce_events/200100101.json", FileAccess.WRITE)
	existing.store_string('[{"text":"existing"}]')
	existing.close()
	store.ensure("produce_events/200100101.json")
	var missing: Dictionary = store.ensure("produce_events/200100201.json", {"source":{"eventTitle":"Original title"}})
	missing.reading.test = "已读"
	store._build_disk_index(ProjectSettings.globalize_path(base + "/assets"))
	store._repair_paths()
	var restored := FileAccess.open(base + "/assets/produce_events/200100201.json", FileAccess.WRITE)
	restored.store_string('[{"text":"restored"}]')
	restored.close()
	store._build_disk_index(ProjectSettings.globalize_path(base + "/assets"))
	store._repair_paths()
	assert(store.by_path["produce_events/200100201.json"].eventSourceData.eventTitle == "Original title")
	assert(store.by_path["produce_events/200100201.json"].reading.test == "已读")
	assert(store.data.unresolvedStories.is_empty())
	store._repair_paths()
	assert(store.data.stories.size() == 2)
	print("ARCHIVE RESTORE: still absent=", not store.by_path.has("produce_events/200100201.json"), " archived=",store.data.unresolvedStories.size())
	var root_path := ProjectSettings.globalize_path(base + "/assets").trim_suffix("/")
	store.data.roots[root_path.to_lower().sha256_text()] = {"complete":true,"files":["produce_events/200100101.json"]}
	var records = load("res://game/scripts/story/story_record_catalog.gd").new()
	records.store = store
	root.add_child(records)
	records.start_scan(root_path, {})
	assert(not records.loaded_from_cache)
	while records.scanning:
		await process_frame
	assert(records.entries.size() == 2)
	records.start_scan(root_path, {})
	assert(records.loaded_from_cache and records.entries.size() == 2)
	var added := FileAccess.open(base + "/assets/produce_events/200100301.json", FileAccess.WRITE)
	added.store_string('[ {"text":"new"} ]')
	added.close()
	records.start_scan(root_path, {})
	assert(not records.loaded_from_cache)
	while records.scanning:
		await process_frame
	assert(records.entries.size() == 3)
	print("NEW FILE CACHE: cached=",records.loaded_from_cache," entries=",records.entries.size()," files_on_disk=3")
	var target := {"eventSourceData":{},"group":"", "reading":{"test":"未读"}}
	store._merge_metadata(target,{"eventSourceData":{},"reading":{"test":"已读"}})
	assert(target.reading.test == "已读")
	print("READ MERGE: result=",target.reading.test)
	records.queue_free()
	await process_frame
	quit()
