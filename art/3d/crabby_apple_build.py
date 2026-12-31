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
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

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
    eye_yaw=14.0,                          # degrees each eye turns outward
    socket_depth=0.012,
    socket_inner=0.014,                    # extra recess on the nose side so the inner corner of the eye shows

    # ---- upper eyelids (heavy rounded folds slanting down toward the nose) ----
    # Edge in eye radii, with u = -1 at the outer corner and +1 at the inner corner:
    #   height = lid_mid - lid_slope * u - lid_curve * u * u
    lid_mid=0.46,                          # edge height at the centre of the eye (lower = heavier lid)
    lid_slope=0.90,                        # how steeply the edge drops toward the nose
    lid_curve=0.25,                        # arch of the edge over the eye
    lid_thick=0.026,                       # thickness of the rounded fold
    lid_width=0.85,                        # width of the fold above its edge, in eye radii
    lid_brow=0.010,                        # broad swell blending the fold into the forehead
    lid_outer_end=-1.20,                   # u where the fold fades out above the outer corner
    lid_inner_end=0.78,                    # u where the rounded inner end of the fold begins

    # ---- lower eyelids (puffy bags wrapping under each orb) ----
    llid_mid=-0.88,                        # bag sits just under the orb at the centre
    llid_slope=-0.22,                      # bag rises toward the nose (pinched inner corner)
    llid_curve=0.10,                       # slight smile of the bag
    llid_thick=0.028,                      # thickness of the lower bag
    llid_width=0.80,                       # how far the bag extends down the cheek
    llid_brow=0.010,                       # swell blending the bag into the cheek
    llid_outer_end=-1.15,
    llid_inner_end=0.72,

    # ---- mouth (wicked upward-curving crescent grin) ----
    mouth_w=0.276, mouth_h=0.112, mouth_z=0.512, mouth_smile=0.072,
    mouth_depth=0.090,
    mouth_bend=0.80,
    mouth_cavity_w=0.220,                  # inside the cheeks; wider values poke through on close
    teeth_inset_u=0.018,                   # how far upper tooth roots sit behind the lip
    teeth_inset_l=0.018,                   # how far lower tooth roots sit behind the lip
    tooth_count_u=6,
    tooth_count_l=5,
    tooth_spacing=0.050,                   # centre-to-centre gap; shrinks only if a row won't fit the opening
    teeth_min_gap=0.60,                    # keep teeth where the opening is at least this fraction of its centre height

    # ---- stems ----
    stem_r=0.0195,                         # olive-green V stems
    stem_top_z=1.000,

    # ---- legs (three-bone crab scurry: hip, knee, ankle) ----
    leg_r_hip=0.043,
    leg_r_knee=0.038,
    leg_r_ankle=0.034,
    leg_r_tip=0.026,                       # plump blunt rounded crab-like foot tip
    scurry_hz=1.7,
    scurry_lift=0.38,                      # hip local-X radians at peak swing
    scurry_reach=0.28,                     # hip local-Z radians, travel direction
    scurry_knee=0.48,                      # extra knee flex while the foot is up
    scurry_ankle=0.22,

    render_samples=48,
    final_height=1.0,
    # Rest pose is the wide grin. closed=1 rotates the jaw about its local X
    # so the chin and lower teeth swing up to meet the upper teeth.
    jaw_close_angle=math.radians(30.0),    # hinge behind the mouth; teeth meet without tearing the grin corners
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

def _write_image(img, filename):
    """Write a packed PNG next to the blend and into textures/, so Godot and Blender both see it."""
    os.makedirs(os.path.join(OUT, "textures"), exist_ok=True)
    for folder in (OUT, os.path.join(OUT, "textures")):
        path = os.path.join(folder, filename if folder.endswith("textures") else f"crabby_apple_{filename}")
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()
    img.pack()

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

    # Pale apple lenticels: lots of tiny dots, a few slightly larger, all flat in colour.
    rng = np.random.default_rng(77)
    speck = np.zeros((H, W), dtype=np.float32)
    n_specks = 9000
    sy = rng.integers(int(H * 0.07), int(H * 0.91), size=n_specks)
    sx = rng.integers(0, W, size=n_specks)
    amp = rng.uniform(0.55, 1.0, size=n_specks).astype(np.float32)
    speck[sy, sx] = np.maximum(speck[sy, sx], amp)
    speck[(sy + 1) % H, sx] = np.maximum(speck[(sy + 1) % H, sx], amp * 0.45)
    speck[sy, (sx + 1) % W] = np.maximum(speck[sy, (sx + 1) % W], amp * 0.35)
    speck[sy, (sx - 1) % W] = np.maximum(speck[sy, (sx - 1) % W], amp * 0.35)
    speck *= (1.0 - 0.75 * dimple_mask)
    r = np.clip(r + 0.32 * speck, 0.0, 1.0)
    g = np.clip(g + 0.28 * speck, 0.0, 1.0)
    b = np.clip(b + 0.14 * speck, 0.0, 1.0)

    rgba = np.ones((H, W, 4), dtype=np.float32)
    rgba[:, :, 0] = r
    rgba[:, :, 1] = g
    rgba[:, :, 2] = b

    img_col = bpy.data.images.new("AppleSkin_Albedo", width=W, height=H, alpha=False)
    img_col.colorspace_settings.name = "sRGB"
    img_col.pixels.foreach_set(rgba.ravel())
    _write_image(img_col, "AppleSkin_Albedo.png")

    # Waxy skin: glossier in the streaks, a little duller in the dimple.
    rough = 0.24 + 0.07 * fine + 0.04 * (1.0 - streaks) + 0.10 * dimple_mask - 0.03 * speck
    rough = np.clip(rough, 0.18, 0.40)
    r_rgba = np.ones((H, W, 4), dtype=np.float32)
    r_rgba[:, :, 0] = rough
    r_rgba[:, :, 1] = rough
    r_rgba[:, :, 2] = rough
    img_rgh = bpy.data.images.new("AppleSkin_Roughness", width=W, height=H, alpha=False)
    img_rgh.colorspace_settings.name = "Non-Color"
    img_rgh.pixels.foreach_set(r_rgba.ravel())
    _write_image(img_rgh, "AppleSkin_Roughness.png")

    # Fine waxy micro-bump. Speckles stay mostly in the albedo so they do not puff into warts.
    h_field = 0.55 * fine + 0.30 * mottle + 0.15 * speck
    n_rgba = _height_to_normal_rgba(h_field, strength=0.80)
    img_nrm = bpy.data.images.new("AppleSkin_Normal", width=W, height=H, alpha=False)
    img_nrm.colorspace_settings.name = "Non-Color"
    img_nrm.pixels.foreach_set(n_rgba.ravel())
    _write_image(img_nrm, "AppleSkin_Normal.png")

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
    _write_image(img, "LegBrown_Albedo.png")

    n_rgba = _height_to_normal_rgba(bump, strength=1.1)
    img_nrm = bpy.data.images.new("LegBrown_Normal", width=W, height=H, alpha=False)
    img_nrm.colorspace_settings.name = "Non-Color"
    img_nrm.pixels.foreach_set(n_rgba.ravel())
    _write_image(img_nrm, "LegBrown_Normal.png")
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

