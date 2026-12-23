# Gera os cabelos e as mãos do jogo (GLB). Tudo original, feito por script.
# Uso: blender --background --python tools/blender/make_characters.py
#
# As coordenadas são escritas no espaço do Godot (Y para cima, frente +Z) e
# convertidas para o Blender em B(). Cabeça: mesma tabela de anéis de
# presentation/sims/character_head.gd (mude as duas juntas).
#
# Cor por vértice: R = tom (x 0.7), G = 1 nas mechas que aceitam a 2ª cor.

import math
import os
import random

import bmesh
import bpy
from mathutils import Vector, kdtree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "characters")

RINGS = [
    (-0.122, 0.024, 0.062, -0.006), (-0.112, 0.041, 0.08, 0.016), (-0.094, 0.06, 0.089, 0.037),
    (-0.07, 0.075, 0.092, 0.056), (-0.042, 0.086, 0.095, 0.076), (-0.008, 0.092, 0.092, 0.096),
    (0.028, 0.096, 0.096, 0.106), (0.064, 0.093, 0.094, 0.107), (0.096, 0.08, 0.079, 0.093),
    (0.117, 0.058, 0.057, 0.07), (0.129, 0.032, 0.031, 0.04), (0.134, 0.004, 0.004, 0.004),
]


def section(y):
    for a, b in zip(RINGS, RINGS[1:]):
        if y <= b[0]:
            t = max(0.0, min(1.0, (y - a[0]) / (b[0] - a[0])))
            return tuple(a[i] + (b[i] - a[i]) * t for i in (1, 2, 3))
    return RINGS[-1][1:]


def surf(a, y, lift=0.0):
    """Ponto na cabeça (espaço Godot): ângulo a (0 = frente), altura y."""
    top = RINGS[-1][0]
    if y > top:
        lift = max(lift - (y - top), 0.0)
    hw, front, back = section(min(y, top))
    c = math.cos(a)
    return Vector((math.sin(a) * (hw + lift), y, c * ((front if c >= 0 else back) + lift)))


def B(v):
    return (v[0], -v[2], v[1])


