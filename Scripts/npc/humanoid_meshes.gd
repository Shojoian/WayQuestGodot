# Scripts/npc/humanoid_meshes.gd
# Smooth body parts for LowPolyHumanoid: lofted shapes (torso, hips, head, hair), tapered limbs,
# ellipsoids, and the toon materials with an ink outline. Meshes and materials are cached and
# shared by every character.
class_name HumanoidMeshes
extends RefCounted

const TOON := preload("res://Scripts/npc/toon_character.gdshader")
const OUTLINE := preload("res://Scripts/npc/toon_outline.gdshader")

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


## A toon material of `color`. outline: ink line around it (thickness in model units).
static func material(color: Color, outline: float = 0.004, gloss: float = 0.0, two_sided: bool = false) -> Material:
	var key := "%s|%.4f|%.2f|%s" % [color.to_html(), outline, gloss, two_sided]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("albedo_color", color)
	m.set_shader_parameter("gloss", gloss)
	m.set_shader_parameter("two_sided", two_sided)
	if two_sided:
		m.render_priority = 0
	if outline > 0.0:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		o.set_shader_parameter("thickness", outline)
		m.next_pass = o
	_mat_cache[key] = m
	return m


## Lofted surface. rings: [[y, cx, cz, rx, rz], ...] bottom to top, each a superellipse (power `n`)
## round the vertical axis. arc: [a0, a1] in radians (x = cos a, z = sin a; the front, -z, is -PI/2);
## a full turn makes a closed tube. cap_top / cap_bottom close the ends with a point.
static func loft(key: String, rings: Array, seg: int = 24, n: float = 2.2, arc := Vector2(0.0, TAU), cap_top := false, cap_bottom := false) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var closed := arc.y - arc.x >= TAU - 0.001
	var rows: Array = []
	for r in rings:
		var row := PackedVector3Array()
		for j in seg + 1:
			var a := lerpf(arc.x, arc.y, float(j) / seg)
			var c := cos(a)
			var s := sin(a)
			var k := pow(pow(absf(c), n) + pow(absf(s), n), -1.0 / n)
			row.append(Vector3(float(r[1]) + float(r[3]) * c * k, float(r[0]), float(r[2]) + float(r[4]) * s * k))
		rows.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rows.size() - 1:
		var ca := Vector3(float(rings[i][1]), float(rings[i][0]), float(rings[i][2]))
		var cb := Vector3(float(rings[i + 1][1]), float(rings[i + 1][0]), float(rings[i + 1][2]))
		var cen := (ca + cb) * 0.5
		for j in seg:
			var p00: Vector3 = rows[i][j]
			var p01: Vector3 = rows[i][j + 1]
			var p10: Vector3 = rows[i + 1][j]
			var p11: Vector3 = rows[i + 1][j + 1]
			_tri(st, p00, p01, p11, cen)
			_tri(st, p00, p11, p10, cen)
	if cap_top:
		var r: Array = rings[rings.size() - 1]
		var pole := Vector3(float(r[1]), float(r[0]), float(r[2]))
		for j in seg:
			_tri(st, rows[rows.size() - 1][j], rows[rows.size() - 1][j + 1], pole, pole - Vector3(0, 0.05, 0))
	if cap_bottom:
		var r0: Array = rings[0]
		var pole0 := Vector3(float(r0[1]), float(r0[0]), float(r0[2]))
		for j in seg:
			_tri(st, rows[0][j], rows[0][j + 1], pole0, pole0 + Vector3(0, 0.05, 0))
	st.index()                       # welds the seam so the shading is smooth all round
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## Godot's front faces are clockwise: the geometric normal of a triangle must point towards `inside`.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.length_squared() < 1e-14:
		return
	if nrm.dot((a + b + c) / 3.0 - inside) > 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## A limb segment hanging down from its joint: radius r_top at the joint to r_bot at `length` below,
## with round ends (so bent joints stay closed).
static func limb(r_top: float, r_bot: float, length: float) -> ArrayMesh:
	var key := "limb %.4f %.4f %.4f" % [r_top, r_bot, length]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var rings: Array = []
	for i in 7:                                  # bottom dome
		var a := PI * 0.5 * (1.0 - float(i) / 6.0)
		rings.append([-length - r_bot * sin(a), 0.0, 0.0, r_bot * cos(a) + 0.0005, r_bot * cos(a) + 0.0005])
	for i in range(1, 7):                        # top dome
		var a := PI * 0.5 * float(i) / 6.0
		rings.append([r_top * sin(a), 0.0, 0.0, r_top * cos(a) + 0.0005, r_top * cos(a) + 0.0005])
	return loft(key, rings, 16, 2.0)


static func ellipsoid() -> SphereMesh:
	var key := "sphere"
	if not _mesh_cache.has(key):
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = 24
		s.rings = 12
		_mesh_cache[key] = s
	return _mesh_cache[key]


## Adds `mesh` under `parent` with a toon material.
static func add(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color, scl := Vector3.ONE, rot := Vector3.ZERO, outline := 0.004, gloss := 0.0, two_sided := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	mi.material_override = material(color, outline, gloss, two_sided)
	parent.add_child(mi)
	return mi
