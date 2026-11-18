extends RefCounted
## Smoothing for the two noisy inputs the map shows live: the compass heading
## and the GPS position. Pure logic (no scene tree) so `test_routes.gd` can
## drive them with synthetic samples.
##
##   const Filters := preload("res://waynavi/scripts/motion_filters.gd")
##   var hf = Filters.HeadingFilter.new()
##   var shown: float = hf.update(raw_deg, delta)


## Circular exponential low-pass for a compass heading (degrees clockwise from
## north). Plain averaging breaks at the 359 -> 0 seam, so the filter steps
## along the shortest arc instead.
##
## The time constant adapts: small wobble (hand shake, magnetometer noise) is
## filtered heavily so the needle stays calm, while a deliberate turn of tens
## of degrees is followed quickly so the dial never feels laggy. A single
## sample that jumps far away (a magnetic spike near a steel door or a car) is
## held until it persists, so one bad reading cannot spin the dial around.
class HeadingFilter:
	## Time constant used for small corrections: calm needle when nearly still.
	const TAU_SLOW_S := 0.35
	## Time constant used for big corrections: a real turn is followed quickly.
	const TAU_FAST_S := 0.10
	## Error (deg) at which the fast time constant applies fully.
	const FAST_DEG := 25.0
	## Changes smaller than this are ignored entirely (sensor wobble).
	const DEADBAND_DEG := 1.2
	## A jump larger than this is treated as a possible spike...
	const SPIKE_DEG := 100.0
	## ...and only followed once it has persisted this long.
	const SPIKE_HOLD_S := 0.30

	## Filtered heading in degrees [0, 360), or -1 before the first sample.
	var value := -1.0
	var _spike_s := 0.0

	func reset() -> void:
		value = -1.0
		_spike_s = 0.0

	## Jumps straight to `deg` (used when the meaning of the dial changes, for
	## example a new destination, so it does not sweep across the card).
	func snap(deg: float) -> void:
		value = fposmod(deg, 360.0) if deg >= 0.0 else -1.0
		_spike_s = 0.0

	## Feeds one raw sample (`raw` < 0 means "no reading") and returns the
	## filtered heading. `dt` is the time since the previous call in seconds.
	func update(raw: float, dt: float) -> float:
		if raw < 0.0 or is_nan(raw):
			return value
		raw = fposmod(raw, 360.0)
		if value < 0.0:
			value = raw
			return value
		var err := wrapf(raw - value, -180.0, 180.0)
		var mag := absf(err)
		if mag > SPIKE_DEG:
			_spike_s += maxf(dt, 0.0)
			if _spike_s < SPIKE_HOLD_S:
				return value
		else:
			_spike_s = 0.0
		if mag < DEADBAND_DEG:
			return value
		var t := clampf((mag - DEADBAND_DEG) / FAST_DEG, 0.0, 1.0)
		var tau := lerpf(TAU_SLOW_S, TAU_FAST_S, t)
		var alpha := 1.0 - exp(-maxf(dt, 0.0) / tau)
		value = fposmod(value + err * alpha, 360.0)
		return value


