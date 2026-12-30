# crabby_apple_build.py
# Procedural "crabby apple" for Godot. Run headless:
#   blender -b --python crabby_apple_build.py
# Builds the model, saves crabby_apple.blend, exports crabby_apple.glb,
# and renders preview_front/side/back/three_quarter.png next to this script.
#
# Coordinates: Blender Z-up, character faces -Y (front view). Ground at Z=0.
# Total height ~1.0. glTF export converts to Y-up.

import bpy
import bmesh
import math
import os
import numpy as np
from mathutils import Vector, Matrix

OUT = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()

# ---------------------------------------------------------------- parameters
P = dict(
    # ---- body (toroidal apple) ----
    body_rx=0.338, body_ry=0.330,          # horizontal half-extents (~0.676 wide vs 0.562 tall -> 1.20x)
    body_top=0.864,                        # shoulder peak height
    body_bot=0.302,                        # bottom lobe height
    body_cz=0.583,                         # apple centre height
    top_dip=0.40, top_dip_w=0.38,          # smooth toroidal top dimple with rounded shoulders
    bot_dip=0.16, bot_dip_w=0.48,          # subtle toroidal bottom hollow
    shoulder_wide=0.10,                    # rounded upper-third fullness (sin 2a term)
    taper_harm=-0.04,                      # subtle apple taper harmonic (sin 3a term)
    lobe=0.015,                            # subtle 5-lobe organic apple feel
    top_saddle=0.034,                      # front/back rim of the top sits lower than the side shoulders
    top_saddle_in=0.30, top_saddle_out=1.25,  # radial extent (in a) of the saddle

    # ---- eyes (large glossy black orbs, nearly round, slightly oval) ----
    eye_x=0.104, eye_z=0.612, eye_r=0.070,
    eye_wide=1.0,                          # horizontal radius factor (width ~0.19 of body width)
    eye_tall=0.94,                         # vertical radius factor
    eye_depth=0.80,
    eye_proud=0.024,                       # how far the eye front sits ahead of the local skin
    socket_depth=0.012,

    # ---- brow / lid fold (heavy angry red fold cutting the top of each orb) ----
    lid_outer=0.86,                        # lid line height at outer end (fraction of eye vertical radius)
    lid_inner=-0.05,                       # lid line height at inner end (down toward nose bridge)
    lid_bow=0.10,                          # slight upward bow of the lid line
    lid_extent=1.30,                       # half-length of lid fold, in eye radii
    brow=0.032,                            # forward bulge of the brow fold
    brow_above=0.70,                       # fold width above the lid line (eye radii)
    brow_below=0.18,                       # fold thickness below the lid line (eye radii)
    brow_drop=0.006,                       # fold edge hangs down over the eye
    brow_inner=0.25,                       # heavier toward the nose bridge
    brow_gap=0.012,

    # ---- mouth (wicked upward-curving crescent grin) ----
    mouth_w=0.276, mouth_h=0.112, mouth_z=0.512, mouth_smile=0.072,
    mouth_depth=0.090,
    mouth_bend=0.80,
    mouth_cavity_w=0.266,
    mouth_teeth_lower_y=0.024,
    teeth_forward_u=0.040,                 # push upper teeth toward the front so they read in profile
    teeth_forward_l=0.0,
    tooth_count_u=6,
    tooth_count_l=5,

    # ---- stems ----
    stem_r=0.0195,                         # olive-green V stems
    stem_top_z=1.000,

    # ---- legs ----
    leg_r_hip=0.043,
    leg_r_knee=0.038,
    leg_r_ankle=0.034,
    leg_r_tip=0.026,                       # plump blunt rounded crab-like foot tip

    render_samples=48,
    final_height=1.0,
)

# ---------------------------------------------------------------- helpers
def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj

def mesh_obj(name, bm, material=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    link(ob)
    if material:
        me.materials.append(material)
    for p in me.polygons:
        p.use_smooth = True
    return ob

def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)

def gauss(d, w):
    return math.exp(-(d / w) ** 2)

# ---------------------------------------------------------------- procedural textures (glTF-safe packed images)
def _value_noise_2d(h, w, grid_y, grid_x, seed=0):
    rng = np.random.default_rng(seed)
    g = rng.random((grid_y, grid_x), dtype=np.float32)
    ys = np.linspace(0, grid_y - 1.001, h, dtype=np.float32)
    xs = np.linspace(0, grid_x, w, endpoint=False, dtype=np.float32)
    y0 = np.floor(ys).astype(np.int32)
    x0 = np.floor(xs).astype(np.int32) % grid_x
    y1 = np.minimum(y0 + 1, grid_y - 1)
    x1 = (x0 + 1) % grid_x
    fy = (ys - y0)[:, None]
    fx = (xs - np.floor(xs))[None, :]
    fy = fy * fy * (3.0 - 2.0 * fy)
    fx = fx * fx * (3.0 - 2.0 * fx)
    v00 = g[y0[:, None], x0[None, :]]
    v01 = g[y0[:, None], x1[None, :]]
    v10 = g[y1[:, None], x0[None, :]]
    v11 = g[y1[:, None], x1[None, :]]
    return (v00 * (1 - fx) + v01 * fx) * (1 - fy) + (v10 * (1 - fx) + v11 * fx) * fy

