# Scripts/world/OutdoorScenery.gd
# Procedural low-poly campus around the classroom, replacing the old 360 photo backdrop:
# sky, lawn, concrete walkway, road, trees, neighbouring school blocks, fence, lamp posts,
# benches, a basketball court, a flagpole and people walking around outside.
#
# The classroom model is a box: x [-17.2, 11.0], z [-14.8, 42.7], floor at y = 2.66. World units
# are about 3.5 per metre (a person is ~6 units tall). Everything is built in code, so there are
# no new asset files.
extends Node3D
class_name OutdoorScenery

@export var ground_y: float = 2.64
@export var building: Rect2 = Rect2(-17.2, -14.8, 28.2, 57.5)   # x, z, width, depth
@export var walker_count: int = 10
@export var scenery_seed: int = 4242
@export var replace_sky: bool = true

const WALK_MARGIN := 9.0          # width of the concrete walkway around the building
const LAWN_HALF := 95.0

var _rng := RandomNumberGenerator.new()
var _tree_spots: Array[Vector2] = []
var _walkers: Array[Node3D] = []


func _ready() -> void:
	_rng.seed = scenery_seed
	if replace_sky:
		_setup_sky()
	_build_ground()
	_build_walkway()
	_build_road()
	_build_trees()
	_build_neighbor_blocks()
	_build_fence()
	_build_props()
	var count := walker_count
	if Global.is_mobile:
		count = mini(count, 5)
	_spawn_walkers(count)


# ── Sky ─────────────────────────────────────────────────────────────────────

func _setup_sky() -> void:
	var scene := get_tree().current_scene
	var we := scene.find_child("WorldEnvironment", true, false) as WorldEnvironment if scene else null
	if we == null or we.environment == null:
		return
	var env := we.environment.duplicate() as Environment
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.46, 0.86)
	sky_mat.sky_horizon_color = Color(0.72, 0.86, 0.96)
	sky_mat.sky_curve = 0.18
	sky_mat.ground_horizon_color = Color(0.62, 0.78, 0.68)
	sky_mat.ground_bottom_color = Color(0.36, 0.5, 0.36)
	sky_mat.sun_angle_max = 30.0
	sky_mat.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.fog_enabled = true
	env.fog_light_color = Color(0.74, 0.86, 0.95)
	env.fog_density = 0.0007
	we.environment = env


# ── Ground, walkway, road ───────────────────────────────────────────────────

func _flat_material(color: Color, rough: float = 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = _flat_material(color)
	parent.add_child(mi)
	return mi


func _build_ground() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.28, 0.52, 0.22), Color(0.4, 0.64, 0.28)])
	tex.color_ramp = grad
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_scale = Vector3(40, 40, 1)
	m.roughness = 1.0
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	plane.mesh = pm
	plane.material_override = m
	plane.position = Vector3(building.get_center().x, ground_y, building.get_center().y)
	add_child(plane)
	# Walkable floor for anything that wants to stand outside.
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(900, 0.5, 900)
	cs.shape = shape
	body.position = Vector3(building.get_center().x, ground_y - 0.25, building.get_center().y)
	body.add_child(cs)
	add_child(body)


func _walkway_rect() -> Rect2:
	return building.grow(WALK_MARGIN)


func _build_walkway() -> void:
	var r := _walkway_rect()
	var concrete := Color(0.72, 0.72, 0.7)
	var y := ground_y + 0.03
	_box(Vector3(r.size.x, 0.06, WALK_MARGIN), Vector3(r.get_center().x, y, r.position.y + WALK_MARGIN * 0.5), concrete)
	_box(Vector3(r.size.x, 0.06, WALK_MARGIN), Vector3(r.get_center().x, y, r.end.y - WALK_MARGIN * 0.5), concrete)
	_box(Vector3(WALK_MARGIN, 0.06, r.size.y - WALK_MARGIN * 2.0), Vector3(r.position.x + WALK_MARGIN * 0.5, y, r.get_center().y), concrete)
	_box(Vector3(WALK_MARGIN, 0.06, r.size.y - WALK_MARGIN * 2.0), Vector3(r.end.x - WALK_MARGIN * 0.5, y, r.get_center().y), concrete)
	# A path from the east side to the road.
	_box(Vector3(60.0, 0.05, 6.0), Vector3(r.end.x + 30.0, y, 10.0), Color(0.78, 0.76, 0.7))


