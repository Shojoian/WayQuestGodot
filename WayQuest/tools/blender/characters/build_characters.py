# tools/blender/characters/build_characters.py
# WayQuest's 3D cast (other than Sophie), from downloaded Ready Player Me style avatars (Sketchfab,
# CC Attribution 4.0; authors in CREDITS below), all on the same Mixamo skeleton as Sophie:
#   john        <- "Guy ReadyPlayerMe Avatar" by 4licia: sweater -> white polo, tan skin, glasses
#   marie       <- "Girl Avatar - Ready Player Me" by Hellencam: dark bob + glasses, white blouse,
#                  blue-grey bottoms, brown shoes
#   student_*   <- five avatars re-coloured into the school uniform (white shirt, navy sweater/jacket,
#                  navy trousers, black shoes): students in the classroom and people outside
#                  (m4 and f3 are the John / Marie bases without their teacher looks)
#   arm_fp      <- the right arm of "Guy ReadyPlayerMe Avatar" in the uniform sweater, rebuilt on the
#                  first-person arm rig (assets/viewmodel/arm_fp.glb: Forearm, Hand, Finger0-3(+Tip), Thumb(+Tip))
#
#   blender -b --python tools/blender/characters/build_characters.py -- [preview] [name ...]
#
# Every model is normalised the same way: bone names without the converter's "_NN" suffixes, facing
# -Y in Blender (+Z in Godot, like Sophie), 1.68 m tall (the game scales them per character).
import bpy, bmesh, math, os, re, sys
import numpy as np
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(HERE, "..", "sophie"))
import sophie_build as sb
import sophie_from_teacher as st

SRC = os.path.join(HERE, "source")
OUT_DIR = os.path.join(ROOT, "assets", "characters")
HEIGHT = 1.68

CREDITS = {
    "john": ("Guy ReadyPlayerMe Avatar", "4licia", "https://sketchfab.com/3d-models/guy-readyplayerme-avatar-00c481fb77344ab79bd63383f8726d98"),
    "marie": ("Girl Avatar - Ready Player Me", "Hellencam (Li cam)", "https://sketchfab.com/3d-models/girl-avatar-ready-player-me-087b7514d9d54bc689b2ca220f7e74f7"),
    "student_m1": ("Casual Male", "ar8machine", "https://sketchfab.com/3d-models/casual-male-1112f54c27f64ce09a1853f69282a223"),
    "student_m3": ("indian male character", "Aashutosh Dabhade (adabhade17)", "https://sketchfab.com/3d-models/indian-male-character-0baf0a4bbe314764a8d7b639e8f600ca"),
    "student_f2": ("Korean Girl ReadyPlayerMe Avatar", "4licia", "https://sketchfab.com/3d-models/korean-girl-readyplayerme-avatar-4d9339b99a0345179f77528744e1c994"),
}
CREDITS["student_m4"] = CREDITS["john"]
CREDITS["student_f3"] = CREDITS["marie"]
SOURCE = {"student_m4": "john", "student_f3": "marie"}       # default: the file named like the character

# School uniform (sRGB)
WHITE, NAVY, TROUSERS, SHOES = (0.94, 0.94, 0.95), (0.16, 0.20, 0.35), (0.13, 0.15, 0.25), (0.07, 0.07, 0.08)
UNIFORM_TOP = {"student_m1": WHITE, "student_m3": WHITE, "student_m4": NAVY, "student_f2": NAVY, "student_f3": WHITE}