## A constant-velocity Kalman filter for a GPS fix. The estimate is a position
## and a walking velocity: between fixes it is carried forward along that
## velocity, then blended with the new fix in proportion to how much each can
## be trusted. The older position-only smoother had no notion of motion, so a
## steady walker's dot trailed 4-5 m behind; predicting along the velocity
## removes that lag while standing-still noise is still damped.
##
## Both axes share one 2x2 covariance (same noise east and north). A fix that
## lands far outside both error circles is taken as-is (the phone re-acquired
## after a tunnel or the app resumed) instead of being dragged in.
class PositionFilter:
	## Walking acceleration noise in m/s^2: how quickly speed or direction may
	## change. Higher = follows turns faster, smooths less.
	const ACCEL_MPS2 := 0.8
	## Velocity uncertainty a fresh estimate starts with (unknown walking speed).
	const SEED_VEL_SD := 1.5
	## Nobody walks faster than this; a larger velocity is GPS noise.
	const MAX_SPEED_MPS := 3.0
	## Accuracy floor so a phone claiming 0 m does not freeze the estimate.
	const MIN_ACC_M := 2.0
	## The reported accuracy never drops below this fraction of the raw one:
	## GPS errors are correlated, so the blend is not as precise as the maths says.
	const ACC_FLOOR_FRAC := 0.6
	## Re-seed when a fix is this many combined error radii away.
	const RESEED_SIGMAS := 3.0
	const M_PER_DEG_LAT := 111320.0

	var lat := 0.0
	var lng := 0.0
	## Velocity in m/s, x east and y north.
	var vel := Vector2.ZERO
	## Covariance [position, position-velocity, velocity]; variance < 0 = no fix yet.
	var variance := -1.0
	var _pv := 0.0
	var _vv := 0.0
	var _t_ms := 0

	func reset() -> void:
		variance = -1.0

	func has_estimate() -> bool:
		return variance >= 0.0

	## Returns Vector3(lat, lng, accuracy_m) of the smoothed fix.
	func update(lat_in: float, lng_in: float, acc_m: float, t_ms: int) -> Vector3:
		var acc := maxf(acc_m, MIN_ACC_M)
		if variance < 0.0:
			return _seed(lat_in, lng_in, acc, t_ms)
		var dt := maxf(float(t_ms - _t_ms) / 1000.0, 0.0)
		_t_ms = t_ms
		var m_lng := M_PER_DEG_LAT * cos(deg_to_rad(lat))
		# predict: carry the position along the velocity
		lat += vel.y * dt / M_PER_DEG_LAT
		lng += vel.x * dt / m_lng
		var q := ACCEL_MPS2 * ACCEL_MPS2
		variance += 2.0 * dt * _pv + dt * dt * _vv + q * pow(dt, 4) / 4.0
		_pv += dt * _vv + q * pow(dt, 3) / 2.0
		_vv += q * dt * dt
		var r := Vector2((lng_in - lng) * m_lng, (lat_in - lat) * M_PER_DEG_LAT)
		if r.length() > RESEED_SIGMAS * (sqrt(variance) + acc):
			return _seed(lat_in, lng_in, acc, t_ms)
		var s := variance + acc * acc
		var k_pos := variance / s
		var k_vel := _pv / s
		lat += k_pos * r.y / M_PER_DEG_LAT
		lng += k_pos * r.x / m_lng
		vel = (vel + k_vel * r).limit_length(MAX_SPEED_MPS)
		_vv -= k_vel * _pv
		_pv *= 1.0 - k_pos
		variance *= 1.0 - k_pos
		return Vector3(lat, lng, maxf(sqrt(variance), acc * ACC_FLOOR_FRAC))

	func _seed(lat_in: float, lng_in: float, acc: float, t_ms: int) -> Vector3:
		lat = lat_in
		lng = lng_in
		vel = Vector2.ZERO
		variance = acc * acc
		_pv = 0.0
		_vv = SEED_VEL_SD * SEED_VEL_SD
		_t_ms = t_ms
		return Vector3(lat, lng, acc)


## Holds a yes/no state until the opposite answer has lasted `hold_s`, so a
## walker on the edge of a walkway does not make the marker flicker between
## arrow and dot.
class Debounce:
	var hold_s := 1.5
	var value := false
	var _pending_s := 0.0

	func update(want: bool, dt: float) -> bool:
		if want == value:
			_pending_s = 0.0
			return value
		_pending_s += maxf(dt, 0.0)
		if _pending_s >= hold_s:
			value = want
			_pending_s = 0.0
		return value


## Keeps the walker moving while the GPS drops out (covered walkways, roofs).
## Each footfall seen on the accelerometer advances the position one stride
## along the compass heading. Without an accelerometer (desktop, a phone that
## reports nothing) it coasts at the last GPS walking speed for a few seconds.
## The result is metres east (x) and north (y) of where it was reset; the
## caller turns that back into lat/lng.
class DeadReckoner:
	const STRIDE_M := 0.7
	## Acceleration above gravity (m/s^2) a footfall must reach, and the level
	## it must drop under before the next one counts.
	const STEP_HI := 1.2
	const STEP_LO := 0.3
	## Nobody takes more than ~3 steps a second.
	const MIN_STEP_S := 0.3
	## Coasting on speed alone is a guess; stop guessing after this long.
	const MAX_COAST_S := 8.0

	var offset := Vector2.ZERO
	var steps := 0
	var _armed := true
	var _since_step := 10.0
	var _coast_s := 0.0
	var _gravity := -1.0

	func reset() -> void:
		offset = Vector2.ZERO
		steps = 0
		_armed = true
		_since_step = 10.0
		_coast_s = 0.0

	## `accel_mag` is |accelerometer| in m/s^2 (gravity included), <= 0 when
	## there is no sensor. `heading_deg` < 0 means no direction: nothing moves.
	func update(accel_mag: float, heading_deg: float, speed_mps: float, dt: float) -> Vector2:
		if heading_deg < 0.0:
			return offset
		var r := deg_to_rad(heading_deg)
		var dir := Vector2(sin(r), cos(r))
		_since_step += dt
		if accel_mag > 0.0:
			# a slow average of the magnitude is gravity; what is left is the step
			_gravity = accel_mag if _gravity < 0.0 else lerpf(_gravity, accel_mag, 0.02)
			var a := accel_mag - _gravity
			if _armed and a > STEP_HI and _since_step >= MIN_STEP_S:
				_armed = false
				_since_step = 0.0
				steps += 1
				offset += dir * STRIDE_M
			elif a < STEP_LO:
				_armed = true
		elif _coast_s < MAX_COAST_S:
			_coast_s += dt
			offset += dir * speed_mps * dt
		return offset
