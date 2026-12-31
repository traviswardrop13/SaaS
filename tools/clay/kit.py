"""A toy box of soft clay shapes and characters, built in Blender with code. No image service, no cost.

    pip install bpy pillow        (Python 3.13)
    python3 tools/clay/runaway_pizza.py out/ [cover p01 ...]

Everything is made of balls, tubes and rounded boxes. The camera looks along +Y; Z is up;
a character stands at its own origin facing the camera (-Y), about 2 units tall."""
import bpy, bmesh, math, random
from mathutils import Vector, Euler

def rgb(h):
    h = h.lstrip('#'); c = [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
    return tuple((x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4) for x in c) + (1,)
_m = {}
def mat(c, rough=.55, sss=.12, emit=0, coat=0):
    k = (c, rough, sss, emit, coat)
    if k in _m: return _m[k]
    m = bpy.data.materials.new(c); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']; i = b.inputs
    i['Base Color'].default_value = rgb(c); i['Roughness'].default_value = rough
    i['Subsurface Weight'].default_value = sss; i['Subsurface Scale'].default_value = .12
    i['Subsurface Radius'].default_value = (1, .5, .35); i['Coat Weight'].default_value = coat
    if emit: i['Emission Color'].default_value = rgb(c); i['Emission Strength'].default_value = emit
    _m[k] = m; return m
def reset(top='#58b9f7', low='#eef6ff', sun=3.7, size=1024, samples=48):
    bpy.ops.wm.read_factory_settings(use_empty=True); _m.clear()
    s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.samples = samples; s.cycles.use_denoising = True
    s.cycles.max_bounces = 5; s.render.resolution_x = s.render.resolution_y = size
    s.view_settings.view_transform = 'Standard'; s.view_settings.look = 'None'
    w = bpy.data.worlds.new('w'); s.world = w; w.use_nodes = True; n = w.node_tree.nodes; l = w.node_tree.links
    g = n.new('ShaderNodeTexGradient'); r = n.new('ShaderNodeValToRGB'); mp = n.new('ShaderNodeMapping'); tc = n.new('ShaderNodeTexCoord')
    mp.inputs['Rotation'].default_value = (0, math.radians(90), 0); mp.inputs['Location'].default_value = (.02, 0, 0)
    l.new(tc.outputs['Generated'], mp.inputs[0]); l.new(mp.outputs[0], g.inputs[0]); l.new(g.outputs[0], r.inputs[0])
    r.color_ramp.elements[0].color = rgb(low); r.color_ramp.elements[1].color = rgb(top); r.color_ramp.elements[1].position = .42
    l.new(r.outputs[0], n['Background'].inputs[0]); n['Background'].inputs[1].default_value = .86
    d = bpy.data.lights.new('sun', 'SUN'); d.energy = sun; d.angle = .35; d.color = (1, .91, .8)
    o = bpy.data.objects.new('sun', d); o.rotation_euler = (math.radians(48), math.radians(-18), math.radians(-28)); s.collection.objects.link(o)
def camera(at=(0, 0, 1.2), frm=(0, -11, 2.6), lens=50):
    c = bpy.data.cameras.new('c'); c.lens = lens; o = bpy.data.objects.new('c', c); s = bpy.context.scene
    s.collection.objects.link(o); s.camera = o; o.location = frm
    o.rotation_euler = (Vector(at) - Vector(frm)).to_track_quat('-Z', 'Y').to_euler()
def shoot(path):
    bpy.context.scene.render.filepath = str(path); bpy.ops.render.render(write_still=True)

class Node:
    """A joint: parts hang from it, so a whole toy moves, turns and grows together."""
    def __init__(s, at=(0, 0, 0), rot=(0, 0, 0), size=1, on=None):
        s.o = bpy.data.objects.new('n', None); bpy.context.scene.collection.objects.link(s.o)
        s.o.location = at; s.o.rotation_euler = [math.radians(a) for a in rot]; s.o.scale = (size,) * 3 if isinstance(size, (int, float)) else size
        if on: s.o.parent = on.o
    def joint(s, at=(0, 0, 0), rot=(0, 0, 0), size=1): return Node(at, rot, size, s)
    def _put(s, o, m, smooth=True):
        o.parent = s.o; o.data.materials.clear(); o.data.materials.append(m if not isinstance(m, str) else mat(m))
        if smooth and o.type == 'MESH':
            for p in o.data.polygons: p.use_smooth = True
        return o
    def ball(s, at, r, c, rot=(0, 0, 0)):
        # One shared ball: Blender's own add-a-ball button gets slower with every toy.
        if 'ball' not in bpy.data.meshes:
            bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=24, radius=1); me = bpy.data.meshes.new('ball'); bm.to_mesh(me); bm.free(); me.materials.append(None)
            for p in me.polygons: p.use_smooth = True
        o = bpy.data.objects.new('b', bpy.data.meshes['ball']); bpy.context.scene.collection.objects.link(o)
        o.material_slots[0].link = 'OBJECT'; o.material_slots[0].material = c if not isinstance(c, str) else mat(c); o.parent = s.o
        o.location = at; o.scale = (r,) * 3 if isinstance(r, (int, float)) else r; o.rotation_euler = [math.radians(a) for a in rot]
        return o
    def tube(s, pts, r, c, ends=None):
        """A soft tube through the points; `ends` gives a radius factor for each one."""
        cu = bpy.data.curves.new('t', 'CURVE'); cu.dimensions = '3D'; cu.bevel_depth = r; cu.bevel_resolution = 6; cu.use_fill_caps = True; cu.resolution_u = 14
        sp = cu.splines.new('BEZIER'); sp.bezier_points.add(len(pts) - 1)
        for i, p in enumerate(pts):
            b = sp.bezier_points[i]; b.co = p; b.handle_left_type = b.handle_right_type = 'AUTO'; b.radius = ends[i] if ends else 1
        o = bpy.data.objects.new('t', cu); bpy.context.scene.collection.objects.link(o); s._put(o, c)
        for i in (0, -1): s.ball(pts[i], r * (ends[i] if ends else 1), c)
        return o
    def box(s, at, dim, c, rot=(0, 0, 0), soft=.08):
        bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.location = at; o.scale = dim; o.rotation_euler = [math.radians(a) for a in rot]
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        b = o.modifiers.new('b', 'BEVEL'); b.width = min(soft, min(dim) * .49); b.segments = 5; return s._put(o, c)
    def disc(s, at, r, h, c, rot=(0, 0, 0), soft=.05, top=None):
        bpy.ops.mesh.primitive_cone_add(vertices=64, radius1=r, radius2=r if top is None else top, depth=h); o = bpy.context.object
        o.location = at; o.rotation_euler = [math.radians(a) for a in rot]
        b = o.modifiers.new('b', 'BEVEL'); b.width = min(soft, h * .45); b.segments = 4; b.limit_method = 'ANGLE'; return s._put(o, c)
    def ring(s, at, R, r, c, rot=(0, 0, 0)):
        bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=72, minor_segments=20); o = bpy.context.object
        o.location = at; o.rotation_euler = [math.radians(a) for a in rot]; return s._put(o, c)

