extends RefCounted
## Builds every sound sample by sample. render() is pure apart from its own RNG, so it can run on worker threads.

const RATE := 22050
const DT := 1.0 / RATE

## Sound name -> [variants, peak]. Loops use the same table and are listed in LOOPS.
const SOUNDS := {
	"ui": [2, 0.32], "step": [4, 0.4], "pickup": [3, 0.45], "chop": [3, 0.8], "stone": [3, 0.7],
	"whoosh": [2, 0.5], "hit": [3, 0.8], "hurt": [3, 0.7], "eat": [2, 0.5], "drink": [2, 0.55],
	"splash": [2, 0.7], "craft": [2, 0.6], "ignite": [1, 0.75], "fire_out": [1, 0.65], "fuel": [2, 0.65],
	"sizzle": [1, 0.45], "growl": [3, 0.8], "roar": [2, 0.9], "howl": [2, 0.7], "trumpet": [2, 0.85],
	"tree_fall": [1, 0.9], "death": [1, 0.8], "step_snow": [4, 0.4], "step_water": [3, 0.4],
	"bird": [8, 0.5], "crow": [2, 0.55], "owl": [2, 0.5],
	"loop_fire": [1, 0.7], "loop_river": [1, 0.6], "loop_wind": [1, 0.6], "loop_blizzard": [1, 0.6],
	"loop_crickets": [1, 0.45], "loop_drums": [1, 0.8],
}
const LOOPS: Array[String] = ["loop_fire", "loop_river", "loop_wind", "loop_blizzard", "loop_crickets", "loop_drums"]

var _rng := RandomNumberGenerator.new()

static func render_stream(sound: String, variant: int) -> AudioStreamWAV:
	var maker := new()
	var buf: PackedFloat32Array = maker.render(sound, variant)
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	if sound in LOOPS:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = buf.size()
	return wav

func render(sound: String, variant: int) -> PackedFloat32Array:
	_rng.seed = hash(sound) + variant * 7919
	var buf: PackedFloat32Array = call("_" + sound, variant)
	_remove_dc(buf)
	if not sound in LOOPS:
		_fade_edges(buf, 0.0015, 0.03)
	_normalize(buf, SOUNDS[sound][1])
	return buf

# --- building blocks ---