def mat_eye():
    """Wet black glass: a hard coat on a near-mirror orb so studio lights become catchlights."""
    m = bpy.data.materials.new("EyeBlack")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.0, 0.0, 0.0, 1.0)
    b.inputs["Roughness"].default_value = 0.012
    b.inputs["Specular IOR Level"].default_value = 1.0
    b.inputs["IOR"].default_value = 1.49
    b.inputs["Coat Weight"].default_value = 1.0
    b.inputs["Coat Roughness"].default_value = 0.018
    b.inputs["Coat IOR"].default_value = 1.52
    m.diffuse_color = (0.001, 0.001, 0.001, 1.0)
    return m

def mat_apple(img_col, img_rgh, img_nrm):
    m = bpy.data.materials.new("AppleRed")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Specular IOR Level"].default_value = 0.68
    bsdf.inputs["Coat Weight"].default_value = 0.34
    bsdf.inputs["Coat Roughness"].default_value = 0.14
    bsdf.inputs["Coat IOR"].default_value = 1.45

    tex_c = nt.nodes.new("ShaderNodeTexImage")
    tex_c.image = img_col
    nt.links.new(tex_c.outputs["Color"], bsdf.inputs["Base Color"])

    tex_r = nt.nodes.new("ShaderNodeTexImage")
    tex_r.image = img_rgh
    nt.links.new(tex_r.outputs["Color"], bsdf.inputs["Roughness"])

    tex_n = nt.nodes.new("ShaderNodeTexImage")
    tex_n.image = img_nrm
    nrm = nt.nodes.new("ShaderNodeNormalMap")
    nrm.inputs["Strength"].default_value = 0.50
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
    try:
        me.calc_tangents()
    except RuntimeError:
        pass

def _lid_w(u):
    """Height of the upper eyelid edge at u, in eye radii (u = -1 at the outer corner, +1 at the inner)."""
    uc = max(-1.0, min(1.0, u))
    w = P["lid_mid"] - P["lid_slope"] * uc - P["lid_curve"] * uc * uc
    return w + (u - uc) * (-P["lid_slope"] - 2.0 * P["lid_curve"] * uc)

def _llid_w(u):
    """Height of the lower eyelid edge at u, in eye radii."""
    uc = max(-1.0, min(1.0, u))
    w = P["llid_mid"] - P["llid_slope"] * uc - P["llid_curve"] * uc * uc
    return w + (u - uc) * (-P["llid_slope"] - 2.0 * P["llid_curve"] * uc)

def _eye_center(sx):
    ex, ez = sx * P["eye_x"], P["eye_z"]
    return Vector((ex, body_surface_point(ex, ez) + P["eye_r"] * P["eye_depth"] - P["eye_proud"], ez))

def _sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)

def _eye_dome(sx, X, Z):
    """Forward depth (-y) of the front of the eyeball, extended smoothly past its rim."""
    c = _eye_center(sx)
    r = P["eye_r"]
    a, b, cz = r * P["eye_wide"], r * P["eye_depth"], r * P["eye_tall"]
    yaw = sx * math.radians(P["eye_yaw"])
    cs, sn = math.cos(yaw), math.sin(yaw)
    A = (sn / a) ** 2 + (cs / b) ** 2
    B = cs * sn * (1 / a ** 2 - 1 / b ** 2)
    C = (cs / a) ** 2 + (sn / b) ** 2
    ap = 1.0 / math.sqrt(C - B * B / A)
    dx, dz = X - c.x, Z - c.z
    rho = np.hypot(dx / ap, dz / cz)
    r0 = 0.85
    h0 = math.sqrt(1 - r0 * r0)
    hgt = np.where(rho < r0, np.sqrt(np.maximum(0.0, 1 - rho * rho)), h0 - (rho - r0) * (r0 / h0) * 0.6)
    return -(c.y - B / A * dx) + hgt / math.sqrt(A)

def _nearest_curve(U, V, cu, cw):
    """For each grid point, nearest sample on a 2D curve: along-u, signed distance, arc length."""
    cl = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(cu), np.diff(cw)))])
    along = np.empty_like(U)
    across = np.empty_like(U)
    arcl = np.empty_like(U)
    for i in range(U.shape[0]):
        d2 = (U[i][:, None] - cu[None]) ** 2 + (V[i][:, None] - cw[None]) ** 2
        k = d2.argmin(axis=1)
        along[i] = cu[k]
        arcl[i] = cl[k]
        across[i] = np.sqrt(d2[np.arange(U.shape[1]), k]) * np.sign(V[i] - np.interp(U[i], cu, cw))
    return along, across, arcl, cu, cl

