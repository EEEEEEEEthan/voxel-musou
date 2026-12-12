extends Node

# 只合成一次短采样，变调、叠音和重采样交给音频线程。音量跟随默认 Master。
const RATE := 22050
const D4 := 293.6648
const REST := -99

# 以 D 为羽，旋律只用 D F G A C。每行两小节，数字是相对 D 的半音数。
const CAMP := [
	7, REST, REST, 5, 3, REST, 0, REST,  -2, REST, REST, 0, 3, REST, REST, REST,
	5, REST, 7, REST, 10, REST, 7, 5,  7, REST, REST, REST, REST, REST, REST, REST,
	12, REST, REST, 10, 7, REST, 5, 7,  3, REST, REST, 5, 0, REST, REST, REST,
	-2, REST, 0, 3, 5, REST, 3, -2,  0, REST, REST, REST, REST, REST, REST, REST,
]
const CHARGE := [
	0, 0, 7, REST, 5, 3, 0, REST,  3, 5, 7, REST, 10, REST, 7, 5,
	7, REST, 12, 10, 7, REST, 5, 3,  5, REST, REST, 3, 0, REST, -2, REST,
	0, 3, 7, REST, 10, 7, 12, REST,  15, REST, 12, 10, 12, REST, 7, REST,
	10, 7, 5, 3, 5, REST, 7, 5,  0, REST, REST, REST, REST, REST, REST, REST,
]
# 按音阶级数移动琶音，转位后仍留在五声音阶内。
const SCALE := [-5, -2, 0, 3, 5, 7, 10, 12, 15, 17, 19]
const ROOTS := [2, 1, 4, 0, 2, 3, 1, 2]
const ARPEGGIO := [0, 3, 5, 3, 6, 5, 3, 5]
const DRUMS := [
	"D..d..D.r.d.D.r.", "D...r.ddD..dR.r.", "D.d...D.r.d.D.d.", "D..dR.r.D.drR.rr",
	"D.d.D..dr.d.D.r.", "D..dR.ddD.d.R.r.", "D.d.D.d.R.d.D.dd", "D...D...D.d.rRrR",
]

var _bank: Dictionary[String, AudioStreamWAV] = {}
var _rng := RandomNumberGenerator.new()
var _music: AudioStreamPlaybackPolyphonic
var _effects: AudioStreamPlaybackPolyphonic
var _combat := false
var _step := 0
var _until_step := 0.0
var _cooldowns: Dictionary[String, float] = {}


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_rng.seed = 317
	_instruments()
	_impacts()
	_music = _voices(32, -3.0)
	_effects = _voices(24, -4.0)


func silence() -> void:
	set_process(false)
	for player in get_children():
		player.stop()
	_music = null
	_effects = null


func _voices(count: int, db: float) -> AudioStreamPlaybackPolyphonic:
	var player := AudioStreamPlayer.new()
	var stream := AudioStreamPolyphonic.new()
	stream.polyphony = count
	player.stream = stream
	player.volume_db = db
	add_child(player)
	player.play()
	return player.get_stream_playback()


func battle(active: bool) -> void:
	if active == _combat:
		return
	# 保留上一句的自然余音，下一帧从新曲的强拍进入。
	_combat = active
	_step = 0
	_until_step = 0.0


func _process(delta: float) -> void:
	# 只按游戏帧推进十六分音符，录制影片时与 --fixed-fps 同步。
	for event in _cooldowns:
		_cooldowns[event] -= delta
	_until_step -= delta
	while _until_step <= 0.0:
		_beat()
		_step = (_step + 1) % 256
		_until_step += 15.0 / (132.0 if _combat else 76.0)


