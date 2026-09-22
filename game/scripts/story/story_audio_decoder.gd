extends Node
## One decoder per channel. Cancellation only removes this operation's partial
## output; completed content-addressed cache files are never deleted by cancel.
signal prepared(stream: AudioStream, token: int, message: String)
var _pid := -1
var _token := 0
var _partial := ""
var _cache := ""
var _started := 0

func prepare(path: String, token: int) -> void:
	cancel()
	_token = token
	if not FileAccess.file_exists(path):
		prepared.emit(null, token, "缺音频: " + path)
		return
	var folder := ProjectSettings.globalize_path("user://story_viewer/audio")
	DirAccess.make_dir_recursive_absolute(folder)
	var key := (path + ":" + str(FileAccess.get_modified_time(path))).sha256_text()
	_cache = folder.path_join(key + ".wav")
	if FileAccess.file_exists(_cache):
		_deliver()
		return
	_partial = _cache + ".%s.%s.part.wav" % [get_instance_id(), token]
	var executable := OS.get_environment("SC_FFMPEG")
	if executable.is_empty():
		executable = "ffmpeg"
	_pid = OS.create_process(executable, PackedStringArray(["-nostdin", "-hide_banner", "-loglevel", "error", "-y", "-i", path, "-vn", "-acodec", "pcm_s16le", "-ar", "44100", _partial]), false)
	_started = Time.get_ticks_msec()
	if _pid < 0:
		prepared.emit(null, token, "无法启动 FFmpeg，检查 SC_FFMPEG")

func _process(_delta: float) -> void:
	if _pid < 0:
		return
	if OS.is_process_running(_pid):
		if Time.get_ticks_msec() - _started > 60000:
			var token := _token
			cancel()
			prepared.emit(null, token, "音频转换超时")
		return
	_pid = -1
	if FileAccess.file_exists(_partial):
		var check := AudioStreamWAV.load_from_file(_partial)
		if check != null:
			DirAccess.rename_absolute(_partial, _cache)
	_partial = ""
	_deliver()

func _deliver() -> void:
	var stream: AudioStreamWAV
	if FileAccess.file_exists(_cache):
		stream = AudioStreamWAV.load_from_file(_cache)
	prepared.emit(stream, _token, "" if stream != null else "音频转换失败")

func cancel() -> void:
	if _pid >= 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	if not _partial.is_empty() and FileAccess.file_exists(_partial):
		DirAccess.remove_absolute(_partial)
	_partial = ""

func _exit_tree() -> void:
	cancel()