def _height_to_normal_rgba(height, strength=1.2):
    """Convert 2D heightfield in [0,1] to tangent-space normal map RGBA (glTF standard)."""
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(height)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    rgba = np.ones((*height.shape, 4), dtype=np.float32)
    rgba[:, :, 0] = np.clip(0.5 * (nx * inv) + 0.5, 0.0, 1.0)
    rgba[:, :, 1] = np.clip(0.5 * (ny * inv) + 0.5, 0.0, 1.0)
    rgba[:, :, 2] = np.clip(0.5 * (nz * inv) + 0.5, 0.0, 1.0)
    return rgba

def make_apple_textures():
    """Generate 1024x1024 rich crimson apple skin albedo, roughness, and normal maps."""
    H, W = 1024, 1024
    v = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]

    streak1 = _value_noise_2d(H, W, 5, 52, seed=11)
    streak2 = _value_noise_2d(H, W, 10, 104, seed=22)
    mottle = _value_noise_2d(H, W, 14, 14, seed=33)
    fine = _value_noise_2d(H, W, 80, 80, seed=44)
    streaks = 0.58 * streak1 + 0.42 * streak2

    # Rich, luscious ruby-crimson apple skin
    r = 0.50 + 0.14 * streaks + 0.06 * mottle - 0.12 * (1.0 - v) ** 1.7
    g = 0.030 + 0.050 * (streaks ** 2.0) + 0.020 * mottle
    b = 0.024 + 0.016 * mottle

    # Warm golden-olive blush inside top stem cavity (v > 0.84)
    dimple_mask = np.clip((v - 0.83) / 0.15, 0.0, 1.0)
    dimple_mask = dimple_mask * dimple_mask * (3.0 - 2.0 * dimple_mask)
    dimple_noise = _value_noise_2d(H, W, 8, 24, seed=55)
    dm = dimple_mask * (0.62 + 0.38 * dimple_noise)
    r = r * (1.0 - 0.50 * dm) + 0.55 * (0.50 * dm)
    g = g * (1.0 - 0.65 * dm) + 0.50 * (0.65 * dm)
    b = b * (1.0 - 0.30 * dm) + 0.11 * (0.30 * dm)

    # Crisp pale apple lenticels (speckles)
    rng = np.random.default_rng(77)
    speck = np.zeros((H, W), dtype=np.float32)
    n_specks = 3200
    sy = rng.integers(int(H * 0.08), int(H * 0.90), size=n_specks)
    sx = rng.integers(0, W, size=n_specks)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            wgt = 0.90 if (dx == 0 and dy == 0) else 0.34
            speck[(sy + dy) % H, (sx + dx) % W] = np.maximum(
                speck[(sy + dy) % H, (sx + dx) % W], wgt
            )
    speck *= (1.0 - 0.75 * dimple_mask)
    r = np.clip(r + 0.28 * speck, 0.0, 1.0)
    g = np.clip(g + 0.25 * speck, 0.0, 1.0)
    b = np.clip(b + 0.12 * speck, 0.0, 1.0)

    rgba = np.ones((H, W, 4), dtype=np.float32)
    rgba[:, :, 0] = r
    rgba[:, :, 1] = g
    rgba[:, :, 2] = b

    img_col = bpy.data.images.new("AppleSkin_Albedo", width=W, height=H, alpha=False)
    img_col.colorspace_settings.name = "sRGB"
    img_col.pixels.foreach_set(rgba.ravel())
    img_col.pack()

    rough = 0.38 + 0.06 * fine + 0.03 * (1.0 - streaks) + 0.08 * dimple_mask - 0.03 * speck
    rough = np.clip(rough, 0.32, 0.58)
    r_rgba = np.ones((H, W, 4), dtype=np.float32)
    r_rgba[:, :, 0] = rough
    r_rgba[:, :, 1] = rough
    r_rgba[:, :, 2] = rough
    img_rgh = bpy.data.images.new("AppleSkin_Roughness", width=W, height=H, alpha=False)
    img_rgh.colorspace_settings.name = "Non-Color"
    img_rgh.pixels.foreach_set(r_rgba.ravel())
    img_rgh.pack()

    # Subtle organic waxy skin micro-bump normal map
    h_field = 0.55 * fine + 0.30 * mottle + 0.15 * speck
    n_rgba = _height_to_normal_rgba(h_field, strength=0.65)
    img_nrm = bpy.data.images.new("AppleSkin_Normal", width=W, height=H, alpha=False)
    img_nrm.colorspace_settings.name = "Non-Color"
    img_nrm.pixels.foreach_set(n_rgba.ravel())
    img_nrm.pack()

    return img_col, img_rgh, img_nrm

