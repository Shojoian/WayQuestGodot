# Scripts/coc1/TrashLook.gd
# COC 1.1 and COC 4 only: the colours of the trash models in assets/Trash and the cleaning cloth. Their main materials came
# out of the export white, so each one gets its colour here by material name. The files stay as they are.
extends RefCounted

const COLORS := {
	"M_Cardboard_Kraft": Color(0.66, 0.47, 0.27),
	"M_ESD_Metallic_Film": Color(0.72, 0.74, 0.78),
	"M_Nickel_Metal": Color(0.74, 0.75, 0.78),
	"M_Corrosion_Crust": Color(0.45, 0.33, 0.18),
	"M_PCB_DustyGreen": Color(0.1, 0.34, 0.16),
	"M_Chip_Burnt": Color(0.12, 0.08, 0.05),
	"M_Gold_Contacts": Color(0.85, 0.65, 0.2),
	"M_Crumpled_Tissue_Paste": Color(0.9, 0.89, 0.85),
	"M_Microfiber_Blue": Color(0.45, 0.68, 0.88),
}


static func apply(node: Node) -> void:
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if mat and COLORS.has(mat.resource_name):
				var own := mat.duplicate() as StandardMaterial3D
				own.albedo_color = COLORS[mat.resource_name]
				own.vertex_color_use_as_albedo = false
				mi.set_surface_override_material(i, own)