INK = '#2a2233'
def eyes(n, gap, y, z, r=.1, look=(0, 0), shut=False):
    for k in (-1, 1):
        if shut: n.tube([(k*gap - r, y, z), (k*gap, y - .02, z + r*.7), (k*gap + r, y, z)], .025, INK); continue
        n.ball((k*gap, y, z), (r, r*.6, r*1.2), mat(INK, .15, 0, 0, 1))
        n.ball((k*gap - r*.3 + look[0]*r, y - r*.52, z + r*.5 + look[1]*r), r*.34, mat('#ffffff', .3, 0, .6))
def cheeks(n, gap, y, z, r=.11, c='#ff8f9f'):
    for k in (-1, 1): n.ball((k*gap, y, z), (r*1.1, r*.35, r*.8), c)
def smile(n, y, z, w=.16, open_=0, c=INK):
    if open_:
        n.ball((0, y, z), (w, .06, w*open_), mat('#7c2036', .5, 0)); n.ball((0, y - .03, z - w*open_*.45), (w*.6, .05, w*open_*.4), '#ff8a94')
    else: n.tube([(-w, y + .02, z + w*.35), (0, y, z - w*.2), (w, y + .02, z + w*.35)], .024, c)
def leg(n, x, swing=0, c='#fff', foot=None, L=.42, r=.13, y=0):
    j = n.joint((x, y, L), (swing, 0, 0)); j.tube([(0, 0, 0), (0, 0, -L + .12)], r, c); j.ball((0, -.07, -L + .1), (r*1.25, r*1.6, r*.85), foot or c)