class Sculpt:
    """Junta sólidos fechados; depois funde tudo numa massa só."""

    def __init__(self, seed):
        self.verts, self.faces = [], []
        self.marks = []  # (ponto, tom, mecha colorida)
        self.random = random.Random(seed)

    def add(self, verts, faces):
        base = len(self.verts)
        self.verts.extend(B(v) for v in verts)
        self.faces.extend([base + i for i in f] for f in faces)

    def mark(self, point, tone, streak=0.0):
        self.marks.append((Vector(B(point)), tone, streak))

    def tone(self):
        return self.random.choice([0.8, 0.9, 1.0, 1.0, 1.1, 1.2])

    def lock(self, points, radii, flat=0.55, tone=None, streak=None, sides=9, out=None):
        """Mecha afilada: tubo de seção elíptica, achatado contra a cabeça."""
        pts = smooth_path([Vector(p) for p in points], 4)
        rad = resample(radii, len(pts))
        tone = self.tone() if tone is None else tone
        streak = (1.0 if self.random.random() < 0.28 else 0.0) if streak is None else streak
        verts, faces = [], []
        for i, p in enumerate(pts):
            along = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            radial = Vector(out) if out else Vector((p.x, 0.0, p.z))
            if radial.length < 1e-4:
                radial = Vector((0.0, 0.0, 1.0))
            normal = radial - along * radial.dot(along)
            if normal.length < 1e-4:
                normal = along.orthogonal()
            normal.normalize()
            side = along.cross(normal).normalized()
            for k in range(sides):
                an = math.tau * k / sides
                offset = side * math.cos(an) * rad[i] + normal * math.sin(an) * rad[i] * flat
                v = p + offset
                verts.append(v)
                t = i / max(len(pts) - 1, 1)
                # Raiz mais escura, ponta mais clara e um risco no meio da mecha.
                shade = tone * (0.9 + 0.14 * t) * (1.06 if k == sides // 4 else (0.8 if k % 3 == 0 else 1.0))
                if math.sin(an) < -0.3 or abs(math.cos(an)) > 0.92:
                    shade *= 0.82
                self.mark(v, shade, streak)
        n = len(pts)
        for i in range(n - 1):
            for k in range(sides):
                a, b = i * sides + k, i * sides + (k + 1) % sides
                faces.append([a, b, b + sides, a + sides])
        faces.append(list(range(sides - 1, -1, -1)))
        faces.append([(n - 1) * sides + k for k in range(sides)])
        self.add(verts, faces)

    def ball(self, center, radius, tone=None, streak=0.0, squash=(1, 1, 1)):
        center = Vector(center)
        tone = self.tone() if tone is None else tone
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=radius)
        bm.verts.ensure_lookup_table()
        bm.verts.index_update()
        verts = [center + Vector((v.co.x * squash[0], v.co.y * squash[1], v.co.z * squash[2])) for v in bm.verts]
        faces = [[v.index for v in f.verts] for f in bm.faces]
        bm.free()
        for v in verts:
            self.mark(v, tone * (0.9 + 0.2 * (v.y - center.y + radius) / (2 * radius)), streak)
        # A conversão de eixos é uma rotação: a orientação das faces se mantém.
        self.add(verts, faces)

    def cap(self, front, side, back, lift=0.011, tone=0.92):
        """Casca fechada da linha do cabelo até o topo."""
        cols, rows = 48, 14
        def line(a):
            c = math.cos(a)
            if c >= 0:
                t = c ** 1.6
                return side + (front - side) * t
            return side + (back - side) * (-c)
        verts, faces = [], []
        for layer, lf in ((0, lift), (1, -0.006)):
            for r in range(rows):
                for k in range(cols):
                    a = math.tau * k / cols
                    low = line(a)
                    y = low + (0.1335 - low) * math.sin(r / (rows - 1) * math.pi / 2)
                    extra = 0.0025 * math.sin(a * 17 + r * 0.7) if layer == 0 else 0.0
                    v = surf(a, y, lf + extra)
                    if r == rows - 1:
                        v = Vector((v.x * 0.3, 0.1335 + lf * 0.55, v.z * 0.3))
                    verts.append(v)
                    if layer == 0:
                        streak = 1.0 if int(k / 4) % 4 == 1 else 0.0
                        self.mark(v, tone * (0.94 + 0.14 * math.sin(a * 13 + 1.0) ** 2) * (1.04 if 0.075 < y < 0.105 else 1.0), streak)
        def idx(layer, r, k):
            return layer * rows * cols + r * cols + k % cols
        for r in range(rows - 1):
            for k in range(cols):
                faces.append([idx(0, r, k), idx(0, r, k + 1), idx(0, r + 1, k + 1), idx(0, r + 1, k)])
                faces.append([idx(1, r, k), idx(1, r + 1, k), idx(1, r + 1, k + 1), idx(1, r, k + 1)])
        for k in range(cols):
            faces.append([idx(0, 0, k), idx(1, 0, k), idx(1, 0, k + 1), idx(0, 0, k + 1)])
        faces.append([idx(0, rows - 1, k) for k in range(cols)])
        faces.append([idx(1, rows - 1, k) for k in range(cols - 1, -1, -1)])
        self.add(verts, faces)


def smooth_path(pts, per):
    if len(pts) < 3:
        return pts
    out = []
    for i in range(len(pts) - 1):
        p0, p1 = pts[max(i - 1, 0)], pts[i]
        p2, p3 = pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for s in range(per):
            t = s / per
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(pts[-1])
    return out


def resample(values, count):
    out = []
    for i in range(count):
        t = i / max(count - 1, 1) * (len(values) - 1)
        a = int(min(t, len(values) - 2))
        out.append(values[a] + (values[a + 1] - values[a]) * (t - a))
    return out


