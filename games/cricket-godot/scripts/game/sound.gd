class_name Sound
extends Node
## Recorded crowd and bat sounds (CC0), a few effects synthesised at start-up, and optional spoken commentary.

const FILES := ["hit1", "hit2", "hit3", "hit4", "edge", "tap", "stumps", "crowd", "murmur", "roar", "cheer", "wave"]
const RATE := 22050

var voice := false
var on := true
var _s := {}
var _pool: Array[AudioStreamPlayer] = []
var _bed := {}
var _ex := 0.1
var _voice_id := ""

func _ready() -> void:
	for b in ["Sfx", "Crowd"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for f in FILES:
		_s[f] = load("res://assets/sound/%s.mp3" % f)
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for b in ["murmur", "crowd"]:
		var p := AudioStreamPlayer.new()
		_s[b].loop = true
		p.stream = _s[b]
		p.bus = "Crowd"
		p.volume_db = -60.0
		add_child(p)
		p.play(randf() * 8.0)
		_bed[b] = [p, 0.5 if b == "murmur" else 0.0]
	WorkerThreadPool.add_task(_synthesise)

func levels(sfx: float, crowd: float, enabled: bool) -> void:
	on = enabled
	for q in [["Sfx", sfx], ["Crowd", crowd]]:
		var i := AudioServer.get_bus_index(q[0])
		AudioServer.set_bus_mute(i, not enabled or q[1] < 0.01)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.001, q[1])))

func _process(dt: float) -> void:
	for b in _bed:
		var q: Array = _bed[b]
		var want := minf(0.9, _ex * 0.95) if b == "crowd" else 0.55 - _ex * 0.2
		q[1] += (want - q[1]) * minf(1.0, dt * (6.0 if want > q[1] else 0.9))
		q[0].volume_db = linear_to_db(maxf(0.001, q[1]))

func excite(e: float) -> void:
	_ex = e

func play(name: String, vol := 1.0, pitch := 1.0, bus := "Sfx", fade := 0.0, delay := 0.0) -> void:
	if not on or not _s.has(name):
		return
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(play.bind(name, vol, pitch, bus, fade))
		return
	var p := _pool[0]
	for q in _pool:
		if not q.playing:
			p = q
			break
	_pool.erase(p)
	_pool.append(p)
	if p.has_meta("tw") and is_instance_valid(p.get_meta("tw")):
		p.get_meta("tw").kill()
	p.stream = _s[name]
	p.bus = bus
	p.volume_db = linear_to_db(vol)
	p.pitch_scale = pitch
	p.play()
	if fade > 0.0:
		var t := create_tween()
		t.tween_interval(fade)
		t.tween_property(p, "volume_db", -50.0, fade * 0.8)
		t.tween_callback(p.stop)
		p.set_meta("tw", t)

# ------------------------------------------------------------ synthesised effects
## Each entry: length, then tones [from Hz, to Hz, seconds, volume, delay] and noises [seconds, volume, centre Hz, delay].
const RECIPES := {
	"nick": [0.06, [[1900, 900, 0.05, 0.08, 0.0]], []],
	"bounce": [0.09, [[130, 60, 0.07, 0.2, 0.0]], [[0.07, 0.35, 320, 0.0]]],
	"pad": [0.12, [[150, 70, 0.10, 0.35, 0.0]], [[0.09, 0.6, 240, 0.0]]],
	"glove": [0.09, [[180, 90, 0.06, 0.22, 0.0]], [[0.07, 0.45, 700, 0.0]]],
	"ping": [0.13, [[900, 420, 0.12, 0.12, 0.0]], []],
	"swish": [0.17, [], [[0.16, 0.2, 900, 0.0]]],
	"gasp": [0.75, [], [[0.7, 0.3, 620, 0.0], [0.5, 0.2, 1100, 0.06]]],
	"bang": [1.3, [[70, 38, 0.4, 0.35, 0.15]], [[0.5, 0.35, 130, 0.15], [0.9, 0.08, 2600, 0.3]]],
	"ui": [0.06, [[620, 780, 0.05, 0.08, 0.0]], []],
	"good": [0.12, [[760, 1140, 0.10, 0.08, 0.0]], []],
	"coin": [0.3, [[1900, 1500, 0.25, 0.12, 0.0]], []],
	"appeal": [1.1, [[210, 315, 0.85, 0.05, 0.0], [255, 380, 0.85, 0.05, 0.05], [300, 440, 0.8, 0.045, 0.09], [505, 640, 0.7, 0.025, 0.03], [620, 800, 0.7, 0.02, 0.08]], [[0.8, 0.12, 1500, 0.0]]],
}