def _fold_height(along, across, arcl, cu, cl, u0, u1, width, thick, brow,
                 crest=0.26, over_r=0.40, below_span=0.36, grow_a=-0.9, grow_b=0.3):
    """Rounded capsule fold on one side of a lid edge. `across` is positive into the fold."""
    grow = 0.55 + 0.45 * _sstep(grow_a, grow_b, along)
    over = np.maximum(0.0, arcl - np.interp(u1, cu, cl))
    toward_open = across < crest
    span = np.where(toward_open, below_span, np.maximum(1e-4, width * (0.8 + 0.2 * grow) - crest))
    rr = np.minimum(1.0, np.hypot(over / over_r, (across - crest) / span))
    prof = np.where(toward_open, (1.0 - rr * rr) ** 0.8, (1.0 - rr * rr) ** 1.6)
    taper = _sstep(u0, u0 + 0.9, along)
    lift = thick * grow * taper * prof
    swell = (brow * taper * np.exp(-((across - 0.75) / 0.65) ** 2)
             * (1.0 - _sstep(0.0, 0.5, over)) * _sstep(-0.2, 0.4, across))
    cover = _sstep(-0.10, 0.10, across) * taper
    return lift, swell, cover

def _smax(a, b, k=0.004):
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.maximum(a, b) + h * h * k * 0.25

def sculpt_eyelids(bm):
    """Sculpt upper lids and lower bags so each eye sits in an almond opening."""
    ex, ez = P["eye_x"], P["eye_z"]
    rx_e = P["eye_r"] * P["eye_wide"]
    rz_e = P["eye_r"] * P["eye_tall"]

    # Smooth reference surface of the coarse body (Phong tessellation).
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    bm.verts.index_update()
    co = [v.co.copy() for v in bm.verts]
    nr = [v.normal.copy() for v in bm.verts]
    tris = [tuple(l.vert.index for l in t) for t in bm.calc_loop_triangles()]
    ref = BVHTree.FromPolygons(co, tris)
    e1, e2, e3 = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))

    def base_f(x, z):
        hit, _, idx, _ = ref.ray_cast(Vector((x, -2.0, z)), e2)
        if hit is None:
            s = -body_surface_point(x, z)
            return s, s
        i, j, k = tris[idx]
        bc = barycentric_transform(hit, co[i], co[j], co[k], e1, e2, e3)
        ph = sum(wt * (hit.y - nr[ii].y * (hit - co[ii]).dot(nr[ii])) for wt, ii in zip(bc, (i, j, k)))
        return -hit.y, -ph

    N = 110
    gx1 = ex + 2.2 * rx_e
    gz0, gz1 = ez - 2.6 * rz_e, ez + 3.0 * rz_e
    X, Z = np.meshgrid(np.linspace(0.0, gx1, N), np.linspace(gz0, gz1, N), indexing="ij")
    U, V = (ex - X) / rx_e, (Z - ez) / rz_e
    gap = _sstep(0.0, 0.040, X)
    cu = np.linspace(-3.0, 3.5, 1300)

    ua, uacross, uarcl, ucu, ucl = _nearest_curve(U, V, cu, np.array([_lid_w(t) for t in cu]))
    ulift, uswell, ucover = _fold_height(
        ua, uacross, uarcl, ucu, ucl,
        P["lid_outer_end"], P["lid_inner_end"],
        P["lid_width"], P["lid_thick"], P["lid_brow"],
    )

    la, lacross, larcl, lcu, lcl = _nearest_curve(U, V, cu, np.array([_llid_w(t) for t in cu]))
    # Lower fold lives below its edge, so flip the signed distance.
    llift, lswell, lcover = _fold_height(
        la, -lacross, larcl, lcu, lcl,
        P["llid_outer_end"], P["llid_inner_end"],
        P["llid_width"], P["llid_thick"], P["llid_brow"],
        crest=0.22, over_r=0.36, below_span=0.28, grow_a=-0.8, grow_b=0.45,
    )
    # Keep the lower bags from fusing across the nose.
    lgap = _sstep(0.012, 0.050, X)
    llift *= lgap
    lswell *= lgap
    lcover *= lgap

    lift = _smax(ulift, llift)
    swell = _smax(uswell, lswell)
    cover = np.maximum(ucover, lcover) * gap
    geom = (lift + swell) * gap

    fields = {}
    for sx in (-1, 1):
        S = np.array([[base_f(sx * max(X[i, j], 1e-4), Z[i, j])[1] for j in range(N)] for i in range(N)])
        dome = _eye_dome(sx, sx * X, Z)
        f0 = S + geom
        f1 = dome + 0.004 + 0.75 * lift
        k = 0.018
        hk = np.maximum(k - np.abs(f0 - f1), 0.0) / k
        f = np.maximum(f0, f1) + hk * hk * k * 0.25
        H = (f0 - S) + (f - f0) * cover
        for _ in range(2):
            Hp = np.pad(H, 1, mode="edge")
            H = 0.5 * H + 0.125 * (Hp[:-2, 1:-1] + Hp[2:, 1:-1] + Hp[1:-1, :-2] + Hp[1:-1, 2:])
        H = np.where(cover > 0.99, np.maximum(H, dome + 0.003 - S), H)
        H[-1, :] = 0
        H[:, 0] = H[:, -1] = 0
        fields[sx] = H

    def sample(F, x, z):
        fi = abs(x) / gx1 * (N - 1)
        fj = (z - gz0) / (gz1 - gz0) * (N - 1)
        if not (0 <= fi < N - 1 and 0 <= fj < N - 1):
            return None
        i, j = int(fi), int(fj)
        a, b = fi - i, fj - j
        return float((F[i, j] * (1 - a) + F[i + 1, j] * a) * (1 - b) + (F[i, j + 1] * (1 - a) + F[i + 1, j + 1] * a) * b)

    def height(x, z):
        return sample(fields[1 if x >= 0 else -1], x, z) or 0.0

    def near(c, rad):
        return any(height(c.x + dx, c.z + dz) > 0.0005 for dx in (-rad, 0, rad) for dz in (-rad, 0, rad))

    def udist(c):
        d = sample(uacross, c.x, c.z)
        return 9.0 if d is None else d

    def ldist(c):
        d = sample(lacross, c.x, c.z)
        return 9.0 if d is None else d

    def refine(test):
        edges = {}
        for f in bm.faces:
            c = f.calc_center_median()
            if c.y < -0.12 and test(c):
                edges.update(dict.fromkeys(f.edges))
        bmesh.ops.subdivide_edges(bm, edges=list(edges), cuts=1, use_grid_fill=True)

    refine(lambda c: near(c, 0.02))
    refine(lambda c: (-0.4 < udist(c) < 0.7 or -0.7 < ldist(c) < 0.4) and near(c, 0.01))
    refine(lambda c: (abs(udist(c)) < 0.2 or abs(ldist(c)) < 0.2)
           and math.hypot((ex - abs(c.x)) / rx_e, (c.z - ez) / rz_e) < 1.25)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])

    for v in bm.verts:
        if v.co.y > -0.12:
            continue
        h = height(v.co.x, v.co.z)
        if h > 1e-5:
            flat, sm = base_f(v.co.x, v.co.z)
            v.co.y = -(flat + (sm - flat) * smoothstep(0.0, 0.006, h) + h)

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

    # Sculpt shallow sockets, then the heavy lids that cut across the top of each eye.
    for sx in (-1, 1):
        ex, ez = sx * P["eye_x"], P["eye_z"]
        rx_e = P["eye_r"] * P["eye_wide"]
        rz_e = P["eye_r"] * P["eye_tall"]
        for v in bm.verts:
            if v.co.y > 0.02:
                continue
            front = smoothstep(0.02, -0.14, v.co.y)
            u = (v.co.x - ex) * -sx / rx_e     # +u toward the nose bridge
            w = (v.co.z - ez) / rz_e
            v.co.y += P["socket_depth"] * gauss(math.hypot(u, w), 1.0) * front
            v.co.y += P["socket_inner"] * gauss(math.hypot(u - 0.75, w + 0.35), 0.6) * front
            v.co.y += 0.005 * gauss(math.hypot(u * 0.85, w + 1.05), 0.55) * front
    sculpt_eyelids(bm)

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
    # Boolean slivers can leave a pin-hole at a grin corner; weld and fill.
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1.5e-4)
    hole_edges = [e for e in bm.edges if e.is_boundary]
    if hole_edges:
        bmesh.ops.holes_fill(bm, edges=hole_edges, sides=0)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        print("MOUTH_CUT filled", len(hole_edges), "boundary edges")
    else:
        print("MOUTH_CUT no boundary edges")
    bm.to_mesh(body.data)
    bm.free()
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

