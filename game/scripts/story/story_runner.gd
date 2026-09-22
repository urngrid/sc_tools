extends Node
## All waits use this local clock. Presentation reports media readiness with an
## epoch + operation token, so replaced stories can never advance the new one.
signal track_requested(track: Dictionary, index: int, silent: bool, epoch: int, operation: int)
signal dialogue_changed(track: Dictionary)
signal choices_changed(choices: Array)
signal state_changed(state: String)
signal diagnostic(message: String)
signal reset_requested()
signal ended()

const Program := preload("res://game/scripts/story/story_program.gd")
const BATCH_SIZE := 64
const MAX_UNBROKEN_STEPS := 10000
var KNOWN := "id label speaker text textCtrl textWait textFrame bg bgEffect bgEffectTime fg fgEffect fgEffectTime middleFg middleFgEffect middleFgEffectTime bgm bgmFadeTime se voice voiceKeep lip select nextLabel still stillId stillType stillCtrl movie charSpine charLabel charType charId charCategory charPosition charScale charAnim1 charAnim2 charAnim3 charAnim4 charAnim5 charAnim1Loop charAnim2Loop charAnim3Loop charAnim4Loop charAnim5Loop charLipAnim lipAnimDuration charEffect effectLabel effectTarget effectValue waitType waitTime translated_text speaker_trans still_trans voice_trans".split(" ")
var program = Program.new()
var current_index := -1
var cursor := 0
var epoch := 0
var operation := 0
var state := "idle"
var auto_play := false
var paused := false
var remaining := 0.0
var choices: Array = []
var decisions: Dictionary = {}
var current_dialogue: Dictionary = {}
var _seeking := false
var _seek_target := -1
var _steps := 0
var _pending_media := ""
var _voice_seconds := 0.0
var _voice_keep := false
var _previous_ctrl := ""
var _choice_start := -1

func load_story(source: Variant, path: String = "") -> bool:
	stop()
	program = Program.new()
	var ok: bool = program.read(source) if source is String else program.parse(source, path)
	if not ok:
		_fail(program.error)
		return false
	decisions.clear()
	_set_state("ready")
	return true

func advance() -> void:
	if paused or state in ["idle", "error", "ended", "choice"]:
		return
	if state == "movie":
		return
	_steps = 0
	_pending_media = ""
	_set_state("running")

func set_auto(enabled: bool) -> void:
	auto_play = enabled
	if enabled and state == "text" and _pending_media.is_empty() and remaining <= 0:
		advance()

func pause() -> void:
	paused = true
	state_changed.emit("paused")

func resume() -> void:
	paused = false
	state_changed.emit(state)

func stop() -> void:
	epoch += 1
	operation = 0
	cursor = 0
	current_index = -1
	paused = false
	remaining = 0
	_pending_media = ""
	_seeking = false
	_steps = 0
	_previous_ctrl = ""
	choices.clear()
	current_dialogue.clear()
	reset_requested.emit()
	_set_state("idle")

func replay() -> void:
	var saved = program
	stop()
	program = saved
	decisions.clear()
	_set_state("running")

func seek_to_track(index: int) -> void:
	if index < 0 or index >= program.tracks.size():
		diagnostic.emit("跳转索引超出范围: %d" % index)
		return
	var saved = program
	var saved_decisions := decisions.duplicate()
	stop()
	program = saved
	decisions = saved_decisions
	_seek_target = index
	_seeking = true
	_set_state("running")

func choose(index: int) -> void:
	if state != "choice" or paused or index < 0 or index >= choices.size():
		return
	var destination := str(choices[index].get("nextLabel", ""))
	decisions[_choice_start] = index
	choices.clear()
	choices_changed.emit([])
	_steps = 0
	_seeking = false
	if _jump(destination):
		_set_state("running")

func media_ready(kind: String, seconds: float, request_epoch: int, request_operation: int) -> void:
	if request_epoch != epoch or request_operation != operation or _pending_media != kind:
		return
	_pending_media = ""
	if kind == "voice":
		_voice_seconds = maxf(seconds, 0.0) + 0.1
		remaining = _voice_seconds
		if _voice_keep and cursor < program.tracks.size():
			var before := str(program.tracks[current_index].get("text", "")).length()
			var after := str(program.tracks[cursor].get("text", "")).length()
			remaining *= float(before) / maxf(before + after, 1)
	else:
		remaining = 0
		_set_state("running")

