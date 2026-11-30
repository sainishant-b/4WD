extends SceneTree
# Generates the daily circuits: a new track for every day, never repeating, its
# difficulty set by the weekday (Daily Circuit #1 was a Monday): Monday is tier
# 1, the easiest (the widest road and slowest car, a sweep and one shallow
# hairpin), up to Sunday's tier 7 (a narrow, fast road with hairpin tongues and
# esses). The user's design, 2026-11-27; Monday was only a wide, wavy loop until
# 2026-11-30, when the user found it "very easy".
#
# Each day's circuit is drawn from a seed (the day and an attempt number), so a
# run is repeatable. A candidate is kept only if it passes:
#   - the geometry checks of tests/track_test.gd (no folded edges or kerbs, no
#     bend tighter than the road can follow, the road clear of itself, here with
#     a wider gap: ROAD_GAP px of grass between two parts of the road),
#   - the tier's lap length, and room for at least one boost pad,
#   - a lap by a bot driver (the auto-driving car, steering only, no boost)
#     with no wall hit: if the bot cannot drive it cleanly, nobody should have to.
# The bot's lap also sets the medals: gold +10%, silver +40%, bronze +80%, like
# the seven hand-made levels (game_data.gd).
#
# Run from the project root (headless; the bot needs --fixed-fps 60):
#   godot --headless --fixed-fps 60 --path . -s tools/daily_tracks.gd -- --days 1-28 --out <dir>
#     writes <dir>/days_1_28.json; run several ranges at once to go faster, then
#   godot --headless --path . -s tools/daily_tracks.gd -- --merge <dir>
#     joins every days_*.json in <dir> into data/daily_tracks.json (the game's)
#     and reddit/src/server/daily-tracks.ts (the server's: post splash, board ids,
#     medal times for players' records and the floor under a believable time).
#   --no-bot skips the bot (fast, for looking at shapes; medals are left at 0).
#   --tier N makes only the days of that tier in the range (e.g. after changing
#     one weekday's TIERS entry), and
#   godot --headless --path . -s tools/daily_tracks.gd -- --merge <dir> --onto-bank
#     puts just the days in <dir> into the current bank, keeping all the others.
#     With an empty <dir> it just rewrites both files from the bank.
#   --stats prints the same measures for the seven hand-made levels.
#
# This folder is .gdignore'd: never imported or exported.

# Per weekday: road width, the car's top speed and drive (the hand-made levels'
# values for the same day), lap length, how many points round the loop and how
# much their distance from the centre wavers, and the features: broad `sweeps`
# into the infield, hairpin `tongues` (dug `depth` of the way in), and `esses`.
const TIERS := [
	# Monday: the widest road and slowest car, a broad sweep and one shallow
	# hairpin tongue. (Until 2026-11-30 only a 9-point wavy loop with a sweep: the
	# user found it "very easy".)
	{"road": 114.0, "speed": 421.6, "accel": 130.6, "length": [7400.0, 8600.0], "points": 10, "noise": 0.17, "sweeps": 1, "tongues": 1, "esses": 0, "depth": 0.32},
	# Tuesday: a little narrower, a sweep and a hairpin tongue.
	{"road": 98.0, "speed": 408.0, "accel": 125.1, "length": [7400.0, 8800.0], "points": 10, "noise": 0.17, "sweeps": 1, "tongues": 1, "esses": 0, "depth": 0.42},
	# Wednesday: faster; a tongue and a run of esses.
	{"road": 94.0, "speed": 452.2, "accel": 138.7, "length": [7800.0, 9400.0], "points": 11, "noise": 0.18, "sweeps": 1, "tongues": 1, "esses": 1, "depth": 0.46},
	# Thursday: two tongues and esses.
	{"road": 88.0, "speed": 476.0, "accel": 145.5, "length": [8400.0, 10000.0], "points": 12, "noise": 0.19, "sweeps": 0, "tongues": 2, "esses": 1, "depth": 0.52},
	# Friday: two deeper tongues, a sweep and esses.
	{"road": 83.0, "speed": 493.0, "accel": 151.0, "length": [9000.0, 10800.0], "points": 13, "noise": 0.21, "sweeps": 1, "tongues": 2, "esses": 1, "depth": 0.56},
	# Saturday: two deep tongues, two runs of esses.
	{"road": 81.0, "speed": 506.6, "accel": 155.0, "length": [9600.0, 11400.0], "points": 14, "noise": 0.23, "sweeps": 0, "tongues": 2, "esses": 2, "depth": 0.60},
	# Sunday, the hardest: three tongues, two runs of esses, the narrowest road.
	{"road": 78.0, "speed": 520.2, "accel": 159.1, "length": [10200.0, 12000.0], "points": 15, "noise": 0.25, "sweeps": 1, "tongues": 3, "esses": 2, "depth": 0.62},
]

