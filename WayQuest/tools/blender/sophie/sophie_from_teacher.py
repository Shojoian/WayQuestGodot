# tools/blender/sophie/sophie_from_teacher.py
# Miss Sophie, restyled from a downloaded base model:
#   "Animated Female Teacher for Narration" by LasquetiSpice, Sketchfab, CC Attribution 4.0
#   https://sketchfab.com/3d-models/animated-female-teacher-for-narration-2b24fd414b9a4fbb9ffb5ffdd4e6a4e5
#   (source/teacher_original.glb + source/textures/, kept as downloaded)
#
#   blender -b --python tools/blender/sophie/sophie_from_teacher.py -- [inspect]
#
# Checks are rendered beside the turnaround sheet with the same views as sophie_build.py.
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sophie_build as sb                                    # sheet constants, render_views, composites

SRC = os.path.join(HERE, "source", "teacher_original.glb")
HEIGHT = sb.HEIGHT                                           # Sophie's in-game height (1.68 m)


def load_base():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    for ob in list(bpy.data.objects):                        # a stray 2 m icosphere ships in the file
        if ob.type == 'MESH' and ob.name.startswith("Icosphere"):
            bpy.data.objects.remove(ob)
    arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
    body = next(o for o in bpy.data.objects if o.type == 'MESH')
    root = arm.parent or arm
    arm.data.pose_position = 'REST'                          # compare the T/A pose, not a gesture frame
    bpy.context.view_layer.update()
    top = max((body.matrix_world @ v.co).z for v in body.data.vertices)
    s = HEIGHT / top
    root.scale = [c * s for c in root.scale]
    bpy.context.view_layer.update()
    return root, arm, body


def render_checks(tag, engine='BLENDER_WORKBENCH'):
    paths = sb.render_views(tag, 'TEXTURE', engine)
    print("COMPOSITE", sb.composite(tag, paths))
    print("HEAD", sb.composite_head(tag, sb.render_head(tag)))


# ---------------------------------------------------------------------------------- mesh parts
# The download is one skinned mesh (a Ready Player Me style avatar); its parts are separate islands.
# Each island is classified by where it is, what it is weighted to and its texture colour at its UVs.
def islands(bm):
    bm.faces.ensure_lookup_table()
    seen, out = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, comp = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            comp.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        out.append(comp)
    return out


def base_image(body):
    for n in body.data.materials[0].node_tree.nodes:
        if n.type == 'TEX_IMAGE' and any(l.to_socket.name == "Base Color" for o in n.outputs for l in o.links):
            return n.image
    raise RuntimeError("no base colour texture")


def classify(body, bm, px):
    """island -> one of: hair, glasses, tie, jacket, trousers, shoes, skin, keep"""
    h, w = px.shape[:2]
    uv = bm.loops.layers.uv.active
    mw = body.matrix_world
    groups = body.vertex_groups
    out = []
    for comp in islands(bm):
        vs = {v for f in comp for v in f.verts}
        co = np.array([tuple(mw @ v.co) for v in vs])
        uvs = np.array([tuple(l[uv].uv) for f in comp for l in f.loops])
        col = np.median(px[np.clip((uvs[:, 1] * (h - 1)).astype(int), 0, h - 1),
                           np.clip((uvs[:, 0] * (w - 1)).astype(int), 0, w - 1), :3], 0)
        wsum = {}
        for v in vs:
            for g in body.data.vertices[v.index].groups:
                wsum[groups[g.group].name] = wsum.get(groups[g.group].name, 0) + g.weight
        bone = max(wsum, key=wsum.get) if wsum else ""
        lo, hi = co.min(0), co.max(0)
        r, g, b = col
        sat = max(col) - min(col)
        z_rel = hi[2] / HEIGHT
        if bone in ("LeftEye", "RightEye"):
            kind = "eyes"
        elif bone in ("Head", "Neck") and lum(col) < 0.2 and r > b + 0.03 and lo[2] > 1.2:
            kind = "hair"                                    # dark brown strands, ponytail, hair tie
        elif bone == "Head" and max(col) < 0.03:
            kind = "glasses"                                 # black frames and lenses
        elif lum(col) > 0.5 and sat < 0.1 and 0.55 < z_rel < 0.9:
            kind = "shirt"                                   # collar, shirt front, cuffs
        elif r > 0.15 and g < 0.08 and b < 0.08 and 0.7 < z_rel < 0.9:
            kind = "tie"                                     # dark red tie and knot
        elif bone in ("Head", "Neck") and r > 0.55 and r > b + 0.2 and len(comp) > 1000:
            kind = "skin"                                    # head and neck
        elif r > 0.7 and 0.45 < g < 0.65 and b < 0.55 and sat > 0.25:
            kind = "skin"                                    # hands, ankles
        elif bone in ("Head", "Neck") and sat > 0.2 and r > 0.6 and len(comp) < 30 and lo[2] > 1.4 and abs(co[:, 0].mean()) > 0.05:
            kind = "skin"                                    # ears
        elif "Foot" in bone or "ToeBase" in bone:
            kind = "shoes" if (r > b + 0.1) else "keep"      # brown uppers; dark soles stay
        elif ("UpLeg" in bone or bone in ("RightLeg", "LeftLeg")) and lum(col) < 0.4 and len(comp) > 300:
            kind = "trousers"
        elif bone in ("Hips", "Spine") and 0.6 < z_rel < 0.68 and lum(col) > 0.35 and hi[1] < 0.05 and lo[1] < -0.12 and len(comp) == 159:
            kind = "trousers"                                # waistband
        elif lum(col) < 0.5 and sat < 0.12 and 0.45 < z_rel < 0.9:
            kind = "jacket"                                  # body, sleeves, lapels, flaps, buttons
        else:
            kind = "keep"
        out.append((kind, comp, col, bone))
    return out