def _bvh(ob):
    me = ob.data
    return BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [tuple(p.vertices) for p in me.polygons])

class MouthOpening:
    """The opening actually cut into the body, measured by comparing the skin before and after the cut.
    The bent cutter only breaks the surface across the middle of `mouth_w`."""

    def __init__(self, skin, cut):
        self.skin, self.cut = skin, cut
        self.z_lo = P["mouth_z"] - P["mouth_h"] - 0.02
        self.z_hi = P["mouth_z"] + P["mouth_smile"] + 0.03
        _, _, self.center_gap = self.column(0.0)
        # Walk outward from the centre and stop where the opening gets too narrow for a tooth.
        step = 0.002
        limits = []
        for sx in (-1, 1):
            x = 0.0
            while x < P["mouth_w"]:
                col = self.column(sx * (x + step))
                if col is None or col[2] < P["teeth_min_gap"] * self.center_gap:
                    break
                x += step
            limits.append(x)
        self.half_width = min(limits)

    def skin_y(self, x, z):
        hit = self.skin.ray_cast(Vector((x, -2.0, z)), Vector((0, 1, 0)))[0]
        return hit.y if hit else body_surface_point(x, z)

    def column(self, x):
        """(bottom z, top z, height) of the opening at x, seen from the front, or None if closed."""
        n = 160
        zs = []
        for i in range(n + 1):
            z = self.z_lo + (self.z_hi - self.z_lo) * i / n
            o, d = Vector((x, -2.0, z)), Vector((0, 1, 0))
            a = self.skin.ray_cast(o, d)[0]
            b = self.cut.ray_cast(o, d)[0]
            if a and b and b.y - a.y > 0.01:
                zs.append(z)
        return (zs[0], zs[-1], zs[-1] - zs[0]) if zs else None