const MAX_ATTEMPTS := 400
const ROAD_GAP := 60.0          # px between two parts of the road, beyond the road's width
const GATE_EVERY := 850.0       # px of lap per checkpoint gate
const PAD_RUN := 450.0          # boost pads: px of gentle road after one ...
const PAD_BEND := 190.0         # ... with no bend tighter than this (tests/track_test.gd)
const PAD_GATE_GAP := 80.0      # ... and this far from any gate
const ORIGIN := Vector2(600, 480)   # where the track's bounding box starts

var _game
var _input
var _tb
var _hits := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("/root/Game")
	_input = root.get_node("/root/InputState")
	_tb = load("res://scripts/track_builder.gd")
	_game.auto_pause = false
	var args := OS.get_cmdline_user_args()
	if args.has("--stats"):
		await _stats()
	elif args.has("--merge"):
		_merge(_arg(args, "--merge", ""), args.has("--onto-bank"))
	else:
		var span := _arg(args, "--days", "1-7").split("-")
		await _make(int(span[0]), int(span[span.size() - 1]), _arg(args, "--out", "."), not args.has("--no-bot"),
			int(_arg(args, "--tier", "0")))
	quit(0)


func _arg(args: PackedStringArray, name: String, fallback: String) -> String:
	var at := args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback


# --- Making a range of days --------------------------------------------------

func _make(first: int, last: int, out_dir: String, bot: bool, only_tier := 0) -> void:
	var days: Array = []
	var started := Time.get_ticks_msec()
	for day in range(first, last + 1):
		var tier := posmod(day - 1, 7) + 1
		if only_tier > 0 and tier != only_tier:
			continue
		var made: Dictionary = {}
		for attempt in MAX_ATTEMPTS:
			var rng := RandomNumberGenerator.new()
			rng.seed = _seed(day, attempt)
			var cand := _candidate(rng, tier)
			if cand.is_empty():
				continue
			if bot:
				var lap: Array = await _bot_lap(cand)
				if lap[0] > 0 or not lap[2]:
					continue
				cand["bot"] = snappedf(lap[1], 0.01)
				cand["gold"] = snappedf(lap[1] * 1.10, 0.5)
				cand["silver"] = snappedf(lap[1] * 1.40, 0.5)
				cand["bronze"] = snappedf(lap[1] * 1.80, 0.5)
			cand["day"] = day
			cand["attempt"] = attempt
			made = cand
			break
		if made.is_empty():
			push_error("day %d: no circuit passed in %d attempts" % [day, MAX_ATTEMPTS])
			quit(1)
			return
		days.append(made)
		print("day %4d  tier %d  attempt %3d  %5.0f px  %d gates  %d pads  bot %5.1f s  (%.0f s so far)" % [
			day, tier, made["attempt"], made["length"], made["checkpoint_count"], made["boost_pads"].size(),
			made.get("bot", 0.0), (Time.get_ticks_msec() - started) / 1000.0])
	var path := _abs(out_dir).path_join("days_%d_%d%s.json" % [first, last,
		"" if only_tier == 0 else "_tier%d" % only_tier])
	_write(path, JSON.stringify({"days": days}))
	print("wrote ", path)


func _seed(day: int, attempt: int) -> int:
	var x := (day * 7919 + attempt * 104729 + 12345) & 0x7fffffff
	x = ((x >> 16) ^ x) * 0x45d9f3b & 0x7fffffff
	x = ((x >> 16) ^ x) * 0x45d9f3b & 0x7fffffff
	return (x >> 16) ^ x