func _build_road() -> void:
	var cx := building.end.x + 78.0
	var cz := building.get_center().y
	_box(Vector3(18.0, 0.08, 330.0), Vector3(cx, ground_y + 0.04, cz), Color(0.2, 0.2, 0.22))
	for i in 26:
		_box(Vector3(0.5, 0.09, 5.0), Vector3(cx, ground_y + 0.05, cz - 160.0 + i * 12.5), Color(0.95, 0.95, 0.85))
	_box(Vector3(1.0, 0.1, 330.0), Vector3(cx - 9.5, ground_y + 0.06, cz), Color(0.8, 0.8, 0.78))
	_box(Vector3(1.0, 0.1, 330.0), Vector3(cx + 9.5, ground_y + 0.06, cz), Color(0.8, 0.8, 0.78))


# ── Trees ───────────────────────────────────────────────────────────────────

func _is_clear(p: Vector2, margin: float) -> bool:
	var keep_out := _walkway_rect().grow(margin)
	if keep_out.has_point(p):
		return false
	var cx := building.end.x + 78.0
	if absf(p.x - cx) < 14.0 + margin:
		return false
	for def in _block_defs():
		var size: Vector3 = def[2]
		if Vector2(def[0].x, def[0].z).distance_to(p) < maxf(size.x, size.z) * 0.5 + 10.0 + margin:
			return false
	return true


func _build_trees() -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.55
	trunk_mesh.bottom_radius = 0.8
	trunk_mesh.height = 6.0
	var leaf_mesh := SphereMesh.new()
	leaf_mesh.radius = 4.2
	leaf_mesh.height = 7.6
	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	trunks.mesh = trunk_mesh
	var leaves := MultiMesh.new()
	leaves.transform_format = MultiMesh.TRANSFORM_3D
	leaves.mesh = leaf_mesh
	var spots: Array[Vector2] = []
	var attempts := 0
	while spots.size() < 70 and attempts < 1200:
		attempts += 1
		var p := Vector2(
			_rng.randf_range(building.position.x - LAWN_HALF, building.end.x + LAWN_HALF * 0.6),
			_rng.randf_range(building.position.y - 70.0, building.end.y + 70.0))
		if not _is_clear(p, 5.0):
			continue
		var ok := true
		for s in spots:
			if s.distance_to(p) < 9.0:
				ok = false
				break
		if ok:
			spots.append(p)
	_tree_spots = spots
	trunks.instance_count = spots.size()
	leaves.instance_count = spots.size()
	for i in spots.size():
		var s := _rng.randf_range(0.8, 1.35)
		var p := spots[i]
		trunks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(p.x, ground_y + 3.0 * s, p.y)))
		leaves.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s * _rng.randf_range(0.9, 1.2), s)), Vector3(p.x, ground_y + 8.6 * s, p.y)))
	var tmi := MultiMeshInstance3D.new()
	tmi.multimesh = trunks
	tmi.material_override = _flat_material(Color(0.4, 0.27, 0.17))
	add_child(tmi)
	var lmi := MultiMeshInstance3D.new()
	lmi.multimesh = leaves
	lmi.material_override = _flat_material(Color(0.2, 0.5, 0.2))
	add_child(lmi)


# ── Neighbouring school blocks, fence, props ────────────────────────────────

func _block_defs() -> Array:
	return [
		[Vector3(building.end.x + 42.0, 0, 14.0), 0.0, Vector3(26, 15, 40)],
		[Vector3(building.position.x - 48.0, 0, 28.0), PI, Vector3(26, 15, 46)],
		[Vector3(-4.0, 0, building.position.y - 60.0), PI * 0.5, Vector3(48, 14, 22)],
		[Vector3(-4.0, 0, building.end.y + 62.0), -PI * 0.5, Vector3(52, 16, 22)],
	]


