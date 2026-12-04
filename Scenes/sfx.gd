extends Node
# noises. autoloaded as "Sfx"
# all placeholder kenney sounds, swap em in placeholders/sfx

const NAMES: Array[String] = [
	"shoot", "break", "hit", "relic", "buy", "deny", "click",
	"open", "close", "boom", "zap", "win", "ending",
]
const VOICES := 10

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _last: Dictionary = {}
var _next: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for sound in NAMES:
		_streams[sound] = load("res://placeholders/sfx/%s.wav" % sound)
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)

# gap = dont replay the same sound for this many ms or 30 fireballs will blow your ears off
func play(sound: String, volume_db: float = 0.0, pitch_wobble: float = 0.08, gap: int = 60) -> void:
	if not _streams.has(sound):
		return
	var now: int = Time.get_ticks_msec()
	if now - int(_last.get(sound, -100000)) < gap:
		return
	_last[sound] = now
	var player := _players[_next]
	_next = (_next + 1) % VOICES
	player.stream = _streams[sound]
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_wobble, pitch_wobble)
	player.play()
