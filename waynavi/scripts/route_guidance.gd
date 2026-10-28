class_name RouteGuidance
extends RefCounted
## Pure decision rules for walking guidance: when a fix counts as arrival, when
## a route is worth rebuilding, which step is current, and how the route line is
## cleaned before drawing. No scene tree, no data files — so `test_routes.gd`
## can exercise every rule directly.

## Arrival needs the walker inside this radius, or 1.5x the GPS accuracy when
## that is wider (a coarse fix must not claim you are at the door).
const ARRIVE_MIN_M := 8.0
const ARRIVE_ACC_MULT := 1.5
## Consecutive fixes that must agree before the arrival card is shown.
const ARRIVE_FIXES := 3

## A route is only replaced when the new one is meaningfully shorter, so noise
## between two parallel walkways cannot make the line flicker.
const REROUTE_MIN_GAIN_M := 15.0
const REROUTE_MIN_GAIN_FRAC := 0.25
## Off the line for this many fixes, this far away, and the route is rebuilt
## from the walker's real position.
const REROUTE_OFF_M := 12.0
const REROUTE_OFF_FIXES := 2

## A step is only retired once the walker is this far past its corner, and only
## handed back to the previous step after the same margin in reverse.
const STEP_HYSTERESIS_M := 3.0

## Beyond this the walker is treated as off the mapped network: the sheet asks
## them to head for the nearest walkway instead of pretending a leg starts there.
const OFF_PATH_M := 40.0


static func arrival_radius(accuracy_m: float) -> float:
	return maxf(ARRIVE_MIN_M, ARRIVE_ACC_MULT * maxf(accuracy_m, 0.0))


static func arrival_hit(distance_m: float, accuracy_m: float) -> bool:
	return distance_m <= arrival_radius(accuracy_m)


## Runs the arrival counter: one more fix inside the radius, or a reset.
static func arrival_update(count: int, inside: bool) -> int:
	return count + 1 if inside else 0


static func arrived(count: int, distance_m: float, accuracy_m: float) -> bool:
	return arrival_hit(distance_m, accuracy_m) and count >= ARRIVE_FIXES


## True when the current route should be replaced by one of `new_m` metres.
## `off_m` is the walker's perpendicular distance from the line and
## `off_streak` how many consecutive fixes it has been that far out.
static func should_reroute(current_m: float, new_m: float, off_m: float,
		off_streak: int) -> bool:
	if off_m > REROUTE_OFF_M and off_streak >= REROUTE_OFF_FIXES:
		return true
	if current_m <= 0.0:
		return true
	var gain := current_m - new_m
	var floor_gain := maxf(REROUTE_MIN_GAIN_M, current_m * REROUTE_MIN_GAIN_FRAC)
	return gain >= floor_gain


## Index of the step being walked, with hysteresis around each corner so the
## text does not oscillate when a fix lands on the boundary.
static func step_index(steps: Array, arc_m: float, previous: int,
		hysteresis_m: float = STEP_HYSTERESIS_M) -> int:
	if steps.is_empty():
		return 0
	var idx: int = clampi(previous, 0, steps.size() - 1)
	while idx + 1 < steps.size() \
			and arc_m >= float(steps[idx + 1].get("at_m", 0.0)) + hysteresis_m:
		idx += 1
	while idx > 0 and arc_m < float(steps[idx].get("at_m", 0.0)) - hysteresis_m:
		idx -= 1
	return idx


## Drops points that sit on top of each other, which is what makes a route draw
## a cap or a doubled line where two vertices describe the same spot.
static func dedupe(pts: PackedVector2Array, min_dist: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		if out.is_empty() or out[out.size() - 1].distance_to(p) >= min_dist:
			out.append(p)
	if out.size() >= 2 and out[0].distance_to(out[out.size() - 1]) < min_dist:
		out.remove_at(out.size() - 1)
	return out


## Arc length of the point on `pts` closest to `p`, in the same units as `pts`.
static func arc_length_at(pts: PackedVector2Array, p: Vector2) -> float:
	if pts.size() < 2:
		return 0.0
	var best_d := INF
	var best_arc := 0.0
	var acc := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_to(p)
		if d < best_d:
			best_d = d
			best_arc = acc + a.distance_to(q)
		acc += a.distance_to(b)
	return best_arc


## Perpendicular distance from `p` to the polyline `pts`.
static func distance_to_polyline(pts: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for i in range(1, pts.size()):
		var q := Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i])
		best = minf(best, q.distance_to(p))
	return best


## Keeps one chosen entrance for a building instead of re-picking the nearest
## door on every fix (which flip-flopped three times past Values Education).
## Switching requires another door to be better by a wide margin, repeatedly.
class DoorPick:
	const SWITCH_M := 20.0
	const SWITCH_FIXES := 3

	var door := ""
	var _better_streak := 0

	func update(best_door: String, best_len: float, current_len: float) -> String:
		if best_door == "":
			return door
		if door == "":
			door = best_door
			_better_streak = 0
			return door
		if best_door == door:
			_better_streak = 0
			return door
		if current_len - best_len > SWITCH_M:
			_better_streak += 1
			if _better_streak >= SWITCH_FIXES:
				door = best_door
				_better_streak = 0
		else:
			_better_streak = 0
		return door

	func reset() -> void:
		door = ""
		_better_streak = 0