def build_teeth(name, material, opening, upper=True, count=6):
    """Row of sharp fangs rooted inside the lips, confined to the actual mouth opening."""
    bm = bmesh.new()
    r0 = 0.0135
    embed = 0.012
    segs = 10
    sign = -1.0 if upper else 1.0          # direction the tip points in Z
    inset = P["teeth_inset_u"] if upper else P["teeth_inset_l"]
    spacing = P["tooth_spacing"]
    if count > 1:
        spacing = min(spacing, 2.0 * max(0.0, opening.half_width - r0) / (count - 1))
        r0 = min(r0, 0.45 * spacing)
    for i in range(count):
        x = (i - 0.5 * (count - 1)) * spacing
        zb, zt, gap = opening.column(x)
        zc = 0.5 * (zb + zt)
        lip_z = zt if upper else zb
        u = x / max(opening.half_width, 1e-4)
        scale_t = 1.0 - 0.25 * min(1.0, u * u)
        visible = min((0.052 if upper else 0.050) * scale_t, 0.5 * gap)
        r = r0 * scale_t
        y = opening.skin_y(x, lip_z) + inset
        root_z = lip_z
        for _ in range(2):
            # Root the tooth in the roof or floor of the cut at this depth.
            hit = opening.cut.ray_cast(Vector((x, y, zc)), Vector((0, 0, -sign)))[0]
            if hit:
                root_z = hit.z
            # Keep the root behind the skin, which curves back sharply under the lower lip.
            y = max(y, opening.skin_y(x, root_z) + r + 0.004)
        base_z = root_z - sign * embed
        base_y = max(y, opening.skin_y(x, base_z) + 0.6 * r + 0.008)
        # Tip leans slightly toward the centre and back into the mouth.
        tip = Vector((x - 0.15 * u * visible, y + 0.15 * visible, root_z + sign * visible))
        tmp = bmesh.new()
        rings = []
        for (cx, cy, cz), rr in (((x, base_y, base_z), 0.6 * r), ((x, y, root_z - sign * 0.003), r), (tip, 0.0008)):
            rings.append([tmp.verts.new((cx + rr * math.cos(2 * math.pi * s / segs),
                                         cy + rr * math.sin(2 * math.pi * s / segs), cz)) for s in range(segs)])
        for ra, rb in zip(rings, rings[1:]):
            for s in range(segs):
                tmp.faces.new((ra[s], ra[(s + 1) % segs], rb[(s + 1) % segs], rb[s]))
        tmp.faces.new(rings[0])
        tmp.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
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
    yaw = sx * math.radians(P["eye_yaw"])
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(yaw, 3, "Z"), verts=bm.verts)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = mesh_obj(name, bm, material)
    ob.location = _eye_center(sx)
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

    # Fat collars at the joints, thinner shafts so a bend reads as a hinge.
    _joint_collar(bm, hip + d1 * 0.008, d1, r_hip * 1.12, length=0.020)
    _segment(bm, hip + d1 * 0.010, knee - d1 * 0.012, r_hip * 0.88, r_knee * 0.86, bulge=1.04)

    _joint_collar(bm, knee, (d1 + d2).normalized(), r_knee * 1.16, length=0.026)
    _segment(bm, knee + d2 * 0.012, ankle - d2 * 0.012, r_knee * 0.86, r_ank * 0.86, bulge=1.04)

    _joint_collar(bm, ankle, (d2 + d3).normalized(), r_ank * 1.14, length=0.022)
    _segment(bm, ankle + d3 * 0.010, foot, r_ank * 0.88, r_tip, bulge=1.04, rings=7, end_cap_scale=1.25)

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

def _apply_world(ob):
    """Bake world transform into mesh data so bones and verts share one space."""
    ob.data.transform(ob.matrix_world)
    ob.matrix_world = Matrix.Identity(4)

def _bind_whole(ob, arm_ob, bone_name):
    while ob.vertex_groups:
        ob.vertex_groups.remove(ob.vertex_groups[0])
    vg = ob.vertex_groups.new(name=bone_name)
    vg.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
    for mod in list(ob.modifiers):
        if mod.type == "ARMATURE":
            ob.modifiers.remove(mod)
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_ob
    ob.parent = arm_ob
    ob.parent_type = "OBJECT"

def _tuck_mouth_inside(mouth, body, margin=0.020):
    """Keep the oral cavity behind the apple skin so a closing jaw cannot
    punch a pin-hole through a cheek."""
    bvh = _bvh(body)
    n = 0
    for v in mouth.data.vertices:
        hit = bvh.ray_cast(Vector((v.co.x, -2.0, v.co.z)), Vector((0.0, 1.0, 0.0)))[0]
        if hit is not None and v.co.y < hit.y + margin:
            v.co.y = hit.y + margin
            n += 1
    print("MOUTH tuck", n, "verts margin", round(margin, 3))


def _weight_mouth_jaw(mouth, mouth_z, s):
    """Floor of the oral cavity follows the mandible; the roof stays on the skull."""
    while mouth.vertex_groups:
        mouth.vertex_groups.remove(mouth.vertex_groups[0])
    g_skull = mouth.vertex_groups.new(name="skull")
    g_jaw = mouth.vertex_groups.new(name="jaw")
    blend = 0.018 * s
    for v in mouth.data.vertices:
        wj = smoothstep(mouth_z + blend, mouth_z - blend, v.co.z)
        g_jaw.add([v.index], wj, "REPLACE")
        g_skull.add([v.index], 1.0 - wj, "REPLACE")


def _weight_body_jaw(body, center, mouth_front_y, mouth_z, s):
    """Lower lip and chin follow the jaw.

    Upper lip and everything above it (cheeks, eye sockets, forehead) stay
    100% skull. The split is a horizontal ceiling at the centre of the upper
    lip — not the smile corners, which sit higher and would drag socket skin
    into the eyes.
    """
    while body.vertex_groups:
        body.vertex_groups.remove(body.vertex_groups[0])
    g_skull = body.vertex_groups.new(name="skull")
    g_jaw = body.vertex_groups.new(name="jaw")
    mouth_w = P["mouth_w"] * s
    # Centre of the upper lip in scaled space (_mouth_top_z at x=0).
    upper_lip_z = mouth_z + 0.012 * s
    blend = 0.018 * s
    # Blend entirely below the upper lip so it never reaches the sockets.
    z_split = upper_lip_z - blend - 0.004 * s
    for v in body.data.vertices:
        co = v.co
        if co.z >= upper_lip_z:
            wj = 0.0
        else:
            w_below = smoothstep(z_split + blend, z_split - blend, co.z)
            w_front = smoothstep(center.y + 0.04 * s, mouth_front_y + 0.03 * s, co.y)
            # Fade out past the mouth so the sides of the head stay on the skull.
            w_x = 1.0 - smoothstep(mouth_w * 1.05, mouth_w * 1.40, abs(co.x))
            wj = max(0.0, min(1.0, w_below * w_front * w_x))
        g_jaw.add([v.index], wj, "REPLACE")
        g_skull.add([v.index], 1.0 - wj, "REPLACE")