## One candidate circuit for `tier`, or {} if it fails the geometry checks.
func _candidate(rng: RandomNumberGenerator, tier: int) -> Dictionary:
	var t: Dictionary = TIERS[tier - 1]
	var waypoints := _shape(rng, t)
	if waypoints.size() < 6:
		return {}
	var track := {"centerline": waypoints, "road_width": t["road"], "boost_pads": [], "checkpoint_count": 9}

	# Scale to a length inside the tier's range, then start on a straight.
	var want := rng.randf_range(t["length"][0], t["length"][1])
	for i in 2:
		var length := _length(_tb.centerline(track))
		var s := want / length
		if s < 0.7 or s > 1.4:
			return {}
		for k in waypoints.size():
			waypoints[k] *= s
	waypoints = _start_on_straight(waypoints, t["road"])
	track["centerline"] = waypoints
	var line: PackedVector2Array = _tb.centerline(track)
	var length := _length(line)
	if length < t["length"][0] * 0.97 or length > t["length"][1] * 1.03:
		return {}
	var bounds := Rect2(line[0], Vector2.ZERO)
	for p in line:
		bounds = bounds.expand(p)
	if bounds.size.x / bounds.size.y > 2.3 or bounds.size.y / bounds.size.x > 1.2:
		return {}
	var shift := ORIGIN - bounds.position
	for k in waypoints.size():
		waypoints[k] = (waypoints[k] + shift).round()
	track["centerline"] = waypoints
	line = _tb.centerline(track)

	if not _geometry_ok(line, t["road"] * 0.5):
		return {}
	track["checkpoint_count"] = clampi(roundi(length / GATE_EVERY), 9, 14)
	var pads := _boost_pads(track, line)
	if pads.is_empty():
		return {}
	track["boost_pads"] = pads
	return {
		"tier": tier,
		"road_width": t["road"],
		"max_speed": t["speed"],
		"accel_force": t["accel"],
		"checkpoint_count": track["checkpoint_count"],
		"boost_pads": pads,
		"length": roundf(length),
		"gold": 0.0, "silver": 0.0, "bronze": 0.0,
		"centerline": waypoints.map(func(p: Vector2) -> Array: return [int(p.x), int(p.y)]),
	}