func _beat() -> void:
	var bar := (_step >> 4) % 8
	var tick := _step % 16
	var reply := _step >= 128
	var degree: int = ROOTS[bar]
	var root: int = SCALE[degree]
	if tick == 0:
		_note("strings", root, -17.0)
		if bar == 0 or (_combat and bar == 4):
			_note("gong", 0, -16.0 if _combat else -21.0)
	if _combat:
		match DRUMS[bar][tick]:
			"D": _note("drum", 0, -9.0)
			"d": _note("drum", 5, -15.0)
			"R": _note("rim", 0, -13.0)
			"r": _note("rim", 3, -19.0)
		if tick == 8:
			_note("strings", root + 12, -21.0)
	elif tick == 0 or (tick == 10 and bar % 2 == 0):
		_note("drum", -3, -17.0 if tick == 0 else -22.0)
	if tick % 2 != 0:
		return
	var pos := tick >> 1
	if _combat or pos in [0, 2, 3, 6]:
		_note("lute", SCALE[degree + ARPEGGIO[pos]] - 12, -18.0 if pos % 2 == 0 else -22.0)
	var melody := CHARGE if _combat else CAMP
	var pitch: int = melody[bar * 8 + pos]
	if pitch != REST:
		if _combat:
			_note("lute", pitch, -13.0)
			if pos % 2 == 0:
				_note("reed" if reply else "strings", pitch + (0 if reply else 12), -19.0)
		else:
			_note("reed" if not reply else "lute", pitch, -15.0)


func _note(sample: String, pitch: int, db: float) -> void:
	_music.play_stream(_bank[sample], 0.0, db, pow(2.0, pitch / 12.0))


func fx(event: String) -> void:
	# 群攻时同一帧可有数十次命中；合并密集同类声，给格挡和必杀留出声部。
	if _effects == null or _cooldowns.get(event, 0.0) > 0.0:
		return
	_cooldowns[event] = 0.055
	var p := _rng.randf_range(0.93, 1.07)
	match event:
		"ui": _play("lute", -10, 2.0)
		"light": _play("swing", -6, p * 1.25)
		"heavy":
			_play("swing", -4, p * 0.72)
			_play("drum", -7, 0.85)
		"hit":
			_play("impact", -4, p)
			_cooldowns[event] = 0.075
		"parry":
			_play("clang", -5, 1.34)
			_play("rim", -7, 1.1)
		"dodge": _play("wind", -7, p * 1.2)
		"musou":
			_play("gong", -5, 1.12)
			_play("drum", -5, 0.88)
			_play("swing", -6, 0.46)
		"kill":
			# 命中和击破往往同帧到达，低频冲击只需一次。
			if _cooldowns.get("hit", 0.0) <= 0.0:
				_play("impact", -7, 0.68 * p)
				_cooldowns["hit"] = 0.055
			_play("lute", -13, 1.5)
			_cooldowns[event] = 0.14
		"win", "lose":
			_play(event, -6)
			_play("gong", -12, 1.0 if event == "win" else 0.74)
		"hurt": _play("impact", -4, 0.57 * p)
		"block": _play("clang", -7, 0.78 * p)
		"bow":
			_play("twang", -6, p)
			_play("wind", -11, 1.8)


func _play(sample: String, db: float, pitch := 1.0) -> void:
	_effects.play_stream(_bank[sample], 0.0, db, pitch)


# 干声使用单声道；长音以左右不同的早期反射制造空间感。
func _save(key: String, pcm: PackedFloat32Array, wide := false) -> void:
	var data := PackedByteArray()
	var stride := 4 if wide else 2
	data.resize(pcm.size() * stride)
	for i in pcm.size():
		var fade := minf(1.0, (pcm.size() - i) / 480.0)
		var l := pcm[i]
		var r := l
		if wide:
			if i >= 1741:
				l += 0.21 * pcm[i - 1741]
			if i >= 2609:
				r += 0.19 * pcm[i - 2609]
			data.encode_s16(i * stride + 2, int(clampf(r, -1.0, 1.0) * 32767 * fade))
		data.encode_s16(i * stride, int(clampf(l, -1.0, 1.0) * 32767 * fade))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = wide
	wav.data = data
	_bank[key] = wav