func _build_neighbor_blocks() -> void:
	var spots := _block_defs()
	var wall_colors := [Color(0.93, 0.88, 0.7), Color(0.88, 0.78, 0.6), Color(0.9, 0.9, 0.82), Color(0.85, 0.7, 0.55)]
	for i in spots.size():
		var holder := Node3D.new()
		holder.position = Vector3(spots[i][0].x, ground_y, spots[i][0].z)
		holder.rotation.y = spots[i][1]
		add_child(holder)
		var size: Vector3 = spots[i][2]
		_box(size, Vector3(0, size.y * 0.5, 0), wall_colors[i], holder)
		_box(Vector3(size.x + 2.0, 1.0, size.z + 2.0), Vector3(0, size.y + 0.5, 0), Color(0.5, 0.2, 0.18), holder)      # roof slab
		_box(Vector3(size.x + 0.4, 1.2, size.z + 0.4), Vector3(0, 6.5, 0), Color(0.8, 0.45, 0.3), holder)                # band
		_windows(holder, size)
		_box(Vector3(4.0, 5.0, 0.4), Vector3(0, 2.5, size.z * 0.5 + 0.2), Color(0.25, 0.2, 0.15), holder)                # door


func _windows(holder: Node3D, size: Vector3) -> void:
	var win := BoxMesh.new()
	win.size = Vector3(2.6, 2.4, 0.3)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = win
	var cols := int(size.x / 5.5)
	var floors := 2
	mm.instance_count = cols * floors * 2
	var idx := 0
	for side in [-1, 1]:
		for fl in floors:
			for c in cols:
				var x := -size.x * 0.5 + 3.0 + c * ((size.x - 6.0) / maxf(cols - 1, 1))
				var y := 3.2 + fl * 6.4
				mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, Vector3(x, y, side * (size.z * 0.5 + 0.1))))
				idx += 1
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := _flat_material(Color(0.25, 0.42, 0.6), 0.2)
	m.metallic = 0.3
	mi.material_override = m
	holder.add_child(mi)


func _build_fence() -> void:
	var x0 := building.position.x - 88.0
	var x1 := building.end.x + 120.0
	var z0 := building.position.y - 80.0
	var z1 := building.end.y + 85.0
	var post := BoxMesh.new()
	post.size = Vector3(0.5, 5.0, 0.5)
	var posts := MultiMesh.new()
	posts.transform_format = MultiMesh.TRANSFORM_3D
	posts.mesh = post
	var xs := int((x1 - x0) / 7.0) + 1
	var zs := int((z1 - z0) / 7.0) + 1
	posts.instance_count = (xs + zs) * 2
	var i := 0
	for k in xs:
		posts.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x0 + k * 7.0, ground_y + 2.5, z0))); i += 1
		posts.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x0 + k * 7.0, ground_y + 2.5, z1))); i += 1
	for k in zs:
		posts.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x0, ground_y + 2.5, z0 + k * 7.0))); i += 1
		posts.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x1, ground_y + 2.5, z0 + k * 7.0))); i += 1
	var pmi := MultiMeshInstance3D.new()
	pmi.multimesh = posts
	pmi.material_override = _flat_material(Color(0.3, 0.32, 0.35))
	add_child(pmi)
	for h in [1.6, 3.6]:
		_box(Vector3(x1 - x0, 0.3, 0.3), Vector3((x0 + x1) * 0.5, ground_y + h, z0), Color(0.35, 0.37, 0.4))
		_box(Vector3(x1 - x0, 0.3, 0.3), Vector3((x0 + x1) * 0.5, ground_y + h, z1), Color(0.35, 0.37, 0.4))
		_box(Vector3(0.3, 0.3, z1 - z0), Vector3(x0, ground_y + h, (z0 + z1) * 0.5), Color(0.35, 0.37, 0.4))
		_box(Vector3(0.3, 0.3, z1 - z0), Vector3(x1, ground_y + h, (z0 + z1) * 0.5), Color(0.35, 0.37, 0.4))