def arm(n, k, to, c, r=.095, z=1.02, x=.38, hand=None):
    """An arm from the shoulder (k -1 or 1) to a point."""
    a = Vector((k*x, 0, z)); b = Vector(to); m = (a + b) / 2 + Vector((k*.08, -.05, -.06)); n.tube([a, m, b], r, c, [1, 1, .95]); n.ball(b, r*1.3, hand or c)

def pig(at, rot=0, size=1, arms=((-.75, -.35, .8), (.75, -.35, .8)), run=0, mouth=0, look=(0, 0), hat=True, lean=0, sit=False, tail='#f79bb0'):
    P, D, L = '#ffb3c1', '#f58ea5', '#ffc9d3'
    n = Node(at, (lean, 0, rot), size)
    if sit:
        for k in (-1, 1): n.tube([(k*.22, -.1, .2), (k*.3, -.6, .14)], .14, P); n.ball((k*.3, -.7, .17), (.15, .1, .17), D)
    else: leg(n, -.24, run, P, D); leg(n, .24, -run, P, D)
    b = n.joint((0, 0, -.22 if sit else 0))
    b.ball((0, 0, .85), (.53, .48, .56), P); b.ball((0, -.13, .8), (.44, .4, .47), '#fff6ea')
    for k in (-1, 1): b.tube([(k*.24, -.42, 1.12), (k*.3, -.25, 1.32)], .035, '#fff6ea')
    b.ring((0, -.03, 1.26), .33, .085, '#f0503f'); b.ball((0, -.42, 1.17), (.1, .07, .08), '#f0503f'); [b.ball((k*.11, -.45, 1.08), (.075, .05, .12), '#f0503f', (0, k*25, 0)) for k in (-1, 1)]
    b.tube([(0, .46, .85), (.12, .6, .95), (0, .66, 1.02), (-.08, .62, .92)], .035, tail)
    arm(b, -1, arms[0], P, hand=D); arm(b, 1, arms[1], P, hand=D)
    h = b.joint((0, -.04, 1.68)); h.ball((0, 0, 0), (.6, .53, .53), P)
    h.ball((0, -.5, -.08), (.22, .14, .165), D)
    for k in (-1, 1):
        h.ball((k*.075, -.635, -.07), (.034, .02, .05), '#b5486a')
        e = h.joint((k*.4, -.05, .4), (0, k*28, 0)); e.ball((0, 0, .08), (.17, .08, .22), P); e.ball((0, -.055, .07), (.1, .05, .14), D)
    eyes(h, .25, -.46, .1, .085, look); cheeks(h, .4, -.4, -.1); smile(h, -.47, -.31, .13, mouth)
    if hat:
        t = h.joint((0, .02, .47), (0, 6, 0)); t.disc((0, 0, .08), .3, .2, '#ffffff'); [t.ball((.2*math.cos(a), .2*math.sin(a), .32), .2, '#ffffff') for a in (0, 1.26, 2.5, 3.77, 5.03)]; t.ball((0, 0, .42), .22, '#ffffff')
    return n
def penguin(at, rot=0, size=1, arms=((-.72, -.15, .72), (.72, -.15, .72)), run=0, mouth=0, look=(0, 0), lean=0, sit=False, scarf='#ffc53d'):
    B, W, O = '#34507c', '#fffaf0', '#ff9f2e'
    n = Node((at[0], at[1], at[2] - (.12*size if sit else 0)), (lean, 0, rot), size)
    for k, sw in ((-1, run), (1, -run)):
        j = n.joint((k*.2, 0, .25), (sw, 0, 0)); j.ball((0, -.18 - (.22 if sit else 0), -.05 if sit else -.17), (.17, .26, .08), O)
    n.ball((0, 0, .82), (.52, .47, .68), B); n.ball((0, -.11, .76), (.42, .4, .57), W)
    for i, k in enumerate((-1, 1)):
        a = Vector((k*.42, 0, 1.05)); b = Vector(arms[i]); n.tube([a, (a + b)/2 + Vector((k*.07, 0, 0)), b], .12, B, [1, 1.05, .6])
    h = n.joint((0, 0, 1.62)); h.ball((0, 0, 0), (.54, .5, .5), B)
    for k in (-1, 1): h.ball((k*.19, -.17, -.02), (.25, .345, .32), W)
    h.ball((0, -.17, -.2), (.33, .33, .2), W)
    eyes(h, .2, -.49, .05, .08, look); cheeks(h, .35, -.41, -.13, .095)
    h.ball((0, -.56, -.08), (.12, .16, .07), O)
    if mouth: h.ball((0, -.5, -.18), (.09, .12, .06*mouth + .02), '#e07f1c')
    for x in (-.05, .04): h.tube([(x, 0, .46), (x*2, .03, .6)], .035, B)
    n.ring((0, -.02, 1.26), .36, .1, scarf); n.tube([(.2, -.38, 1.2), (.27, -.52, .95)], .085, scarf)
    return n
