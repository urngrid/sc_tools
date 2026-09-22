extends SceneTree
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ",message)
func _run() -> void:
	root.size = Vector2i(720,1100)
	var viewer: Control = load("res://game/scenes/story_viewer.tscn").instantiate()
	viewer.records.history_path = "res://logs/story_media_test_history.cfg"
	root.add_child(viewer)
	viewer.open_story("produce_events/202100711.json")
	viewer.translation.cancel()
	viewer.runner.seek_to_track(20)
	await process_frame
	await process_frame
	viewer._advance()
	var start := Time.get_ticks_msec()
	while viewer.stage.media.channels.voice.player.stream == null and Time.get_ticks_msec()-start < 15000:
		await process_frame
	var player: AudioStreamPlayer = viewer.stage.media.channels.voice.player
	check(player.stream != null,"real event M4A decoded")
	await create_timer(0.2).timeout
	viewer.runner.pause()
	viewer.stage.set_paused(true)
	var before := player.get_playback_position()
	var operation: int = viewer.runner.operation
	for i in 6:
		viewer.stage.set_portrait(i % 2 == 0)
		await process_frame
	await create_timer(0.2).timeout
	check(absf(player.get_playback_position()-before) < 0.06,"paused audio position survives layout switch")
	check(viewer.runner.operation == operation,"layout does not replay track")
	viewer.stage.set_paused(false)
	viewer.runner.resume()
	await create_timer(0.2).timeout
	check(player.get_playback_position() >= before,"resume retains media position")
	viewer.runner.stop()
	check(player.stream == null and viewer.stage.media.channels.voice.decoder._pid < 0,"stop releases player and decoder")
	viewer.runner.load_story([{"movie":"sc_logo"},{"text":"after movie","textFrame":"001"},{"label":"end"}])
	viewer.runner.advance()
	await process_frame
	await process_frame
	check(viewer.stage.video.is_playing(),"FFmpeg video starts")
	await create_timer(0.2).timeout
	viewer.runner.pause()
	viewer.stage.set_paused(true)
	var video_time: float = viewer.stage.video.stream_position
	viewer.stage.set_portrait(not viewer.stage.portrait)
	await create_timer(0.2).timeout
	check(absf(viewer.stage.video.stream_position-video_time) < 0.08,"paused video survives layout switch")
	viewer.stage.set_paused(false)
	viewer.runner.resume()
	viewer.runner.load_story([{"voice":"missing_for_story_test","text":"missing","textFrame":"001"},{"label":"end"}])
	viewer.runner.advance()
	await process_frame
	await process_frame
	check(viewer.runner._pending_media.is_empty(),"missing voice does not hang")
	viewer.stage.set_portrait(true)
	viewer.stage._hidden = true
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	viewer.stage._gui_input(down)
	await create_timer(0.85).timeout
	check(not viewer.stage._hidden,"800ms hold reveals buttons")
	var prior: int = viewer.runner.current_index
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	viewer.stage._gui_input(up)
	check(viewer.runner.current_index == prior,"long press release does not advance")
	viewer.debug_back()
	check(viewer.selector.visible,"debug back returns from playback")
	viewer.queue_free()
	await process_frame
	await process_frame
	print("STORY MEDIA: ",checks-failures," PASS / ",failures," FAIL")
	quit(1 if failures else 0)
