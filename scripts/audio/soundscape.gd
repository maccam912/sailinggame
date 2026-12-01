extends Node
## All recordings play locally. The hull, cloth and rigging follow the sailing model.

const AMBIENCE := ["hull", "rigging", "creak", "luff", "diesel", "rain"]
# Match the field recordings' very different levels before applying wind and speed.
const RECORDING_TRIM_DB := {
	"hull": 8.0, "rigging": 25.0, "creak": 9.0,
	"luff": 10.0, "diesel": -2.0, "rain": 15.0,
}
const CUE_GAIN := {
	"winch": -3.0, "radio": -5.0, "timer": -5.5, "pencil": 0.0,
	"repair": 5.0, "harbor": 12.0, "pulse": -8.0,
}

var _layers: Dictionary = {}
var _targets: Dictionary = {}
var _cues: Dictionary = {}
var _muted := false
var _can_play := DisplayServer.get_name() != "headless"
var _speech_enabled := true


func _ready() -> void:
	for key: String in AMBIENCE:
		var player := _new_player(key, true)
		player.volume_db = -80.0
		_layers[key] = player
		_targets[key] = 0.0
	for key: String in CUE_GAIN:
		var player := _new_player(key, false)
		player.volume_db = float(CUE_GAIN[key])
		_cues[key] = player
	set_conditions(9.0, 2.5)


func _new_player(key: String, repeat: bool) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = key.capitalize()
	var sample := load("res://assets/audio/%s.mp3" % key) as AudioStreamMP3
	if sample:
		sample.loop = repeat
		player.stream = sample
	add_child(player)
	return player


func set_conditions(wind_knots: float, speed_knots: float, sheltered := false,
		uncanny_calm := false, luffing := false, engine := false, raining := false) -> void:
	var exposure := 0.39 if sheltered else 1.0
	var wind := clampf(wind_knots / 26.0, 0.0, 1.0)
	var wash := clampf(speed_knots / 7.0, 0.0, 1.0)
	_targets["rigging"] = 0.0 if uncanny_calm else wind * exposure * 0.82
	_targets["hull"] = 0.0 if uncanny_calm else (0.20 + wash * 0.62) * lerpf(exposure, 1.0, 0.45)
	_targets["creak"] = 0.36 if sheltered or uncanny_calm else 0.22
	_targets["luff"] = 0.54 * exposure if luffing and not uncanny_calm else 0.0
	_targets["diesel"] = 0.72 if engine else 0.0
	_targets["rain"] = 0.57 if raining and not uncanny_calm else 0.0


func set_muted(muted: bool) -> void:
	_muted = muted
	if muted:
		stop_radio()
		for player: AudioStreamPlayer in _cues.values():
			player.stop()
		for player: AudioStreamPlayer in _layers.values():
			player.volume_db = -80.0
			player.stop()


func play_cue(key: String) -> void:
	if not _can_play or _muted or not _cues.has(key):
		return
	var player: AudioStreamPlayer = _cues[key]
	if player.stream:
		player.play()


func _process(delta: float) -> void:
	if not _can_play or _muted:
		return
	# Crossfade the boat's ordinary sounds out as the water falls still.
	var settle := 1.0 - exp(-2.2 * delta)
	for key: String in AMBIENCE:
		var player: AudioStreamPlayer = _layers[key]
		if not player.stream:
			continue
		var target: float = _targets[key] * db_to_linear(float(RECORDING_TRIM_DB[key]))
		if target > 0.0 and not player.playing:
			player.play()
		var gain := lerpf(db_to_linear(player.volume_db), target, settle)
		if gain < 0.001 and target <= 0.0:
			if player.playing:
				player.stop()
			player.volume_db = -80.0
		else:
			player.volume_db = linear_to_db(maxf(0.0001, gain))


func set_radio_voice_enabled(enabled: bool) -> void:
	_speech_enabled = enabled
	if not enabled:
		stop_radio()


func say_radio(transcript: String) -> void:
	if not _can_play or _muted or not _speech_enabled:
		return
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	var voices := PackedStringArray()
	for voice_id: String in DisplayServer.tts_get_voices_for_language("en"):
		var id := voice_id.to_lower()
		if not id.contains("network") and not id.contains("online"):
			voices.append(voice_id)
	if voices.is_empty():
		return
	voices.sort()
	stop_radio()
	var directions := RegEx.create_from_string("\\[[^\\]]*\\]")
	for line in transcript.split("\n", false):
		var tagged := line.split(":", true, 1)
		var speaker := tagged[0].strip_edges() if tagged.size() == 2 else ""
		var dialogue := directions.sub(tagged[-1], "", true).strip_edges()
		if not dialogue.is_empty():
			var voice := voices[posmod(speaker.hash(), voices.size())]
			DisplayServer.tts_speak(dialogue, voice, 63, 1.0, 0.98)


func stop_radio() -> void:
	if _can_play and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		DisplayServer.tts_stop()


func _exit_tree() -> void:
	stop_radio()
	for player in get_children():
		if player is AudioStreamPlayer:
			player.stop()