def lum(c):
    return float(sum(c[:3]) / 3)


def raster_mask(comps, uv, w, h, grow=2):
    """Pixels covered by the islands' UV triangles (+ a small margin for texture filtering)."""
    m = np.zeros((h, w), bool)
    for comp in comps:
        for f in comp:
            p = [Vector((l[uv].uv.x * w, l[uv].uv.y * h)) for l in f.loops]
            for i in range(1, len(p) - 1):
                a, b, c = p[0], p[i], p[i + 1]
                x0, x1 = int(max(0, min(a.x, b.x, c.x) - 1)), int(min(w - 1, max(a.x, b.x, c.x) + 1))
                y0, y1 = int(max(0, min(a.y, b.y, c.y) - 1)), int(min(h - 1, max(a.y, b.y, c.y) + 1))
                if x1 < x0 or y1 < y0:
                    continue
                xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
                d = (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
                if abs(d) < 1e-9:
                    continue
                l1 = ((b.y - c.y) * (xs - c.x) + (c.x - b.x) * (ys - c.y)) / d
                l2 = ((c.y - a.y) * (xs - c.x) + (a.x - c.x) * (ys - c.y)) / d
                inside = (l1 >= -0.02) & (l2 >= -0.02) & (1 - l1 - l2 >= -0.02)
                m[y0:y1 + 1, x0:x1 + 1] |= inside
    for _ in range(grow):
        m = m | np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1)
    return m


# Sophie's colours (sRGB), from the turnaround sheet
TARGET = {"jacket": (0.20, 0.22, 0.31), "trousers": (0.38, 0.35, 0.34), "shoes": (0.07, 0.07, 0.07),
          "skin": (0.88, 0.66, 0.54), "shirt": (0.94, 0.94, 0.94)}
LIPS = (0.80, 0.44, 0.42)
IRIS = (0.42, 0.27, 0.16)
HAIR = (0.36, 0.25, 0.18)
GAME_GLB = os.path.abspath(os.path.join(HERE, "..", "..", "..", "assets", "characters", "sophie", "sophie.glb"))