def make_leg_textures():
    """Dark chestnut brown chitin/bark albedo & subtle bump normal map for legs."""
    H, W = 512, 512
    n1 = _value_noise_2d(H, W, 24, 24, seed=91)
    n2 = _value_noise_2d(H, W, 64, 64, seed=92)
    bump = 0.65 * n1 + 0.35 * n2
    r = 0.27 + 0.07 * (bump - 0.5)
    g = 0.15 + 0.04 * (bump - 0.5)
    b = 0.10 + 0.03 * (bump - 0.5)
    rgba = np.ones((H, W, 4), dtype=np.float32)
    rgba[:, :, 0] = np.clip(r, 0, 1)
    rgba[:, :, 1] = np.clip(g, 0, 1)
    rgba[:, :, 2] = np.clip(b, 0, 1)
    img = bpy.data.images.new("LegBrown_Albedo", width=W, height=H, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.pixels.foreach_set(rgba.ravel())
    img.pack()

    n_rgba = _height_to_normal_rgba(bump, strength=1.1)
    img_nrm = bpy.data.images.new("LegBrown_Normal", width=W, height=H, alpha=False)
    img_nrm.colorspace_settings.name = "Non-Color"
    img_nrm.pixels.foreach_set(n_rgba.ravel())
    img_nrm.pack()
    return img, img_nrm

def mat(name, color, rough, coat=0.0, spec=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = spec
    if coat > 0:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = 0.04
    m.diffuse_color = (*color, 1.0)
    return m

def mat_apple(img_col, img_rgh, img_nrm):
    m = bpy.data.materials.new("AppleRed")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Specular IOR Level"].default_value = 0.48
    bsdf.inputs["Coat Weight"].default_value = 0.10
    bsdf.inputs["Coat Roughness"].default_value = 0.30

    tex_c = nt.nodes.new("ShaderNodeTexImage")
    tex_c.image = img_col
    nt.links.new(tex_c.outputs["Color"], bsdf.inputs["Base Color"])

    tex_r = nt.nodes.new("ShaderNodeTexImage")
    tex_r.image = img_rgh
    nt.links.new(tex_r.outputs["Color"], bsdf.inputs["Roughness"])

    tex_n = nt.nodes.new("ShaderNodeTexImage")
    tex_n.image = img_nrm
    nrm = nt.nodes.new("ShaderNodeNormalMap")
    nrm.inputs["Strength"].default_value = 0.35
    nt.links.new(tex_n.outputs["Color"], nrm.inputs["Color"])
    nt.links.new(nrm.outputs["Normal"], bsdf.inputs["Normal"])

    m.diffuse_color = (0.48, 0.03, 0.025, 1.0)
    return m

def mat_leg(img_col, img_nrm):
    m = bpy.data.materials.new("LegBrown")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.40
    bsdf.inputs["Specular IOR Level"].default_value = 0.42

    tex_c = nt.nodes.new("ShaderNodeTexImage")
    tex_c.image = img_col
    nt.links.new(tex_c.outputs["Color"], bsdf.inputs["Base Color"])

    tex_n = nt.nodes.new("ShaderNodeTexImage")
    tex_n.image = img_nrm
    nrm = nt.nodes.new("ShaderNodeNormalMap")
    nrm.inputs["Strength"].default_value = 0.45
    nt.links.new(tex_n.outputs["Color"], nrm.inputs["Color"])
    nt.links.new(nrm.outputs["Normal"], bsdf.inputs["Normal"])

    m.diffuse_color = (0.06, 0.025, 0.012, 1.0)
    return m

# ---------------------------------------------------------------- toroidal apple profile
def _raw_apple_rz(a):
    s = math.sin(a)
    c = math.cos(a)
    R = s * (1.0 + P["shoulder_wide"] * math.sin(2.0 * a) + P["taper_harm"] * math.sin(3.0 * a))
    top_dip = P["top_dip"] * math.exp(-(a / P["top_dip_w"]) ** 2)
    bot_dip = P["bot_dip"] * math.exp(-((math.pi - a) / P["bot_dip_w"]) ** 2)
    Z = c - top_dip + bot_dip + 0.08 * math.sin(2.0 * a) * s
    return R, Z

_SAMPLES = [_raw_apple_rz(math.pi * i / 360.0) for i in range(361)]
_MAX_R = max(r for r, z in _SAMPLES)
_MAX_Z = max(z for r, z in _SAMPLES)
_MIN_Z = min(z for r, z in _SAMPLES)
_TOP_PEAK_I = max(range(180), key=lambda i: _SAMPLES[i][1])
_BOT_PEAK_I = min(range(180, 361), key=lambda i: _SAMPLES[i][1])

def apple_rz_world(a):
    r, z = _raw_apple_rz(a)
    rn = r / _MAX_R
    zn = P["body_bot"] + (z - _MIN_Z) / (_MAX_Z - _MIN_Z) * (P["body_top"] - P["body_bot"])
    return rn, zn

def body_radius_at_z(z_world):
    best_r = 0.05
    best_d = 1e9
    for i in range(_TOP_PEAK_I, _BOT_PEAK_I + 1):
        rn, zn = apple_rz_world(math.pi * i / 360.0)
        d = abs(zn - z_world)
        if d < best_d:
            best_d = d
            best_r = rn
    return best_r

def body_surface_point(dx, z_world):
    R = body_radius_at_z(z_world)
    q = 1.0 - (dx / (P["body_rx"] * max(R, 0.05))) ** 2
    return -P["body_ry"] * R * math.sqrt(max(q, 0.01))

def assign_spherical_uvs(ob, z_bot, z_top):
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv_layer = me.uv_layers.active.data
    zc = 0.5 * (z_bot + z_top)
    hh = max(0.01, 0.5 * (z_top - z_bot))
    for poly in me.polygons:
        us = []
        vs = []
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            u = (math.atan2(v.y, v.x) / (2.0 * math.pi)) + 0.5
            r_xy = math.hypot(v.x, v.y)
            theta = math.atan2((v.z - zc) / hh, max(r_xy / P["body_rx"], 1e-4))
            vv = (theta / math.pi) + 0.5
            us.append(u)
            vs.append(max(0.002, min(0.998, vv)))
        if max(us) - min(us) > 0.5:
            us = [u + 1.0 if u < 0.5 else u for u in us]
        for li, u, vv in zip(poly.loop_indices, us, vs):
            uv_layer[li].uv = (u, vv)

def build_body(material):
    bm = bmesh.new()
    NU, NV = 112, 72
    bmesh.ops.create_uvsphere(bm, u_segments=NU, v_segments=NV, radius=1.0)
    rx, ry = P["body_rx"], P["body_ry"]

    for v in bm.verts:
        x, y, z = v.co
        zc_clamped = max(-1.0, min(1.0, z))
        a = math.acos(zc_clamped)
        rho = math.hypot(x, y)
        phi = math.atan2(y, x)
        R, Z = apple_rz_world(a)
        lobe = 1.0 + P["lobe"] * math.cos(5.0 * phi + 0.3) * (math.sin(a) ** 1.5)
        if rho > 1e-6:
            X = x / rho * rx * R * lobe
            Y = y / rho * ry * R * lobe
        else:
            X = Y = 0.0
        # Subtle twin-shoulder contour near top so soft center valley reads from front & back
        valley = 0.011 * math.cos(2.0 * phi) * (math.sin(a) ** 1.4) * (max(0.0, math.cos(a)) ** 1.6)
        # Saddle: side shoulders stay high, the front & back rim of the top dip toward the stem,
        # so the front/back silhouette shows two rounded shoulders with a valley between them.
        radial = smoothstep(0.0, P["top_saddle_in"], a) * (1.0 - smoothstep(P["top_saddle_out"] * 0.55, P["top_saddle_out"], a))
        saddle = -P["top_saddle"] * (0.5 - 0.5 * math.cos(2.0 * phi)) * radial
        v.co = Vector((X, Y, Z + valley + saddle))

    # Sculpt shallow sockets & a heavy angry lid fold that cuts across the top of each orb
    for sx in (-1, 1):
        ex, ez = sx * P["eye_x"], P["eye_z"]
        inner = -sx
        rx_e = P["eye_r"] * P["eye_wide"]
        rz_e = P["eye_r"] * P["eye_tall"]
        for v in bm.verts:
            if v.co.y > 0.02:
                continue
            front = smoothstep(0.02, -0.14, v.co.y)
            dx = v.co.x - ex
            dz = v.co.z - ez
            u = dx * inner / rx_e            # +u toward the nose bridge
            w = dz / rz_e
            d = math.hypot(u, w)
            v.co.y += P["socket_depth"] * gauss(d, 1.0) * front

            t = max(-1.0, min(1.0, u / P["lid_extent"]))
            lid = P["lid_outer"] + (P["lid_inner"] - P["lid_outer"]) * (0.5 + 0.5 * t) \
                + P["lid_bow"] * (1.0 - t * t)
            dw = w - lid
            span = P["brow_above"] if dw >= 0.0 else P["brow_below"]
            wb = max(0.0, 1.0 - (dw / span) ** 2) ** 1.4
            along = 1.0 - smoothstep(P["lid_extent"] * 0.72, P["lid_extent"] * 1.05, abs(u))
            boost = 1.0 + P["brow_inner"] * smoothstep(-0.6, 1.0, u)
            nose = smoothstep(P["brow_gap"] * 0.3, P["brow_gap"] * 1.6, abs(v.co.x))
            k = wb * along * front * boost * nose
            v.co.y -= P["brow"] * k
            if dw < 0.0:
                v.co.z -= P["brow_drop"] * k

    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return mesh_obj("Body", bm, material)

def _mouth_top_z(x_frac):
    """Upper lip curve: slightly concave upward, curving up into wicked grin corners."""
    return P["mouth_z"] + 0.012 * (1.0 - x_frac * x_frac) + P["mouth_smile"] * (x_frac * x_frac)

def _mouth_bot_z(x_frac):
    """Lower lip curve: deep U-shape in center, tapering smoothly into grin corners."""
    return P["mouth_z"] - P["mouth_h"] * math.sqrt(max(0.0, 1.0 - x_frac * x_frac)) + P["mouth_smile"] * (x_frac * x_frac)

def cut_mouth(body):
    """Boolean a wicked crescent grin into the front of the body."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=52, v_segments=26, radius=1.0)
    mw = P["mouth_w"]
    for v in bm.verts:
        x, y, z = v.co  # x, y, z on unit sphere
        xf = max(-1.0, min(1.0, x))
        zt = _mouth_top_z(xf)
        zb = _mouth_bot_z(xf)
        # Map sphere z in [-sqrt(1-x^2), +sqrt(1-x^2)] linearly onto [zb, zt]
        z_span = math.sqrt(max(1e-6, 1.0 - xf * xf))
        s = max(-1.0, min(1.0, z / z_span))  # -1 at bottom lip, +1 at top lip
        zz = 0.5 * (zt + zb) + 0.5 * (zt - zb) * s
        yy = y * 0.15 + P["mouth_bend"] * (xf * xf) * mw * 1.55
        v.co = Vector((xf * mw, yy, zz - P["mouth_z"]))
    cutter = mesh_obj("MouthCutter", bm)
    front_y = body_surface_point(0.0, P["mouth_z"] - 0.03)
    cutter.location = (0.0, front_y + 0.12 - P["mouth_depth"], P["mouth_z"])
    mod = body.modifiers.new("MouthCut", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.object = cutter
    mod.solver = "EXACT"
    dg = bpy.context.evaluated_depsgraph_get()
    new_me = bpy.data.meshes.new_from_object(body.evaluated_get(dg))
    old = body.data
    body.modifiers.remove(mod)
    body.data = new_me
    bpy.data.meshes.remove(old)
    bpy.data.objects.remove(cutter, do_unlink=True)
    for p in body.data.polygons:
        p.use_smooth = True
    assign_spherical_uvs(body, P["body_bot"], P["body_top"])
    return front_y

def build_mouth_cavity(material, front_y):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=36, v_segments=20, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * P["mouth_cavity_w"], v.co.y * 0.09, v.co.z * (P["mouth_h"] * 0.85)))
    ob = mesh_obj("Mouth", bm, material)
    ob.location = (0.0, front_y + 0.075 + P["mouth_depth"] + 0.012, P["mouth_z"] - 0.025)
    return ob

def build_teeth(name, material, front_y, upper=True, count=12):
    """Row of sharp fangs along the crescent grin arc."""
    bm = bmesh.new()
    mw = P["mouth_w"]
    for i in range(count):
        t = -1.0 + 2.0 * (i + 0.5) / count
        xf = t * 0.88
        x = xf * mw
        if upper:
            z = _mouth_top_z(xf) + 0.002
        else:
            z = _mouth_bot_z(xf) - 0.002
        y = body_surface_point(x, z) + (0.026 if upper else P["mouth_teeth_lower_y"]) \
            - (P["teeth_forward_u"] if upper else P["teeth_forward_l"]) * (1.0 - xf * xf) ** 3
        scale_t = 1.0 - 0.34 * (xf * xf)
        h = (0.060 if upper else 0.052) * scale_t
        r = 0.0120 * scale_t
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=True, segments=10, radius1=r, radius2=0.0008, depth=h)
        rot = Matrix.Rotation(math.pi if upper else 0.0, 4, "X")
        tilt = Matrix.Rotation(-xf * 0.32, 4, "Y")
        inward = Matrix.Rotation(-0.15 if upper else 0.15, 4, "X")
        bmesh.ops.transform(tmp, matrix=tilt @ inward @ rot, verts=tmp.verts)
        zoff = -h * 0.34 if upper else h * 0.34
        bmesh.ops.translate(tmp, vec=Vector((x, y, z + zoff)), verts=tmp.verts)
        me = bpy.data.meshes.new("t")
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    return mesh_obj(name, bm, material)

def build_eye(name, sx, material):
    """Large glossy black orb, nearly round and slightly oval, set slightly proud of the skin."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=44, v_segments=26, radius=1.0)
    r = P["eye_r"]
    for v in bm.verts:
        x, y, z = v.co
        v.co = Vector((x * r * P["eye_wide"], y * r * P["eye_depth"], z * r * P["eye_tall"]))
    yaw = sx * math.radians(14.0)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(yaw, 3, "Z"), verts=bm.verts)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = mesh_obj(name, bm, material)
    ex, ez = sx * P["eye_x"], P["eye_z"]
    sy = body_surface_point(ex, ez)
    ob.location = (ex, sy + r * P["eye_depth"] - P["eye_proud"], ez)
    return ob

def build_stem(name, sx, material):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    r0 = P["stem_r"]
    cu.bevel_depth = r0
    cu.bevel_resolution = 6
    cu.resolution_u = 18
    cu.use_fill_caps = True
    sp = cu.splines.new("BEZIER")
    _, dimple_z = apple_rz_world(0.0)
    top = P["body_top"]
    tip_z = P["stem_top_z"] - r0 * 1.15
    pts = [
        (sx * 0.008, 0.0, dimple_z - 0.030, r0 * 1.10),
        (sx * 0.022, 0.0, dimple_z + 0.045, r0 * 0.92),
        (sx * 0.062, 0.0, top + 0.045,      r0 * 0.88),
        (sx * 0.115, 0.0, top + 0.098,      r0 * 0.96),
        (sx * 0.148, 0.0, tip_z,            r0 * 1.12),
    ]
    sp.bezier_points.add(len(pts) - 1)
    for bp, (x, y, z, r) in zip(sp.bezier_points, pts):
        bp.co = (x, y, z)
        bp.radius = r / r0
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    ob = bpy.data.objects.new(name, cu)
    link(ob)
    cu.materials.append(material)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bm = bmesh.new()
    bm.from_mesh(me)
    tip = bmesh.new()
    bmesh.ops.create_uvsphere(tip, u_segments=18, v_segments=12, radius=r0 * 1.14)
    bmesh.ops.translate(tip, vec=Vector(pts[-1][:3]), verts=tip.verts)
    tme = bpy.data.meshes.new("tip")
    tip.to_mesh(tme)
    tip.free()
    bm.from_mesh(tme)
    bpy.data.meshes.remove(tme)
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.curves.remove(cu)
    return mesh_obj(name, bm, material)

def _segment(bm, a, b, r0, r1, bulge=1.08, rings=7, segs=16, end_cap_scale=0.55):
    a, b = Vector(a), Vector(b)
    axis = b - a
    L = axis.length
    if L < 1e-6:
        return
    rot = axis.to_track_quat("Z", "Y").to_matrix().to_4x4()
    tmp = bmesh.new()
    prof = []
    cap = 4
    for i in range(cap + 1):
        ang = -math.pi / 2 + (math.pi / 2) * i / cap
        prof.append((r0 * 0.94 * math.cos(ang), r0 * 0.45 * math.sin(ang)))
    for i in range(1, rings):
        t = i / rings
        r = (r0 + (r1 - r0) * t) * (1.0 + (bulge - 1.0) * math.sin(math.pi * t))
        prof.append((r, L * t))
    for i in range(1, cap + 1):
        ang = (math.pi / 2) * i / cap
        prof.append((r1 * 0.96 * math.cos(ang), L + r1 * end_cap_scale * math.sin(ang)))
    verts_rings = []
    for r, z in prof:
        if r < 1e-5:
            verts_rings.append([tmp.verts.new((0, 0, z))])
            continue
        ring = []
        for s in range(segs):
            th = 2.0 * math.pi * s / segs
            ring.append(tmp.verts.new((r * math.cos(th), r * math.sin(th), z)))
        verts_rings.append(ring)
    for ra, rb in zip(verts_rings, verts_rings[1:]):
        if len(ra) == 1:
            for s in range(segs):
                tmp.faces.new((ra[0], rb[(s + 1) % segs], rb[s]))
        elif len(rb) == 1:
            for s in range(segs):
                tmp.faces.new((ra[s], ra[(s + 1) % segs], rb[0]))
        else:
            for s in range(segs):
                tmp.faces.new((ra[s], ra[(s + 1) % segs], rb[(s + 1) % segs], rb[s]))
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
    bmesh.ops.transform(tmp, matrix=Matrix.Translation(a) @ rot, verts=tmp.verts)
    me = bpy.data.meshes.new("seg")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)

