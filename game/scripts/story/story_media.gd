extends Node
signal media_ready(kind: String, seconds: float, epoch: int, operation: int)
signal voice_ended(character: String)
signal diagnostic(message: String)
const Decoder := preload("res://game/scripts/story/story_audio_decoder.gd")
var assets: Node
var video: VideoStreamPlayer
var channels: Dictionary = {}
var _serial := 0
var _paused := false
var _movie_epoch := -1
var _movie_operation := -1
var _se_left := -1.0
var volume := 0.1
var _bgm_fade: Tween
var _movie_start := 0

func setup(source: Node, movie_player: VideoStreamPlayer) -> void:
	assets = source
	video = movie_player
	video.finished.connect(_movie_finished)
	for kind in ["voice", "bgm", "se"]:
		var decoder := Decoder.new()
		var player := AudioStreamPlayer.new()
		add_child(decoder)
		add_child(player)
		channels[kind] = {"decoder": decoder, "player": player, "token": -1, "epoch": -1, "operation": -1, "character": "", "paused": false}
		decoder.prepared.connect(_decoded.bind(kind))
		player.finished.connect(_finished.bind(kind))

func apply_track(track: Dictionary, silent: bool, epoch: int, operation: int) -> void:
	if silent:
		return
	for kind in ["bgm", "se", "voice"]:
		if not track.has(kind):
			continue
		var name_value := str(track[kind])
		var channel: Dictionary = channels[kind]
		if kind == "bgm" and name_value == "fade_out":
			if _bgm_fade != null and _bgm_fade.is_valid():
				_bgm_fade.kill()
			_bgm_fade = create_tween()
			_bgm_fade.tween_property(channel.player,"volume_linear",0.0,maxf(0.01,float(track.get("bgmFadeTime",3000))/1000.0))
			if _paused:
				_bgm_fade.pause()
			continue
		if name_value == "pause":
			channel.paused = true
			channel.player.stream_paused = true
			continue
		if name_value == "resume":
			channel.paused = false
			channel.player.stream_paused = _paused
			continue
		_stop_channel(kind)
		if name_value in ["off", "fade_out"]:
			continue
		var prefix := {"voice": "sounds/voice/events/", "bgm": "sounds/bgm/", "se": "sounds/se/event/"}
		_serial += 1
		channel.token = _serial
		channel.epoch = epoch
		channel.operation = operation
		channel.character = str(track.get("charLabel", ""))
		channel["duration_limit"] = float(track.get("waitTime", -1000)) / 1000.0 if kind == "se" and not track.has("voice") else -1.0
		channel.decoder.prepare(assets.external(prefix[kind] + name_value + ".m4a"), _serial)
	if track.has("movie"):
		video.stop()
		_movie_epoch = epoch
		_movie_operation = operation
		_movie_start = Time.get_ticks_msec()
		var path: String = assets.external("movies/idols/card/%s.mp4" % str(track.movie))
		if str(track.movie) == "sc_logo":
			path = assets.fork("assets/sc_logo.mp4")
		if not FileAccess.file_exists(path) or not ClassDB.class_exists("FFmpegVideoStream"):
			_movie_start = 0
			diagnostic.emit("缺视频或 FFmpeg 插件: " + path)
			media_ready.emit("movie", 0, epoch, operation)
			return
		var stream: VideoStream = ClassDB.instantiate("FFmpegVideoStream")
		stream.file = path
		video.stream = stream
		video.volume = volume
		video.show()
		video.play()
		video.paused = _paused

func play_file(path: String, character: String = "") -> void:
	_stop_channel("voice")
	_serial += 1
	channels.voice.token = _serial
	channels.voice.character = character
	channels.voice.decoder.prepare(path, _serial)

func _decoded(stream: AudioStream, token: int, message: String, kind: String) -> void:
	var channel: Dictionary = channels[kind]
	if token != int(channel.token):
		return
	if not message.is_empty():
		diagnostic.emit(message)
	var seconds := 0.0
	if stream != null:
		seconds = stream.get_length()
		channel.player.stream = stream
		channel.player.volume_linear = volume * (0.3 if kind == "bgm" else 1.0)
		channel.player.play()
		channel.player.stream_paused = _paused or bool(channel.paused)
		if kind == "se":
			_se_left = float(channel.get("duration_limit",-1))
	if kind == "voice":
		media_ready.emit("voice", seconds, int(channel.epoch), int(channel.operation))
		if stream == null:
			voice_ended.emit(str(channel.character))

func _finished(kind: String) -> void:
	var channel: Dictionary = channels[kind]
	if kind == "bgm" and channel.player.stream != null:
		channel.player.play()
	elif kind == "voice":
		voice_ended.emit(str(channel.character))

func _movie_finished() -> void:
	video.hide()
	media_ready.emit("movie", 0, _movie_epoch, _movie_operation)
	_movie_start = 0

func _stop_channel(kind: String) -> void:
	if kind == "bgm" and _bgm_fade != null and _bgm_fade.is_valid():
		_bgm_fade.kill()
	var channel: Dictionary = channels[kind]
	channel.token = -1
	channel.decoder.cancel()
	channel.player.stop()
	channel.player.stream = null
	channel.paused = false
	if kind == "voice":
		voice_ended.emit(str(channel.character))

func set_paused(value: bool) -> void:
	_paused = value
	if _bgm_fade != null and _bgm_fade.is_valid():
		if value:
			_bgm_fade.pause()
		else:
			_bgm_fade.play()
	for channel in channels.values():
		channel.player.stream_paused = value or bool(channel.paused)
	video.paused = value

func stop() -> void:
	for kind in channels:
		_stop_channel(kind)
	if video != null:
		video.stop()
		video.stream = null
		video.hide()
	_movie_epoch = -1
	_movie_start = 0
	_movie_operation = -1
	_se_left = -1
	_paused = false

func _process(delta: float) -> void:
	if _movie_start > 0 and not _paused and Time.get_ticks_msec() - _movie_start > 2000 and not video.is_playing():
		diagnostic.emit("视频未能开始播放，已解除等待")
		_movie_finished()
	if not _paused and _se_left > 0:
		_se_left -= delta
		if _se_left <= 0:
			_stop_channel("se")
