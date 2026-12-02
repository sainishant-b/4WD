extends AudioStreamPlayer
## The car's engine (the Car's "Engine" node). Four loops of a modelled racing
## V8 held at `LAYER_RPMS` (audio/engine_0..3.wav, made by
## tools/generate_sfx.py; 2026-11-30, the user: "add a real car noise for
## acceleration and revving"; it was one buzzy clip pitched with speed). The
## engine's rpm follows a "rev"; the two loops either side of that rpm play,
## crossfaded at equal power and each pitched to the exact rpm, so no loop is
## stretched far from the speed it was made at.
##
## The rev climbs smoothly with the car's speed, like one long gear (the user,
## 2026-11-24: "one continuous acceleration instead of changing gears"): it
## follows the speed up quickly and sinks only slowly, so a bend or a light
## wall touch doesn't dip the note. Full rev is the cruising speed
## (`car.cruise_speed()`); a boost or a boost pad pushes it past. Gaining
## speed (pulling away, a boost) it is louder, under load; losing it (a bend
## scrubbing speed) it backs off.
##
## It is silent until GO (the user, 2026-12-01: no revving through the
## countdown, as it was before 2026-11-30), while the race is paused (`muted`)
## and once it is over: whenever the car's physics is stopped. This node plays
## nothing itself; the loops are its child players.
##
## Only the loops being heard play (at most two), and a player's volume and
## pitch are set only when they have moved noticeably (2026-11-30, the user:
## frame drops on phones): in a web page each playing sound reports its
## position to the page hundreds of times a second and each change is a call
## into the browser's audio. On the web the loops loop seamlessly only because
## reddit/tools/export-godot.mjs patches Godot's sample looping
## (`LOOP_NATIVELY`; 2026-12-01, the user: it broke "every second"). The
## loops are exactly 0.5 s, the same at every cycle, with no hiss, and stored
## uncompressed (their .import `compress/mode=0`), so they join cleanly at any
## audio rate (2026-12-01, the user on an iPad: it still ticked "per second
## and also randomly", and an "air noise"; see tools/generate_sfx.py). Each
## file starts with `PRE_ROLL` s of its loop's end, played once, and loops from
## `loop_begin` past it: a web build makes every first few samples of a sound
## wrong, and a loop from the very start repeated them every time round, a
## click (2026-12-02, the user: still "static clicking" while revving).

const LAYER_RPMS := [1200.0, 3600.0, 6000.0, 8400.0]   # tools/generate_sfx.py ENGINE_RPMS
const PRE_ROLL := 0.01        # s; tools/generate_sfx.py PRE_ROLL
const IDLE_RPM := 1200.0
const CRUISE_RPM := 7400.0    # rev 1: cruising speed
const BOOST_RPM := 8900.0     # rev 1.5: the top of a boost
const SILENT := 0.0005        # a loop quieter than this (linear) is stopped
const VOLUME_STEP := 0.1      # dB a loop's volume moves before it is set again
const PITCH_STEP := 0.002     # ... and its pitch

@export var rise_rate: float = 4.0         # 1/s the rev follows the speed up
@export var fall_rate: float = 0.5         # 1/s it sinks (after a boost, or a scrub)

var muted := false    # paused

var _car: Node = null
var _layers: Array[AudioStreamPlayer] = []
var _rev := 0.0       # 0 = idle, 1 = cruising speed, up to 1.5 on a boost
var _load := 0.0      # -1 easing off .. 1 pulling hard
var _last_speed := 0.0
var _amp := 0.0       # overall level, linear (smoothed: no clicks)


func _ready() -> void:
	_car = get_parent()
	for i in LAYER_RPMS.size():
		var s := load("res://audio/engine_%d.wav" % i) as AudioStreamWAV
		if s == null:
			_layers.clear()
			return   # stays silent without its loops
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = roundi(PRE_ROLL * s.mix_rate)
		s.loop_end = roundi(s.get_length() * s.mix_rate)
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.bus = bus
		p.volume_db = -80.0
		add_child(p)
		_layers.append(p)


## The engine's rpm at a rev.
static func rpm_at(rev: float) -> float:
	if rev <= 1.0:
		return lerpf(IDLE_RPM, CRUISE_RPM, maxf(rev, 0.0))
	return lerpf(CRUISE_RPM, BOOST_RPM, clampf((rev - 1.0) / 0.5, 0.0, 1.0))


func _process(delta: float) -> void:
	if _layers.is_empty() or _car == null:
		return
	var racing: bool = _car.is_physics_processing()
	var target := 0.0
	var load_target := 0.0
	if racing:
		var speed: float = (_car.velocity as Vector2).length()
		var cruise: float = _car.cruise_speed() if _car.has_method("cruise_speed") else _car.max_speed
		target = clampf(speed / maxf(cruise, 1.0), 0.0, 1.5)
		# Gaining a third of cruising speed a second is pulling hard.
		load_target = clampf((speed - _last_speed) / maxf(delta, 0.001) / maxf(cruise * 0.33, 1.0), -1.0, 1.0)
		_last_speed = speed
	else:
		_last_speed = 0.0
	_rev = lerpf(_rev, target, 1.0 - exp(-(rise_rate if target > _rev else fall_rate) * delta))
	_load = lerpf(_load, load_target, 1.0 - exp(-6.0 * delta))

	# Idle quiet, cruising loud; +3 dB pulling, -4 dB easing off.
	var level := lerpf(-15.0, -5.0, clampf(_rev, 0.0, 1.0)) + 3.0 * maxf(_load, 0.0) - 4.0 * maxf(-_load, 0.0)
	var on := racing and not muted
	_amp = lerpf(_amp, db_to_linear(level) if on else 0.0, 1.0 - exp(-14.0 * delta))

	# The two loops either side of the rpm, crossfaded at equal power.
	var rpm := rpm_at(_rev)
	var below := 0
	while below < LAYER_RPMS.size() - 2 and rpm > LAYER_RPMS[below + 1]:
		below += 1
	var t := clampf((rpm - LAYER_RPMS[below]) / (LAYER_RPMS[below + 1] - LAYER_RPMS[below]), 0.0, 1.0)
	for i in _layers.size():
		var w := 0.0
		if i == below:
			w = cos(t * PI * 0.5)
		elif i == below + 1:
			w = sin(t * PI * 0.5)
		var p := _layers[i]
		var a := w * _amp
		if a <= SILENT:
			if p.playing:
				p.stop()
			continue
		var db := linear_to_db(a)
		var pitch := clampf(rpm / LAYER_RPMS[i], 0.5, 2.0)
		if not p.playing:
			p.volume_db = db
			p.pitch_scale = pitch
			p.play()   # it comes in from silence (its weight starts at 0), so no click
			continue
		if absf(p.volume_db - db) > VOLUME_STEP:
			p.volume_db = db
		if absf(p.pitch_scale - pitch) > PITCH_STEP:
			p.pitch_scale = pitch
