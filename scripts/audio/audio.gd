extends RefCounted
## Sound, synthesised in code at runtime, so there is nothing to license: UI clicks, key
## taps, alert chimes, the review stamp, footsteps, the coffee machine and two ambience
## loops. Players live under the scene tree's root, so they survive the scene reloads
## between nights. Everything is static: call Audio.play("click") from anywhere.

const RATE := 22050
const AMBIENCE_RATE := 11025
const BUSES := ["SFX", "Ambience"]
## Name -> [volume dB, pitch spread] for one-shot effects.
const EFFECTS := {
	"click": [-14.0, 0.06], "key": [-21.0, 0.12], "pin": [-10.0, 0.0], "open": [-13.0, 0.0],
	"alert": [-5.0, 0.0], "alert_high": [-3.0, 0.0], "message": [-9.0, 0.0], "stamp": [0.0, 0.04],
	"coffee": [-7.0, 0.0], "step": [-17.0, 0.15], "ring": [-11.0, 0.0], "pickup": [-10.0, 0.0],
	"beep": [-14.0, 0.0], "yawn": [-12.0, 0.05],
}

static var _streams := {}
static var _host: Node
static var _players: Array = []
static var _next := 0
static var _ambience: AudioStreamPlayer
static var _ambience_name := ""
static var _last_key := 0
static var _fade: Tween


## Plays a one-shot effect (generated the first time it's needed).
static func play(name: String, pitch := 1.0) -> void:
	if not EFFECTS.has(name):
		return
	_ensure_host()
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _stream(name)
	p.volume_db = float(EFFECTS[name][0])
	var spread: float = EFFECTS[name][1]
	p.pitch_scale = pitch * (1.0 + randf_range(-spread, spread))
	p.call_deferred("play")


## A key tap while typing, at most every 45 ms.
static func key_tap() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_key > 45:
		_last_key = now
		play("key")


## Fades to an ambience loop: "street" (title), "office" (the night) or "" (silence).
static func ambience(name: String) -> void:
	if name == _ambience_name:
		return
	_ambience_name = name
	_ensure_host()
	if _fade and _fade.is_valid():
		_fade.kill()
	var tw := (Engine.get_main_loop() as SceneTree).create_tween()
	_fade = tw
	if _ambience.playing:
		tw.tween_property(_ambience, "volume_db", -60.0, 0.6)
	if name == "":
		tw.tween_callback(_ambience.stop)
		return
	tw.tween_callback(func() -> void:
		_ambience.stream = _stream("amb_" + name)
		_ambience.volume_db = -60.0
		_ambience.play())
	tw.tween_property(_ambience, "volume_db", -18.0 if name == "office" else -15.0, 1.2)


## Generates a sound ahead of time, so its first use doesn't stall a frame (the yawn is slow).
static func warm(name: String) -> void:
	if EFFECTS.has(name):
		_stream(name)


## Drops every player and generated sound (the test runner calls this before quitting).
static func shutdown() -> void:
	if _fade and _fade.is_valid():
		_fade.kill()
	_fade = null
	if _host != null and is_instance_valid(_host):
		for p: AudioStreamPlayer in _players:
			p.stop()
			p.stream = null
		if _ambience:
			_ambience.stop()
			_ambience.stream = null
		_host.free()
	_host = null
	_players.clear()
	_ambience = null
	_ambience_name = ""
	_streams.clear()


## Bus volume from a 0-1 slider. 0 mutes.
static func set_volume(bus: String, linear: float) -> void:
	_ensure_buses()
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)))


## The buses are declared in res://default_bus_layout.tres. They must be: on the web, Godot
## plays samples through its own Web Audio bus graph, built from the layout it starts with,
## and a bus added at runtime there is silent. This only covers a missing layout file.
static func _ensure_buses() -> void:
	for b: String in BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, b)
			AudioServer.set_bus_send(idx, "Master")


static func _ensure_host() -> void:
	if _host != null and is_instance_valid(_host):
		return
	_ensure_buses()
	_host = Node.new()
	_host.name = "Audio"
	_host.process_mode = Node.PROCESS_MODE_ALWAYS
	_players.clear()
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		_host.add_child(p)
		_players.append(p)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = "Ambience"
	_host.add_child(_ambience)
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_host)


static func _stream(name: String) -> AudioStreamWAV:
	if not _streams.has(name):
		_streams[name] = _make(name)
	return _streams[name]


