# Scripts/world/RoomUpgrade.gd
# Makes the classroom itself look better without changing its model: neutral warm lighting (the
# green ceiling was the lawn colour of the sky bouncing in), ceiling light panels that really light
# the room, a polished tiled floor, baseboards, plants and bins.
# Everything is generated here, so there are no new asset files.
extends Node3D
class_name RoomUpgrade

const FLOOR_Y := 2.7
const CEIL_Y := 15.7
const X0 := -17.0
const X1 := 10.8
const Z0 := -12.0
const Z1 := 34.0

func _ready() -> void:
	_environment()
	_floor()
	_baseboards()
	_ceiling_lights()
	# Floor props need the room's colliders, so wait a couple of physics frames.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if is_inside_tree():
		_floor_props()


# ── Environment ─────────────────────────────────────────────────────────────

func _environment() -> void:
	var we := get_parent().find_children("*", "WorldEnvironment", true, false)
	if we.is_empty():
		return
	var env := (we[0] as WorldEnvironment).environment
	if env == null:
		return
	# Neutral warm ambient instead of the sky's green ground colour.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.88, 0.95)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.12
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	# The board was pure green (0, 0.67, 0), which the stronger colours turn neon: use a deep slate green.
	var board := get_parent().find_child("Geom3D138", true, false) as MeshInstance3D
	if board:
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.09, 0.3, 0.24)
		bm.roughness = 0.9
		board.material_override = bm
	for l in get_parent().find_children("*", "DirectionalLight3D", true, false):
		(l as DirectionalLight3D).light_color = Color(1.0, 0.96, 0.88)
		(l as DirectionalLight3D).light_energy = 0.95


# ── Floor, baseboards ───────────────────────────────────────────────────────

func _tile_texture() -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var a := Color(0.86, 0.87, 0.9)
	var b := Color(0.8, 0.82, 0.87)
	var grout := Color(0.58, 0.6, 0.66)
	for y in n:
		for x in n:
			var c := a if ((x < n / 2) == (y < n / 2)) else b
			if x < 2 or y < 2 or x >= n - 1 or y >= n - 1:
				c = grout
			# faint speckle so large floors do not look like flat plastic
			var v := float(((x * 73856093) ^ (y * 19349663)) % 97) / 97.0
			c = c.darkened(v * 0.04)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _floor() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "PolishedFloor"
	var pm := PlaneMesh.new()
	pm.size = Vector2(X1 - X0 - 0.2, Z1 - Z0 - 0.2)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tile_texture()
	mat.uv1_scale = Vector3(pm.size.x / 4.0, pm.size.y / 4.0, 1.0)
	mat.roughness = 0.32
	mat.metallic_specular = 0.7
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = mat
	mi.position = Vector3((X0 + X1) * 0.5, FLOOR_Y + 0.025, (Z0 + Z1) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _baseboards() -> void:
	var col := Color(0.28, 0.31, 0.38)
	var h := 0.9
	var th := 0.16
	_box(Vector3(th, h, Z1 - Z0), Vector3(X0 + th * 0.5, FLOOR_Y + h * 0.5, (Z0 + Z1) * 0.5), col)
	_box(Vector3(th, h, Z1 - Z0), Vector3(X1 - th * 0.5, FLOOR_Y + h * 0.5, (Z0 + Z1) * 0.5), col)
	_box(Vector3(X1 - X0, h, th), Vector3((X0 + X1) * 0.5, FLOOR_Y + h * 0.5, Z0 + th * 0.5), col)
	_box(Vector3(X1 - X0, h, th), Vector3((X0 + X1) * 0.5, FLOOR_Y + h * 0.5, Z1 - th * 0.5), col)


# ── Lights ──────────────────────────────────────────────────────────────────

func _ceiling_lights() -> void:
	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = Color(1.0, 0.98, 0.92)
	panel_mat.emission_enabled = true
	panel_mat.emission = Color(1.0, 0.96, 0.86)
	panel_mat.emission_energy_multiplier = 2.2
	panel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for zi in 4:
		var z := Z0 + 6.0 + float(zi) * 11.0
		for x in [-9.5, 3.3]:
			var p := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(4.6, 0.12, 1.3)
			p.mesh = bm
			p.material_override = panel_mat
			p.position = Vector3(x, CEIL_Y - 0.3, z)
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(p)
		var l := OmniLight3D.new()
		l.position = Vector3(-3.1, CEIL_Y - 2.0, z)
		l.omni_range = 19.0
		l.light_energy = 0.75
		l.light_color = Color(1.0, 0.96, 0.88)
		l.omni_attenuation = 1.3
		l.shadow_enabled = false
		add_child(l)


# ── Wall decor ──────────────────────────────────────────────────────────────

# ── Props on the floor ──────────────────────────────────────────────────────

func _floor_props() -> void:
	var space := get_world_3d().direct_space_state
	var spots := [
		Vector3(X0 + 1.4, FLOOR_Y, Z0 + 1.4), Vector3(X1 - 1.4, FLOOR_Y, Z0 + 1.4),
		Vector3(X0 + 1.4, FLOOR_Y, Z1 - 1.4), Vector3(X1 - 1.4, FLOOR_Y, Z1 - 1.4),
		Vector3(X0 + 1.4, FLOOR_Y, 12.0), Vector3(X1 - 1.4, FLOOR_Y, 20.0),
	]
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 3.0, 2.4)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	for i in spots.size():
		var p: Vector3 = spots[i]
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.8, 0))
		if not space.intersect_shape(q, 1).is_empty():
			continue
		if i < 4:
			_plant(p, i)
		else:
			_bin(p)


func _plant(p: Vector3, seed_i: int) -> void:
	var g := Node3D.new()
	g.position = p
	add_child(g)
	_cyl(g, 0.62, 0.5, 1.5, Vector3(0, 0.75, 0), Color(0.72, 0.38, 0.25))
	_cyl(g, 0.58, 0.58, 0.12, Vector3(0, 1.5, 0), Color(0.22, 0.14, 0.1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + seed_i
	for k in 9:
		var leaf := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		sm.radial_segments = 8
		sm.rings = 4
		leaf.mesh = sm
		leaf.material_override = _mat(Color(0.14 + rng.randf() * 0.08, 0.5 + rng.randf() * 0.2, 0.2))
		leaf.scale = Vector3(0.45, 1.6 + rng.randf() * 0.8, 0.18)
		var ang := TAU * float(k) / 9.0
		leaf.position = Vector3(cos(ang) * 0.3, 2.3 + rng.randf() * 0.4, sin(ang) * 0.3)
		leaf.rotation = Vector3(sin(ang) * 0.5, ang, -cos(ang) * 0.5)
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(leaf)


func _bin(p: Vector3) -> void:
	var g := Node3D.new()
	g.position = p
	add_child(g)
	_cyl(g, 0.55, 0.45, 1.5, Vector3(0, 0.75, 0), Color(0.3, 0.34, 0.4))
	_cyl(g, 0.58, 0.58, 0.1, Vector3(0, 1.5, 0), Color(0.18, 0.2, 0.25))


# ── Helpers ─────────────────────────────────────────────────────────────────

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.75
	return m


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(color)
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = 14
	mi.mesh = cm
	mi.material_override = _mat(color)
	mi.position = pos
	parent.add_child(mi)