# ---------------------------------------------------------------------------------- loading
def load(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, SOURCE.get(name, name) + ".glb"))
    for ob in list(bpy.data.objects):
        if ob.type == 'MESH' and ob.name.startswith("Icosphere"):   # the importer's bone shape
            bpy.data.objects.remove(ob)
    arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
    for b in arm.data.bones:                                          # Hips_01 -> Hips (groups follow)
        b.name = re.sub(r"_\d+$", "", b.name)
    # These conversions keep a rest pose (Y-up, cm) that differs from their node pose (what Sketchfab
    # and Godot show). Bake the pose into the meshes and make it the rest pose, so rest == pose.
    arm.data.pose_position = 'POSE'
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.context.view_layer.update()
    for ob in meshes:
        for m in [m for m in ob.modifiers if m.type == 'ARMATURE']:
            with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
                bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.context.view_layer.objects.active = arm
    with bpy.context.temp_override(active_object=arm, object=arm, selected_objects=[arm]):
        bpy.ops.object.mode_set(mode='POSE')
        bpy.ops.pose.select_all(action='SELECT')
        bpy.ops.pose.armature_apply(selected=False)
        bpy.ops.object.mode_set(mode='OBJECT')
    for ob in meshes:
        m = ob.modifiers.new("Armature", 'ARMATURE')
        m.object = arm
    top = arm
    while top.parent:
        top = top.parent
    bpy.context.view_layer.update()
    # face -Y: the toes point forward
    mw = arm.matrix_world
    fwd = (mw @ arm.data.bones["LeftToeBase"].head_local) - (mw @ arm.data.bones["LeftFoot"].head_local)
    fwd.z = 0
    turn = math.atan2(fwd.x, -fwd.y)                                 # angle from -Y to fwd, about Z
    top.matrix_world = Matrix.Rotation(turn, 4, 'Z') @ top.matrix_world
    bpy.context.view_layer.update()
    zs = skinned_z(meshes)              # the skinned result: some converted meshes store raw verts in cm
    s = HEIGHT / (max(zs) - min(zs))
    top.matrix_world = Matrix.Translation((0, 0, -min(zs) * s)) @ Matrix.Diagonal((s, s, s, 1)) @ top.matrix_world
    bpy.context.view_layer.update()
    return arm, meshes


def skinned_z(meshes):
    dg = bpy.context.evaluated_depsgraph_get()
    zs = []
    for o in meshes:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        zs += [(ev.matrix_world @ v.co).z for v in me.vertices]
        ev.to_mesh_clear()
    return zs


def material_image(mat):
    for n in mat.node_tree.nodes:
        if n.type == 'TEX_IMAGE' and n.image and any(l.to_socket.name == "Base Color" for o in n.outputs for l in o.links):
            return n
    return None


def retint(px, m, target, contrast=0.6):
    """Masked pixels -> `target`, keeping their light and dark (compressed by `contrast`), so that even
    a black sweater can become a white polo without the texture noise blowing up."""
    rgb = px[..., :3]
    sel = rgb[m]
    l = sel.mean(1, keepdims=True)
    ref = max(float(np.median(l)), 1e-3)
    shade = np.clip((l / ref), 0.3, 1.6) ** contrast
    rgb[m] = np.clip(np.array(target) * shade, 0, 1)


