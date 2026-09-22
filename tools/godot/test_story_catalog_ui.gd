extends SceneTree
const Presentation := preload("res://game/scripts/story/story_presentation.gd")
const Catalog := preload("res://game/scripts/story/story_record_catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print("PASS " if condition else "FAIL ", message)

func capture(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://logs/" + file)

func _run() -> void:
	check(Presentation.group_for("produce_events/200100301.json", {}) == "produce", "2-prefix story belongs to Produce")
	check(Presentation.group_for("produce_events/300100101.json", {}) == "support", "3-prefix story belongs to Support")
	check(Presentation.group_for("birthday_event/3001.json", {}, "idol") == "idol", "unrelated character IDs are not treated as cards")
	var first := Catalog.describe("support_skills/001/promise_recover.json", {})
	var second := Catalog.describe("support_skills/032/promise_reject_recover.json", {})
	check(first.category_title == second.category_title and first.category == "support_skills", "support_skills subdirectories share one category")
	var model := Catalog.new()
	model.store = load("res://game/scripts/story/story_catalog_store.gd").new()
	model.store.data = {"stories":[]}
	var legacy: Dictionary = model.store.ensure("support_skills/001/promise_recover.json")
	legacy.tags.category = ["support_skills/001"]
	legacy.tagsInitialized = true
	check(model._entry(legacy).category_title == "支援技能剧情" and legacy.tags.category == ["支援技能剧情"], "legacy automatic tags migrate on load")
	legacy.tags.category = ["我的收藏分类"]
	legacy.userAnnotated = true
	check(model._entry(legacy).category_title == "支援技能剧情" and legacy.tags.category == ["我的收藏分类"], "custom tags survive structural category merging")
	model.free()
	var special := Presentation.artwork("game_event_communications/490100101.json", {"albumId":"1", "eventType":"specialEvents"})
	check(special.is_empty(), "special event never borrows a marathon banner with the same album ID")
	var viewer = load("res://game/scenes/story_viewer.tscn").instantiate()
	viewer.library.store.path = "res://logs/catalog_ui_%d.json" % OS.get_process_id()
	root.size = Vector2i(1280, 900)
	root.add_child(viewer)
	var deadline := Time.get_ticks_msec() + 45000
	while viewer.records.scanning and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not viewer.records.scanning, "real resource inventory completes")
	var paths := {}
	var all_exist := true
	for row in viewer.library.store.data.stories:
		paths[row.path] = true
		all_exist = all_exist and FileAccess.file_exists(viewer.assets.story_path(row.path))
	check(all_exist and paths.size() == viewer.library.store.data.stories.size(), "import creates only unique existing file paths")
	viewer.library.rebuild()
	var selector = viewer.selector
	selector._group.select(1)
	selector._filter()
	check(not selector._owners.is_empty() and selector._preview.texture != null, "Produce parent displays card icon")
	check(selector._episodes.size() > 1 and selector._owners[0].entries[0].id.begins_with("2"), "Produce card groups its story chapters")
	check(selector._episode_buttons.size() == selector._episodes.size(), "chapter list has no duplicate parent entries")
	var expanded := 0
	for section_state in selector._character_sections.values():
		if section_state.content.visible:
			expanded += 1
	check(expanded == 1, "only first character starts expanded")
	check(Presentation.character_for({"path":"support_skills/001/promise_recover.json"}) == "櫻木真乃", "follow character ID resolves to name")
	check(Presentation.family_for({"path":"produce_communications_promises/20010010011.json", "group":"other"}) == "约定提出", "documented promise family groups together")
	selector.hide()
	selector._filter()
	await process_frame
	check(selector._owner_buttons[0].icon == null, "hidden selector defers initial image load")
	selector.show()
	await process_frame
	await process_frame
	check(selector._owner_buttons[0].icon != null, "first expanded section loads on initial appearance without toggling")
	check(selector._owner_buttons.size() == selector._owners.size(), "all owner icons load at once")
	check(selector._character_sections.has("櫻木真乃"), "cards fold under character name")
	var section: Dictionary = selector._character_sections["櫻木真乃"]
	check(section.grid.columns == 6, "character grid has six columns")
	section.header.button_pressed = false
	check(not section.content.visible, "character header collapses icons")
	section.header.button_pressed = true
	check(section.content.visible, "character header expands icons")
	check(Presentation.episode_marker(selector._episodes.back(), 2) == "True End", "real Produce 11 suffix is True End")
	check(Presentation.episode_marker({"path":"produce_events/200100512.json", "group":"produce", "source":{"enzaId":"1050010010"}}, 4) == "True End 2", "105 UR card 12 suffix is True End 2")
	check(Presentation.episode_marker({"path":"produce_events/200100512.json", "group":"produce", "source":{"enzaId":"1040010010"}}, 4) == "05.", "non UR 12 suffix stays numbered")
	check(Presentation.episode_marker({"path":"produce_events/300100111.json", "group":"support"}, 10) == "11.", "Support 11 suffix stays numbered")
	selector._owner_buttons[1].pressed.emit()
	check(selector._title.text == selector._owners[1].title, "icon selection updates shared title")
	selector._owner_buttons[0].mouse_entered.emit()
	check(selector._title.text == selector._owners[0].title, "hover previews title in shared area")
	selector._owner_buttons[0].mouse_exited.emit()
	check(selector._title.text == selector._owners[1].title, "leaving hover restores selected title")
	selector._select(0)
	await capture("catalog_produce.png")
	selector._group.select(2)
	selector._filter()
	check(selector._preview.texture != null and selector._owners[0].image.contains("support_idols/icon/"), "Support parent resolves the support icon directory")
	check(selector._owners[0].entries[0].id.begins_with("3"), "Support tab contains 3-prefix story IDs")
	for character in ["黒川あかね", "七草はづき"]:
		check(selector._character_sections.has(character), character + " section appears on initial Support page")
		if selector._character_sections.has(character):
			selector._character_sections[character].header.button_pressed = true
			await process_frame
			await process_frame
			var grid: GridContainer = selector._character_sections[character].grid
			check(grid.get_child_count() > 0 and grid.get_child(0).icon != null, character + " has a loaded card icon")
	selector._search.text = "黒川あかね"
	selector._filter()
	check(selector._owners.size() == 1 and selector._episodes.size() == 3, "804 search resolves Actors and its three chapters")
	selector._search.text = "七草はづき"
	selector._filter()
	check(not selector._owners.is_empty() and selector._preview.texture != null, "091 search resolves Hazuki card artwork")
	selector._search.clear()
	selector._group.select(0)
	selector._filter()
	check(selector._character_sections.has("黒川あかね") and selector._character_sections.has("七草はづき"), "both characters appear on initial All page")
	selector._group.select(2)
	selector._filter()
	var loaded_keys := {}
	for owner in selector._owners:
		loaded_keys[owner.key] = true
	check(loaded_keys.size() == selector._owner_buttons.size(), "all owners load without duplicates")
	selector._group.select(2)
	selector._filter()
	await capture("catalog_support.png")
	selector._group.select(4)
	selector._filter()
	check(selector._preview.texture != null and selector._owners[0].image.ends_with("00001.png"), "activity banner uses zero-padded album ID")
	check(selector._owners[0].entries.size() > 1, "activity chapters share one album parent")
	var markers := PackedStringArray()
	for chapter in selector._episodes.size():
		markers.append(Presentation.episode_marker(selector._episodes[chapter], chapter))
	check(markers == PackedStringArray(["Opening", "01.", "02.", "03.", "04.", "05.", "06.", "Ending"]), "event commu metadata supplies Opening, six chapters, Ending")
	check(selector._owner_buttons[0].get_parent().columns == 2 and selector._owner_buttons[0].custom_minimum_size.x == 240, "event banners use a larger two-column layout")
	await capture("catalog_events.png")
	selector._group.select(5)
	selector._filter()
	check(selector._owners.size() == 32 and selector._matches.size() == 64, "64 follow stories group under 32 characters")
	check(selector._owner_buttons[0].get_child(0).text == selector._owners[0].title, "text row displays full story title")
	check(selector._source_info.text.contains(selector._episodes[0].id), "info panel shows selected source ID")
	check(selector._episodes[0].title.contains("恢复") and not selector._episodes[0].title.contains("角色 001"), "support skill rows have readable labels")
	await capture("catalog_skills.png")
	selector._group.select(3)
	selector._filter()
	check(selector._owner_buttons.size() == selector._owners.size(), "all script entries load at once")
	var chapter_count := 0
	var wing_index := -1
	for index in selector._owners.size():
		var owner: Dictionary = selector._owners[index]
		chapter_count += owner.entries.size()
		if owner.key == "scenario:櫻木真乃:W.I.N.G.":
			wing_index = index
	check(chapter_count == selector._matches.size(), "script grouping preserves every character chapter")
	check(wing_index >= 0, "WING is one selectable script entry under Mano")
	selector._owner_buttons[wing_index].pressed.emit()
	check(selector._episodes.size() > 1 and selector._episode_buttons.size() == selector._episodes.size(), "selecting script displays all chapters on the right")
	check(selector._title.text == "W.I.N.G.", "info panel displays selected script")
	selector._select_episode(1)
	check(selector.path_edit.text == selector._episodes[1].path and selector._source_info.text.contains(selector._episodes[1].id), "chapter selection updates source path and ID")
	check(Presentation.scenario_for({"path":"character_event/100100301.json", "source":{}}) == "G.R.A.D.", "known nine-digit ID supplies missing scenario")
	check(Presentation.scenario_for({"path":"seasonal_event/490100301.json", "source":{}}) == "其他角色剧情", "seasonal IDs do not use scenario bit fallback")
	await capture("catalog_character_text.png")
	selector._search.text = "__no_such_story__"
	selector._filter()
	check(selector._owners.is_empty() and selector._play.disabled, "empty filter clears stale selection")
	selector._search.clear()
	selector._group.select(1)
	selector._filter()
	selector._select_episode(1)
	check(selector.path_edit.text == selector._episodes[1].path, "chapter selection resolves its exact source file")
	viewer.show_records()
	await process_frame
	var table = viewer.record_table
	var categories: Array = table._nodes.keys()
	check(categories.has("category:Produce 卡剧情") and categories.has("category:Support 卡剧情"), "reading records split Produce and Support categories")
	check(categories.has("category:支援技能剧情"), "reading records merge support skill categories")
	var nested_skills := false
	for category in categories:
		if str(category).contains("support_skills/"):
			nested_skills = true
	check(not nested_skills, "old support skill directory labels are migrated")
	table.search.text = "ナチュラルモード"
	table.refresh()
	await expand(table.tree.get_root(), table)
	check(has_icon(table.tree.get_root()), "reading records show icon on the card parent")
	await capture("catalog_records.png")
	viewer.queue_free()
	await process_frame
	await process_frame
	print("CATALOG UI: %d PASS / %d FAIL" % [checks - failures, failures])
	quit(1 if failures else 0)

func expand(item: TreeItem, table: Control) -> void:
	item.collapsed = false
	table._expand(item)
	await process_frame
	for child in item.get_children():
		await expand(child, table)

func has_icon(item: TreeItem) -> bool:
	if item.get_icon(0) != null:
		return true
	for child in item.get_children():
		if has_icon(child):
			return true
	return false
