# Scripts/Cable3DRenderer.gd
# Helper for 3D dynamic catenary and bezier curve cable mesh calculation and cylinder alignment
class_name Cable3DRenderer
extends Node

static func calculate_catenary_points(p0: Vector3, p1: Vector3, segments: int, sag: float) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var p = p0.lerp(p1, t)
		var sag_offset = sin(t * PI) * sag
		p.y -= sag_offset
		points.append(p)
	return points

static func evaluate_bezier_interpolate(p0: Vector3, p1: Vector3, p2: Vector3, t: float) -> Vector3:
	var l1 = p0.lerp(p1, t)
	var l2 = p1.lerp(p2, t)
	return l1.lerp(l2, t)

static func align_cylinder(mesh_instance: MeshInstance3D, p1: Vector3, p2: Vector3, radius: float) -> void:
	var dir = p2 - p1
	var length = dir.length()
	if length < 0.001:
		return
	mesh_instance.global_position = (p1 + p2) * 0.5
	var up = dir.normalized()
	var arbitrary = Vector3.UP if abs(up.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var side = up.cross(arbitrary).normalized()
	var forward = side.cross(up).normalized()
	mesh_instance.global_transform.basis = Basis(side * radius, up * length, forward * radius)