def save_image(px, w, h, name, node):
    out = os.path.join(HERE, "textures", name + ".png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw = out
    img.file_format = 'PNG'
    img.save()
    node.image = img


def image_pixels(node):
    w, h = node.image.size
    return np.array(node.image.pixels[:], dtype=np.float32).reshape(h, w, 4), w, h


# ---------------------------------------------------------------------------------- restyles
def classify_parts(body):
    """Islands of a single-mesh (atlas) avatar -> skin / top / bottom / shoes / hair / eyes / other."""
    node = material_image(body.data.materials[0])
    px, w, h = image_pixels(node)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    uv = bm.loops.layers.uv.active
    groups = body.vertex_groups
    out = []
    for comp in st.islands(bm):
        vs = {v for f in comp for v in f.verts}
        uvs = np.array([tuple(l[uv].uv) for f in comp for l in f.loops])
        col = np.median(px[np.clip((uvs[:, 1] * (h - 1)).astype(int), 0, h - 1),
                           np.clip((uvs[:, 0] * (w - 1)).astype(int), 0, w - 1), :3], 0)
        wsum = {}
        for v in vs:
            for g in body.data.vertices[v.index].groups:
                wsum[groups[g.group].name] = wsum.get(groups[g.group].name, 0) + g.weight
        bone = max(wsum, key=wsum.get) if wsum else ""
        cz = sum((body.matrix_world @ v.co).z for v in vs) / len(vs)
        r, g, b = col
        skin = r > g > b and r - b > 0.12 and col.mean() > 0.35
        if "Eye" in bone:
            kind = "eyes"
        elif skin:
            kind = "skin"
        elif bone in ("Head", "Neck", "HeadTop_End"):
            kind = "hair"
        elif "Foot" in bone or "Toe" in bone:
            kind = "shoes"
        elif cz < 0.55 * HEIGHT:                                      # below the waist (a vest's hem is above)
            kind = "bottom"
        else:
            kind = "top"
        out.append((kind, comp, col, bone))
    return bm, uv, node, px, w, h, out


def restyle_john(arm, meshes):
    body = max(meshes, key=lambda o: len(o.data.polygons))
    bm, uv, node, px, w, h, parts = classify_parts(body)
    print("JOHN PARTS", {k: sum(len(c) for kk, c, _, _ in parts if kk == k) for k in {p[0] for p in parts}})
    for kind, target, contrast in (("top", (0.93, 0.93, 0.95), 0.35), ("bottom", (0.33, 0.29, 0.26), 0.6),
                                   ("skin", (0.66, 0.46, 0.33), 0.8), ("shoes", (0.09, 0.09, 0.12), 0.6)):
        comps = [c for k, c, col, _ in parts if k == kind and not (kind == "top" and col.mean() > 0.6)]  # white collar stays
        if comps:
            retint(px, st.raster_mask(comps, uv, w, h), target, contrast)
    bm.free()
    save_image(px, w, h, "john_base", node)
    add_glasses(arm, body)


def restyle_marie(arm, meshes):
    by_mat = {o.data.materials[0].name: o for o in meshes if o.data.materials}
    for mname, target, contrast in (("Wolf3D_Outfit_Top", (0.92, 0.93, 0.96), 0.4),
                                    ("Wolf3D_Outfit_Bottom", (0.50, 0.58, 0.72), 0.6),
                                    ("Wolf3D_Outfit_Footwear", (0.30, 0.17, 0.12), 0.6)):
        ob = by_mat.get(mname)
        node = material_image(ob.data.materials[0]) if ob else None
        if node:
            px, w, h = image_pixels(node)
            retint(px, px[..., 3] >= 0.0, target, contrast)
            save_image(px, w, h, "marie_" + mname.split("_")[-1].lower(), node)
    hair = by_mat.get("Wolf3D_Hair")
    if hair:
        bpy.data.objects.remove(hair)
    skin = by_mat["Wolf3D_Skin"]
    add_glasses(arm, skin, hair_color=(0.11, 0.09, 0.09))


def add_glasses(arm, head_mesh, hair_color=None):
    """Sophie's glasses (and, with `hair_color`, her bob) fitted to this head (sophie_from_teacher)."""
    if hair_color:
        st.HAIR = hair_color
        hair, glasses = st.build_hair_and_glasses(arm, head_mesh)
    else:
        from mathutils.bvhtree import BVHTree
        m, eye_x, faces, mw = st.head_mapping(arm, head_mesh)
        verts, polys = [], []
        for f in faces:
            polys.append(list(range(len(verts), len(verts) + len(f))))
            verts += [tuple(m @ (mw @ c)) for c in f]
        bvh = BVHTree.FromPolygons(verts, polys)
        sb.EYE_X = abs(eye_x)
        sb.LENS_HW = 0.80 * sb.EYE_X
        sb.LENS_HH = sb.LENS_HW / 1.55
        glasses = [st.bake_to_mesh(o) if o.type == 'CURVE' else o for o in sb.build_glasses(bvh)]
        for ob in glasses:
            ob.data.transform(m.inverted())
            ob.data.update()
            st.skin_to_head(ob, arm)
    for o in glasses:
        if o.name.startswith("Lens"):
            o.hide_render = True


# ---------------------------------------------------------------------------------- export
def export(name, arm):
    lens = bpy.data.materials.get("lens")
    if lens:
        bsdf = lens.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Alpha"].default_value = 0.18
        lens.surface_render_method = 'BLENDED'
    arm.data.pose_position = 'POSE'
    out = os.path.join(OUT_DIR, name, name + ".glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_apply=True, export_animations=False,
                              export_morph=True, export_skins=True, export_yup=True)
    title, author, url = CREDITS[name]
    with open(os.path.join(OUT_DIR, name, "CREDITS.txt"), "w", encoding="utf-8") as f:
        f.write('%s.glb - WayQuest character\n\nBased on "%s" by %s\n%s\n'
                'Licensed under Creative Commons Attribution 4.0 (CC BY 4.0): https://creativecommons.org/licenses/by/4.0/\n\n'
                'Changes: bone names cleaned, rescaled to 1.68 m%s.\nRebuild script: tools/blender/characters/build_characters.py\n'
                % (name, title, author, url, {"john": ", sweater re-coloured to a white polo, trousers and skin re-coloured, glasses added",
                                               "marie": ", outfit re-coloured, hair replaced with a bob, glasses added"}.get(name, ", outfit re-coloured into a school uniform")))
    print("EXPORTED", out, os.path.getsize(out))


def preview(name):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.color_type = 'TEXTURE'
    sc.render.resolution_x, sc.render.resolution_y = 500, 900
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.color = (0.82, 0.84, 0.87)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    bpy.context.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 1.9
    paths = []
    for tag, loc, rot in (("front", (0, -6, 0.85), (math.pi / 2, 0, 0)), ("side", (-6, 0, 0.85), (math.pi / 2, 0, -math.pi / 2))):
        cam.location, cam.rotation_euler = loc, rot
        p = os.path.join(HERE, "renders", "%s_%s.png" % (name, tag))
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        paths.append(p)
    return paths


# ---------------------------------------------------------------------------------- first-person arm
# ViewmodelArms.gd drives assets/viewmodel/arm_fp.glb: armature "Arm" with Forearm (elbow -> wrist at
# the origin, along +Y), Hand, Finger0..3 (+Tip; index at -X, pinky at +X) and Thumb (+Tip); fingers
# curl about their local X towards -Z (the palm); meshes "ArmMesh" (drawn under a held item) and
# "FingerMesh" (drawn over it). The avatar's right forearm and hand are moved into that frame (wrist at
# the origin, knuckles 12.8 cm along +Y like the old arm, so grips and sockets still line up) and
# re-weighted to those bones.
ARM_KNUCKLE_Y = 0.128
FINGERS = ["Index", "Middle", "Ring", "Pinky"]
ARM_GROUPS = {"RightArm": "Forearm", "RightForeArm": "Forearm", "RightHand": "Hand", "RightHandThumb1": "Hand",
              "RightHandThumb2": "Thumb", "RightHandThumb3": "ThumbTip", "RightHandThumb4": "ThumbTip"}
for _i, _f in enumerate(FINGERS):
    ARM_GROUPS["RightHand%s1" % _f] = "Finger%d" % _i
    for _k in (2, 3, 4):
        ARM_GROUPS["RightHand%s%d" % (_f, _k)] = "Finger%dTip" % _i


def build_arm(src_name="john"):
    arm, meshes = load(src_name)
    uniform(arm, meshes, NAVY, "arm_fp")                        # the player wears the uniform sweater too
    body = max(meshes, key=lambda o: len(o.data.polygons))
    J = lambda n: arm.matrix_world @ arm.data.bones[n].head_local
    wrist = J("RightHand")
    x = (J("RightHandPinky1") - J("RightHandIndex1")).normalized()
    y = J("RightHandMiddle1") - wrist
    y = (y - x * y.dot(x)).normalized()
    z = x.cross(y)
    rot = Matrix((x, y, z))                                      # rows: world -> arm frame
    # turn about the palm normal so the fingers (not the wrist->knuckle line) point along +Y
    d = sum(((rot @ (J("RightHand%s4" % f) - J("RightHand%s1" % f))) for f in FINGERS), Vector())
    rot = Matrix.Rotation(math.atan2(d.x, d.y), 3, 'Z') @ rot
    s = ARM_KNUCKLE_Y / (rot @ (J("RightHandMiddle1") - wrist)).y
    to_arm = lambda p: (rot @ (p - wrist)) * s
    # The source is in a T-pose with the thumb hanging ~35 deg under the palm; the arm rig (and its grip
    # poses) expects it in the palm plane, so fold it up about the hand's long axis at its base.
    t_piv = to_arm(J("RightHandThumb1"))
    td = to_arm(J("RightHandThumb4")) - to_arm(J("RightHandThumb2"))
    t_rot = Matrix.Rotation(math.atan(td.z / td.x), 3, 'Y') if abs(td.x) > 1e-6 else Matrix.Identity(3)
    fold = lambda q, w: q + ((t_rot @ (q - t_piv)) + t_piv - q) * w
    thumb_w = {"RightHandThumb2": 1.0, "RightHandThumb3": 1.0, "RightHandThumb4": 1.0, "RightHandThumb1": 0.5}
    # the new skeleton, in the arm frame
    joints = {"Forearm": (J("RightForeArm"), wrist), "Hand": (wrist, wrist + (J("RightHandMiddle1") - wrist) * 0.68),
              "Thumb": (J("RightHandThumb2"), J("RightHandThumb3")), "ThumbTip": (J("RightHandThumb3"), J("RightHandThumb4"))}
    for i, f in enumerate(FINGERS):
        joints["Finger%d" % i] = (J("RightHand%s1" % f), J("RightHand%s2" % f))
        joints["Finger%dTip" % i] = (J("RightHand%s2" % f), J("RightHand%s4" % f))
    parent = {"Hand": "Forearm", "Thumb": "Hand", "ThumbTip": "Thumb"}
    for i in range(4):
        parent["Finger%d" % i] = "Hand"
        parent["Finger%dTip" % i] = "Finger%d" % i
    # the forearm and hand, weights merged onto those bones
    keep_w = lambda v: sum(g.weight for g in v.groups if body.vertex_groups[g.group].name in ARM_GROUPS
                           and body.vertex_groups[g.group].name != "RightArm")
    me = body.data
    mw = body.matrix_world
    keep = {v.index for v in me.vertices if keep_w(v) >= 0.5}
    finger_bones = {"Finger%d" % i for i in range(4)} | {"Finger%dTip" % i for i in range(4)} | {"Thumb", "ThumbTip"}
    out_objs = []
    for obj_name, want_fingers in (("ArmMesh", False), ("FingerMesh", True)):
        verts, faces, weights, uvs = {}, [], [], []
        uv_layer = me.uv_layers.active.data
        for p in me.polygons:
            if not all(i in keep for i in p.vertices):
                continue
            dom = {}
            for i in p.vertices:
                for g in me.vertices[i].groups:
                    n = ARM_GROUPS.get(body.vertex_groups[g.group].name)
                    if n:
                        dom[n] = dom.get(n, 0) + g.weight
            if (max(dom, key=dom.get) in finger_bones) != want_fingers:
                continue
            idx = []
            for i in p.vertices:
                if i not in verts:
                    verts[i] = len(verts)
                idx.append(verts[i])
            faces.append(idx)
            uvs += [tuple(uv_layer[li].uv) for li in p.loop_indices]
        co = [None] * len(verts)
        for i, j in verts.items():
            w_t = min(1.0, sum(g.weight * thumb_w.get(body.vertex_groups[g.group].name, 0.0) for g in me.vertices[i].groups))
            co[j] = tuple(fold(to_arm(mw @ me.vertices[i].co), w_t))
        m2 = bpy.data.meshes.new(obj_name)
        m2.from_pydata(co, [], faces)
        uvl = m2.uv_layers.new(name="UVMap")
        for k, uv in enumerate(uvs):
            uvl.data[k].uv = uv
        for p in m2.polygons:
            p.use_smooth = True
        m2.update()
        # ViewmodelArms draws the arm unshaded, albedo x vertex colour: bake soft light into the colour
        # (key light over the back of the hand, darker sides) so fingers and knuckles read
        light = Vector((0.25, -0.35, 1.0)).normalized()
        col = m2.color_attributes.new("Col", 'BYTE_COLOR', 'POINT')
        for k, nv in enumerate(m2.vertex_normals):
            n = nv.vector
            f = (0.5 + 0.5 * max(0.0, n.dot(light))) * (0.72 + 0.28 * abs(n.z))
            col.data[k].color = (f, f, f, 1.0)
        m2.color_attributes.active_color = col
        m2.materials.append(body.data.materials[0])
        ob = bpy.data.objects.new(obj_name, m2)
        bpy.context.collection.objects.link(ob)
        groups = {n: ob.vertex_groups.new(name=n) for n in joints}
        for i, j in verts.items():
            acc = {}
            for g in me.vertices[i].groups:
                n = ARM_GROUPS.get(body.vertex_groups[g.group].name)
                if n:
                    acc[n] = acc.get(n, 0) + g.weight
            tot = sum(acc.values()) or 1.0
            for n, wv in acc.items():
                groups[n].add([j], wv / tot, 'REPLACE')
        out_objs.append(ob)
    # armature
    ad = bpy.data.armatures.new("Arm")
    rig = bpy.data.objects.new("Arm", ad)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    with bpy.context.temp_override(active_object=rig, object=rig, selected_objects=[rig]):
        bpy.ops.object.mode_set(mode='EDIT')
        # ViewmodelArms poses the fingers with a bare X rotation (pose replaces the bone's rest rotation),
        # so like the old arm every finger bone rests parallel to the hand (+Y), pivoting at the
        # avatar's own knuckles; the thumb rests along the old arm's thumb direction.
        old_dir = {"Thumb": Vector((-0.012, 0.038, 0.0)), "ThumbTip": Vector((-0.007, 0.039, 0.0))}
        for n, (h, t) in joints.items():
            eb = ad.edit_bones.new(n)
            head, tail = to_arm(h), to_arm(t)
            if n in ("Thumb", "ThumbTip"):
                head, tail = fold(head, 1.0), fold(tail, 1.0)
            if n == "Hand":
                head, tail = Vector((0, 0, 0)), Vector((0, 0.087, 0))
            elif n != "Forearm":
                tail = head + old_dir.get(n, Vector((0, 1, 0))).normalized() * (tail - head).length
            eb.head, eb.tail = head, tail
        for n, p in parent.items():
            ad.edit_bones[n].parent = ad.edit_bones[p]
            ad.edit_bones[n].use_connect = False
        for eb in ad.edit_bones:
            eb.align_roll(Vector((0, 0, 1)))                    # local X = the hinge (+X), like the old arm
        bpy.ops.object.mode_set(mode='OBJECT')
    for ob in out_objs:
        ob.parent = rig
        mod = ob.modifiers.new("Armature", 'ARMATURE')
        mod.object = rig
    # only the arm is exported
    for ob in list(bpy.data.objects):
        if ob not in out_objs and ob is not rig:
            bpy.data.objects.remove(ob)
    out = os.path.join(ROOT, "assets", "viewmodel", "arm_fp.glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_apply=True, export_animations=False,
                              export_skins=True, export_yup=True, export_vertex_color='ACTIVE')
    print("ARM", out, {o.name: len(o.data.polygons) for o in out_objs}, "scale %.2f" % s,
          {n: tuple(round(c, 3) for c in to_arm(h)) for n, (h, t) in joints.items() if n in ("Forearm", "Finger0", "Finger3", "Thumb")})


def uniform(arm, meshes, top, prefix):
    """School uniform: shirt / sweater / jacket -> `top` (white collars and cuffs stay white), trousers
    navy, shoes black. Works on per-part meshes (Wolf3D_Outfit_*) and on single-mesh atlases."""
    looks = {"top": (top, 0.18 if top == WHITE else 0.6), "bottom": (TROUSERS, 0.6), "shoes": (SHOES, 0.6)}
    by_mat = {o.data.materials[0].name: o for o in meshes if o.data.materials}
    parts = {"Wolf3D_Outfit_Top": "top", "Wolf3D_Outfit_Bottom": "bottom", "Wolf3D_Outfit_Footwear": "shoes"}
    if any(m in by_mat for m in parts):
        for mname, kind in parts.items():
            node = material_image(by_mat[mname].data.materials[0]) if mname in by_mat else None
            if node:
                px, w, h = image_pixels(node)
                retint(px, px[..., 3] >= 0.0, *looks[kind])
                save_image(px, w, h, "%s_%s" % (prefix, kind), node)
        return
    body = max(meshes, key=lambda o: len(o.data.polygons))
    bm, uv, node, px, w, h, found = classify_parts(body)
    for kind, (target, contrast) in looks.items():
        comps = [c for k, c, col, _ in found if k == kind and not (kind == "top" and col.mean() > 0.6)]
        if comps:
            retint(px, st.raster_mask(comps, uv, w, h), target, contrast)
    bm.free()
    save_image(px, w, h, prefix + "_base", node)


RESTYLE = {"john": restyle_john, "marie": restyle_marie}
for _n, _top in UNIFORM_TOP.items():
    RESTYLE[_n] = (lambda top, n: lambda arm, meshes: uniform(arm, meshes, top, n))(_top, _n)

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "arm" in args:
        build_arm()
        sys.exit(0)
    names = [a for a in args if a in CREDITS] or list(CREDITS)
    for name in names:
        arm, meshes = load(name)
        if name in RESTYLE:
            RESTYLE[name](arm, meshes)
        if "preview" in args:
            print("PREVIEW", preview(name))
        else:
            export(name, arm)