def _dist_seg(p, a, b):
    ab = b - a
    denom = ab.length_squared
    if denom < 1e-12:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / denom))
    return (p - (a + ab * t)).length


def _weight_leg(ob, hip, knee, ankle, foot, prefix):
    """Skin one leg mesh to hip / knee / ankle bones along the chain."""
    while ob.vertex_groups:
        ob.vertex_groups.remove(ob.vertex_groups[0])
    names = (f"{prefix}_hip", f"{prefix}_knee", f"{prefix}_ankle")
    groups = [ob.vertex_groups.new(name=n) for n in names]
    segs = ((hip, knee), (knee, ankle), (ankle, foot))
    for v in ob.data.vertices:
        ds = [_dist_seg(v.co, *seg) for seg in segs]
        inv = [1.0 / max(d, 1e-5) ** 4 for d in ds]
        tot = sum(inv)
        for g, w in zip(groups, inv):
            g.add([v.index], w / tot, "REPLACE")


def _leg_roll(bone, head, tail):
    y = (tail - head).normalized()
    flex = y.cross(Vector((0.0, 0.0, 1.0)))
    if flex.length < 1e-5:
        flex = y.cross(Vector((1.0, 0.0, 0.0)))
    bone.align_roll(flex.normalized())


def _add_leg_chain(arm_data, skull, prefix, hip, knee, ankle, foot, center):
    """Three bones, hip parented to skull so the leg stays on the apple."""
    inward = Vector((center.x - hip.x, center.y - hip.y, 0.0))
    if inward.length > 1e-5:
        hip_head = hip + inward.normalized() * 0.022
    else:
        hip_head = hip
    b_hip = arm_data.edit_bones.new(f"{prefix}_hip")
    b_hip.head = hip_head
    b_hip.tail = knee
    b_hip.parent = skull
    b_hip.use_connect = False
    _leg_roll(b_hip, hip_head, knee)
    b_knee = arm_data.edit_bones.new(f"{prefix}_knee")
    b_knee.head = knee
    b_knee.tail = ankle
    b_knee.parent = b_hip
    b_knee.use_connect = True
    _leg_roll(b_knee, knee, ankle)
    b_ank = arm_data.edit_bones.new(f"{prefix}_ankle")
    b_ank.head = ankle
    b_ank.tail = foot
    b_ank.parent = b_knee
    b_ank.use_connect = True
    _leg_roll(b_ank, ankle, foot)


def make_armature(center, hinge, chin, leg_rigs):
    """Skull at the apple centre. Jaw is a child of skull; each leg is a
    hip-knee-ankle chain parented to skull."""
    arm_data = bpy.data.armatures.new("Armature")
    arm_ob = bpy.data.objects.new("CrabbyApple", arm_data)
    link(arm_ob)
    arm_ob.show_in_front = True
    arm_ob.hide_render = True
    bpy.context.view_layer.objects.active = arm_ob
    arm_ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    skull = arm_data.edit_bones.new("skull")
    skull.head = center
    skull.tail = center + Vector((0.0, 0.0, 0.16))
    skull.roll = 0.0
    jaw = arm_data.edit_bones.new("jaw")
    jaw.head = hinge
    jaw.tail = chin
    jaw.parent = skull
    jaw.use_connect = False
    y = (chin - hinge).normalized()
    jaw.align_roll(Vector((1.0, 0.0, 0.0)).cross(y))
    for _ob, prefix, hip, knee, ankle, foot in leg_rigs:
        _add_leg_chain(arm_data, skull, prefix, hip, knee, ankle, foot, center)
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_ob

def probe_leg_lift(arm_ob):
    """Print which hip Euler axis raises the FL foot, then restore rest."""
    ob = bpy.data.objects.get("Leg_FL")
    if ob is None:
        return
    hip = arm_ob.pose.bones["FL_hip"]
    hip.rotation_mode = "XYZ"

    def foot_z():
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        zs = [(ob.matrix_world @ v.co).z for v in me.vertices]
        bpy.data.meshes.remove(me)
        return min(zs), max(zs)

    rest_mn, rest_mx = foot_z()
    print("PROBE rest FL z", round(rest_mn, 3), round(rest_mx, 3))
    for axis, euler in (
        ("X+", (0.4, 0.0, 0.0)),
        ("X-", (-0.4, 0.0, 0.0)),
        ("Z+", (0.0, 0.0, 0.4)),
        ("Z-", (0.0, 0.0, -0.4)),
    ):
        hip.rotation_euler = euler
        mn, mx = foot_z()
        print("PROBE", axis, "z", round(mn, 3), round(mx, 3),
              "dmin", round(mn - rest_mn, 3))
    hip.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()


def pose_jaw(arm_ob, closed):
    """closed=0 rest (wide grin), closed=1 chin swung up to meet the upper lip."""
    pb = arm_ob.pose.bones["jaw"]
    pb.rotation_mode = "XYZ"
    pb.rotation_euler = (-P["jaw_close_angle"] * closed, 0.0, 0.0)