# --- Synthesis ----------------------------------------------------------------------------

static func _make(name: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = name.hash()
	match name:
		"click":
			return _wav(_noise_burst(rng, 0.03, 0.004, true, 0.5))
		"key":
			return _wav(_noise_burst(rng, 0.018, 0.003, true, 0.45))
		"pin":
			return _wav(_tone([[620.0, 1.0], [1240.0, 0.25]], 0.09, 0.03, 0.002, 0.5))
		"open":
			return _wav(_whoosh(rng, 0.16))
		"alert":
			return _wav(_notes([[784.0, 0.0], [1046.5, 0.13]], 0.6, 0.18, 0.45))
		"alert_high":
			return _wav(_notes([[880.0, 0.0], [698.5, 0.12], [880.0, 0.24]], 0.6, 0.12, 0.5))
		"message":
			return _wav(_tone([[1318.5, 1.0], [2637.0, 0.2]], 0.5, 0.12, 0.004, 0.35))
		"stamp":
			return _wav(_thud(rng))
		"coffee":
			return _wav(_coffee(rng))
		"step":
			return _wav(_step(rng))
		"ring":
			return _wav(_ring())
		"pickup":
			return _wav(_noise_burst(rng, 0.05, 0.008, false, 0.45))
		"beep":
			return _wav(_beep(1000.0, 0.3))
		"yawn":
			return _wav(_yawn(rng), AMBIENCE_RATE)
		"amb_office":
			return _wav(_office(rng), AMBIENCE_RATE, true)
		"amb_street":
			return _wav(_street(rng), AMBIENCE_RATE, true)
	return _wav(PackedFloat32Array([0.0]))


static func _wav(samples: PackedFloat32Array, rate := RATE, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## A short tick: noise with a fast decay; "bright" keeps only the high part (a first difference).
static func _noise_burst(rng: RandomNumberGenerator, dur: float, tau: float, bright: bool, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		var v := (x - prev) * 0.5 if bright else x
		prev = x
		out[i] = v * amp * exp(-t / tau)
	return out


## A struck tone: partials [[freq, gain]], an attack and an exponential decay.
static func _tone(partials: Array, dur: float, tau: float, attack: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t / attack) * exp(-t / tau)
		var v := 0.0
		for p: Array in partials:
			v += sin(TAU * float(p[0]) * t) * float(p[1])
		out[i] = v * env * amp
	return out


## A little melody: [[freq, start time]], each note a soft bell.
static func _notes(notes: Array, dur: float, tau: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for note: Array in notes:
		var f: float = note[0]
		var start := int(float(note[1]) * RATE)
		for i in range(start, n):
			var t := float(i - start) / RATE
			var env := minf(1.0, t / 0.006) * exp(-t / tau)
			out[i] += (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t) + 0.08 * sin(TAU * f * 3.01 * t)) * env * amp * 0.7
	return out


## A phone ringing at the other end (the UK double ring: 400 + 450 Hz, on 0.4 s, off 0.2 s,
## on 0.4 s).
static func _ring() -> PackedFloat32Array:
	var n := int(1.0 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var local := t if t < 0.4 else t - 0.6
		if local < 0.0 or local >= 0.4:
			continue
		var env := minf(1.0, local / 0.01) * minf(1.0, (0.4 - local) / 0.01)
		out[i] = (sin(TAU * 400.0 * t) + sin(TAU * 450.0 * t)) * 0.22 * env
	return out


## A yawn: a breathy inhale, then a voiced "aah" that rises, falls and closes towards "oh".
## Additive synthesis at 11 kHz: the voice's harmonics weighted by vowel formants, plus breath.
static func _yawn(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var rate := float(AMBIENCE_RATE)
	var n := int(2.1 * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var lp := 0.0
	var prev := 0.0
	var peak := 0.0
	for i in n:
		var t := float(i) / rate
		var x := rng.randf_range(-1.0, 1.0)
		lp += (x - lp) * 0.35
		var band := lp - prev
		prev = lp
		var breath := smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.45, 0.75, t)) + 0.2 * smoothstep(0.6, 0.9, t) * (1.0 - smoothstep(1.7, 2.1, t))
		var s := band * breath * 0.5
		if t > 0.55:
			var vt := t - 0.55
			var f0 := lerpf(200.0, 250.0, smoothstep(0.0, 0.5, vt)) if vt < 0.5 else lerpf(250.0, 120.0, smoothstep(0.5, 1.55, vt))
			phase += TAU * f0 / rate
			var k := clampf(vt / 1.55, 0.0, 1.0)
			var f1 := lerpf(780.0, 450.0, k)
			var f2 := lerpf(1200.0, 800.0, k)
			var v := 0.0
			for h in range(1, 16):
				var hf := f0 * h
				if hf > 3500.0:
					break
				var amp := exp(-pow((hf - f1) / 160.0, 2.0)) + 0.6 * exp(-pow((hf - f2) / 200.0, 2.0)) \
					+ 0.25 * exp(-pow((hf - 2500.0) / 300.0, 2.0)) + 0.08 / h
				v += sin(phase * h) * amp
			s += v * smoothstep(0.0, 0.25, vt) * (1.0 - smoothstep(1.1, 1.55, vt)) * 0.22
		out[i] = s
		peak = maxf(peak, absf(s))
	if peak > 0.0:
		for i in n:
			out[i] *= 0.8 / peak
	return out


## A plain tone with soft edges: the voicemail beep, the line going dead.
static func _beep(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t / 0.01) * minf(1.0, (dur - t) / 0.02)
		out[i] = sin(TAU * freq * t) * 0.3 * env
	return out


## A rising breath of filtered noise, for a window opening.
static func _whoosh(rng: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		var k := 0.04 + 0.4 * t  # the filter opens up as it goes
		lp += (rng.randf_range(-1.0, 1.0) - lp) * k
		out[i] = lp * sin(PI * t) * 0.6
	return out


## The rubber stamp: a low thump with a falling pitch and a papery slap.
static func _thud(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(0.22 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 55.0 + 85.0 * exp(-t / 0.03)
		phase += TAU * f / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.25
		out[i] = sin(phase) * exp(-t / 0.07) * 0.8 + lp * exp(-t / 0.012) * 0.5
	return out


## The coffee machine: a pump's buzz and the gurgle of water, for about a second and a half.
static func _coffee(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(1.5 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var bubble := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t / 0.08) * minf(1.0, (1.5 - t) / 0.25)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.06
		if rng.randf() < 0.0009:
			bubble = 1.0
		bubble *= 0.9993
		var buzz := sin(TAU * 118.0 * t) * 0.25 + sin(TAU * 236.0 * t) * 0.1
		out[i] = (buzz * (0.6 + 0.4 * sin(TAU * 6.0 * t)) + lp * 1.6 + sin(TAU * 420.0 * t * (1.0 + bubble)) * bubble * 0.2) * env * 0.5
	return out


## A soft footstep on wood.
static func _step(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(0.07 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.18
		out[i] = (lp * 0.9 + sin(TAU * 95.0 * t) * 0.5) * exp(-t / 0.015) * 0.7
	return out


## The office at night: air handling and the faint hum of the lights. Loops seamlessly.
static func _office(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := 6 * AMBIENCE_RATE
	var out := _brown(rng, n, 0.02)
	for i in n:
		var t := float(i) / AMBIENCE_RATE
		out[i] = out[i] * 0.55 + sin(TAU * 50.0 * t) * 0.035 + sin(TAU * 100.0 * t) * 0.02
	return _seam(out, AMBIENCE_RATE / 2)


## The street at night: distant traffic swelling and fading. Loops seamlessly.
static func _street(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := 8 * AMBIENCE_RATE
	var out := _brown(rng, n, 0.035)
	for i in n:
		var t := float(i) / n
		out[i] *= 0.45 + 0.35 * sin(TAU * 2.0 * t) * sin(TAU * t)  # whole cycles: no jump at the loop
	return _seam(out, AMBIENCE_RATE / 2)


## Brown-ish noise: noise run through a gentle low-pass, normalised to about +-0.6.
static func _brown(rng: RandomNumberGenerator, n: int, k: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var peak := 0.001
	for i in n:
		lp += (rng.randf_range(-1.0, 1.0) - lp) * k
		out[i] = lp
		peak = maxf(peak, absf(lp))
	for i in n:
		out[i] = out[i] / peak * 0.6
	return out


## Crossfades the end into the start so a noise loop has no click at the seam.
static func _seam(s: PackedFloat32Array, fade: int) -> PackedFloat32Array:
	var n := s.size()
	var out := s.slice(0, n - fade)
	for i in fade:
		var a := float(i) / fade
		out[i] = s[i] * a + s[n - fade + i] * (1.0 - a)
	return out