def _joint_collar(bm, pos, direction, radius, length=0.020):
    d = direction.normalized()
    _segment(bm, pos - d * (length * 0.5), pos + d * (length * 0.5),
             radius, radius, bulge=1.08, rings=4, segs=16, end_cap_scale=0.35)

def build_leg(name, hip, knee, ankle, foot, material):
    bm = bmesh.new()
    hip, knee, ankle, foot = Vector(hip), Vector(knee), Vector(ankle), Vector(foot)
    r_hip = P["leg_r_hip"]
    r_knee = P["leg_r_knee"]
    r_ank = P["leg_r_ankle"]
    r_tip = P["leg_r_tip"]

    d1 = (knee - hip).normalized()
    d2 = (ankle - knee).normalized()
    d3 = (foot - ankle).normalized()

    _joint_collar(bm, hip + d1 * 0.008, d1, r_hip * 1.06, length=0.018)
    _segment(bm, hip + d1 * 0.006, knee, r_hip * 0.96, r_knee * 0.96, bulge=1.07)

    _joint_collar(bm, knee, (d1 + d2).normalized(), r_knee * 1.08, length=0.022)
    _segment(bm, knee, ankle, r_knee * 0.97, r_ank * 0.96, bulge=1.06)

    _joint_collar(bm, ankle, (d2 + d3).normalized(), r_ank * 1.07, length=0.020)
    _segment(bm, ankle, foot, r_ank * 0.95, r_tip, bulge=1.04, rings=7, end_cap_scale=1.25)

    ob = mesh_obj(name, bm, material)
    me = ob.data
    me.uv_layers.new(name="UVMap")
    uv_layer = me.uv_layers.active.data
    for poly in me.polygons:
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            u = (math.atan2(v.y - hip.y, v.x - hip.x) / (2.0 * math.pi)) + 0.5
            vv = max(0.0, min(1.0, v.z / 0.36))
            uv_layer[li].uv = (u, vv)

    bm2 = bmesh.new()
    bm2.from_mesh(ob.data)
    bmesh.ops.translate(bm2, vec=-hip, verts=bm2.verts)
    bm2.to_mesh(ob.data)
    bm2.free()
    ob.location = hip
    return ob

def parent_keep(child, parent):
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()

# ---------------------------------------------------------------- build
def build():
    clear_scene()
    img_apple_col, img_apple_rgh, img_apple_nrm = make_apple_textures()
    img_leg_col, img_leg_nrm = make_leg_textures()

    m_body = mat_apple(img_apple_col, img_apple_rgh, img_apple_nrm)
    m_eye = mat("EyeBlack", (0.001, 0.001, 0.001), 0.025, coat=0.6, spec=0.50)
    m_stem = mat("StemGreen", (0.145, 0.265, 0.045), 0.34, coat=0.15, spec=0.45)
    m_leg = mat_leg(img_leg_col, img_leg_nrm)
    m_tooth = mat("ToothCream", (0.76, 0.64, 0.44), 0.32, coat=0.15)
    m_mouth = mat("MouthDark", (0.045, 0.005, 0.008), 0.65)

    root = bpy.data.objects.new("CrabbyApple", None)
    root.empty_display_size = 0.1
    link(root)

    body = build_body(m_body)
    front_y = cut_mouth(body)
    mouth = build_mouth_cavity(m_mouth, front_y)
    teeth_u = build_teeth("Teeth_Upper", m_tooth, front_y, upper=True, count=P["tooth_count_u"])
    jaw = build_teeth("Jaw", m_tooth, front_y, upper=False, count=P["tooth_count_l"])
    eye_l = build_eye("Eye_L", -1, m_eye)
    eye_r = build_eye("Eye_R", 1, m_eye)
    stem_l = build_stem("Stem_L", -1, m_stem)
    stem_r = build_stem("Stem_R", 1, m_stem)

    # 4 articulated legs matched to reference stance
    legs = []
    for sx, side in ((-1, "L"), (1, "R")):
        legs.append(build_leg(
            f"Leg_F{side}",
            hip=(sx * 0.112, -0.130, 0.345),
            knee=(sx * 0.175, -0.215, 0.245),
            ankle=(sx * 0.205, -0.240, 0.125),
            foot=(sx * 0.220, -0.250, 0.030),
            material=m_leg,
        ))
        legs.append(build_leg(
            f"Leg_B{side}",
            hip=(sx * 0.165, 0.115, 0.350),
            knee=(sx * 0.275, 0.195, 0.245),
            ankle=(sx * 0.315, 0.225, 0.125),
            foot=(sx * 0.345, 0.240, 0.030),
            material=m_leg,
        ))

    bpy.context.view_layer.update()
    parent_keep(body, root)
    bpy.context.view_layer.update()
    for ob in [mouth, teeth_u, jaw, eye_l, eye_r, stem_l, stem_r] + legs:
        parent_keep(ob, body)

    # Jaw origin at hinge
    jh = Vector((0.0, front_y + 0.03, P["mouth_z"] - P["mouth_h"]))
    bm = bmesh.new()
    bm.from_mesh(jaw.data)
    bmesh.ops.translate(bm, vec=-jh, verts=bm.verts)
    bm.to_mesh(jaw.data)
    bm.free()
    jaw.location = jaw.location + jh

    # Normalize so feet sit cleanly on Z=0 and top reaches final_height
    bpy.context.view_layer.update()
    all_meshes = [body] + list(body.children)
    min_z = min((ob.matrix_world @ v.co).z for ob in all_meshes for v in ob.data.vertices)
    max_z = max((ob.matrix_world @ v.co).z for ob in all_meshes for v in ob.data.vertices)
    height = max_z - min_z
    s = P["final_height"] / height

    worlds = {ob.name: ob.matrix_world.copy() for ob in all_meshes}
    for ob in all_meshes:
        ob.parent = None
    for ob in all_meshes:
        mw = worlds[ob.name]
        orig = mw.translation.copy()
        new_orig = Vector((orig.x * s, orig.y * s, (orig.z - min_z) * s))
        rot = mw.to_3x3().normalized()
        for v in ob.data.vertices:
            w = mw @ v.co
            nw = Vector((w.x * s, w.y * s, (w.z - min_z) * s))
            v.co = rot.inverted() @ (nw - new_orig)
        ob.matrix_world = Matrix.Translation(new_orig) @ rot.to_4x4()
    root.location = (0, 0, 0)
    root.scale = (1, 1, 1)
    bpy.context.view_layer.update()
    parent_keep(body, root)
    bpy.context.view_layer.update()
    for ob in all_meshes:
        if ob is not body:
            parent_keep(ob, body)
    bpy.context.view_layer.update()
    return root

# ---------------------------------------------------------------- render
def build_studio_cove(material):
    bm = bmesh.new()
    segs = 64
    prof = [(0.0, 0.0), (0.6, 0.0), (1.3, 0.0), (1.8, 0.0)]
    for i in range(1, 14):
        th = (math.pi / 2.0) * (i / 13.0)
        r = 1.8 + 4.0 * math.sin(th)
        z = 4.0 * (1.0 - math.cos(th))
        prof.append((r, z))
    rings = []
    for r, z in prof:
        if r < 1e-5:
            rings.append([bm.verts.new((0.0, 0.0, z))])
        else:
            ring = []
            for s in range(segs):
                a = 2.0 * math.pi * s / segs
                ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
            rings.append(ring)
    for ra, rb in zip(rings, rings[1:]):
        if len(ra) == 1:
            for s in range(segs):
                bm.faces.new((ra[0], rb[s], rb[(s + 1) % segs]))
        else:
            for s in range(segs):
                bm.faces.new((ra[s], rb[s], rb[(s + 1) % segs], ra[(s + 1) % segs]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return mesh_obj("Ground", bm, material)

def setup_render():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.render.resolution_x = sc.render.resolution_y = 768
    sc.render.film_transparent = False
    sc.eevee.taa_render_samples = P["render_samples"]

    world = bpy.data.worlds.new("World")
    sc.world = world
    world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes["Background"]
    bg.inputs[0].default_value = (0.48, 0.44, 0.42, 1.0)
    bg.inputs[1].default_value = 0.5

    try:
        sc.view_settings.view_transform = "AgX"
        sc.view_settings.look = "AgX - Base Contrast"  # "Medium Contrast" does not exist in 4.3 and silently fell back to Standard
        sc.view_settings.exposure = 0.12
    except Exception:
        sc.view_settings.view_transform = "Standard"
        sc.view_settings.exposure = -0.2

    build_studio_cove(mat("Ground", (0.50, 0.46, 0.44), 0.94, spec=0.08))

    def soft_light(name, loc, energy, size, shape="DISK", color=(1.0, 0.98, 0.96)):
        ld = bpy.data.lights.new(name, "AREA")
        ld.shape = shape
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        link(lo)
        lo.location = loc
        d = Vector((0, 0, 0.50)) - Vector(loc)
        lo.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()

    # Soft studio lighting with crisp eye catchlight from upper-left key
    # Key from upper front-left, large and soft: highlight on the shoulders reads as a soft streak
    soft_light("Key",  (-2.6, -3.0, 1.0), 150, 2.2, shape="RECTANGLE", color=(1.0, 0.97, 0.94))
    soft_light("Fill", ( 2.6, -1.6, 1.2),  70, 3.2, shape="DISK", color=(0.96, 0.97, 1.0))
    soft_light("Rim",  ( 0.4,  2.8, 2.0),  90, 2.4, shape="DISK", color=(1.0, 0.98, 0.95))
    
    cam_d = bpy.data.cameras.new("Cam")
    cam_d.lens = 75
    cam = bpy.data.objects.new("Cam", cam_d)
    link(cam)
    sc.camera = cam
    return cam

def render_views(cam):
    views = {
        "front":         (0.0,  -1.0,  0.15),
        "side":          (1.0,   0.0,  0.12),
        "back":          (0.0,   1.0,  0.15),
        "three_quarter": (-0.48, -0.88, 0.18),
    }
    target = Vector((0.0, 0.0, 0.50))
    for name, d in views.items():
        dv = Vector(d).normalized()
        cam.location = target + dv * 2.78
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        bpy.context.scene.render.filepath = os.path.join(OUT, f"preview_{name}.png")
        bpy.ops.render.render(write_still=True)

def stats():
    dg = bpy.context.evaluated_depsgraph_get()
    total = 0
    lines = []
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH" or ob.name == "Ground":
            continue
        me = ob.evaluated_get(dg).to_mesh()
        me.calc_loop_triangles()
        n = len(me.loop_triangles)
        total += n
        lines.append(f"  {ob.name:12s} parent={ob.parent.name if ob.parent else '-':12s} tris={n}")
        for v in me.vertices:
            w = ob.matrix_world @ v.co
            mn = Vector(map(min, mn, w))
            mx = Vector(map(max, mx, w))
    print("OBJECTS\n" + "\n".join(lines))
    print("TOTAL TRIS", total)
    print("BOUNDS min", tuple(round(c, 3) for c in mn), "max", tuple(round(c, 3) for c in mx))
    print("DIMS", tuple(round(c, 3) for c in (mx - mn)))

if __name__ == "__main__":
    build()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "crabby_apple.blend"))
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, "crabby_apple.glb"),
        export_format="GLB",
        export_apply=True,
        export_yup=True,
    )
    stats()
    cam = setup_render()
    render_views(cam)
