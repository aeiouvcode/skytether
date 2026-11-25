class_name Synth
extends AudioStreamPlayer
## All sound is synthesized here at 22.05 kHz: speed wind, web launch, swing-release
## whoosh, landing thud, footsteps, soft UI chimes, a low pursuit pulse, win/lose stings
## and a continuous low city ambience bed.
## Levels stay low and highs are filtered (soft, never harsh).

const RATE := 22050.0
var pb: AudioStreamGeneratorPlayback
var speed := 0.0          # set by main each frame (m/s)
var voices: Array = []    # {k: kind, t: age, a: amp, f: freq}
var wind_lp := 0.0
var wind_lp2 := 0.0
var bed_lp := 0.0
var bed_ph := 0.0
var out_lp := 0.0
var rng := RandomNumberGenerator.new()
var master := 0.8
var muted := false
var danger_on := false
var danger_ph := 0.0

func _ready() -> void:
	var g := AudioStreamGenerator.new()
	g.mix_rate = RATE
	g.buffer_length = 0.12
	stream = g
	volume_db = -4.0
	play()
	pb = get_stream_playback()

func toggle_mute() -> bool:
	muted = not muted
	return muted

func danger(on: bool) -> void:
	danger_on = on

func web() -> void:
	voices.append({"k": 0, "t": 0.0, "a": 1.0, "f": rng.randf_range(0.9, 1.1)})

func whoosh() -> void:
	voices.append({"k": 5, "t": 0.0, "a": 1.0, "f": rng.randf_range(0.9, 1.1)})

func thud(impact: float) -> void:
	voices.append({"k": 1, "t": 0.0, "a": clamp(impact / 30.0, 0.25, 1.0), "f": 1.0})

func step() -> void:
	voices.append({"k": 2, "t": 0.0, "a": rng.randf_range(0.6, 1.0), "f": rng.randf_range(0.9, 1.15)})

func chime(high := false) -> void:
	voices.append({"k": 3, "t": 0.0, "a": 1.0, "f": 1.5 if high else 1.0})

func alert() -> void:
	voices.append({"k": 4, "t": 0.0, "a": 1.0, "f": 1.0})

func sting(win: bool) -> void:
	voices.append({"k": 6, "t": 0.0, "a": 1.0, "f": 1.0 if win else -1.0})

func _process(_dt: float) -> void:
	if pb == null:
		return
	var n := pb.get_frames_available()
	if n <= 0:
		return
	for i in n:
		var y := mix_frame()
		pb.push_frame(Vector2(y, y))

# One output sample of the full production mix. Extracted so the QA --audiodump path
# can render the identical mix offline (no audio server / ALSA dependency).
func mix_frame() -> float:
	var dt := 1.0 / RATE
	var w: float = clamp((speed - 6.0) / 45.0, 0.0, 1.0)
	var wind_amp := w * w * 0.16
	var cut := 0.02 + w * 0.10
	var noise := rng.randf() * 2.0 - 1.0
	wind_lp += (noise - wind_lp) * cut
	wind_lp2 += (wind_lp - wind_lp2) * cut
	var s := wind_lp2 * wind_amp * 3.0
	# C33: city ambience bed - very low, heavily low-passed rumble with a slow swell,
	# independent of hero speed so quiet moments still read as a living city.
	bed_ph += dt
	bed_lp += (noise - bed_lp) * 0.008
	var swell := 0.7 + 0.3 * sin(TAU * bed_ph * 0.13)
	s += bed_lp * 0.36 * swell
	if danger_on:
		# low two-note pursuit pulse, heavily subdued
		danger_ph += dt
		var df := 110.0 if fmod(danger_ph, 0.9) < 0.45 else 98.0
		var denv := 0.6 + 0.4 * sin(TAU * danger_ph * 1.1)
		s += sin(TAU * df * danger_ph) * 0.05 * denv
	for v in voices:
		var t: float = v.t
		match v.k:
			0:  # web launch: filtered hiss plus a falling tone
				s += (noise * 0.35 + sin(TAU * (520.0 - t * 1400.0) * v.f * t)) * exp(-t * 22.0) * 0.07
			1:  # landing: low sine drop
				s += sin(TAU * (68.0 - t * 30.0) * t) * exp(-t * 9.0) * 0.32 * v.a
			2:  # footstep: short muted tick
				s += sin(TAU * 140.0 * v.f * t) * exp(-t * 45.0) * 0.07 * v.a
			3:  # chime: two soft partials with a gentle attack
				var e := (1.0 - exp(-t * 60.0)) * exp(-t * 2.6)
				s += (sin(TAU * 523.25 * v.f * t) + 0.5 * sin(TAU * 784.0 * v.f * t)) * e * 0.06
			4:  # alert: two-note low pulse
				var f := 330.0 if t < 0.16 else 262.0
				s += sin(TAU * f * t) * exp(-fmod(t, 0.16) * 10.0) * (1.0 if t < 0.32 else 0.0) * 0.07
			5:  # C33 release whoosh: airy noise burst with a falling tone, fast attack
				var e5 := (1.0 - exp(-t * 90.0)) * exp(-t * 4.0)
				var fc: float = (640.0 - 400.0 * t) * v.f
				s += (sin(TAU * fc * t) * 0.5 + noise * 0.35) * e5 * 0.21
			6:  # sting: win rises 392-523-659, loss falls 311-262-196
				var step_i := int(t / 0.14)
				if step_i < 3:
					var seq := [392.0, 523.25, 659.0] if v.f > 0.0 else [311.0, 262.0, 196.0]
					s += sin(TAU * seq[step_i] * t) * exp(-fmod(t, 0.14) * 5.0) * 0.08
		v.t = t + dt
	for k in range(voices.size() - 1, -1, -1):
		if voices[k].t > 1.6:
			voices.remove_at(k)
	out_lp += (s - out_lp) * 0.45   # soften the top end
	return tanh(out_lp * 1.4) * (0.0 if muted else master)