func _instruments() -> void:
	var pcm := PackedFloat32Array()
	pcm.resize(int(RATE * 1.25))
	for i in pcm.size():
		var t := float(i) / RATE
		var a := TAU * D4 * t
		var pick := sin(a * 2.01) * 0.31 + sin(a * 3.015) * 0.23 + sin(a * 6.09) * 0.14
		pcm[i] = (0.51 * sin(a) + pick * exp(-5 * t)) * exp(-3.8 * t) * minf(1, t * 600)
	_save("lute", pcm, true)
	for i in pcm.size():
		var t := float(i) / RATE
		var a := TAU * D4 * t + sin(32 * t) * 0.36 + 0.95 * exp(-45 * t)
		var breath := _rng.randf_range(-0.04, 0.04) * exp(-8 * t)
		pcm[i] = (0.55 * sin(a) + 0.17 * sin(2 * a) + 0.09 * sin(3 * a) + breath) * minf(1, t * 16) * exp(-2.65 * t)
	_save("reed", pcm, true)
	pcm.resize(RATE * 2)
	for i in pcm.size():
		var t := float(i) / RATE
		var a := TAU * D4 * 0.5 * t
		var low := sin(a * 0.5) * 0.31 + sin(a) * 0.25 + sin(a * 1.008) * 0.17
		var bow := sin(a * 2.008) * 0.13 + sin(a * 3.01) * 0.1 + sin(a * 3.99) * 0.08
		pcm[i] = (low + bow) * minf(1, t * 12) * exp(-1.75 * t)
	_save("strings", pcm, true)
	# 结算短句也预混成采样，切换场景或曲速不会打断琶音。
	for key in ["win", "lose"]:
		pcm.fill(0.0)
		var notes := [0, 7, 12, 15, 19] if key == "win" else [3, 0, -5, -7, -12]
		for n in notes.size():
			var start := int(RATE * n * (0.115 if key == "win" else 0.19))
			var freq := TAU * D4 * pow(2.0, notes[n] / 12.0)
			for i in pcm.size() - start:
				var t := float(i) / RATE
				var a := freq * t
				pcm[start + i] += (sin(a) * 0.37 + sin(2.005 * a) * 0.15) * exp(-3.5 * t) * minf(1.0, t * 90)
		_save(key, pcm, true)


func _impacts() -> void:
	var pcm := PackedFloat32Array()
	# 下坠的鼓皮基频、短促的鼓槌噪声和不谐和金属泛音。
	for key in ["drum", "rim", "impact", "gong", "clang", "twang", "swing", "wind"]:
		var length := 2.35 if key == "gong" else (0.85 if key in ["drum", "clang"] else 0.4)
		pcm.resize(int(RATE * length))
		var low := 0.0
		var mid := 0.0
		for i in pcm.size():
			var t := float(i) / RATE
			var a := TAU * t
			var noise := _rng.randf_range(-1, 1)
			low += (noise - low) * 0.08
			mid += (noise - mid) * 0.46
			match key:
				"drum":
					var skin := sin(71 * a - 8.0 * exp(-45 * t)) * 0.73 + sin(119 * a) * 0.19
					pcm[i] = skin * exp(-6 * t) + mid * 0.57 * exp(-46 * t)
				"rim":
					pcm[i] = (0.5 * sin(202 * a) + 0.35 * sin(467 * a) + mid * 0.65) * exp(-18 * t)
				"impact":
					var thump := sin(98 * a - 15 * exp(-58 * t)) * exp(-16 * t)
					pcm[i] = 0.8 * thump + (noise * 0.55 + mid) * exp(-38 * t)
				"gong":
					var mode := 146 * a + 4 * exp(-6 * t)
					var ring := sin(mode) + sin(mode * 1.474) * 0.7 + sin(mode * 2.53) * 0.49
					pcm[i] = 0.34 * ring * exp(-1.55 * t) + (sin(mode * 6.89) * 0.2 + mid * 0.5) * exp(-8 * t)
				"clang":
					var metal := sin(a * 742) * 0.37 + sin(a * 1172) * 0.31 + sin(a * 1987) * 0.18
					pcm[i] = metal * exp(-6 * t) + noise * 0.68 * exp(-65 * t)
				"twang":
					var string := 387 * a - 9 * exp(-30 * t)
					pcm[i] = (sin(string) * 0.46 + sin(string * 2.1) * 0.25 + mid * 0.5) * exp(-14 * t)
				"swing", "wind":
					var swell := minf(1.0, t * 9) * exp(-14 * maxf(0.0, t - 0.11))
					var air := (mid - low) * 0.87 if key == "swing" else low * 1.6
					pcm[i] = (air + 0.16 * sin(a * (540 - 810 * t))) * swell
			pcm[i] *= minf(1.0, t * 1100)
		_save(key, pcm, key == "gong")
