class_name RouteGuidance
extends RefCounted
## Pure decision rules for walking guidance: when a fix counts as arrival, when
## a route is worth rebuilding, which step is current, and how the route line is
## cleaned before drawing. No scene tree, no data files — so `test_routes.gd`
## can exercise every rule directly.

## Arrival radius: the GPS accuracy, but never tighter than ARRIVE_MIN_M (a good
## fix still wobbles a few metres) and never wider than ARRIVE_MAX_M. Without
## the cap a 30 m indoor fix used to stretch the circle to 45 m and fire early,
## and without the floor a walker at the door waited for a perfect fix.
const ARRIVE_MIN_M := 6.0
const ARRIVE_MAX_M := 15.0
const ARRIVE_ACC_MULT := 1.0
## Fixes inside the radius needed before the arrival card is shown. The
## counter steps back by one on a miss instead of resetting, so one stray
## indoor fix does not restart the wait at the door.
const ARRIVE_FIXES := 2
## With the fix snapped onto the route, this little route left counts as being
## at the destination (the route ends at the door, the walker may stop short).
const ARRIVE_ROUTE_LEFT_M := 5.0
## Inside the destination's own footprint counts as arrived once the route says
## the walker is at most this far from the door (indoor GPS lands inside walls).
const ARRIVE_FOOTPRINT_LEFT_M := 30.0

## Marker snapping: a fix this close to the route line is drawn and measured on
## the line (perpendicular GPS noise removed). The reach follows the accuracy,
## within these bounds; farther out the raw fix is used so going off-route
## still shows and still triggers a reroute.
const SNAP_MIN_M := 5.0
const SNAP_MAX_M := 15.0

## A route is only replaced when the new one is meaningfully shorter, so noise
## between two parallel walkways cannot make the line flicker.
const REROUTE_MIN_GAIN_M := 15.0
const REROUTE_MIN_GAIN_FRAC := 0.25
## Off the line for this many fixes, this far away, and the route is rebuilt
## from the walker's real position. The distance follows the GPS accuracy
## between these bounds, so small drift never reroutes and a wrong turn does.
const REROUTE_OFF_MIN_M := 6.0
const REROUTE_OFF_M := 10.0
const REROUTE_OFF_FIXES := 2

## A step is only retired once the walker is this far past its corner, and only
## handed back to the previous step after the same margin in reverse.
const STEP_HYSTERESIS_M := 3.0

## Route simplification: a leg shorter than this is a jog, not a turn worth
## its own instruction, so it is folded into the leg before it.
const MIN_LEG_M := 12.0
## Neighbouring legs closer than this in heading read as one direction.
const TURN_DEG := 40.0

## Beyond this the walker is treated as off the mapped network: the sheet asks
## them to head for the nearest walkway instead of pretending a leg starts there.
const OFF_PATH_M := 40.0


static func arrival_radius(accuracy_m: float) -> float:
	return clampf(ARRIVE_ACC_MULT * maxf(accuracy_m, 0.0), ARRIVE_MIN_M, ARRIVE_MAX_M)


static func arrival_hit(distance_m: float, accuracy_m: float) -> bool:
	return distance_m <= arrival_radius(accuracy_m)


## Runs the arrival counter: one more fix inside the radius, or one step back.
## Capped just above ARRIVE_FIXES so a long wait inside cannot bank credit.
static func arrival_update(count: int, inside: bool) -> int:
	if inside:
		return mini(count + 1, ARRIVE_FIXES + 1)
	return maxi(count - 1, 0)


## How far from the route line a fix may be and still be snapped onto it.
static func snap_reach(accuracy_m: float) -> float:
	return clampf(maxf(accuracy_m, 0.0), SNAP_MIN_M, SNAP_MAX_M)


static func should_snap(off_line_m: float, accuracy_m: float) -> bool:
	return off_line_m <= snap_reach(accuracy_m)


## The point on `pts` closest to `p`.
static func closest_point_on_polyline(pts: PackedVector2Array, p: Vector2) -> Vector2:
	if pts.size() == 1:
		return pts[0]
	var best := p
	var best_d := INF
	for i in range(1, pts.size()):
		var q := Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i])
		var d := q.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = q
	return best


## The point `arc` units along `pts` (clamped to the ends).
static func point_at_arc(pts: PackedVector2Array, arc: float) -> Vector2:
	if pts.is_empty():
		return Vector2.ZERO
	if arc <= 0.0:
		return pts[0]
	var acc := 0.0
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		if acc + seg >= arc:
			return pts[i - 1].lerp(pts[i], (arc - acc) / maxf(seg, 0.0001))
		acc += seg
	return pts[pts.size() - 1]


## How far off the route line counts as off route for a fix this accurate.
static func off_route_limit(accuracy_m: float) -> float:
	return clampf(accuracy_m, REROUTE_OFF_MIN_M, REROUTE_OFF_M)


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


## Merges legs ({heading, dist, idx}) so the step list has no run of tiny
## left/right turns: a short leg joins the previous one, and two legs that end
## up pointing the same way become one (length-weighted heading).
static func simplify_legs(legs: Array, min_m: float = MIN_LEG_M,
		turn_deg: float = TURN_DEG) -> Array:
	var out: Array = []
	for leg in legs:
		var l: Dictionary = leg.duplicate()
		if not out.is_empty():
			var p: Dictionary = out[out.size() - 1]
			var turn := absf(wrapf(float(l["heading"]) - float(p["heading"]), -180.0, 180.0))
			if float(l["dist"]) < min_m or turn < turn_deg:
				if turn < turn_deg:
					var v := Vector2.from_angle(deg_to_rad(float(p["heading"]))) * float(p["dist"]) \
						+ Vector2.from_angle(deg_to_rad(float(l["heading"]))) * float(l["dist"])
					p["heading"] = fposmod(rad_to_deg(v.angle()), 360.0)
				p["dist"] = float(p["dist"]) + float(l["dist"])
				p["idx"] = l["idx"]
				continue
		out.append(l)
	# a short opening leg is folded forward instead
	if out.size() > 1 and float(out[0]["dist"]) < min_m:
		out[1]["dist"] = float(out[1]["dist"]) + float(out[0]["dist"])
		out.remove_at(0)
	return out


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