def pony(at, rot=0, size=1, run=0, mouth=0, look=(0, 0), lean=0, tilt=0):
    """Stands side on; rot 0 faces the camera's right, with its face turned to us."""
    C, M, H = '#d9a066', '#7a4a2b', '#6b4a3a'
    n = Node(at, (0, lean, rot), size)
    for x, y, s in ((-.45, -.2, run), (-.45, .2, -run), (.45, -.2, -run*.9), (.45, .2, run*.9)):
        j = n.joint((x, y, .75), (0, s, 0)); j.tube([(0, 0, 0), (0, 0, -.58)], .14, C); j.disc((0, 0, -.65), .17, .17, H, top=.15)
    n.ball((0, 0, 1.02), (.76, .46, .46), C); n.ball((.1, -.08, .92), (.5, .4, .34), '#ecc391')
    n.tube([(-.7, 0, 1.15), (-1.02, 0, 1.18), (-1.12, 0, .75), (-1.2, 0, .5)], .15, M, [.6, 1, 1.1, .4])
    n.tube([(.5, 0, 1.2), (.72, -.03, 1.6)], .25, C, [1.15, .9])
    h = n.joint((.84, -.1, 1.95), (0, tilt, 34)); h.ball((0, 0, 0), (.42, .42, .42), C); h.ball((0, -.36, -.17), (.31, .3, .24), '#f4d9b5')
    for k in (-1, 1):
        h.ball((k*.1, -.64, -.12), (.035, .02, .045), '#8a5a3c'); e = h.joint((k*.24, .02, .4), (0, k*16, 0)); e.ball((0, 0, .08), (.1, .08, .2), C); e.ball((0, -.05, .07), (.055, .05, .13), '#f3b6a0')
    eyes(h, .22, -.37, .09, .08, look); cheeks(h, .32, -.33, -.05, .08); smile(h, -.62, -.25, .11, mouth)
    for p, r in (((0, -.2, .43), .17), ((.06, .05, .5), .19), ((0, .3, .4), .19), ((0, .42, .16), .19)): h.ball(p, r, M)
    for p in ((.52, .08, 1.62), (.42, .06, 1.42)): n.ball(p, .2, M)
    return n
def pizza(at, r=1, rot=(90, 0, 0), slices=0, spin=0):
    """Lies flat at rot 0; rot x=90 stands it up facing the camera. `slices` leaves gaps."""
    n = Node(at, rot, r).joint((0, 0, 0), (0, 0, spin))
    if not slices:
        n.disc((0, 0, 0), .96, .12, '#e9b266'); n.ring((0, 0, .03), .92, .115, '#dc9a48'); n.disc((0, 0, .075), .86, .06, '#ffd25e')
        spots = [(0, 0)] + [(.52*math.cos(a), .52*math.sin(a)) for a in [i*2*math.pi/6 + .3 for i in range(6)]]
    random.seed(4)
    if not slices:
        for x, y in spots: n.disc((x, y, .115), .15, .05, '#d8432f', soft=.02); n.ball((x + .05, y + .04, .14), (.03, .03, .012), '#f08a72')
        for i in range(9):
            a = i*2.4; q = .3 + .4*((i*37) % 10)/10; n.ball((q*math.cos(a + .8), q*math.sin(a + .8), .115), (.075, .04, .02), '#4f9a45', (0, 0, i*50))
        for i in range(12): a = i*.523; n.ball((.8*math.cos(a), .8*math.sin(a), .1), (.07, .05, .03), '#ffdf86')
    return n
