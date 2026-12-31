## What clockwork sounds like: a bell, the tick of a pendulum, a weight that lands. The
## tones are worked out here, so there are no sound files to load.
class_name ClockSound
extends Node3D

const RATE := 22050
## Of a bell cast in tune: partials as [times the strike note, loudness, seconds to die away].
const BELL := [[0.5, 0.5, 3.0], [1.0, 1.0, 2.0], [1.2, 0.7, 1.5], [1.5, 0.4, 1.0], [2.0, 0.6, 0.8], [2.67, 0.3, 0.4]]
const LOUD := {"bell": 2.0, "tick": -14.0, "thud": -2.0}  ## dB
const AT_ONCE := 6

static var _tones: Dictionary[String, AudioStreamWAV] = {}

var _players: Array[AudioStreamPlayer3D] = []
var _next := 0


func _init(works: MachineWorks) -> void:
	for i in AT_ONCE:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 8
		p.max_distance = 80
		_players.append(p)
		add_child(p)
	works.heard.connect(play)


func play(_id: int, what: String, at: Vector3) -> void:
	if not LOUD.has(what) or not is_inside_tree():
		return
	var p := _players[_next]
	_next = (_next + 1) % AT_ONCE
	p.stream = tone(what)
	p.volume_db = LOUD[what]
	p.position = at
	p.play()


static func tone(what: String) -> AudioStreamWAV:
	if not _tones.has(what):
		_tones[what] = _make(what)
	return _tones[what]


static func _make(what: String) -> AudioStreamWAV:
	var length: float = {"bell": 3.0, "tick": 0.05, "thud": 0.35}[what]
	var data := PackedByteArray()
	data.resize(int(length * RATE) * 2)
	for i in data.size() / 2:
		var s := i / float(RATE)
		var v := 0.0
		match what:
			"bell":
				for tone_of: Array in BELL:
					v += sin(TAU * 392.0 * tone_of[0] * s) * tone_of[1] * exp(-4.0 * s / tone_of[2]) * 0.25
			"tick": v = sin(TAU * 2100.0 * s) * exp(-140.0 * s)
			"thud": v = sin(TAU * (45.0 + 40.0 * exp(-20.0 * s)) * s) * exp(-12.0 * s)
		v *= minf(1.0, (length - s) * 100.0)  # no click at the end
		data.encode_s16(i * 2, int(clampf(v, -1, 1) * 32000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream
