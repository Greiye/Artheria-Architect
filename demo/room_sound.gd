## The background sound of the room someone is in. Two players for the whole building:
## one fades in while the other fades out.
class_name RoomSound
extends Node

const FADE := 1.2 ## seconds
const FOLDER := "res://assets/sounds/%s.ogg"

var _players: Array[AudioStreamPlayer] = []
var _now := 0
var _sound := ""
var _fade: Tween


func _init() -> void:
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.volume_linear = 0.0
		_players.append(p)
		add_child(p)


## Call whenever the room or its mood changes; {} for outdoors or silence.
func play(mood: Dictionary) -> void:
	var sound: String = mood.get("sound", "")
	var volume: float = mood.get("volume", 0.0)
	if sound != _sound:
		_sound = sound
		_now = 1 - _now
		_players[_now].stop()
		if sound != "" and ResourceLoader.exists(FOLDER % sound):
			var stream: AudioStreamOggVorbis = load(FOLDER % sound)
			stream.loop = true
			_players[_now].stream = stream
			_players[_now].volume_linear = 0.0
			_players[_now].play()
	elif is_equal_approx(volume, _players[_now].volume_linear) and _fade == null:
		return
	if _fade != null:
		_fade.kill()
	var other := _players[1 - _now]
	_fade = create_tween().set_parallel()
	_fade.tween_property(_players[_now], "volume_linear", volume, FADE)
	_fade.tween_property(other, "volume_linear", 0.0, FADE)
	_fade.chain().tween_callback(func() -> void:
		other.stop()
		if _sound == "":
			_players[_now].stop()
		_fade = null)