func _process(delta: float) -> void:
	step(delta)

func step(delta: float) -> void:
	if paused:
		return
	if state in ["time", "effect", "text"] and _pending_media.is_empty():
		remaining -= delta
		if remaining <= 0 and (state != "text" or auto_play or _voice_keep):
			_set_state("running")
	if state != "running":
		return
	for _batch in BATCH_SIZE:
		if state != "running":
			break
		if cursor >= program.tracks.size():
			_finish()
			break
		_steps += 1
		if _steps > MAX_UNBROKEN_STEPS:
			_fail("连续执行超限，可能存在循环")
			break
		_execute()

func _execute() -> void:
	current_index = cursor
	cursor += 1
	operation += 1
	var track: Dictionary = program.tracks[current_index].duplicate(true)
	if str(track.get("label", "")) == "end":
		_finish()
		return
	for key in track:
		if not KNOWN.has(str(key)):
			diagnostic.emit("track %d: 未支持字段 %s" % [current_index, key])
	var silent := _seeking
	_pending_media = ""
	_voice_keep = bool(track.get("voiceKeep", false))
	if track.has("select"):
		if choices.is_empty():
			_choice_start = current_index
		choices.append({"text": str(track.select), "nextLabel": str(track.get("nextLabel", "")), "track": current_index})
		if str(track.get("textCtrl", "")) == "cm":
			if _seeking and decisions.has(_choice_start):
				var selected := int(decisions[_choice_start])
				if selected < choices.size():
					var target := str(choices[selected].nextLabel)
					choices.clear()
					_jump(target)
					return
			_seeking = false
			_set_state("choice")
			choices_changed.emit(choices.duplicate(true))
			_steps = 0
	else:
		var wait_kind := str(track.get("waitType", ""))
		if track.has("movie") and not silent:
			_pending_media = "movie"
			_set_state("movie")
		elif wait_kind in ["time", "effect"] and not silent:
			remaining = float(track.get("waitTime", 0)) / 1000.0
			if wait_kind == "effect":
				remaining = float(track.get("effectValue", {}).get("time", 1000)) / 1000.0
			_set_state(wait_kind)
		elif track.has("text") and not silent:
			remaining = str(track.text).length() * 0.15 + 1.2
			_set_state("text")
			if track.has("voice"):
				_pending_media = "voice"
	if track.has("textFrame") and str(track.textFrame) == "off":
		current_dialogue.clear()
		dialogue_changed.emit({})
	elif track.has("text"):
		if _previous_ctrl == "r":
			pass # The fork already displays both parts on the preceding track.
		elif str(track.get("textCtrl", "")) == "r":
			current_dialogue = track.duplicate(true)
			var following := str(program.tracks[cursor].get("text", "")) if cursor < program.tracks.size() else ""
			current_dialogue.text = str(track.text) + ("\n" + following if not following.is_empty() else "")
		else:
			current_dialogue = track.duplicate(true)
		dialogue_changed.emit(current_dialogue.duplicate(true))
	_previous_ctrl = str(track.get("textCtrl", ""))
	track_requested.emit(track, current_index, silent, epoch, operation)
	if not track.has("select") and track.has("nextLabel"):
		_jump(str(track.nextLabel))
	if _seeking and current_index == _seek_target:
		_seeking = false
		_set_state("text")
		remaining = INF
	if state != "running" and not silent:
		_steps = 0

func _jump(label: String) -> bool:
	if not program.labels.has(label):
		_fail("不存在 label: " + label)
		return false
	cursor = int(program.labels[label])
	return true

func _finish() -> void:
	_pending_media = ""
	_seeking = false
	_set_state("ended")
	ended.emit()

func _fail(message: String) -> void:
	_set_state("error")
	diagnostic.emit("track %d: %s" % [current_index, message])

func _set_state(value: String) -> void:
	state = value
	state_changed.emit(value)
