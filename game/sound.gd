class_name Sound
extends Node
## v5.2's sounds, made from the same recipe (no sound files): three voices (triangle, sine, square) and a band-passed
## noise, each sound a few envelope ramps. Here every one-shot is rendered once at start into a short buffer, and the
## quiet "line-out" tone (rises as the line grows) is a looping sine whose pitch and level follow the line.
## As in v5.2, a new sound on a voice cuts the one still playing there.

const RATE := 44100
const MASTER := 0.25
const PENTA := [0, 2, 4, 7, 9, 12, 14, 16, 19]
const LOOP_HZ := 220.0

var on := true
var bufs := {}
var v0: AudioStreamPlayer      # triangle voice: pops, the "good" jingle
var v2: AudioStreamPlayer      # square voice + noise: crunch, death
var tl: AudioStreamPlayer      # the line-out tone
var tl_g := 0.0
var tl_f := 170.0
var urs := 12345


func _ready() -> void:
	v0 = AudioStreamPlayer.new(); add_child(v0)
	v2 = AudioStreamPlayer.new(); add_child(v2)
	tl = AudioStreamPlayer.new(); add_child(tl)
	for c in range(1, 10):
		var f := pop_freq(c)
		bufs["pop%d" % c] = render([["tone", 0, f, f * 1.5, 0.1, 0.5, 0.0]], 0.12)
	bufs["crunch"] = render([["hiss", 900.0, 0.05, 0.9, 0.0], ["hiss", 1500.0, 0.04, 0.7, 0.06], ["hiss", 650.0, 0.08, 0.8, 0.11],
		["tone", 2, 150.0, 60.0, 0.16, 0.16, 0.0]], 0.2)
	bufs["death"] = render([["tone", 2, 330.0, 70.0, 0.34, 0.2, 0.0], ["hiss", 500.0, 0.2, 0.5, 0.0]], 0.36)
	bufs["good"] = render([["tone", 0, 523.0, 523.0, 0.09, 0.4, 0.0], ["tone", 0, 659.0, 659.0, 0.09, 0.4, 0.09],
		["tone", 0, 784.0, 1046.0, 0.2, 0.45, 0.18]], 0.4)
	# one second of a 220 Hz sine loops seamlessly (220 whole cycles)
	var data := PackedByteArray(); data.resize(RATE * 2)
	for i in RATE:
		data.encode_s16(i * 2, int(sin(TAU * LOOP_HZ * i / RATE) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = RATE; w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_begin = 0; w.loop_end = RATE
	tl.stream = w


func urnd() -> float:
	urs = (urs * 1664525 + 1013904223) & 0xffffffff
	return urs / 4294967296.0


static func pop_freq(combo: int) -> float:
	var k := 0 if combo < 1 else (8 if combo > 9 else combo - 1)
	return 392.0 * pow(2.0, PENTA[k] / 12.0)


## v5.2 trailFreq
static func trail_freq(len: float) -> float:
	return 170.0 + 330.0 * minf(1.0, len / 260.0)


## mixes the parts of one sound: ["tone", voice, f0, f1, dur, vol, delay] (WebAudio's tone(): 8 ms rise, exponential
## fall to 0.0001 at dur, frequency gliding exponentially f0 -> f1) and ["hiss", freq, dur, vol, delay] (white noise
## through a band-pass of Q 0.9, 6 ms rise, exponential fall)
func render(parts: Array, total: float) -> AudioStreamWAV:
	var n := int(total * RATE)
	var mix := PackedFloat32Array(); mix.resize(n)
	for p in parts:
		if p[0] == "tone":
			var voice: int = p[1]
			var f0: float = p[2]; var f1: float = p[3]; var dur: float = p[4]; var vol: float = p[5]; var d0: float = p[6]
			var ph := 0.0
			var s0 := int(d0 * RATE)
			for i in range(s0, mini(n, s0 + int((dur + 0.004) * RATE))):
				var t := (i - s0) / float(RATE)
				var f := f0 if f1 == f0 else f0 * pow(f1 / f0, minf(1.0, t / dur))
				ph = fmod(ph + f / RATE, 1.0)
				var wv := 0.0
				if voice == 0: wv = 4.0 * absf(ph - 0.5) - 1.0     # triangle
				elif voice == 1: wv = sin(TAU * ph)
				else: wv = 1.0 if ph < 0.5 else -1.0                # square
				mix[i] += wv * env(t, 0.008, dur, vol)
		else:
			var freq: float = p[1]; var dur2: float = p[2]; var vol2: float = p[3]; var d1: float = p[4]
			var w0 := TAU * freq / RATE
			var al := sin(w0) / (2.0 * 0.9)
			var a0 := 1.0 + al
			var b0 := al / a0; var b2 := -al / a0; var a1 := -2.0 * cos(w0) / a0; var a2 := (1.0 - al) / a0
			var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
			var s1 := int(d1 * RATE)
			for i in range(s1, mini(n, s1 + int((dur2 + 0.004) * RATE))):
				var x := urnd() * 2.0 - 1.0
				var y := b0 * x + b2 * x2 - a1 * y1 - a2 * y2
				x2 = x1; x1 = x; y2 = y1; y1 = y
				mix[i] += y * env((i - s1) / float(RATE), 0.006, dur2, vol2)
	var data := PackedByteArray(); data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(mix[i] * MASTER, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = RATE; w.data = data
	return w


static func env(t: float, rise: float, dur: float, vol: float) -> float:
	if t < rise: return 0.0001 + (vol - 0.0001) * t / rise
	if t < dur: return vol * pow(0.0001 / vol, (t - rise) / (dur - rise))
	return 0.0


func play(name: String, arg: int) -> void:
	if not on:
		return
	var key := ("pop%d" % clampi(arg, 1, 9)) if name == "pop" else name
	if not bufs.has(key):
		return
	var pl := v0 if (name == "pop" or name == "good") else v2
	pl.stream = bufs[key]
	pl.play()


## once a frame: the line-out tone glides toward the line's pitch while the head is out (v5.2 audioTick)
func trail_tick(out: bool, len: float, dt: float) -> void:
	var want := 0.11 if (out and on) else 0.0
	if want == 0.0 and tl_g <= 0.0005 and not tl.playing:
		return
	tl_f += (trail_freq(len) - tl_f) * (1.0 - exp(-dt / 0.12)) if out else 0.0
	tl_g += (want - tl_g) * (1.0 - exp(-dt / (0.25 if want > 0.0 else 0.04)))
	if want == 0.0 and tl_g < 0.0005:
		tl_g = 0.0; tl.stop()
		return
	if not tl.playing:
		tl_f = trail_freq(len); tl.play()
	tl.pitch_scale = tl_f / LOOP_HZ
	tl.volume_db = linear_to_db(tl_g * MASTER)


## cut the line-out tone at once (pause, death, sound off)
func trail_cut() -> void:
	tl_g = 0.0
	tl.stop()