## The loop: points round an ellipse at jittered angles, their distance from
## the centre wavering (smoothly, plus a little noise); then `tongues` of them
## become hairpin tongues dug in toward the middle and `esses` runs become
## zigzags. A star-shaped loop like this cannot cross itself; the checks catch
## any parts that end up too close.
func _shape(rng: RandomNumberGenerator, t: Dictionary) -> Array:
	var b := 760.0
	var a := b * rng.randf_range(1.4, 1.75)
	var k: int = t["points"]
	var harmonics: Array = []
	for f in [2, 3, 4]:
		harmonics.append([f, rng.randf_range(-1.0, 1.0), rng.randf_range(0.0, TAU)])
	var angles: Array = []
	var radii: Array = []
	for i in k:
		var th := TAU * i / k + rng.randf_range(-0.2, 0.2) * TAU / k
		var wave := 0.0
		for h in harmonics:
			wave += h[1] * sin(h[0] * th + h[2])
		angles.append(th)
		radii.append(1.0 + t["noise"] * (wave / 1.6 + rng.randf_range(-0.4, 0.4)))

	# Which slots get a feature: spread round the loop, never next to each other.
	var kinds: Array = []
	kinds.resize(k)
	kinds.fill("")
	var wanted: Array = []
	for i in int(t["sweeps"]):
		wanted.append("sweep")
	for i in int(t["tongues"]):
		wanted.append("tongue")
	for i in int(t["esses"]):
		wanted.append("esses")
	for i in range(wanted.size() - 1, 0, -1):   # shuffle with the seeded rng
		var j := rng.randi() % (i + 1)
		var swap: String = wanted[i]
		wanted[i] = wanted[j]
		wanted[j] = swap
	var free: Array = range(k)
	for kind in wanted:
		var options: Array = []
		for i in free:
			if kinds[(i - 1 + k) % k] == "" and kinds[(i + 1) % k] == "" and kinds[(i + 2) % k] == "":
				options.append(i)
		if options.is_empty():
			return []
		var at: int = options[rng.randi() % options.size()]
		kinds[at] = kind
		free.erase(at)

	var hw: float = t["road"] * 0.5
	var out: Array = []
	for i in k:
		var th: float = angles[i]
		var r: float = radii[i]
		var step: float = TAU / k
		match kinds[i]:
			"tongue":
				# Two legs dug in toward the middle and a U-turn at the tip, wide
				# enough to turn the car round and keep grass between the legs.
				var depth: float = t["depth"] * rng.randf_range(0.85, 1.15)
				var tip := r * (1.0 - depth)
				var sep := 2.0 * (hw + 24.0) + ROAD_GAP + 20.0
				# Chord between the parametric angles th +- half at radius `tip`.
				var stretch := tip * sqrt(pow(a * sin(th), 2.0) + pow(b * cos(th), 2.0))
				var half := asin(clampf(sep * 0.5 / maxf(stretch, 1.0), 0.0, 0.9))
				var mouth := maxf(half * 1.8, step * 0.3)
				out.append(_ellipse(a, b, th - mouth, r))
				for f in [0.12, 0.55]:   # a straight leg in ...
					out.append(_ellipse(a, b, th - half, lerpf(r, tip, f)))
				out.append(_ellipse(a, b, th - half * 0.9, tip))
				out.append(_ellipse(a, b, th + half * 0.9, tip))
				for f in [0.55, 0.12]:   # ... and back out
					out.append(_ellipse(a, b, th + half, lerpf(r, tip, f)))
				out.append(_ellipse(a, b, th + mouth, r))
			"sweep":
				# A broad U into the infield: a long fast bend each way.
				var tip := r * (1.0 - rng.randf_range(0.30, 0.42))
				var sep: float = t["road"] * rng.randf_range(4.0, 6.0)
				var stretch := tip * sqrt(pow(a * sin(th), 2.0) + pow(b * cos(th), 2.0))
				var half := asin(clampf(sep * 0.5 / maxf(stretch, 1.0), 0.0, 0.9))
				var mouth := maxf(half * 1.5, step * 0.35)
				out.append(_ellipse(a, b, th - mouth, r))
				out.append(_ellipse(a, b, th - half, lerpf(r, tip, 0.6)))
				out.append(_ellipse(a, b, th, tip))
				out.append(_ellipse(a, b, th + half, lerpf(r, tip, 0.6)))
				out.append(_ellipse(a, b, th + mouth, r))
			"esses":
				# A zigzag across the slot: in, out, in, out.
				var amp: float = t["noise"] * rng.randf_range(0.45, 0.6)
				var flip := 1.0 if rng.randf() < 0.5 else -1.0
				for j in 4:
					var f := (j - 1.5) / 2.0
					out.append(_ellipse(a, b, th + f * step * 0.45, r * (1.0 + flip * amp)))
					flip = -flip
			_:
				out.append(_ellipse(a, b, th, r))
	if rng.randf() < 0.5:
		out.reverse()   # either way round
	return out


func _ellipse(a: float, b: float, th: float, r: float) -> Vector2:
	return Vector2(cos(th) * a * r, sin(th) * b * r)


func _length(line: PackedVector2Array) -> float:
	var total := 0.0
	for i in line.size():
		total += line[i].distance_to(line[(i + 1) % line.size()])
	return total


## Rotates the waypoints so the first one (the start/finish line) begins the
## straightest, longest stretch between two waypoints.
func _start_on_straight(waypoints: Array, road: float) -> Array:
	var n := waypoints.size()
	var best := 0
	var best_score := -INF
	for i in n:
		var p0: Vector2 = waypoints[(i - 1 + n) % n]
		var p1: Vector2 = waypoints[i]
		var p2: Vector2 = waypoints[(i + 1) % n]
		var p3: Vector2 = waypoints[(i + 2) % n]
		var run := p1.distance_to(p2)
		var turn := absf((p1 - p0).angle_to(p2 - p1)) + absf((p2 - p1).angle_to(p3 - p2))
		var score := run - turn * road * 4.0
		if score > best_score:
			best_score = score
			best = i
	var out: Array = []
	for i in n:
		out.append(waypoints[(best + i) % n])
	return out


# --- Checks (the geometry ones mirror tests/track_test.gd) ---------------------