func _build_props() -> void:
	var r := _walkway_rect()
	# Lamp posts and benches along the walkway.
	var step := 16.0
	var z := r.position.y + 8.0
	while z < r.end.y - 4.0:
		for side in [r.position.x + 1.5, r.end.x - 1.5]:
			var pole := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.18
			cm.bottom_radius = 0.25
			cm.height = 9.0
			pole.mesh = cm
			pole.material_override = _flat_material(Color(0.2, 0.2, 0.22))
			pole.position = Vector3(side, ground_y + 4.5, z)
			add_child(pole)
			var lamp := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.7
			sm.height = 1.4
			lamp.mesh = sm
			var lm := StandardMaterial3D.new()
			lm.albedo_color = Color(1.0, 0.95, 0.75)
			lm.emission_enabled = true
			lm.emission = Color(1.0, 0.92, 0.7)
			lamp.material_override = lm
			lamp.position = Vector3(side, ground_y + 9.2, z)
			add_child(lamp)
		z += step
	var bz := r.position.y + 20.0
	while bz < r.end.y - 10.0:
		_bench(Vector3(building.position.x - 4.5, ground_y, bz), PI * 0.5)
		_bench(Vector3(building.end.x + 4.5, ground_y, bz + 8.0), -PI * 0.5)
		bz += 34.0
	# Hedge along the building wall.
	for side_x in [building.position.x - 1.2, building.end.x + 1.2]:
		_box(Vector3(1.8, 1.4, building.size.y - 4.0), Vector3(side_x, ground_y + 0.7, building.get_center().y), Color(0.16, 0.42, 0.18))
	# Basketball court on the west lawn.
	var court := Vector3(building.position.x - 40.0, ground_y + 0.04, building.get_center().y - 10.0)
	_box(Vector3(30.0, 0.08, 56.0), court, Color(0.7, 0.35, 0.3))
	_box(Vector3(30.4, 0.09, 0.4), court + Vector3(0, 0.01, 0), Color(0.95, 0.95, 0.95))
	_box(Vector3(0.4, 0.09, 56.0), court + Vector3(0, 0.01, 0), Color(0.95, 0.95, 0.95))
	for sz in [-1, 1]:
		_box(Vector3(0.5, 12.0, 0.5), court + Vector3(0, 6.0, sz * 27.0), Color(0.3, 0.3, 0.33))
		_box(Vector3(6.0, 4.0, 0.3), court + Vector3(0, 12.0, sz * 26.4), Color(0.95, 0.95, 0.95))
	# Flagpole.
	var fp := Vector3(building.end.x + 20.0, ground_y, building.position.y + 8.0)
	_box(Vector3(0.35, 24.0, 0.35), fp + Vector3(0, 12.0, 0), Color(0.8, 0.8, 0.82))
	_box(Vector3(7.0, 4.5, 0.15), fp + Vector3(3.8, 21.5, 0), Color(0.15, 0.3, 0.75))


func _bench(pos: Vector3, yaw: float) -> void:
	var b := Node3D.new()
	b.position = pos
	b.rotation.y = yaw
	add_child(b)
	_box(Vector3(5.0, 0.4, 1.4), Vector3(0, 1.8, 0), Color(0.5, 0.33, 0.2), b)
	_box(Vector3(5.0, 1.6, 0.3), Vector3(0, 2.8, -0.6), Color(0.5, 0.33, 0.2), b)
	_box(Vector3(0.4, 1.8, 1.2), Vector3(-2.2, 0.9, 0), Color(0.25, 0.25, 0.28), b)
	_box(Vector3(0.4, 1.8, 1.2), Vector3(2.2, 0.9, 0), Color(0.25, 0.25, 0.28), b)


# ── Walking people ──────────────────────────────────────────────────────────

func _spawn_walkers(count: int) -> void:
	if Global.is_free_build and not Global.is_random_quest:
		return      # plain Free Build has no people, in the lab or outside it
	var r := _walkway_rect()
	for i in count:
		var w := OutdoorWalker.new()
		w.name = "Walker%d" % i
		# Random outfits only: Sophie, John and Marie are the story characters and must not wander outside.
		w.seed_value = scenery_seed + i * 17
		w.ground_y = ground_y
		w.ring = r
		w.lawn_bounds = Rect2(r.position.x - 55.0, r.position.y - 30.0, r.size.x + 110.0 - 30.0, r.size.y + 60.0)
		w.avoid_spots = _tree_spots
		w.keep_out = building.grow(3.0)
		var start := Vector2(
			_rng.randf_range(r.position.x + 1.0, r.end.x - 1.0),
			r.position.y + WALK_MARGIN * 0.5 if i % 2 == 0 else r.end.y - WALK_MARGIN * 0.5)
		w.position = Vector3(start.x, ground_y, start.y)
		add_child(w)
		_walkers.append(w)
