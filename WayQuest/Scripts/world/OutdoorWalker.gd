# Scripts/world/OutdoorWalker.gd
# A person strolling outside the classroom: picks a spot on the walkway or lawn, walks there with
# the low-poly walk animation, pauses (idle, sometimes a wave), then picks the next spot.
# No physics or navigation mesh needed; spots are chosen away from trees.
extends Node3D
class_name OutdoorWalker

@export var preset: StringName = &""
@export var seed_value: int = 1
@export var ground_y: float = 2.64
@export var ring: Rect2 = Rect2()
@export var lawn_bounds: Rect2 = Rect2()
var avoid_spots: Array[Vector2] = []
## Never walk into or across this area (the building).
@export var keep_out: Rect2 = Rect2()

## World units (a person is ~6 tall here).
const BASE_HEIGHT := 6.2
const WALK_SPEED := 3.0

var humanoid: LowPolyHumanoid
var _rng := RandomNumberGenerator.new()
var _target: Vector3
var _state: StringName = &"idle"
var _wait: float = 0.0


func _ready() -> void:
	_rng.seed = seed_value
	humanoid = LowPolyHumanoid.new()
	if preset != &"":
		humanoid.apply_preset(preset)
	else:
		_random_outfit()
	humanoid.body_height = BASE_HEIGHT * _rng.randf_range(0.92, 1.08) * (humanoid.body_height / 1.75 if preset != &"" else 1.0)
	add_child(humanoid)
	rotation.y = _rng.randf() * TAU
	_pick_next(true)


func _random_outfit() -> void:
	var shirts := [Color(0.85, 0.3, 0.3), Color(0.25, 0.55, 0.85), Color(0.9, 0.8, 0.25), Color(0.3, 0.7, 0.45), Color(0.6, 0.4, 0.8), Color(0.9, 0.9, 0.92), Color(0.95, 0.55, 0.2)]
	var pants := [Color(0.2, 0.22, 0.3), Color(0.3, 0.27, 0.22), Color(0.15, 0.15, 0.17), Color(0.4, 0.45, 0.55)]
	var skins := [Color(0.9, 0.72, 0.58), Color(0.78, 0.58, 0.42), Color(0.6, 0.42, 0.3), Color(0.95, 0.8, 0.68)]
	var hairs := [Color(0.1, 0.08, 0.07), Color(0.25, 0.16, 0.1), Color(0.5, 0.35, 0.18), Color(0.08, 0.08, 0.1)]
	humanoid.shirt_color = shirts[_rng.randi() % shirts.size()]
	humanoid.pants_color = pants[_rng.randi() % pants.size()]
	humanoid.skin_color = skins[_rng.randi() % skins.size()]
	humanoid.hair_color = hairs[_rng.randi() % hairs.size()]
	humanoid.hair_style = LowPolyHumanoid.HairStyle.BOB if _rng.randf() < 0.4 else LowPolyHumanoid.HairStyle.SHORT
	humanoid.glasses = _rng.randf() < 0.25
	humanoid.build = _rng.randf_range(0.88, 1.08)
	humanoid.model_glb = LowPolyHumanoid.STUDENT_MODELS[_rng.randi() % LowPolyHumanoid.STUDENT_MODELS.size()]


func _process(delta: float) -> void:
	if humanoid == null or humanoid.anim_player == null:
		return
	match _state:
		&"walk":
			var to := _target - global_position
			to.y = 0.0
			var dist := to.length()
			if dist < 0.8:
				_state = &"idle"
				_wait = _rng.randf_range(1.5, 5.0)
				_play(&"idle", 1.0)
				if _rng.randf() < 0.25:
					humanoid.anim_player.play(&"talk")     # a little wave / gesture
				return
			var dir := to / dist
			global_position += dir * WALK_SPEED * delta
			global_position.y = ground_y
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 6.0, 0.0, 1.0))
		_:
			_wait -= delta
			if _wait <= 0.0:
				_pick_next(false)


func _pick_next(first: bool) -> void:
	var p := Vector2.ZERO
	var from := Vector2(global_position.x, global_position.z)
	var found := false
	for attempt in 30:
		if _rng.randf() < 0.7 and ring.size != Vector2.ZERO:
			p = _point_on_ring()
		else:
			p = Vector2(
				_rng.randf_range(lawn_bounds.position.x, lawn_bounds.end.x),
				_rng.randf_range(lawn_bounds.position.y, lawn_bounds.end.y))
		var ok := true
		for s in avoid_spots:
			if s.distance_to(p) < 4.0:
				ok = false
				break
		if ok and not _segment_clear(from, p):
			ok = false
		if ok:
			found = true
			break
	if not found:
		# No safe destination this time: stay put a moment and try again.
		_state = &"idle"
		_wait = 1.0
		_play(&"idle", 1.0)
		return
	_target = Vector3(p.x, ground_y, p.y)
	_state = &"walk"
	# Walk cycle is authored for ~1.8 m/s on a 1.7 m person; slow it to match this world's scale.
	_play(&"walk", WALK_SPEED / (humanoid.body_height * 1.06))


## True when the straight walk from `a` to `b` never enters the keep-out area (the building).
func _segment_clear(a: Vector2, b: Vector2) -> bool:
	if keep_out.size == Vector2.ZERO:
		return true
	var steps := int(a.distance_to(b) / 2.0) + 1
	for i in steps + 1:
		if keep_out.has_point(a.lerp(b, float(i) / float(steps))):
			return false
	return true


func _point_on_ring() -> Vector2:
	# A random point on the middle of the walkway strip.
	var inner := ring.grow(-4.5)
	var side := _rng.randi() % 4
	match side:
		0: return Vector2(_rng.randf_range(inner.position.x, inner.end.x), inner.position.y)
		1: return Vector2(_rng.randf_range(inner.position.x, inner.end.x), inner.end.y)
		2: return Vector2(inner.position.x, _rng.randf_range(inner.position.y, inner.end.y))
		_: return Vector2(inner.end.x, _rng.randf_range(inner.position.y, inner.end.y))


func _play(clip: StringName, speed: float) -> void:
	humanoid.anim_player.speed_scale = speed
	humanoid.anim_player.play(clip)