func _synthesise() -> void:
	for name in RECIPES:
		var q: Array = RECIPES[name]
		var n := int(q[0] * RATE)
		var a := PackedFloat32Array()
		a.resize(n)
		for t in q[1]:
			var ph := 0.0
			var at := int(t[4] * RATE)
			var m := int(t[2] * RATE)
			for i in mini(m, n - at):
				var u := float(i) / m
				ph += t[0] * pow(float(t[1]) / t[0], u) / RATE
				var env: float = t[3] * minf(1.0, i / (0.008 * RATE)) * pow(0.004, u)
				a[at + i] += (sin(ph * TAU) + 0.3 * sin(ph * TAU * 2.0)) * env
		for t in q[2]:
			var w: float = TAU * t[2] / RATE
			var damp := 0.6
			var y1 := 0.0
			var y2 := 0.0
			var at := int(t[3] * RATE)
			var m := int(t[0] * RATE)
			for i in mini(m, n - at): # a simple resonant band-pass over white noise
				y1 += w * (randf() * 2.0 - 1.0 - y2 - damp * y1)
				y2 += w * y1
				a[at + i] += y1 * t[1] * pow(0.004, float(i) / m) * minf(1.0, i / 40.0)
		var b := PackedByteArray()
		b.resize(n * 2)
		for i in n:
			b.encode_s16(i * 2, int(clampf(a[i], -1.0, 1.0) * 32000.0))
		var s := AudioStreamWAV.new()
		s.format = AudioStreamWAV.FORMAT_16_BITS
		s.mix_rate = RATE
		s.data = b
		_add.call_deferred(name, s)

func _add(name: String, s: AudioStream) -> void:
	_s[name] = s

# ------------------------------------------------------------ match events
func hit(q: float, defence: bool) -> void:
	if defence:
		play("tap", 0.8, randf_range(0.95, 1.05))
	play((["hit1", "hit3"] if q > 0.72 else ["hit2", "hit4"]).pick_random(), 0.45 if defence else 0.5 + 0.5 * q, randf_range(0.94, 1.04) + (-0.04 if q > 0.85 else 0.04))

func edge() -> void:
	play("edge", 1.0, randf_range(1.0, 1.1))
	play("nick")

func stumps() -> void:
	play("stumps", 1.1)
	play("ping")

func four() -> void:
	play("cheer", 0.95, 1.0, "Crowd", 3.5)

func six() -> void:
	play("roar", 1.1, 1.0, "Crowd", 5.5)

func wicket(home: bool) -> void:
	play("roar" if home else "cheer", 1.05, 1.0, "Crowd", 5.0)

func big() -> void:
	play("roar", 1.2, 1.0, "Crowd")
	play("wave", 0.8, 1.0, "Crowd", 5.0, 2.5)

func gasp() -> void:
	play("gasp", 1.0, 1.0, "Crowd")

func ui() -> void:
	play("ui")

func say(text: String, urgent := false) -> void:
	if not voice or not on or not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	if _voice_id == "":
		var v := DisplayServer.tts_get_voices_for_language("en")
		if v.is_empty():
			return
		_voice_id = v[0]
	if urgent:
		DisplayServer.tts_stop()
	elif DisplayServer.tts_is_speaking():
		return
	DisplayServer.tts_speak(text, _voice_id, 95, 1.12 if urgent else 1.0, 1.18 if urgent else 1.05)