def finish(name, sculpt, voxel, tris, smooth=3):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(sculpt.verts, [], sculpt.faces)
    mesh.validate()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    for o in bpy.data.objects:
        o.select_set(o == obj)
    mod = obj.modifiers.new("remesh", "REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = voxel
    bpy.ops.object.modifier_apply(modifier=mod.name)
    if smooth:
        mod = obj.modifiers.new("smooth", "SMOOTH")
        mod.factor = 0.55
        mod.iterations = smooth
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.calc_loop_triangles()
    count = len(obj.data.loop_triangles)
    if count > tris:
        mod = obj.modifiers.new("decimate", "DECIMATE")
        mod.ratio = tris / count
        bpy.ops.object.modifier_apply(modifier=mod.name)
    mesh = obj.data
    for poly in mesh.polygons:
        poly.use_smooth = True
    if sculpt.marks:
        tree = kdtree.KDTree(len(sculpt.marks))
        for i, (p, _t, _s) in enumerate(sculpt.marks):
            tree.insert(p, i)
        tree.balance()
        attr = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for v in mesh.vertices:
            near = tree.find_n(v.co, 3)
            tone = sum(sculpt.marks[i][1] for _c, i, _d in near) / len(near)
            streak = sculpt.marks[near[0][1]][2]
            attr.data[v.index].color = (min(tone * 0.7, 1.0), streak, 0.0, 1.0)
        mesh.color_attributes.active_color = attr
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    mesh.calc_loop_triangles()
    print("GLB %s: %d triangulos" % (name, len(mesh.loop_triangles)))
    bpy.data.objects.remove(obj)


# --- Cabelos ---------------------------------------------------------------------

def flow(s, count, end_y, width, lift, start=math.radians(62), stop=math.radians(298), wave=0.0, turn=0.0,
         spread=0.0, begin_y=0.118, radius_end=0.003):
    """Mechas do alto da cabeça para baixo, em volta (deixa o rosto livre)."""
    for i in range(count):
        a = start + (stop - start) * (i + 0.5) / count + s.random.uniform(-0.05, 0.05)
        end = end_y + s.random.uniform(-0.012, 0.012)
        pts = [surf(a * 0.9 + math.pi * 0.1, begin_y, lift * 0.3), surf(a, 0.07, lift)]
        mid = max(end, -0.02)
        pts.append(surf(a, (0.07 + mid) / 2, lift + 0.004))
        if end < -0.02:
            pts.append(surf(a, mid, lift + 0.006))
            steps = 3
            base = pts[-1]
            for k in range(1, steps + 1):
                t = k / steps
                y = mid + (end - mid) * t
                out = 1.0 + spread * t
                wiggle = math.sin(t * math.pi * 3 + i) * wave
                curl = turn * t * t
                pts.append(Vector((base.x * out + wiggle - math.sin(a) * curl, y,
                                   base.z * out * (0.9 if base.z < 0 else 1.0) + wiggle * 0.4 - math.cos(a) * curl)))
        else:
            pts.append(surf(a, end, lift - 0.002))
        s.lock(pts, [width * 0.45, width, width * 1.08, width * 0.8, radius_end], 0.5)


def front_lock(s, path, width, flat=0.45, tip=0.003):
    s.lock([surf(a, y, lf) for a, y, lf in path], [width * 0.6, width, width * 0.85, tip], flat)


def side_part(s, sign, low=0.03, width=0.022):
    """Franja de lado: mechas largas que saem da risca e varrem a testa."""
    part = -0.55 * sign
    for i, (reach, end) in enumerate([(0.55, 0.085), (0.95, 0.066), (1.3, low + 0.014), (1.55, low)]):
        front_lock(s, [(part, 0.129, 0.006), (part + sign * (0.3 + 0.08 * i), 0.114 - 0.006 * i, 0.028),
                       (part + sign * (0.55 + reach * 0.55), (0.1 + end) / 2, 0.022), (part + sign * (0.5 + reach), end, 0.008)],
                   width * (1.0 - 0.07 * i))
    front_lock(s, [(part, 0.129, 0.006), (part - sign * 0.3, 0.11, 0.024), (part - sign * 0.65, 0.075, 0.02),
                   (part - sign * 0.85, low + 0.02, 0.008)], width * 0.85)


def curtain(s, low=0.0, width=0.021):
    """Risca no meio: duas cortinas que abrem a testa."""
    for sign in (-1, 1):
        for i, (reach, end) in enumerate([(1.15, low), (0.95, 0.045)]):
            front_lock(s, [(sign * 0.04, 0.13, 0.005), (sign * (0.28 + 0.1 * i), 0.108 - 0.004 * i, 0.028 - 0.005 * i),
                           (sign * (0.78 + 0.1 * i), 0.07, 0.022), (sign * reach, end, 0.008)], width * (1.0 - 0.2 * i))


def blunt(s, end_y, spread=1.7, count=13):
    """Franja reta: muitas mechas sobrepostas, pontas redondas na mesma altura."""
    for i in range(count):
        a = ((i + 0.5) / count - 0.5) * spread
        front_lock(s, [(a * 0.35, 0.126, 0.006), (a * 0.75, 0.102, 0.026), (a, (0.09 + end_y) / 2, 0.02), (a, end_y, 0.007)],
                   0.0145, 0.4, 0.0085)


def swept(s, count=9, spread=2.0, lift=0.018):
    """Sem franja: mechas puxadas da testa para trás, com volume no alto."""
    for i in range(count):
        a = ((i + 0.5) / count - 0.5) * spread
        front_lock(s, [(a, 0.074, 0.001), (a * 0.9, 0.11, lift), (a * 0.65, 0.131, lift * 0.9), (math.pi - a * 0.5, 0.122, 0.01)],
                   0.019, 0.5)


def bun(s, center, radius):
    center = Vector(center)
    s.ball(center, radius * 0.9, 0.85)
    for i in range(6):
        turn = i * math.pi / 6
        tilt = 0.5 + 0.35 * (i % 3)
        pts = []
        for k in range(9):
            an = -2.4 + k * 0.6 + i
            x, y, z = math.cos(an), math.sin(an) * math.cos(tilt), math.sin(an) * math.sin(tilt)
            pts.append(center + Vector((x * math.cos(turn) - z * math.sin(turn), y, x * math.sin(turn) + z * math.cos(turn))) * radius * 0.92)
        s.lock(pts, [0.003, radius * 0.2, radius * 0.24, radius * 0.2, 0.003], 0.6)


def tail(s, root, length, radius, sway=0.0, count=7, back=-0.05):
    """Rabo: cordões que se abrem no meio e se juntam na ponta."""
    root = Vector(root)
    for i in range(count + 1):
        an = math.tau * i / count
        off = Vector((math.cos(an), 0, math.sin(an))) * (1.0 if i < count else 0.0)
        ln = length * (0.78 + s.random.random() * 0.3)
        pts = [root + off * radius * 0.2, root + off * radius * 1.0 + Vector((0, -ln * 0.12, back)),
               root + off * radius * 1.5 + Vector((sway * 0.5, -ln * 0.45, back * 1.3)),
               root + off * radius * 1.35 + Vector((sway, -ln * 0.78, back * 0.9)),
               root + off * radius * 0.7 + Vector((sway * 1.2, -ln, back * 0.4))]
        s.lock(pts, [radius * 0.4, radius * 0.62, radius * 0.66, radius * 0.46, 0.002], 0.8, tone=0.8 + 0.12 * (i % 4))


def braid(s, start, end, radius, steps=13):
    start, end = Vector(start), Vector(end)
    for i in range(steps):
        t = i / (steps - 1)
        r = radius * (1.0 - 0.45 * t)
        p = start.lerp(end, t) + Vector((0, 0, -0.012 * math.sin(t * math.pi)))
        for side in (-1, 1):
            a = p + Vector((side * r * 0.75, r * 0.7, 0))
            b = p + Vector((-side * r * 0.45, -r * 0.9, r * 0.25 * side))
            s.lock([a, p + Vector((side * r * 0.25, 0, r * 0.35)), b], [r * 0.35, r * 0.68, r * 0.3], 0.8, streak=float(side > 0))
    s.ball(end + Vector((0, -radius * 0.5, 0)), radius * 0.45, 0.7)


def curls(s, count, lift, y_low, size, face=0.072, drop=0.0):
    placed = 0
    tries = 0
    points = []
    while placed < count and tries < count * 40:
        tries += 1
        a = s.random.uniform(0, math.tau)
        y = s.random.uniform(y_low, 0.14)
        front = math.cos(a) > 0.45
        if front and y < face:
            continue
        p = surf(a, min(y, 0.132), lift + s.random.uniform(-0.006, 0.01))
        if y < -0.03:
            p.x *= 1.0 + drop
        if any((p - q).length < size * 0.9 for q in points):
            continue
        points.append(p)
        placed += 1
        s.ball(p, size * s.random.uniform(0.85, 1.2), streak=float(s.random.random() < 0.2))


def strands(s, count, end_y, radius, beads=False, lift=0.016, start=math.radians(55), stop=math.radians(305)):
    """Tranças box / dreads: muitos cordões."""
    for i in range(count):
        a = start + (stop - start) * (i % (count // 2) + 0.5 * (i // (count // 2)) + 0.25) / (count // 2)
        root_y = 0.122 if i < count // 2 else 0.095
        end = end_y + s.random.uniform(-0.03, 0.03)
        base = surf(a, -0.02, lift + 0.006)
        pts = [surf(a, root_y, 0.006), surf(a, 0.05, lift + (0.008 if i < count // 2 else 0.0)), base,
               Vector((base.x * 1.06, (end - 0.02) / 2, base.z * 1.02)), Vector((base.x * 1.02, end, base.z * 0.96))]
        if beads:
            path = smooth_path(pts, 6)
            for k in range(0, len(path), 2):
                s.ball(path[k], radius * (1.15 if (k // 2) % 2 else 0.9), 0.92 + 0.2 * ((k // 2) % 2), float(i % 4 == 0))
            s.lock(pts, [radius * 0.7] * 4 + [radius * 0.5], 0.9, streak=float(i % 4 == 0))
        else:
            s.lock(pts, [radius, radius * 1.1, radius * 1.2, radius * 1.1, radius * 0.75], 0.95, streak=float(i % 5 == 0), sides=7)


def style(s, name):
    """Monta um penteado; devolve (tamanho do voxel, triângulos, suavização)."""
    d = math.radians
    if name == "short":
        s.cap(0.076, 0.01, -0.062)
        flow(s, 16, -0.03, 0.02, 0.012, d(55), d(305))
        side_part(s, 1, 0.045, 0.02)
    elif name == "pixie":
        s.cap(0.07, -0.005, -0.075)
        flow(s, 13, -0.05, 0.024, 0.016, d(62), d(298))
        side_part(s, -1, 0.03, 0.025)
        for a in (d(72), d(-72)):
            s.lock([surf(a, 0.06, 0.012), surf(a * 1.05, 0.0, 0.01), surf(a * 0.9, -0.055, 0.004)], [0.012, 0.01, 0.002], 0.4)
    elif name == "long":
        s.cap(0.072, -0.03, -0.085)
        curtain(s, -0.03, 0.024)
        flow(s, 17, -0.25, 0.028, 0.02, spread=0.12)
        flow(s, 11, -0.2, 0.025, 0.012, d(100), d(260), spread=0.08)
    elif name == "wavy":
        s.cap(0.07, -0.03, -0.085)
        curtain(s, -0.045, 0.025)
        flow(s, 16, -0.24, 0.027, 0.024, wave=0.022, spread=0.3)
        flow(s, 10, -0.2, 0.022, 0.012, d(105), d(255), wave=0.018, spread=0.15)
    elif name == "long_bob":
        s.cap(0.068, -0.035, -0.085)
        side_part(s, -1, 0.0, 0.026)
        flow(s, 18, -0.155, 0.028, 0.02, turn=0.02, spread=0.1)
    elif name == "bob":
        s.cap(0.066, -0.035, -0.085)
        side_part(s, 1, 0.012, 0.025)
        flow(s, 18, -0.105, 0.028, 0.022, turn=0.035, spread=0.2)
    elif name == "bangs":
        s.cap(0.064, -0.03, -0.085)
        blunt(s, 0.038)
        flow(s, 18, -0.2, 0.027, 0.02, d(68), d(292), spread=0.06)
    elif name in ("bun", "low_bun", "double_bun"):
        s.cap(0.076, -0.005, -0.072)
        flow(s, 22, -0.025, 0.018, 0.007, d(58), d(302))
        if name == "bun":
            swept(s)
        elif name == "low_bun":
            curtain(s, -0.01, 0.018)
        else:
            blunt(s, 0.054, 1.3, 9)
        if name == "bun":
            bun(s, (0, 0.142, -0.06), 0.055)
        elif name == "low_bun":
            bun(s, (0, -0.045, -0.118), 0.058)
            for a in (d(68), d(-68)):
                s.lock([surf(a, 0.08, 0.012), surf(a, 0.01, 0.014), surf(a * 0.95, -0.075, 0.008)], [0.01, 0.008, 0.002], 0.5)
        else:
            for x in (-0.068, 0.068):
                bun(s, (x, 0.128, -0.02), 0.042)
    elif name in ("ponytail", "high_pony"):
        s.cap(0.076, -0.005, -0.07)
        flow(s, 18, -0.02, 0.02, 0.008, d(58), d(302))
        if name == "ponytail":
            swept(s, 10, 2.2, 0.012)
        else:
            side_part(s, 1, 0.035, 0.018)
        if name == "ponytail":
            s.ball((0, 0.035, -0.115), 0.022, 0.6)
            tail(s, (0, 0.035, -0.12), 0.24, 0.028)
        else:
            s.ball((0, 0.135, -0.075), 0.026, 0.6)
            tail(s, (0, 0.145, -0.085), 0.31, 0.033, 0.03, 8, -0.085)
    elif name == "pigtails":
        s.cap(0.064, -0.012, -0.072)
        flow(s, 16, -0.035, 0.022, 0.01, d(65), d(295))
        blunt(s, 0.042, 1.6, 12)
        for x in (-0.098, 0.098):
            s.ball((x, -0.01, -0.035), 0.022, 0.6)
            tail(s, (x * 1.12, -0.015, -0.035), 0.15, 0.028, x * 0.4, 6, -0.008)
    elif name == "braid":
        s.cap(0.07, -0.014, -0.075)
        flow(s, 18, -0.04, 0.022, 0.012, d(62), d(298))
        curtain(s, -0.02, 0.02)
        braid(s, (0, -0.035, -0.112), (0.03, -0.29, -0.11), 0.037)
    elif name == "curly":
        s.cap(0.07, -0.005, -0.072, 0.008)
        curls(s, 90, 0.022, -0.055, 0.025)
    elif name == "curly_long":
        s.cap(0.07, -0.02, -0.085, 0.008)
        curls(s, 80, 0.026, -0.04, 0.027, drop=0.1)
        for i in range(17):
            a = d(72) + d(216) * i / 16
            base = surf(a, -0.03, 0.028)
            pts = []
            for k in range(14):
                t = k / 13
                an = k * 1.5 + i
                pts.append(Vector((base.x * (1 + 0.2 * t) + math.cos(an) * 0.013, -0.03 - 0.2 * t,
                                   base.z * (1 + 0.05 * t) + math.sin(an) * 0.013)))
            s.lock(pts, [0.016, 0.017, 0.015, 0.006], 0.9)
    elif name == "afro":
        s.cap(0.072, -0.01, -0.07, 0.01)
        for _ in range(520):
            a = s.random.uniform(0, math.tau)
            y = s.random.uniform(-0.3, 1.0)
            r = math.sqrt(max(1 - y * y, 0))
            p = Vector((math.sin(a) * r * 0.152, 0.048 + y * 0.145, math.cos(a) * r * 0.145 - 0.022))
            if p.z > 0.035 and p.y < 0.085:
                continue
            s.ball(p, s.random.uniform(0.019, 0.026), streak=float(s.random.random() < 0.15))
        s.ball((0, 0.07, -0.03), 0.118, 0.85)
        return 0.0065, 7000, 1
    elif name == "spiky":
        s.cap(0.078, 0.012, -0.058)
        for row, (y, count) in enumerate([(0.128, 5), (0.108, 10), (0.078, 13), (0.045, 14)]):
            for i in range(count):
                a = math.tau * (i + 0.5 * row) / count
                if math.cos(a) > 0.6 and y < 0.09:
                    continue
                root = surf(a, y, 0.004)
                direction = Vector((root.x, root.y + 0.035, root.z)).normalized()
                tip = root + direction * s.random.uniform(0.045, 0.065) + Vector((0, 0.008, 0.012))
                s.lock([root, root.lerp(tip, 0.55) + direction * 0.008, tip], [0.02, 0.013, 0.0015], 0.8)
    elif name == "box_braids":
        s.cap(0.074, -0.01, -0.075, 0.009)
        strands(s, 26, -0.25, 0.0082, beads=True)
        pass
        return 0.0034, 9000, 1
    elif name == "dreads":
        s.cap(0.076, -0.01, -0.075, 0.012)
        strands(s, 30, -0.17, 0.0115)
        for i in range(7):
            a = d(-60) + d(120) * i / 6
            s.lock([surf(a * 0.3, 0.125, 0.008), surf(a, 0.11, 0.03), surf(a * 1.6, 0.06, 0.034)], [0.012, 0.012, 0.008], 0.9, sides=7)
        return 0.004, 8000, 1
    elif name == "mohawk":
        s.cap(0.07, 0.035, -0.04, 0.0035, 0.62)
        for i in range(11):
            t = i / 10
            an = -0.2 + t * 2.9  # da testa à nuca, pelo alto
            def at(extra):
                return Vector((0, 0.035 + math.sin(an) * (0.105 + extra), math.cos(an) * (0.098 + extra)))
            h = 0.05 * math.sin(math.pi * (0.12 + t * 0.8))
            tip = at(h) + Vector((0, 0.012, 0.012))
            for x in (-0.012, 0.012):
                s.lock([at(-0.004) + Vector((x, 0, 0)), at(h * 0.6) + Vector((x * 0.5, 0, 0)), tip], [0.017, 0.012, 0.002], 1.0, out=(1, 0, 0))
    elif name == "undercut":
        s.cap(0.072, 0.02, -0.055, 0.003, 0.6)
        for i in range(17):
            t = i / 16
            z = 0.078 - t * 0.17
            y = 0.1 + 0.04 * math.sin(math.pi * (0.15 + t * 0.7))
            s.lock([Vector((-0.055, y - 0.012, z)), Vector((0.0, y + 0.024, z - 0.008)), Vector((0.075, y - 0.012, z - 0.012)),
                    Vector((0.108, 0.035 - 0.04 * t, z * 0.82 - 0.015))], [0.01, 0.024, 0.024, 0.003], 0.5, out=(0, 1, 0))
    elif name == "quiff":
        s.cap(0.076, 0.008, -0.062, 0.006, 0.8)
        flow(s, 13, -0.025, 0.018, 0.007, d(70), d(290))
        for i in range(7):
            x = -0.054 + 0.018 * i
            h = 0.036 * max(1 - (x / 0.062) ** 2, 0.05)
            s.lock([Vector((x * 1.1, 0.098, 0.08)), Vector((x, 0.122 + h, 0.082 - abs(x) * 0.2)),
                    Vector((x * 0.8 + 0.012, 0.136 + h * 0.75, 0.028)), Vector((x * 0.6 + 0.008, 0.128, -0.045))],
                   [0.008, 0.017, 0.013, 0.002], 0.6, out=(0, 1, 0.3))
    else:
        raise ValueError(name)
    return 0.0034, 7500, 1


STYLES = ["short", "long", "bun", "curly", "ponytail", "bob", "pigtails", "afro", "braid", "spiky",
          "pixie", "long_bob", "wavy", "curly_long", "double_bun", "low_bun", "box_braids", "dreads",
          "mohawk", "undercut", "quiff", "bangs", "high_pony"]


# --- Mãos -------------------------------------------------------------------------

def hand(hold):
    """Mão esquerda (palma voltada para -X), punho na origem, dedos para -Y."""
    s = Sculpt(5)
    s.lock([(0, 0.02, 0), (0, -0.012, 0.001), (0, -0.04, 0.002), (0, -0.066, 0.002)], [0.021, 0.0245, 0.033, 0.029], 0.52,
           1.0, 0.0, 14, (1, 0, 0))
    for i, length in enumerate([0.052, 0.061, 0.056, 0.044]):
        z = 0.0225 - i * 0.0148
        root = Vector((0, -0.062, z))
        if hold:
            pts = [root, root + Vector((-0.006, -length * 0.45, 0)), root + Vector((-0.026, -length * 0.62, 0)),
                   root + Vector((-0.041, -length * 0.36, 0))]
        else:
            pts = [root, root + Vector((-0.002, -length * 0.4, 0)), root + Vector((-0.008, -length * 0.74, 0)),
                   root + Vector((-0.017, -length, 0))]
        s.lock(pts, [0.0092, 0.0084, 0.0079, 0.0064], 1.0, 1.0, 0.0, 10, (1, 0, 0))
    if hold:
        thumb = [(-0.002, -0.016, 0.022), (-0.016, -0.035, 0.038), (-0.033, -0.047, 0.034), (-0.045, -0.052, 0.022)]
    else:
        thumb = [(-0.002, -0.016, 0.022), (-0.008, -0.037, 0.039), (-0.016, -0.056, 0.045), (-0.022, -0.071, 0.047)]
    s.lock(thumb, [0.0135, 0.0115, 0.0092, 0.007], 0.95, 1.0, 0.0, 10, (1, 0, 0))
    s.marks = []
    finish("hand_hold" if hold else "hand", s, 0.0026, 1600, 2)


def main():
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name in STYLES:
        s = Sculpt(sum(map(ord, name)))
        voxel, tris, smooth = style(s, name)
        finish("hair_" + name, s, voxel, tris, smooth)
    hand(False)
    hand(True)


main()