def _scurry_cycle(u):
    """u in [0,1). Stance 0–0.5: foot down, reach forward→back.
    Swing 0.5–1: lift, extra knee/ankle bend, reach back→forward."""
    lift_m = P["scurry_lift"]
    reach_m = P["scurry_reach"]
    knee_m = P["scurry_knee"]
    ank_m = P["scurry_ankle"]
    u = u % 1.0
    if u < 0.5:
        t = u / 0.5
        return 0.0, reach_m * (1.0 - 2.0 * t), 0.06 * knee_m, 0.0
    t = (u - 0.5) / 0.5
    swing = math.sin(t * math.pi)
    return lift_m * swing, reach_m * (2.0 * t - 1.0), knee_m * swing, ank_m * swing


def pose_scurry(arm_ob, t, hz=None):
    """Four-phase crab scurry. Local X = reach, local Z = lift (see _leg_roll)."""
    if hz is None:
        hz = P["scurry_hz"]
    phases = (("FL", 0.00), ("FR", 0.50), ("BL", 0.25), ("BR", 0.75))
    for prefix, phase in phases:
        lift, reach, knee, ank = _scurry_cycle(t * hz + phase)
        hip = arm_ob.pose.bones[f"{prefix}_hip"]
        kn = arm_ob.pose.bones[f"{prefix}_knee"]
        an = arm_ob.pose.bones[f"{prefix}_ankle"]
        hip.rotation_mode = "XYZ"
        kn.rotation_mode = "XYZ"
        an.rotation_mode = "XYZ"
        # Reach around local X (swings the chain in the travel / facing plane).
        # Lift around local Z (raises the foot).
        hip.rotation_euler = (reach, 0.0, lift)
        kn.rotation_euler = (knee, 0.0, 0.0)
        an.rotation_euler = (-ank, 0.0, 0.0)

def _skin_to_armature(ob, arm_ob):
    for mod in list(ob.modifiers):
        if mod.type == "ARMATURE":
            ob.modifiers.remove(mod)
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_ob
    ob.parent = arm_ob
    ob.parent_type = "OBJECT"


def _tooth_gap_at(arm_ob, closed):
    """min(upper tooth z) - max(lower tooth z). Positive = still open."""
    pose_jaw(arm_ob, closed)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    jaw = bpy.data.objects["Jaw"]
    up = bpy.data.objects["Teeth_Upper"]
    jme = bpy.data.meshes.new_from_object(jaw.evaluated_get(dg))
    ume = bpy.data.meshes.new_from_object(up.evaluated_get(dg))
    jzs = [(jaw.matrix_world @ v.co).z for v in jme.vertices]
    uzs = [(up.matrix_world @ v.co).z for v in ume.vertices]
    gap = min(uzs) - max(jzs)
    bpy.data.meshes.remove(jme)
    bpy.data.meshes.remove(ume)
    pose_jaw(arm_ob, 0.0)
    bpy.context.view_layer.update()
    return gap


def report_bite(arm_ob):
    rest_gap = _tooth_gap_at(arm_ob, 0.0)
    shut_gap = _tooth_gap_at(arm_ob, 1.0)
    print("BITE rest_gap", round(rest_gap, 4),
          "closed_gap", round(shut_gap, 4),
          "close_deg", round(math.degrees(P["jaw_close_angle"]), 2))


def rig_character(body, parts, mouth, mouth_front_y, mouth_z, s, leg_rigs):
    """parts: dict of bone_name -> list of objects that are 100% that bone.
    leg_rigs: list of (ob, prefix, hip, knee, ankle, foot) in world space."""
    extras = [mouth] + [o for group in parts.values() for o in group]
    extras += [ob for ob, *_ in leg_rigs]
    for ob in [body] + extras:
        if ob.parent:
            ob.parent = None
        _apply_world(ob)
    bpy.context.view_layer.update()
    _tuck_mouth_inside(mouth, body, margin=0.022)
    center = sum((v.co for v in body.data.vertices), Vector()) / len(body.data.vertices)
    # Mandible joint behind the lips at the opening height, not the apple centre.
    # Chin is the bone tail so the lower teeth ride an arc around that joint.
    hinge = Vector((center.x, mouth_front_y + 0.20 * s, mouth_z + 0.02 * s))
    chin = Vector((0.0, mouth_front_y + 0.01 * s, mouth_z - 0.11 * s))
    arm_ob = make_armature(center, hinge, chin, leg_rigs)
    _weight_body_jaw(body, center, mouth_front_y, mouth_z, s)
    _skin_to_armature(body, arm_ob)
    _weight_mouth_jaw(mouth, mouth_z, s)
    _skin_to_armature(mouth, arm_ob)
    for bone_name, obs in parts.items():
        for ob in obs:
            _bind_whole(ob, arm_ob, bone_name)
    for ob, prefix, hip, knee, ankle, foot in leg_rigs:
        _weight_leg(ob, hip, knee, ankle, foot, prefix)
        _skin_to_armature(ob, arm_ob)
        print("LEG", prefix, ob.name,
              "hip", tuple(round(c, 3) for c in hip),
              "knee", tuple(round(c, 3) for c in knee),
              "ankle", tuple(round(c, 3) for c in ankle),
              "foot", tuple(round(c, 3) for c in foot))
    bpy.context.view_layer.update()
    report_bite(arm_ob)
    print("RIG skull", tuple(round(c, 3) for c in center),
          "hinge", tuple(round(c, 3) for c in hinge),
          "chin", tuple(round(c, 3) for c in chin),
          "close_rad", round(P["jaw_close_angle"], 3),
          "close_deg", round(math.degrees(P["jaw_close_angle"]), 2),
          "leg_bones", [f"{p}_{j}" for p in ("FL", "FR", "BL", "BR")
                        for j in ("hip", "knee", "ankle")])
    return arm_ob, center