def slice_(at, rot=(0, 0, 0), size=1):
    n = Node(at, rot, size); me = bpy.data.meshes.new('s'); v = [(0, -.42, 0)] + [(.62*math.sin(a), -.42 + .8*math.cos(a), 0) for a in [math.radians(d) for d in range(-24, 25, 6)]]
    k = len(v); v += [(x, y, .07) for x, y, _ in v]; f = [tuple(range(k))[::-1], tuple(range(k, 2*k))] + [(i, (i+1) % k, (i+1) % k + k, i + k) for i in range(k)]
    me.from_pydata(v, [], f); o = bpy.data.objects.new('s', me); bpy.context.scene.collection.objects.link(o); b = o.modifiers.new('b', 'BEVEL'); b.width = .025; b.segments = 3; n._put(o, '#ffd25e', False)
    n.tube([(.62*math.sin(a)*1.03, -.42 + .8*math.cos(a)*1.03, .04) for a in [math.radians(d) for d in (-24, 0, 24)]], .08, '#dc9a48')
    for x, y in ((0, .12), (-.09, -.1), (.12, .2)): n.disc((x, y, .085), .075, .04, '#d8432f', soft=.015)
    return n

def world(seed=1, path=True, trees=True, far=True, clear=()):
    """A sunny hill. `clear` lists (x, y, radius) spots where no flower may grow."""
    g = Node(); random.seed(seed); G = '#8ccf5f'
    bpy.ops.mesh.primitive_plane_add(size=80); o = bpy.context.object; g._put(o, G)
    if far:
        for x, y, r, h, c in ((-9, 17, 9, 3.6, '#a5da76'), (8, 19, 10, 4.6, '#97d46c'), (0, 25, 12, 5.2, '#b9e394'), (16, 23, 9, 4, '#a9db80'), (-18, 24, 10, 5, '#b2e08c')): g.ball((x, y, -.4), (r, r*.6, h), c)
    if path:  # flat, so nobody's feet sink into it
        g.tube([(-30, 2.6, 0), (-6, .3, 0), (6, .1, 0), (30, 3, 0)], .9, '#f6dda8', [1.4, 1.5, 1.5, 1.4]).scale = (1, 1, .012)
    if trees:
        for x, y, q in ((-5.6, 6, 1.1), (5.7, 7, 1.2), (-8.5, 9, 1.3), (9.5, 10, 1.3), (2.4, 12, 1.1), (-2.6, 13, 1.1)): tree((x, y, 0), q)
        for i in range(34):
            x = random.uniform(-7, 7); y = random.choice([random.uniform(-4, -1.8), random.uniform(2.2, 8)]); c = random.choice(['#ffffff', '#ffd23f', '#ff8fb1', '#ff7b5a']); q = random.uniform(.6, 1)
            if any((x - a)**2 + (y - b)**2 < k*k for a, b, k in clear): continue
            flower((x, y, 0), c, q)
    for x, z, q in ((-6.5, 8.6, 1.1), (5.6, 9.7, 1.3), (.2, 11.3, .9)): cloud((x, 26, z), q*1.5)
    return g
def tree(at, q=1, c='#5fb04c'):
    n = Node(at, size=q); n.tube([(0, 0, 0), (0, 0, 1.3)], .2, '#a8703f', [1.2, .9])
    for x, y, z, r in ((0, 0, 2.2, .95), (-.65, -.1, 1.8, .65), (.65, -.1, 1.85, .68), (0, -.35, 1.75, .62), (.1, .1, 2.9, .6)): n.ball((x, y, z), r, c)
def flower(at, c, q=1):
    n = Node(at, size=q); n.tube([(0, 0, 0), (0, 0, .2)], .018, '#4f9a45'); [n.ball((.07*math.cos(a), -.02, .23 + .07*math.sin(a)), (.05, .03, .05), c) for a in [i*1.2566 for i in range(5)]]; n.ball((0, -.045, .23), .035, '#ffb52e')
def cloud(at, q=1):
    n = Node(at, size=q); m = mat('#ffffff', .9, 0, .45); [n.ball(p, r, m) for p, r in (((0, 0, 0), .8), ((-.8, 0, -.15), .55), ((.85, 0, -.12), .6), ((.35, 0, .3), .6), ((-.35, 0, .2), .55))]
def gable(n, at, w, d, h, c):
    x, y, z = at; me = bpy.data.meshes.new('g'); v = [(x + a, y + b, z + e) for b in (0, d) for a, e in ((-w/2, 0), (w/2, 0), (0, h))]
    me.from_pydata(v, [], [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]); o = bpy.data.objects.new('g', me); bpy.context.scene.collection.objects.link(o); n._put(o, c, False)
def whoosh(at, w=1, n=3, c='#ffffff'):
    g = Node(at); [g.tube([(0, 0, i*.32), (-w*(1 - .22*i), 0, i*.32 + .05)], .045, mat(c, .6, 0, .5), [1, .25]) for i in range(n)]
