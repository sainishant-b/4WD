extends AudioStreamPlayer
## Engine hum on the Car: loops a short clip and sets its pitch and volume from
## an engine "rev" that climbs smoothly with the car's speed, like one long gear
## (the user, 2026-11-24: "one continuous acceleration instead of changing
## gears"). The note used to follow the speed exactly, so every corner's scrub
## or steering wobble dipped it, which sounded like a gear change.
##
## The rev follows the speed up quickly and sinks only slowly (the car is
## always on the throttle, it drives itself), so a bend or a light wall touch
## doesn't dip the note. Full rev is the cruising speed
## (`car.cruise_speed()`); a boost or a boost pad pushes it a little past.
## Stays silent if the audio file is missing.

@export var idle_pitch: float = 0.55
@export var max_pitch: float = 1.9         # at cruising speed
@export var boost_pitch: float = 2.2       # at the top of a boost
@export var rise_rate: float = 4.0         # 1/s the rev follows the speed up
@export var fall_rate: float = 0.5         # 1/s it sinks (after a boost, or a scrub)

var _car: Node = null
var _rev: float = 0.0   # 0 = idle, 1 = cruising speed, up to 1.5 on a boost


func _ready() -> void:
	_car = get_parent()
	var s: Resource = load("res://audio/engine.wav")
	if s == null:
		return
	if s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	stream = s
	finished.connect(_on_finished)  # safety net if looping is unavailable
	play()


func _on_finished() -> void:
	if stream != null:
		play()


func _process(delta: float) -> void:
	if stream == null or _car == null:
		return
	# Silence the engine whenever the car isn't actively racing (countdown, pause,
	# or after the race is finished) — its physics processing is disabled then.
	if not _car.is_physics_processing():
		volume_db = -60.0
		_rev = 0.0
		return
	var speed: float = (_car.velocity as Vector2).length()
	var cruise: float = _car.cruise_speed() if _car.has_method("cruise_speed") else _car.max_speed
	var target := clampf(speed / maxf(cruise, 1.0), 0.0, 1.5)
	var rate := rise_rate if target > _rev else fall_rate
	_rev = lerpf(_rev, target, 1.0 - exp(-rate * delta))
	var base := clampf(_rev, 0.0, 1.0)
	var over := clampf((_rev - 1.0) / 0.5, 0.0, 1.0)
	pitch_scale = lerpf(idle_pitch, max_pitch, base) + (boost_pitch - max_pitch) * over
	volume_db = lerpf(-14.0, -3.0, base)