func _crosses(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var d1 := (d - c).cross(a - c)
	var d2 := (d - c).cross(b - c)
	var d3 := (b - a).cross(c - a)
	var d4 := (b - a).cross(d - a)
	return d1 * d2 < 0.0 and d3 * d4 < 0.0


## True when a closed polyline crosses itself. Segments are bucketed in a grid,
## so only near ones are tested.
func _folds(points: PackedVector2Array) -> bool:
	var n := points.size()
	const CELL := 24.0
	var grid := {}
	for i in n:
		var a := points[i]
		var b := points[(i + 1) % n]
		var lo := Vector2i(floori(minf(a.x, b.x) / CELL), floori(minf(a.y, b.y) / CELL))
		var hi := Vector2i(floori(maxf(a.x, b.x) / CELL), floori(maxf(a.y, b.y) / CELL))
		for cx in range(lo.x, hi.x + 1):
			for cy in range(lo.y, hi.y + 1):
				var key := Vector2i(cx, cy)
				if grid.has(key):
					for j in grid[key]:
						var gap := absi(i - int(j))
						if gap < 2 or n - gap < 2:
							continue
						if _crosses(a, b, points[j], points[(j + 1) % n]):
							return true
					grid[key].append(i)
				else:
					grid[key] = [i]
	return false


func _geometry_ok(line: PackedVector2Array, hw: float) -> bool:
	var n := line.size()
	for i in n:
		var r: float = _tb.bend_radius(line[(i - 1 + n) % n], line[i], line[(i + 1) % n])
		if r < hw + _tb.BEND_MARGIN - 4.0:
			return false
		var step := line[i].distance_to(line[(i + 1) % n])
		if step < 7.0 or step > 13.0:
			return false
	# Two parts of the road keep ROAD_GAP px of grass between them (a grid of
	# cells as wide as that distance: only neighbouring cells can be too close).
	var skip := ceili(PI * (hw + _tb.BEND_MARGIN) / _tb.SPACING)
	var reach := hw * 2.0 + ROAD_GAP
	var grid := {}
	for i in n:
		var c := Vector2i(floori(line[i].x / reach), floori(line[i].y / reach))
		if grid.has(c):
			grid[c].append(i)
		else:
			grid[c] = [i]
	for i in n:
		var c := Vector2i(floori(line[i].x / reach), floori(line[i].y / reach))
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for j in grid.get(c + Vector2i(dx, dy), []):
					var gap := absi(i - int(j))
					if gap < skip or n - gap < skip:
						continue
					if line[i].distance_squared_to(line[j]) < reach * reach:
						return false
	var rim: float = hw + _tb.LIMIT_WIDTH + _tb.KERB_WIDTH + _tb.CASING_WIDTH
	for d in [hw, -hw, rim, -rim]:
		if _folds(_tb.offset(line, d)):
			return false
	return true


## Up to two boost pads, each at the start of one of the longest gentle runs
## (PAD_RUN px with no bend under PAD_BEND), clear of the gates and of each
## other. As fractions of the way round, the way track dicts list them.
func _boost_pads(track: Dictionary, line: PackedVector2Array) -> Array:
	var n := line.size()
	var count: int = track["checkpoint_count"]
	var gates: Array = []
	for j in count:
		gates.append(line[_tb.nearest(line, _tb.spline_point(track["centerline"], float(j) / float(count)))])
	var gentle := PackedByteArray()
	gentle.resize(n)
	for k in n:
		gentle[k] = 1 if _tb.bend_radius(line[(k - 3 + n) % n], line[k], line[(k + 3) % n]) >= PAD_BEND else 0
	var need := int(ceil(PAD_RUN / _tb.SPACING))
	var runs: Array = []   # [start index, run length]
	for i in n:
		if gentle[i] == 0 or gentle[(i - 1 + n) % n] == 1:
			continue   # only where a gentle run begins
		var run := 0
		while run < n and gentle[(i + run) % n] == 1:
			run += 1
		# Start a little into the run, past the end of the bend.
		var at := (i + 4) % n
		if run - 4 < need:
			continue
		var clear := true
		for g in gates:
			if (g as Vector2).distance_to(line[at]) < PAD_GATE_GAP + 10.0:
				clear = false
		if clear:
			runs.append([at, run])
	runs.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
	var picked: Array = []
	for r in runs:
		var far := true
		for p in picked:
			var d := absi(int(r[0]) - int(p))
			if mini(d, n - d) < n / 4:
				far = false
		if far:
			picked.append(r[0])
		if picked.size() == 2:
			break
	picked.sort()
	return picked.map(func(i: int) -> float: return snappedf((i + 0.5) / n, 0.0001))


# --- The bot -----------------------------------------------------------------

func _on_hit() -> void:
	_hits += 1


## Drives one lap of the candidate in a real race (casual, so nothing is saved
## and the walls do not end it). Returns [wall hits, lap seconds, finished].
## A pure-pursuit driver steers the front wheels; when the bend asks for more
## than the front lock gives, it swings the rear the other way (a pivot).
func _bot_lap(cand: Dictionary) -> Array:
	cand["day"] = 0
	_game.daily = _game.daily_level(cand)
	_game.casual = true
	_game.casual_speed = _game.SPEED_MEDIUM   # the circuit's own speed, whatever casual's saved pick
	_game.current_level = _game.DAILY_SLOT
	change_scene_to_file("res://scenes/Main.tscn")
	for i in 3:
		await physics_frame
	var race = current_scene
	var car = get_first_node_in_group("car")
	_hits = 0
	car.wall_touched.connect(_on_hit)
	var line: PackedVector2Array = _tb.centerline(_game.daily["track"])
	var n := line.size()
	while race._state == race.State.COUNTDOWN:
		await physics_frame
	var last_i: int = _tb.nearest(line, car.position)
	var progress := 0
	var frames := 0
	var stuck := 0
	while progress < n and frames < 60 * 150:
		var pos: Vector2 = car.position
		var speed: float = car.velocity.length()
		var i := _near(line, pos, last_i)
		var step := i - last_i
		if step > n / 2:
			step -= n
		elif step < -n / 2:
			step += n
		progress += step
		last_i = i
		var look := 30.0 + speed * 0.12
		var target := line[(i + int(look / 10.0)) % n]
		var fwd: Vector2 = Vector2.from_angle(car.rotation - PI / 2.0)
		var to := target - pos
		var alpha := fwd.angle_to(to)
		var want: float = atan(2.0 * car.wheelbase * sin(alpha) / maxf(to.length(), 1.0))
		var lock: float = car.lock_factor(speed)
		var max_f: float = deg_to_rad(car.max_steer_aligned_deg) * lock
		var front := clampf(want / max_f, -1.0, 1.0)
		var rear := 0.0
		if absf(want) > max_f * 0.9:
			var max_o: float = deg_to_rad(car.max_steer_opposed_deg) * lock
			front = signf(want)
			rear = -clampf((absf(want) - max_o * 0.5) / max_o, 0.0, 1.0) * signf(want)
		_input.touch_front = front
		_input.touch_rear = rear
		_input.touch_boost = false
		race._wall_touches = 0
		await physics_frame
		frames += 1
		stuck = stuck + 1 if speed < 15.0 else 0
		if stuck > 180:
			break
	car.wall_touched.disconnect(_on_hit)
	_input.touch_front = 0.0
	_input.touch_rear = 0.0
	_input.touch_boost = false
	return [_hits, frames / 60.0, progress >= n]


## The centre-line point nearest `pos`, searched near the last one (fast).
func _near(line: PackedVector2Array, pos: Vector2, last: int) -> int:
	var n := line.size()
	var best := last
	var best_d := INF
	for k in range(-40, 41):
		var i := posmod(last + k, n)
		var d := line[i].distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = i
	return best


# --- Hand-made levels, for comparison ------------------------------------------

func _stats() -> void:
	for i in _game.level_count():
		var lv: Dictionary = _game.get_level(i)
		var line: PackedVector2Array = _tb.centerline(lv["track"])
		var bounds := Rect2(line[0], Vector2.ZERO)
		for p in line:
			bounds = bounds.expand(p)
		print("%s  %5.0f px  box %4.0f x %4.0f  road %3.0f  %s" % [lv["name"], _length(line), bounds.size.x,
			bounds.size.y, lv["track"]["road_width"], _tightness(line)])


## How twisty a line is: how much of it bends tighter than 150 / 300 px.
func _tightness(line: PackedVector2Array) -> String:
	var n := line.size()
	var tight := 0
	var medium := 0
	for k in n:
		var r: float = _tb.bend_radius(line[(k - 3 + n) % n], line[k], line[(k + 3) % n])
		if r < 150.0:
			tight += 1
		elif r < 300.0:
			medium += 1
	return "bends <150: %4.1f%%  <300: %4.1f%%" % [100.0 * tight / n, 100.0 * medium / n]


# --- Merging ranges into the game's and the server's files ---------------------

## Joins every days_*.json in `dir`; `onto_bank`: into the current bank,
## replacing only the days they hold (each day once, else it stops).
func _merge(dir: String, onto_bank := false) -> void:
	var folder := _abs(dir)
	var by_day := {}
	if onto_bank:
		var bank: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/daily_tracks.json"))
		for d in bank["days"]:
			by_day[int(d["day"])] = d
	var replaced := {}
	for f in DirAccess.get_files_at(folder):
		if f.begins_with("days_") and f.ends_with(".json"):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(f)))
			for d in data["days"]:
				var day := int(d["day"])
				if replaced.has(day):
					push_error("day %d is in more than one file in %s" % [day, folder])
					quit(1)
					return
				replaced[day] = true
				by_day[day] = d
	var all: Array = by_day.values()
	all.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["day"]) < int(y["day"]))
	for i in all.size():
		if int(all[i]["day"]) != i + 1:
			push_error("days are not 1..%d without gaps (day %d at %d)" % [all.size(), int(all[i]["day"]), i + 1])
			quit(1)
			return
	var days: Array = []
	var ts: PackedStringArray = []
	for d in all:
		var entry := {}
		for key in ["day", "tier", "road_width", "max_speed", "accel_force", "checkpoint_count", "boost_pads",
				"gold", "silver", "bronze", "centerline"]:
			entry[key] = d[key]
		entry["day"] = int(d["day"])
		entry["tier"] = int(d["tier"])
		entry["checkpoint_count"] = int(d["checkpoint_count"])
		days.append(entry)
		var flat: Array = []
		for p in d["centerline"]:
			flat.append(int(p[0]))
			flat.append(int(p[1]))
		ts.append("  [%d, %d, %d, %s, %s, %s, [%s]]," % [int(d["tier"]), int(d["max_speed"]), int(d["road_width"]),
			_num(d["gold"]), _num(d["silver"]), _num(d["bronze"]),
			",".join(flat.map(func(v: int) -> String: return str(v)))])
	var json_path := ProjectSettings.globalize_path("res://data/daily_tracks.json")
	DirAccess.make_dir_recursive_absolute(json_path.get_base_dir())
	_write(json_path, JSON.stringify({"first_day": 1, "days": days}))
	var ts_path := ProjectSettings.globalize_path("res://reddit/src/server/daily-tracks.ts")
	_write(ts_path, """// GENERATED by tools/daily_tracks.gd (--merge). Do not edit by hand.
// The daily circuits, one per day from Daily Circuit #1 (index 0), never
// repeating: [tier (1 = Monday, the easiest ... 7 = Sunday), top speed, road
// width, gold, silver, bronze (medal times in seconds, from the bot's lap),
// waypoints as x, y pairs]. The game's copy is data/daily_tracks.json.
// The server reads them for the post's splash, to know which days have one,
// for the medals in a player's record and to turn away impossible times.

export type DailyTrackRow = readonly [number, number, number, number, number, number, readonly number[]];

export const DAILY_TRACKS: readonly DailyTrackRow[] = [
%s
];
""" % "\n".join(ts))
	print("merged %d days into %s and %s" % [days.size(), json_path, ts_path])


## A medal time as TypeScript writes it: 38.5, 41 (no trailing ".0").
func _num(v: Variant) -> String:
	var f := float(v)
	return str(int(f)) if is_equal_approx(f, roundf(f)) else str(f)


func _abs(path: String) -> String:
	if path.is_absolute_path():
		return path
	return ProjectSettings.globalize_path("res://").path_join(path)


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("cannot write " + path)
		return
	f.store_string(text)
	f.close()