def restyle_body(body):
    """Deletes the ponytail, the thin glasses and the tie; recolours the atlas: navy blazer, warm grey
    trousers, black shoes, lighter skin, softer lips. Writes the new atlas next to the .blend."""
    img = base_image(body)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    uv = bm.loops.layers.uv.active
    parts = classify(body, bm, px)
    counts = {}
    for kind, comp, col, bone in parts:
        counts[kind] = counts.get(kind, 0) + len(comp)
    print("PARTS", counts)
    for kind, target in TARGET.items():
        # skin: each island against its own base tone (the hands are already lighter than the face)
        groups = [[c] for k, c, _, _ in parts if k == kind] if kind == "skin" else [[c for k, c, _, _ in parts if k == kind]]
        for comps in groups:
            if comps and comps[0]:
                recolor(px, raster_mask(comps, uv, w, h), kind, target)
    # irises: gold -> Sophie's warm brown (only the saturated iris pixels, keeping their shading)
    eyes = [c for k, c, _, _ in parts if k == "eyes"]
    if eyes:
        m = raster_mask(eyes, uv, w, h, grow=0)
        rgb = px[..., :3]
        sel = rgb[m]
        iris = (sel.max(1) - sel.min(1) > 0.15)
        shade = sel[iris].mean(1, keepdims=True) / max(float(sel[iris].mean()), 1e-3)
        sel[iris] = np.clip(np.array(IRIS) * shade, 0, 1)
        rgb[m] = sel
    kill = [f for k, c, _, _ in parts if k in ("hair", "glasses", "tie") for f in c]
    bmesh.ops.delete(bm, geom=list({v for f in kill for v in f.verts}), context='VERTS')
    bm.to_mesh(body.data)
    bm.free()
    out = os.path.join(HERE, "textures", "sophie_base.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    new_img = bpy.data.images.new("sophie_base", w, h, alpha=True)
    new_img.pixels.foreach_set(px.ravel())
    new_img.filepath_raw = out
    new_img.file_format = 'PNG'
    new_img.save()
    for n in body.data.materials[0].node_tree.nodes:
        if n.type == 'TEX_IMAGE' and n.image == img:
            n.image = new_img
    body.data.materials[0].name = "Sophie"
    return parts


def recolor(px, m, kind, target):
    """Moves the masked pixels' base tone to `target`, keeping the texture's own shading and detail."""
    rgb = px[..., :3]
    sel = rgb[m]
    if kind == "skin":                                       # base tone from skin-coloured pixels only
        r, g, b = sel[:, 0], sel[:, 1], sel[:, 2]
        ok = (r > g) & (g > b) & (r - b > 0.15) & (sel.mean(1) > 0.3)
        ref = np.median(sel[ok], 0) if ok.sum() > 20 else np.median(sel, 0)
    else:
        ref = np.median(sel, 0)
    new = np.clip(sel * (np.array(target) / np.maximum(ref, 1e-3)), 0, 1)
    if kind == "skin":                                       # red lipstick -> natural lips
        red = (sel[:, 0] - sel[:, 1] > 0.35) & (sel[:, 0] > 0.35)
        if red.any():
            shade = sel[red].mean(1, keepdims=True) / sel[red].mean()
            new[red] = np.clip(np.array(LIPS) * shade, 0, 1)
    rgb[m] = new


# ---------------------------------------------------------------------------------- hair and glasses
# sophie_build.py builds the bob (from the sheet's hair silhouettes) and the thick frames in sheet
# units around its own skull. Here the base model's skull is mapped onto that skull (per-axis scale
# and offset, from her eye height, crown and forehead width/depth), both are built there against her
# real head surface, then mapped back and skinned to the Head bone.
def bone_world(arm, name):
    return arm.matrix_world @ arm.data.bones[name].head_local


def head_mapping(arm, body):
    from mathutils import Matrix
    dg = bpy.context.evaluated_depsgraph_get()
    me = body.evaluated_get(dg).to_mesh()
    gi = body.vertex_groups["Head"].index
    mw = body.matrix_world
    head = [mw @ v.co for v in me.vertices if any(g.group == gi and g.weight > 0.5 for g in v.groups)]
    eye_l, eye_r = bone_world(arm, "LeftEye"), bone_world(arm, "RightEye")
    eye_z = (eye_l.z + eye_r.z) / 2
    top = max(p.z for p in head)
    band = [p for p in head if eye_z + 0.03 < p.z < eye_z + 0.05]       # forehead, above the ears
    half_w = max(abs(p.x) for p in band)
    y_front, y_back = min(p.y for p in band), max(p.y for p in band)
    zs = sb.EYE + 0.04 * (sb.EYE + 0.142 - sb.EYE) / (top - eye_z)     # that band's height on the sheet
    e = math.sqrt(max(0.0, 1 - ((zs - 1.667) / 0.125) ** 2))
    sx = 0.092 * e / half_w
    sy = 2 * 0.118 * e / (y_back - y_front)
    sz = 0.142 / (top - eye_z)                                         # eyes -> EYE, crown -> skull top
    m = Matrix.Identity(4)
    m[0][0], m[1][1], m[2][2] = sx, sy, sz
    m[1][3] = sb.HEAD_CY - (y_front + y_back) / 2 * sy
    m[2][3] = sb.EYE - eye_z * sz
    faces = [[me.vertices[i].co.copy() for i in p.vertices] for p in me.polygons
             if all(any(g.group == gi and g.weight > 0.3 for g in me.vertices[i].groups) for i in p.vertices)]
    body.evaluated_get(dg).to_mesh_clear()
    print("HEADMAP eye_z=%.3f top=%.3f half_w=%.3f y=%.3f..%.3f s=(%.2f %.2f %.2f)" % (eye_z, top, half_w, y_front, y_back, sx, sy, sz))
    return m, (m @ eye_l).x, faces, mw


def bake_to_mesh(ob):
    """Curve -> mesh object with the same name and materials (needed before a non-uniform transform)."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    name, mats, hide = ob.name, list(ob.data.materials), ob.hide_render
    bpy.data.objects.remove(ob)
    new = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(new)
    new.hide_render = hide
    return new


def skin_to_head(ob, arm):
    vg = ob.vertex_groups.new(name="Head")
    vg.add(list(range(len(ob.data.vertices))), 1.0, 'REPLACE')
    mod = ob.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm
    ob.parent = arm
    ob.matrix_parent_inverse = arm.matrix_world.inverted()


def build_hair_and_glasses(arm, body):
    from mathutils.bvhtree import BVHTree
    m, eye_x, faces, mw = head_mapping(arm, body)
    verts, polys = [], []
    for f in faces:
        polys.append(list(range(len(verts), len(verts) + len(f))))
        verts += [tuple(m @ (mw @ c)) for c in f]
    bvh = BVHTree.FromPolygons(verts, polys)
    # glasses sized to her eyes (the sheet's are wider apart than a real face)
    sb.EYE_X = abs(eye_x)
    sb.LENS_HW = 0.80 * sb.EYE_X
    sb.LENS_HH = sb.LENS_HW / 1.55
    sb.COLORS["hair"] = HAIR                                 # a lighter brown than the block-out's
    hair = sb.build_hair(bvh)
    glasses = [bake_to_mesh(o) if o.type == 'CURVE' else o for o in sb.build_glasses(bvh)]
    inv = m.inverted()
    for ob in [hair] + glasses:
        ob.data.transform(inv)
        ob.data.update()
        skin_to_head(ob, arm)
    for o in glasses:
        if o.name.startswith("Lens"):
            o.hide_render = True                             # opaque in Workbench; real glass in the game
    return hair, glasses


def export_game(arm):
    """GLB for Godot: skinned body + hair + glasses, face blendshapes, the talking-gesture animation."""
    lens = bpy.data.materials.get("lens")
    if lens:                                                 # see-through lenses (alpha blend in glTF)
        bsdf = lens.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Alpha"].default_value = 0.18
        bsdf.inputs["Roughness"].default_value = 0.05
        lens.surface_render_method = 'BLENDED'
    for name, rough in (("frame", 0.35), ("hair", 0.55)):
        m = bpy.data.materials.get(name)
        if m:
            m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = rough
    arm.data.pose_position = 'POSE'
    os.makedirs(os.path.dirname(GAME_GLB), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=GAME_GLB, export_format='GLB', export_apply=True,
                              export_animations=True, export_morph=True, export_skins=True,
                              export_yup=True)
    print("EXPORTED", GAME_GLB, os.path.getsize(GAME_GLB))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(sb.OUT, exist_ok=True)
    root, arm, body = load_base()
    if "inspect" in args:
        render_checks("teacher_orig")
    else:
        restyle_body(body)
        build_hair_and_glasses(arm, body)
        render_checks("sophie_v1")
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "sophie_v1.blend"))
        export_game(arm)
        print("SOPHIE V1 OK")