# ---------------------------------------------------------------- build
def build():
    clear_scene()
    img_apple_col, img_apple_rgh, img_apple_nrm = make_apple_textures()
    img_leg_col, img_leg_nrm = make_leg_textures()

    m_body = mat_apple(img_apple_col, img_apple_rgh, img_apple_nrm)
    m_eye = mat_eye()
    m_stem = mat("StemGreen", (0.145, 0.265, 0.045), 0.34, coat=0.15, spec=0.45)
    m_leg = mat_leg(img_leg_col, img_leg_nrm)
    m_tooth = mat("ToothCream", (0.76, 0.64, 0.44), 0.32, coat=0.15)
    m_mouth = mat("MouthDark", (0.045, 0.005, 0.008), 0.65)

    body = build_body(m_body)
    skin = _bvh(body)
    front_y = cut_mouth(body)
    opening = MouthOpening(skin, _bvh(body))
    mouth = build_mouth_cavity(m_mouth, front_y)
    teeth_u = build_teeth("Teeth_Upper", m_tooth, opening, upper=True, count=P["tooth_count_u"])
    jaw = build_teeth("Jaw", m_tooth, opening, upper=False, count=P["tooth_count_l"])
    eye_l = build_eye("Eye_L", -1, m_eye)
    eye_r = build_eye("Eye_R", 1, m_eye)
    stem_l = build_stem("Stem_L", -1, m_stem)
    stem_r = build_stem("Stem_R", 1, m_stem)

    # 4 articulated legs matched to reference stance. Each is one mesh with
    # a hip-knee-ankle bone chain (weighted after scale).
    raw_legs = []
    for sx, side in ((-1, "L"), (1, "R")):
        hip_f = Vector((sx * 0.112, -0.130, 0.345))
        knee_f = Vector((sx * 0.175, -0.215, 0.245))
        ankle_f = Vector((sx * 0.205, -0.240, 0.125))
        foot_f = Vector((sx * 0.220, -0.250, 0.030))
        ob_f = build_leg(f"Leg_F{side}", hip_f, knee_f, ankle_f, foot_f, m_leg)
        raw_legs.append((ob_f, f"F{side}", hip_f, knee_f, ankle_f, foot_f))
        hip_b = Vector((sx * 0.165, 0.115, 0.350))
        knee_b = Vector((sx * 0.275, 0.195, 0.245))
        ankle_b = Vector((sx * 0.315, 0.225, 0.125))
        foot_b = Vector((sx * 0.345, 0.240, 0.030))
        ob_b = build_leg(f"Leg_B{side}", hip_b, knee_b, ankle_b, foot_b, m_leg)
        raw_legs.append((ob_b, f"B{side}", hip_b, knee_b, ankle_b, foot_b))
    legs = [ob for ob, *_ in raw_legs]

    extras = [mouth, teeth_u, jaw, eye_l, eye_r, stem_l, stem_r] + legs
    all_meshes = [body] + extras
    bpy.context.view_layer.update()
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
    bpy.context.view_layer.update()

    def _scaled_pt(p):
        return Vector((p.x * s, p.y * s, (p.z - min_z) * s))

    leg_rigs = [
        (ob, prefix, _scaled_pt(hip), _scaled_pt(knee), _scaled_pt(ankle), _scaled_pt(foot))
        for ob, prefix, hip, knee, ankle, foot in raw_legs
    ]
    arm_ob, _center = rig_character(
        body,
        {
            "skull": [teeth_u, eye_l, eye_r, stem_l, stem_r],
            "jaw": [jaw],
        },
        mouth,
        mouth_front_y=front_y * s,
        mouth_z=(P["mouth_z"] - min_z) * s,
        s=s,
        leg_rigs=leg_rigs,
    )
    probe_leg_lift(arm_ob)
    return arm_ob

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
    sc.render.engine = "BLENDER_EEVEE"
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
    # Small hard lights so the wet eyes pick up two bright catchlights.
    soft_light("Catch", (-0.85, -1.55, 1.12), 55, 0.28, shape="DISK", color=(1.0, 0.99, 0.97))
    soft_light("Catch2", (0.55, -1.35, 0.95), 22, 0.18, shape="DISK", color=(0.95, 0.97, 1.0))
    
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

def render_mouth_poses(arm_ob, cam):
    """Face-on stills from rest (wide grin) to fully closed."""
    pose_dir = os.path.join(OUT, "mouth_poses")
    os.makedirs(pose_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.resolution_x = 768
    sc.render.resolution_y = 768
    target = Vector((0.0, -0.22, 0.56))
    cam.location = target + Vector((0.0, -1.0, 0.10)).normalized() * 1.42
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    steps = (0.0, 0.25, 0.50, 0.75, 1.0)
    for i, closed in enumerate(steps):
        pose_jaw(arm_ob, closed)
        bpy.context.view_layer.update()
        name = f"mouth_{i}_{int(round(closed * 100)):03d}.png"
        sc.render.filepath = os.path.join(pose_dir, name)
        bpy.ops.render.render(write_still=True)
        print("WROTE", sc.render.filepath)
    pose_jaw(arm_ob, 0.0)
    bpy.context.view_layer.update()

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
    arm_ob = build()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "crabby_apple.blend"))
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, "crabby_apple.glb"),
        export_format="GLB",
        export_apply=False,
        export_yup=True,
    )
    stats()
    skip_render = os.environ.get("CRABBY_SKIP_RENDER") == "1"
    skip_previews = skip_render or os.environ.get("CRABBY_SKIP_PREVIEWS") == "1"
    if not skip_render:
        cam = setup_render()
        if not skip_previews:
            render_views(cam)
        render_mouth_poses(arm_ob, cam)
