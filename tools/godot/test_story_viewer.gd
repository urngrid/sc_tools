extends SceneTree
const Runner := preload("res://game/scripts/story/story_runner.gd")
const Translations := preload("res://game/scripts/story/story_translation.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ",message)

func _run() -> void:
	var runner := Runner.new()
	root.add_child(runner)
	runner.set_process(false)
	var fixture := [{"label":"start","text":"first","textFrame":"001","voice":"test"},{"select":"A","nextLabel":"a"},{"select":"B","nextLabel":"b","textCtrl":"cm"},{"label":"a","text":"A","nextLabel":"end"},{"label":"b","text":"B"},{"label":"end"}]
	var original := JSON.stringify(fixture)
	check(runner.load_story(fixture),"parse valid tracks")
	runner.advance()
	runner.step(0)
	check(runner.current_index == 0 and runner.cursor == 1 and runner.state == "text","explicit current / next cursor")
	var old_epoch := runner.epoch
	runner.media_ready("voice",2,old_epoch,runner.operation)
	runner.pause()
	var remaining := runner.remaining
	runner.step(20)
	check(runner.remaining == remaining and runner.current_index == 0,"pause freezes waits")
	runner.resume()
	runner.advance()
	runner.step(0)
	check(runner.state == "choice" and runner.choices.size() == 2,"collect consecutive choices")
	runner.choose(1)
	runner.step(0)
	check(runner.current_index == 4 and runner.current_dialogue.text == "B","choose correct label")
	runner.replay()
	runner.seek_to_track(4)
	runner.step(0)
	check(runner.state == "choice" and runner.current_index == 2,"seek stops at unresolved branch")
	runner.choose(0)
	runner.step(0)
	runner.seek_to_track(3)
	runner.step(0)
	check(runner.current_index == 3,"seek reuses resolved branch")
	check(JSON.stringify(fixture) == original,"source is immutable")
	runner.load_story([{"text":"new","voice":"new","textFrame":"001"},{"label":"end"}])
	runner.advance()
	runner.step(0)
	runner.media_ready("voice",99,old_epoch,1)
	check(runner._pending_media == "voice","stale callback cannot release new wait")
	runner.media_ready("voice",0,runner.epoch,runner.operation)
	check(runner._pending_media.is_empty(),"missing voice releases wait")
	runner.load_story([{"nextLabel":"absent"}])
	runner.advance()
	runner.step(0)
	check(runner.state == "error","invalid jump fails with location")
	runner.load_story([{"label":"loop","nextLabel":"loop"}])
	runner.advance()
	for i in 160:
		runner.step(0)
	check(runner.state == "error","unbounded script loop is stopped")
	var rows := Translations.csv_rows("id,name,text,trans\r\n1,\"A,B\",\"line1\nline2\",\"say \"\"yes\"\"\"\r\n")
	check(rows.size() == 2 and rows[1][1] == "A,B" and rows[1][2] == "line1\nline2" and rows[1][3] == 'say "yes"',"CSV quoted commas, newlines and quotes")
	runner.queue_free()
	await process_frame
	var viewer: Control = load("res://game/scenes/story_viewer.tscn").instantiate()
	viewer.records.history_path = "res://logs/story_runner_test_history.cfg"
	root.add_child(viewer)
	await process_frame
	check(viewer.initialization_phase == "就绪" and viewer.selector.visible,"initialization reaches selector")
	check(viewer.get_node_or_null("DebugOverlay/DebugPanel") != null,"independent floating debug escape route exists")
	viewer.stage._update_actors()
	check(viewer.stage._cover.position.is_finite() and viewer.stage._cover.size.is_finite(),"empty initialization preserves finite cover geometry")
	viewer.runner.set_process(false)
	viewer.runner.track_requested.disconnect(viewer.stage.apply_track)
	viewer.runner.track_requested.connect(func(track: Dictionary,index: int,_silent: bool,epoch: int,operation: int) -> void:
		viewer.stage.apply_track(track,index,true,epoch,operation)
		viewer.runner.media_ready("voice",0,epoch,operation)
		viewer.runner.media_ready("movie",0,epoch,operation))
	for path in ["produce_events/200100301.json","produce_events/100100101.json","produce_events/202100711.json","game_event_communications/400100101.json"]:
		viewer.open_story(path)
		viewer.translation.cancel()
		viewer.runner.advance()
		for step_index in 2000:
			viewer.runner.step(5)
			if viewer.runner.state == "choice":
				viewer.runner.choose(0)
			elif viewer.runner.state in ["text","time","effect"]:
				viewer.runner.advance()
			elif viewer.runner.state in ["ended","error"]:
				break
			if step_index % 20 == 0:
				viewer.stage.set_portrait(not viewer.stage.portrait)
				await process_frame
		check(viewer.runner.state == "ended","real script reaches end: " + path)
		print("SAMPLE ",path," diagnostics=",viewer.diagnostics)
	viewer.open_story("produce_events/202100711.json")
	viewer.translation.cancel()
	viewer.runner.seek_to_track(21)
	viewer.runner.step(0)
	viewer.stage.set_portrait(false)
	var actor = viewer.stage.actors.get("madoka")
	check(actor != null,"target character exists")
	if actor != null:
		check(actor.position.is_equal_approx(Vector2(568,640)),"canonical target position")
		for i in 12:
			viewer.stage.set_portrait(i % 2 == 0)
		viewer.stage.set_portrait(true)
		actor.map_layout()
		check((actor.position + actor.sprite.position * actor.scale).is_equal_approx(Vector2(568,1260)),"portrait mapping does not accumulate")
		check(actor.sprite.scale.is_equal_approx(Vector2.ONE * 1.6),"portrait single character scale")
	viewer.stage.set_portrait(false)
	viewer.stage._update_actors()
	check(viewer.stage._cover.size.is_finite() and is_equal_approx(viewer.stage._cover.position.y,640),"landscape cover survives empty stage and layout switches")
	viewer.debug_back()
	check(viewer.selector.visible and not viewer.stage.visible and viewer.stage.actors.is_empty(),"back releases playback and returns selector")
	viewer.open_reader("produce_events/202100711.json")
	viewer.translation.cancel()
	check(viewer.tool_page.program.tracks.size() == 137,"ScriptReader opens real script")
	viewer.show_selector()
	await process_frame
	viewer.open_reactions()
	await process_frame
	check(viewer.tool_page.actor != null,"ReactionViewer loads its own actor")
	viewer.show_selector()
	await process_frame
	viewer.queue_free()
	await process_frame
	await process_frame
	print("STORY TESTS: ",checks-failures," PASS / ",failures," FAIL")
	quit(1 if failures else 0)