func _silence(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b

func _noise(seconds: float) -> PackedFloat32Array:
	var b := _silence(seconds)
	for i in b.size():
		b[i] = _rng.randf() * 2.0 - 1.0
	return b

## Zero-delay state variable filter; mode 0 low, 1 band (unity at the peak), 2 high. Cutoff glides exponentially f0 -> f1.
func _filter(b: PackedFloat32Array, mode: int, f0: float, f1 := -1.0, q := 0.7) -> void:
	if f1 < 0.0:
		f1 = f0
	var k := 1.0 / q
	var ic1 := 0.0
	var ic2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var a3 := 0.0
	var n := b.size()
	for i in n:
		if i & 63 == 0:
			var g := tan(PI * minf(f0 * pow(f1 / f0, float(i) / n), RATE * 0.45) * DT)
			a1 = 1.0 / (1.0 + g * (g + k))
			a2 = g * a1
			a3 = g * a2
		var v0 := b[i]
		var v3 := v0 - ic2
		var v1 := a1 * ic1 + a2 * v3
		var v2 := ic2 + a2 * ic1 + a3 * v3
		ic1 = 2.0 * v1 - ic1
		ic2 = 2.0 * v2 - ic2
		if mode == 0:
			b[i] = v2
		elif mode == 1:
			b[i] = v1 * k
		else:
			b[i] = v0 - k * v1 - v2

## Band filter whose centre follows a curve of [time 0..1, Hz] points.
func _band_curve(b: PackedFloat32Array, points: Array, q: float) -> void:
	var k := 1.0 / q
	var ic1 := 0.0
	var ic2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var n := b.size()
	for i in n:
		if i & 63 == 0:
			var g := tan(PI * _curve(points, float(i) / n) * DT)
			a1 = 1.0 / (1.0 + g * (g + k))
			a2 = g * a1
		var v3 := b[i] - ic2
		var v1 := a1 * ic1 + a2 * v3
		ic2 += 2.0 * (a2 * ic1 + (a2 * a2 / a1) * v3)
		ic1 = 2.0 * v1 - ic1
		b[i] = v1 * k

func _curve(points: Array, t: float) -> float:
	for i in range(1, points.size()):
		var x1: float = points[i][0]
		if t <= x1:
			var x0: float = points[i - 1][0]
			var y0: float = points[i - 1][1]
			var y1: float = points[i][1]
			return lerpf(y0, y1, smoothstep(0.0, 1.0, (t - x0) / maxf(x1 - x0, 0.00001)))
	return points[-1][1]

func _shape(b: PackedFloat32Array, points: Array) -> void:
	var n := b.size()
	var gain := _curve(points, 0.0)
	var step := 0.0
	for i in n:
		if i & 31 == 0:
			step = (_curve(points, minf(1.0, float(i + 32) / n)) - gain) / 32.0
		b[i] *= gain
		gain += step

## Fast attack, exponential decay; decay is the time to fall by 60 dB.
func _decay(b: PackedFloat32Array, attack: float, decay: float) -> void:
	var m := exp(-6.9 * DT / decay)
	var e := 1.0
	var a := int(attack * RATE)
	for i in b.size():
		if i < a:
			b[i] *= float(i) / a
		else:
			b[i] *= e
			e *= m

func _mix(dst: PackedFloat32Array, src: PackedFloat32Array, at := 0.0, gain := 1.0, wrap := false) -> void:
	var o := int(at * RATE)
	var n := dst.size()
	if wrap:
		for i in src.size():
			dst[(o + i) % n] += src[i] * gain
	else:
		for i in mini(src.size(), n - o):
			dst[o + i] += src[i] * gain

## A struck body: sum of damped resonances [Hz, decay seconds (-60 dB), gain].
func _modes(dst: PackedFloat32Array, at: float, modes: Array, gain := 1.0, detune := 1.0, wrap := false) -> void:
	var n := dst.size()
	var o := int(at * RATE)
	for m in modes:
		var w: float = TAU * float(m[0]) * detune * DT
		var r := exp(-6.9 * DT / float(m[1]))
		var c := 2.0 * r * cos(w)
		var r2 := r * r
		var y1 := 0.0
		var y2: float = -sin(w) * float(m[2]) * gain / r
		var count := int(float(m[1]) * 1.2 * RATE)
		if not wrap:
			count = mini(count, n - o)
		for i in count:
			var y := c * y1 - r2 * y2
			y2 = y1
			y1 = y
			dst[(o + i) % n] += y

func _grain(dst: PackedFloat32Array, at: float, freq: float, q: float, decay: float, gain: float, wrap := false) -> void:
	var g := _noise(decay * 1.1)
	_filter(g, 1, freq, -1.0, q)
	_decay(g, 0.0004, decay)
	_mix(dst, g, at, gain, wrap)

func _thump(dst: PackedFloat32Array, at: float, f0: float, f1: float, decay: float, gain: float, wrap := false) -> void:
	var b := _silence(decay)
	var phase := 0.0
	for i in b.size():
		var t := i * DT
		phase += TAU * (f1 + (f0 - f1) * exp(-t * 14.0 / decay)) * DT
		b[i] = sin(phase)
	_decay(b, 0.002, decay)
	_mix(dst, b, at, gain, wrap)

## Glottal pulse train (flow derivative). pitch is a curve in Hz, rough adds cycle to cycle irregularity.
func _voice(seconds: float, pitch: Array, rough: float, breath: float) -> PackedFloat32Array:
	var b := _silence(seconds)
	var n := b.size()
	var phase := 0.0
	var inc := 0.0
	var amp := 1.0
	var wobble := 1.0
	for i in n:
		if i & 31 == 0:
			inc = _curve(pitch, float(i) / n) * wobble * DT
		phase += inc
		if phase >= 1.0:
			phase -= 1.0
			wobble = 1.0 + _rng.randf_range(-1.0, 1.0) * rough * 0.35
			amp = 1.0 - _rng.randf() * rough
		var v := 0.0
		if phase < 0.45:
			v = sin(phase * 6.98) * 0.5
		elif phase < 0.62:
			v = -sin((phase - 0.45) * 18.48)
		b[i] = v * amp + (_rng.randf() - 0.5) * breath * (1.0 if phase < 0.62 else 0.35)
	return b

## Parallel formants [Hz start, Hz end, q, gain].
func _formants(src: PackedFloat32Array, formants: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(src.size())
	for f in formants:
		var b := src.duplicate()
		_filter(b, 1, f[0], f[1], f[2])
		_mix(out, b, 0.0, f[3])
	return out

func _drive(b: PackedFloat32Array, amount: float) -> void:
	_normalize(b, 1.0)
	for i in b.size():
		b[i] = tanh(b[i] * amount)

## Cheap outdoor echo from a few filtered reflections.
func _echo(b: PackedFloat32Array, taps: Array, wrap := false) -> void:
	var dry := b.duplicate()
	_filter(dry, 0, 1800.0)
	for t in taps:
		_mix(b, dry, t[0], t[1], wrap)

## Folds the tail into the head with equal power so the noise bed has no seam.
func _seamless(b: PackedFloat32Array, fold: float) -> PackedFloat32Array:
	var f := int(fold * RATE)
	var n := b.size() - f
	var out := b.slice(0, n)
	for i in f:
		var t := float(i) / f * PI * 0.5
		out[i] = b[i] * sin(t) + b[n + i] * cos(t)
	return out

func _remove_dc(b: PackedFloat32Array) -> void:
	var sum := 0.0
	for v in b:
		sum += v
	sum /= maxi(1, b.size())
	for i in b.size():
		b[i] -= sum

func _fade_edges(b: PackedFloat32Array, a: float, z: float) -> void:
	var na := mini(int(a * RATE), b.size())
	for i in na:
		b[i] *= float(i) / na
	var nz := mini(int(z * RATE), b.size())
	for i in nz:
		b[b.size() - 1 - i] *= float(i) / nz

func _normalize(b: PackedFloat32Array, peak: float) -> void:
	var top := 0.0
	for v in b:
		top = maxf(top, absf(v))
	if top < 0.00001:
		return
	var g := peak / top
	for i in b.size():
		b[i] *= g

func _vary(amount: float) -> float:
	return 1.0 + _rng.randf_range(-amount, amount)

# --- hands, tools, body ---

func _ui(v: int) -> PackedFloat32Array:
	var b := _silence(0.12)
	_modes(b, 0.0, [[430, 0.06, 1.0], [1010, 0.035, 0.5], [1730, 0.02, 0.25]], 1.0, 1.0 + v * 0.12)
	_grain(b, 0.0, 1500, 1.0, 0.012, 0.6)
	return b

func _chop(_v: int) -> PackedFloat32Array:
	var b := _silence(0.42)
	var d := _vary(0.09)
	_grain(b, 0.0, 2300, 0.7, 0.03, 1.6)
	_modes(b, 0.001, [[172, 0.2, 1.0], [388, 0.14, 0.7], [655, 0.1, 0.5], [1120, 0.06, 0.35], [1840, 0.035, 0.2]], 1.0, d)
	_thump(b, 0.0, 150, 70, 0.16, 0.9)
	for i in 7:
		_grain(b, 0.012 + _rng.randf() * 0.09, _rng.randf_range(1400, 4200), 2.5, 0.018, _rng.randf_range(0.2, 0.7))
	return b

func _stone(_v: int) -> PackedFloat32Array:
	var b := _silence(0.3)
	var d := _vary(0.12)
	var modes := [[1240, 0.07, 0.6], [2170, 0.055, 1.0], [3380, 0.04, 0.7], [5150, 0.03, 0.4], [7300, 0.018, 0.25]]
	_grain(b, 0.0, 3400, 0.6, 0.02, 1.8)
	_modes(b, 0.0, modes, 0.8, d)
	_thump(b, 0.0, 260, 130, 0.05, 0.7)
	_grain(b, 0.055 + _rng.randf() * 0.03, 2700, 1.2, 0.02, 0.5)
	_modes(b, 0.09 + _rng.randf() * 0.04, modes, 0.18, d * 1.21)
	for i in 5:
		_grain(b, 0.05 + _rng.randf() * 0.18, _rng.randf_range(2500, 6000), 3.0, 0.012, 0.2)
	return b

func _pickup(_v: int) -> PackedFloat32Array:
	var b := _silence(0.26)
	_thump(b, 0.05, 210, 110, 0.07, 0.6)
	_modes(b, 0.052, [[520, 0.05, 0.25], [890, 0.035, 0.15]], 1.0, _vary(0.15))
	for i in 9:
		_grain(b, _rng.randf() * 0.16, _rng.randf_range(900, 3400), 1.3, 0.04, _rng.randf_range(0.2, 0.7))
	return b

func _craft(_v: int) -> PackedFloat32Array:
	var b := _silence(1.25)
	for t in [0.0, 0.23, 0.45]:
		_mix(b, _stone(0), t + _rng.randf() * 0.03, _rng.randf_range(0.6, 0.9))
	var rub := _noise(0.5)
	_band_curve(rub, [[0, 900], [0.25, 2300], [0.5, 1100], [0.75, 2500], [1, 1000]], 1.6)
	for i in rub.size():
		rub[i] *= 0.45 + 0.55 * absf(sin(i * DT * 95.0))
	_shape(rub, [[0, 0], [0.2, 1], [0.48, 0.15], [0.7, 1], [1, 0]])
	_mix(b, rub, 0.66, 1.6)
	return b

func _whoosh(v: int) -> PackedFloat32Array:
	var b := _noise(0.34 + v * 0.05)
	_band_curve(b, [[0, 320], [0.5, 1250 + v * 200], [1, 420]], 1.8)
	_shape(b, [[0, 0], [0.45, 1], [1, 0]])
	return b

func _hit(_v: int) -> PackedFloat32Array:
	var b := _silence(0.28)
	_thump(b, 0.0, 190 * _vary(0.12), 58, 0.2, 1.0)
	var flesh := _noise(0.14)
	_filter(flesh, 0, 1400, 320, 0.8)
	_decay(flesh, 0.001, 0.11)
	_mix(b, flesh, 0.0, 1.3)
	_grain(b, 0.004, 1700, 0.8, 0.02, 0.6)
	_grain(b, 0.03, 700, 1.0, 0.07, 0.5)
	return b

func _hurt(v: int) -> PackedFloat32Array:
	var f0: float = [128.0, 148.0, 116.0][v]
	var src := _voice(0.36 + v * 0.05, [[0, f0 * 1.05], [0.18, f0 * 1.35], [1, f0 * 0.72]], 0.16, 0.5)
	var b := _formants(src, [[690, 480, 6, 1.0], [1180, 960, 8, 0.6], [2450, 2300, 9, 0.28], [3300, 3200, 9, 0.12]])
	_shape(b, [[0, 0], [0.08, 1], [0.4, 0.75], [1, 0]])
	return b

func _chew(b: PackedFloat32Array, at: float, crisp: float) -> void:
	for i in 14:
		_grain(b, at + pow(_rng.randf(), 1.5) * 0.13, _rng.randf_range(700, 2600) * crisp, 1.8, 0.022, _rng.randf_range(0.2, 0.9))
	var wet := _noise(0.12)
	_filter(wet, 1, 420, 900, 2.5)
	_shape(wet, [[0, 0], [0.4, 1], [1, 0]])
	_mix(b, wet, at + 0.02, 0.7)

func _eat(v: int) -> PackedFloat32Array:
	var b := _silence(1.0)
	for i in 3:
		_chew(b, i * 0.29 + _rng.randf() * 0.03, [1.2, 0.95, 0.75][i] * (1.0 + v * 0.15))
	return b

func _bubble(dst: PackedFloat32Array, at: float, freq: float, rise: float, decay: float, gain: float, wrap := false) -> void:
	var b := _silence(decay)
	var phase := 0.0
	for i in b.size():
		phase += TAU * freq * (1.0 + rise * float(i) / b.size()) * DT
		b[i] = sin(phase)
	_decay(b, 0.003, decay)
	_mix(dst, b, at, gain, wrap)

func _drink(_v: int) -> PackedFloat32Array:
	var b := _silence(1.15)
	var slurp := _noise(0.3)
	_filter(slurp, 1, 1100, 2400, 2.0)
	_shape(slurp, [[0, 0], [0.5, 1], [1, 0]])
	_mix(b, slurp, 0.0, 0.5)
	for i in 3:
		var t := 0.3 + i * 0.27 + _rng.randf() * 0.03
		var gulp := _voice(0.1, [[0, 95], [1, 150]], 0.1, 0.8)
		_filter(gulp, 1, 260, 620, 5.0)
		_shape(gulp, [[0, 0], [0.3, 1], [1, 0]])
		_mix(b, gulp, t, 1.4)
		_bubble(b, t + 0.03, 310 * _vary(0.15), 0.9, 0.08, 0.55)
		_grain(b, t + 0.1, 1500, 2.0, 0.03, 0.3)
	return b

func _step(_v: int) -> PackedFloat32Array:
	var b := _silence(0.24)
	_thump(b, 0.0, 120, 62, 0.08, 0.6)
	var soil := _noise(0.12)
	_filter(soil, 0, 900, 380)
	_decay(soil, 0.006, 0.12)
	_mix(b, soil, 0.0, 0.9)
	for i in 10:
		_grain(b, _rng.randf() * 0.13, _rng.randf_range(1200, 4200), 1.6, 0.014, _rng.randf_range(0.08, 0.35))
	return b

func _step_snow(_v: int) -> PackedFloat32Array:
	var b := _silence(0.32)
	for i in 34:
		var t := _rng.randf()
		_grain(b, t * 0.2, lerpf(1500, 2900, t) * _vary(0.2), 2.6, 0.02, _rng.randf_range(0.2, 0.6) * sin(PI * clampf(t + 0.1, 0.0, 1.0)))
	var press := _noise(0.2)
	_filter(press, 1, 520, 760, 1.4)
	_shape(press, [[0, 0], [0.3, 1], [1, 0]])
	_mix(b, press, 0.0, 0.8)
	return b

func _step_water(_v: int) -> PackedFloat32Array:
	var b := _silence(0.42)
	var wash := _noise(0.36)
	_filter(wash, 1, 1500, 600, 0.8)
	_shape(wash, [[0, 0], [0.12, 1], [0.4, 0.4], [1, 0]])
	_mix(b, wash, 0.0, 1.0)
	for i in 6:
		_bubble(b, 0.05 + _rng.randf() * 0.25, _rng.randf_range(450, 1300), 0.8, 0.04, 0.22)
	return b

func _splash(_v: int) -> PackedFloat32Array:
	var b := _silence(1.3)
	_thump(b, 0.0, 170, 60, 0.18, 0.7)
	var body := _noise(0.55)
	_filter(body, 1, 1700, 480, 0.6)
	_decay(body, 0.012, 0.5)
	_mix(b, body, 0.0, 1.5)
	var spray := _noise(0.8)
	_filter(spray, 2, 2600)
	_shape(spray, [[0, 0], [0.12, 0.8], [0.3, 0.35], [1, 0]])
	_mix(b, spray, 0.03, 0.45)
	for i in 26:
		var t := 0.1 + pow(_rng.randf(), 1.4) * 0.95
		_bubble(b, t, _rng.randf_range(380, 1700), 0.7, _rng.randf_range(0.03, 0.08), 0.28 * (1.2 - t))
	return b

# --- fire and wood ---

func _crackles(b: PackedFloat32Array, from: float, to: float, count: int, gain: float, wrap := false) -> void:
	for i in count:
		var size := pow(_rng.randf(), 4.0)
		var t := _rng.randf_range(from, to)
		_grain(b, t, lerpf(4600, 1100, size) * _vary(0.35), 1.1, lerpf(0.004, 0.03, size), gain * lerpf(0.12, 1.0, size), wrap)
		if size > 0.5:
			_grain(b, t + _rng.randf_range(0.01, 0.04), 3300, 1.4, 0.006, gain * 0.4, wrap)

func _ignite(_v: int) -> PackedFloat32Array:
	var b := _silence(1.5)
	var body := _noise(1.3)
	_filter(body, 0, 160, 620, 0.9)
	_shape(body, [[0, 0], [0.22, 1], [0.45, 0.5], [1, 0]])
	_normalize(body, 0.9)
	for i in body.size():
		body[i] *= 0.8 + 0.2 * sin(i * DT * 71.0) * sin(i * DT * 23.0)
	_mix(b, body, 0.0)
	_crackles(b, 0.05, 1.3, 42, 0.6)
	return b

func _fire_out(_v: int) -> PackedFloat32Array:
	var b := _noise(2.0)
	_filter(b, 1, 4200, 1300, 0.5)
	_shape(b, [[0, 0], [0.04, 1], [0.25, 0.45], [1, 0]])
	_normalize(b, 0.7)
	for i in b.size():
		b[i] *= 0.75 + 0.25 * _rng.randf()
	_crackles(b, 0.1, 1.5, 12, 0.5)
	return b

func _fuel(_v: int) -> PackedFloat32Array:
	var b := _silence(0.9)
	var d := _vary(0.1)
	_modes(b, 0.0, [[210, 0.12, 1.0], [470, 0.08, 0.6], [810, 0.05, 0.35]], 0.8, d)
	_grain(b, 0.0, 1300, 0.8, 0.03, 0.8)
	_modes(b, 0.11, [[250, 0.09, 0.8], [560, 0.06, 0.5]], 0.5, d)
	_crackles(b, 0.05, 0.75, 34, 0.75)
	return b

func _sizzle(_v: int) -> PackedFloat32Array:
	var b := _noise(1.6)
	_filter(b, 2, 3200)
	_shape(b, [[0, 0], [0.06, 1], [0.5, 0.5], [1, 0]])
	_normalize(b, 0.35)
	for i in 60:
		_grain(b, _rng.randf() * 1.5, _rng.randf_range(2200, 6500), 2.0, 0.009, _rng.randf_range(0.1, 0.8))
	return b

func _tree_fall(_v: int) -> PackedFloat32Array:
	var b := _silence(3.4)
	var t := 0.0
	var gap := 0.075
	while t < 1.45:
		_modes(b, t, [[310, 0.07, 0.6], [640, 0.05, 0.5], [980, 0.04, 0.3], [1510, 0.03, 0.2]], _rng.randf_range(0.15, 0.4), 1.0 + t * 0.25)
		t += gap * _vary(0.3)
		gap *= 0.955
	for i in 9:
		_grain(b, 0.5 + _rng.randf() * 1.1, _rng.randf_range(1200, 3000), 1.0, 0.035, _rng.randf_range(0.3, 0.9))
	var rush := _noise(1.9)
	_filter(rush, 1, 700, 2300, 0.6)
	_shape(rush, [[0, 0], [0.55, 0.9], [0.62, 1], [1, 0]])
	_mix(b, rush, 0.75, 1.1)
	_thump(b, 1.85, 95, 34, 0.75, 2.0)
	_thump(b, 1.99, 80, 40, 0.4, 0.9)
	var crash := _noise(0.9)
	_filter(crash, 0, 1900, 260)
	_decay(crash, 0.004, 0.7)
	_mix(b, crash, 1.85, 1.6)
	for i in 26:
		var c := pow(_rng.randf(), 1.8)
		_grain(b, 1.85 + c * 1.1, _rng.randf_range(900, 3600), 1.4, 0.03, _rng.randf_range(0.2, 0.9) * (1.0 - c * 0.7))
	return b

# --- voices ---

func _growl(v: int) -> PackedFloat32Array:
	var f0: float = [58.0, 47.0, 68.0][v]
	var src := _voice(1.5 + v * 0.15, [[0, f0], [0.35, f0 * 1.3], [1, f0 * 0.85]], 0.55, 1.1)
	var b := _formants(src, [[250, 330, 3, 1.0], [620, 820, 4, 0.8], [1450, 1700, 5, 0.4], [2700, 2700, 5, 0.18]])
	_shape(b, [[0, 0], [0.15, 0.7], [0.4, 1], [0.7, 0.8], [1, 0]])
	_drive(b, 1.8)
	return b

func _roar(v: int) -> PackedFloat32Array:
	var k := 1.0 - v * 0.14
	var pitch := [[0, 95 * k], [0.2, 185 * k], [0.55, 160 * k], [1, 62 * k]]
	var src := _voice(2.3, pitch, 0.4, 1.5)
	var sub := _voice(2.3, [[0, 47 * k], [0.2, 92 * k], [0.55, 80 * k], [1, 31 * k]], 0.3, 0.3)
	_mix(src, sub, 0.0, 0.8)
	var b := _formants(src, [[330, 480, 3, 1.0], [760, 640, 3.5, 0.9], [1500, 1150, 4, 0.5], [2700, 2300, 4, 0.25]])
	_shape(b, [[0, 0], [0.12, 0.8], [0.3, 1], [0.6, 0.7], [1, 0]])
	_drive(b, 2.6)
	_shape(b, [[0, 0], [0.1, 1], [0.6, 0.85], [1, 0]])
	_filter(b, 0, 4200, 2200)
	b.resize(int(2.8 * RATE))
	_echo(b, [[0.21, 0.22], [0.4, 0.1]])
	return b

func _howl(v: int) -> PackedFloat32Array:
	var k := 1.0 + v * 0.16
	var seconds := 3.2 + v * 0.4
	var pitch := [[0, 290 * k], [0.16, 540 * k], [0.24, 610 * k], [0.65, 575 * k], [0.85, 480 * k], [1, 350 * k]]
	var b := _silence(seconds)
	var n := b.size()
	var phase := 0.0
	var drift := 0.0
	var f := 300.0
	for i in n:
		if i & 31 == 0:
			var t := float(i) / n
			drift = lerpf(drift, _rng.randf_range(-1, 1), 0.02)
			f = _curve(pitch, t) * (1.0 + 0.013 * sin(i * DT * 31.0) * smoothstep(0.3, 0.7, t) + drift * 0.03)
		phase += TAU * f * DT
		b[i] = sin(phase) + 0.42 * sin(2.0 * phase) + 0.17 * sin(3.0 * phase) + 0.06 * sin(4.0 * phase)
	var air := _noise(seconds)
	_filter(air, 1, 700, 900, 2.0)
	_mix(b, air, 0.0, 0.28)
	_shape(b, [[0, 0], [0.1, 0.6], [0.3, 1], [0.7, 0.85], [1, 0]])
	b.resize(n + int(0.9 * RATE))
	_echo(b, [[0.27, 0.3], [0.49, 0.2], [0.78, 0.11]])
	return b

func _trumpet(v: int) -> PackedFloat32Array:
	var k := 1.0 - v * 0.15
	var src := _voice(1.7, [[0, 240 * k], [0.12, 430 * k], [0.4, 560 * k], [0.7, 470 * k], [1, 260 * k]], 0.12, 0.7)
	var b := _formants(src, [[620, 760, 2.5, 1.0], [1350, 1650, 3, 0.9], [2600, 2900, 3, 0.6], [4100, 4100, 4, 0.25]])
	for i in b.size():
		b[i] *= 0.72 + 0.28 * sin(i * DT * TAU * 27.0)
	_shape(b, [[0, 0], [0.08, 0.9], [0.5, 1], [1, 0]])
	_drive(b, 3.0)
	_shape(b, [[0, 0], [0.05, 1], [0.75, 0.8], [1, 0]])
	b.resize(int(2.3 * RATE))
	_echo(b, [[0.24, 0.25], [0.5, 0.12]])
	return b

func _flute(b: PackedFloat32Array, at: float, seconds: float, freq: float, gain: float) -> void:
	var tone := _silence(seconds)
	var phase := 0.0
	for i in tone.size():
		var t := i * DT
		phase += TAU * freq * (1.0 - 0.05 * exp(-t * 22.0) + 0.006 * sin(t * 30.0) * minf(1.0, t * 2.0)) * DT
		tone[i] = sin(phase) + 0.16 * sin(2.0 * phase) + 0.09 * sin(3.0 * phase)
	var air := _noise(seconds)
	_filter(air, 1, freq * 1.9, -1.0, 2.0)
	_mix(tone, air, 0.0, 0.35)
	_shape(tone, [[0, 0], [0.1, 1], [0.6, 0.8], [1, 0]])
	_mix(b, tone, at, gain)

func _death(_v: int) -> PackedFloat32Array:
	var b := _silence(5.2)
	_drum(b, 0.0, 1.3)
	_drum(b, 0.42, 0.8)
	_flute(b, 0.75, 0.95, 440.0, 0.34)
	_flute(b, 1.6, 0.95, 392.0, 0.32)
	_flute(b, 2.45, 2.0, 293.7, 0.32)
	_drum(b, 2.45, 1.0)
	_drum(b, 3.7, 0.6)
	_echo(b, [[0.19, 0.24], [0.37, 0.17], [0.61, 0.1]])
	return b

# --- birds: phrases placed around the listener by audio.gd ---

## One whistled syllable gliding f0 -> f1 -> f2 with a trill.
func _whistle(b: PackedFloat32Array, at: float, seconds: float, f0: float, f1: float, f2: float, gain: float, trill := 0.0, trill_rate := 0.0) -> void:
	var s := _silence(seconds)
	var phase := 0.0
	var n := s.size()
	for i in n:
		var t := float(i) / n
		var f := lerpf(f0, f1, t * 2.0) if t < 0.5 else lerpf(f1, f2, t * 2.0 - 1.0)
		phase += TAU * f * (1.0 + trill * sin(i * DT * TAU * trill_rate)) * DT
		var e := sin(PI * pow(t, 0.7))
		s[i] = (sin(phase) + 0.08 * sin(2.0 * phase)) * e * e
	_mix(b, s, at, gain)

func _bird(v: int) -> PackedFloat32Array:
	var b := _silence(2.4)
	match v:
		0:
			for i in 4:
				_whistle(b, i * 0.36, 0.11, 4500, 4350, 4300, 0.8)
				_whistle(b, i * 0.36 + 0.16, 0.14, 3400, 3300, 3250, 1.0)
		1:
			var t := 0.0
			for f in [1950, 2350, 1750, 2600, 2100]:
				var d := _rng.randf_range(0.16, 0.3)
				_whistle(b, t, d, f, f * _vary(0.14), f * _vary(0.1), 1.0, 0.012, 14.0)
				t += d + 0.05
			for i in 5:
				_whistle(b, t + i * 0.055, 0.05, 4800, 3600, 5200, 0.35)
		2:
			for i in 6:
				var up := i % 2 == 0
				_whistle(b, i * 0.27, 0.13, 5000 if up else 3900, 4500 if up else 3700, 4300 if up else 3500, 0.9)
		3:
			for i in 13:
				var k := i / 12.0
				_whistle(b, 0.12 * i * (1.0 - k * 0.3), 0.07, lerpf(5600, 3600, k), lerpf(4700, 2900, k), lerpf(4300, 2600, k), lerpf(0.4, 1.0, k))
			_whistle(b, 1.35, 0.2, 2700, 4300, 3100, 0.9)
		4:
			for i in 3:
				_whistle(b, i * 0.16, 0.12, 6200, 6700, 6300, 0.6)
			_whistle(b, 0.55, 0.9, 5600, 5200, 4700, 0.8, 0.06, 26.0)
		5:
			for i in 17:
				var strength := sin(PI * (i + 1) / 18.0)
				_modes(b, i * 0.052, [[720, 0.05, 1.0], [1260, 0.035, 0.7], [2100, 0.02, 0.35]], strength)
		6:
			var t := 0.0
			for i in 5:
				var f := _rng.randf_range(1700, 2500)
				var d := _rng.randf_range(0.2, 0.34)
				_whistle(b, t, d, f, f * 1.12, f * 0.92, 1.0, 0.02, 9.0)
				t += d + _rng.randf_range(0.03, 0.1)
		7:
			for i in 5:
				_whistle(b, i * 0.31, 0.24, 430, 470, 420, 1.0 if i != 1 else 1.3, 0.012, 24.0)
	_filter(b, 0, 6500)
	_echo(b, [[0.09, 0.16], [0.17, 0.12], [0.31, 0.07]])
	return b

func _crow(v: int) -> PackedFloat32Array:
	var b := _silence(1.9)
	for i in 2 + v:
		var caw := _voice(0.36, [[0, 420], [0.3, 510], [1, 360]], 0.45, 1.2)
		caw = _formants(caw, [[1050, 950, 4, 1.0], [1750, 1500, 5, 0.9], [2900, 2700, 5, 0.4]])
		_shape(caw, [[0, 0], [0.12, 1], [0.7, 0.8], [1, 0]])
		_drive(caw, 2.0)
		_mix(b, caw, i * 0.5, 1.0 - i * 0.12)
	_echo(b, [[0.13, 0.22], [0.29, 0.13]])
	return b

func _owl(v: int) -> PackedFloat32Array:
	var b := _silence(3.2)
	var f := 370.0 - v * 45.0
	for s in [[0.0, 0.5, 1.0], [0.95, 0.12, 0.6], [1.15, 0.12, 0.7], [1.36, 0.9, 1.0]]:
		_whistle(b, s[0], s[1], f * 0.94, f * 1.02, f * 0.9, s[2], 0.012, 11.0 if s[1] > 0.6 else 0.0)
	var air := _noise(3.2)
	_filter(air, 1, f * 1.1, -1.0, 4.0)
	for i in b.size():
		b[i] += air[i] * absf(b[i]) * 0.5
	_echo(b, [[0.23, 0.26], [0.47, 0.15]])
	return b

# --- loops ---

func _loop_fire(_v: int) -> PackedFloat32Array:
	var len := 9.0
	var rumble := _noise(len + 1.0)
	_filter(rumble, 0, 260)
	_filter(rumble, 2, 45)
	var hiss := _noise(len + 1.0)
	_filter(hiss, 1, 2600, -1.0, 0.5)
	_mix(rumble, hiss, 0.0, 0.05)
	_normalize(rumble, 0.32)
	var b := _seamless(rumble, 1.0)
	var n := b.size()
	for i in n:
		var p := TAU * i / n
		b[i] *= 0.75 + 0.16 * sin(p * 5.0) + 0.09 * sin(p * 17.0 + 1.3)
	_crackles(b, 0.0, len, 190, 0.75, true)
	return b

func _loop_river(_v: int) -> PackedFloat32Array:
	var len := 10.0
	var bed := _silence(len + 1.0)
	for band in [[280, 0.6, 0.9], [760, 0.7, 1.0], [1700, 0.8, 0.6], [3900, 0.6, 0.28]]:
		var s := _noise(len + 1.0)
		_filter(s, 1, band[0], -1.0, band[1])
		_mix(bed, s, 0.0, band[2])
	_normalize(bed, 0.6)
	var b := _seamless(bed, 1.0)
	var n := b.size()
	for i in n:
		var p := TAU * i / n
		b[i] *= 0.84 + 0.1 * sin(p * 4.0) + 0.06 * sin(p * 11.0 + 2.0)
	for i in 330:
		_bubble(b, _rng.randf() * len, _rng.randf_range(320, 1500), _rng.randf_range(0.1, 0.8), _rng.randf_range(0.03, 0.11), _rng.randf_range(0.02, 0.11), true)
	return b

func _wander(base: float, spread: float, points: int) -> Array:
	var out := []
	for i in points:
		out.append([float(i) / (points - 1), base * pow(spread, _rng.randf_range(-1, 1))])
	return out

func _loop_wind(_v: int) -> PackedFloat32Array:
	var len := 15.0
	var b := _noise(len + 2.0)
	_band_curve(b, _wander(330, 1.6, 9), 0.9)
	var leaves := _noise(len + 2.0)
	_filter(leaves, 1, 2400, -1.0, 0.5)
	_shape(leaves, [[0, 0.3], [0.2, 0.9], [0.35, 0.3], [0.6, 0.6], [0.75, 1], [0.9, 0.35], [1, 0.3]])
	_shape(b, [[0, 0.5], [0.2, 1], [0.35, 0.45], [0.6, 0.7], [0.78, 1], [0.92, 0.5], [1, 0.5]])
	_mix(b, leaves, 0.0, 0.16)
	return _seamless(b, 2.0)

func _loop_blizzard(_v: int) -> PackedFloat32Array:
	var len := 15.0
	var b := _noise(len + 2.0)
	_band_curve(b, _wander(420, 1.5, 11), 1.2)
	for voice in [[610, 0.7], [930, 0.4]]:
		var whistle := _noise(len + 2.0)
		_band_curve(whistle, _wander(voice[0], 1.35, 12), 16.0)
		_shape(whistle, _wander(0.8, 1.9, 10))
		_mix(b, whistle, 0.0, float(voice[1]) * 2.2)
	_shape(b, [[0, 0.6], [0.15, 1], [0.3, 0.55], [0.5, 0.95], [0.68, 0.5], [0.85, 1], [1, 0.6]])
	return _seamless(b, 2.0)

func _loop_crickets(_v: int) -> PackedFloat32Array:
	var len := 8.0
	var b := _silence(len)
	for c in [[4350.0, 14, 4, 1.0], [4780.0, 18, 3, 0.55], [3980.0, 11, 5, 0.4], [5230.0, 21, 3, 0.25]]:
		var offset := _rng.randf()
		var chirps: int = c[1]
		for i in chirps:
			if _rng.randf() < 0.12:
				continue
			var at := (i + offset + _rng.randf() * 0.08) * len / chirps
			for p in int(c[2]):
				var s := _silence(0.013)
				var n := s.size()
				for k in n:
					s[k] = sin(TAU * float(c[0]) * k * DT) * sin(PI * k / n)
				_mix(b, s, at + p * 0.021, float(c[3]) * (0.55 + 0.45 * float(p + 1) / float(c[2])), true)
	return b

func _drum(b: PackedFloat32Array, at: float, gain: float, wrap := false) -> void:
	_thump(b, at, 150, 68, 0.7, gain, wrap)
	_modes(b, at, [[96, 0.35, 0.35], [153, 0.26, 0.3], [221, 0.2, 0.24], [338, 0.12, 0.14]], gain, 1.0, wrap)
	var skin := _noise(0.09)
	_filter(skin, 0, 750, 300)
	_decay(skin, 0.002, 0.08)
	_mix(b, skin, at, gain * 0.55, wrap)

func _loop_drums(_v: int) -> PackedFloat32Array:
	var beat := 0.78
	var b := _silence(beat * 8.0)
	for h in [[0, 1.0], [0.5, 0.45], [2, 0.85], [3, 0.5], [4, 1.0], [4.5, 0.45], [6, 0.85], [6.75, 0.35], [7, 0.55], [7.5, 0.4]]:
		_drum(b, h[0] * beat, h[1], true)
	return b
