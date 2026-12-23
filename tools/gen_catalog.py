#!/usr/bin/env python3
"""Gera data/objects/catalog.json (móveis novos da V2) e acrescenta variantes e
interações aos objetos antigos. Uso: python tools/gen_catalog.py
Estilo da V1: madeira torneada, estofado com estampa, cores profundas, miudezas."""
import glob
import json
import math
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")

WOOD, WOOD_D, WOOD_L = "#9c6238", "#6f4428", "#b0794a"
CREAM, SHEET = "#f1e9da", "#f4ecdc"
FAB, MAC, CER = "#8e3b3f", "#e9eef0", "#f1ede4"
DARK, METAL, BRASS = "#2d2d33", "#c9d2d8", "#c9a35a"
GREEN, WATER, BLUE = "#56714a", "#9fd0da", "#4f7fa8"


def shade(hexa, f):
    v = [min(255, int(int(hexa[i:i + 2], 16) * f)) for i in (1, 3, 5)]
    return "#%02x%02x%02x" % tuple(v)


def R(v):
    return [round(a, 3) for a in v]


def B(size, pos, color, r=0.03, tint=0, glow=0, shape=None):
    part = {"size": R(size), "pos": R(pos), "color": shade(color, tint) if tint else color, "round": r}
    if shape:
        part["shape"] = shape
        del part["round"]
    if tint:
        part["tint"] = tint
    if glow:
        part["glow"] = glow
    return part


def C(top, h, bottom, pos, color, tint=0, glow=0):
    return B([top, h, bottom], pos, color, tint=tint, glow=glow, shape="cylinder")


def S(d, h, pos, color, tint=0, glow=0):
    return B([d, h, d], pos, color, tint=tint, glow=glow, shape="sphere")


def P(prop, pos, size=(0.3, 0.3, 0.3), color=WOOD_L, color2=None, style=None, rot=0, tilt=0, seed=1, tint=0):
    part = {"prop": prop, "pos": R(pos), "size": R(size), "color": color}
    if color2:
        part["color2"] = color2
    if style:
        part["style"] = style
    if rot:
        part["rot"] = rot
    if tilt:
        part["tilt"] = tilt
    if seed != 1:
        part["seed"] = seed
    if tint:
        part["tint"] = tint
    return part


def legs(w, d, h, color=WOOD_D, t=0.07, tint=0):
    return [P("turned", [x * w / 2, 0, z * d / 2], [t, h, t], color, tint=tint) for x in (-1, 1) for z in (-1, 1)]


def stand(depth=1, x=0.0, name="use", z=None):
    return {"name": name, "pos": R([x, 0, depth * 0.5 + 0.25 if z is None else z]), "facing": 180, "kind": "stand"}


def sit(h, x=0.0, z=0.0, name="sit", kind="sit"):
    return {"name": name, "pos": R([x, h, z]), "facing": 0, "kind": kind}


ITEMS = []


def add(ident, name, cat, price, foot, variants, acts, parts, slots=None, amb=0, q=1.0, tags=(), **extra):
    if slots is None:
        if extra.get("on_wall"):
            slots = [stand(z=0.2)]
        elif extra.get("on_ceiling") or extra.get("blocks") is False:
            slots = [stand(z=0.0)]
        else:
            slots = [stand(foot[1])]
    d = {"id": "obj." + ident, "display_name": name, "category": cat, "price": price, "footprint": list(foot),
         "variants": variants, "interactions": ["int." + a for a in acts], "slots": slots}
    if amb:
        d["ambience"] = amb
    if q != 1.0:
        d["quality"] = q
    if tags:
        d["tags"] = list(tags)
    d.update(extra)
    d["parts"] = parts
    ITEMS.append(d)


# ---------------------------------------------------------------- quarto

def bed(width, posts=False, grade=False, wood=WOOD):
    hw = width / 2
    parts = [B([width, 0.2, 1.96], [0, 0.22, 0], wood), B([width - 0.04, 0.18, 1.88], [0, 0.4, 0.01], CREAM, 0.08),
             B([width + 0.02, 0.5, 0.09], [0, 0.75, -0.95], wood, 0.04), B([width + 0.06, 0.07, 0.13], [0, 1.02, -0.93], WOOD_D),
             P("soft", [0, 0.5, 0.34], [width + 0.01, 0.12, 1.24], FAB, CREAM, "floral", tint=1),
             B([width + 0.03, 0.04, 0.2], [0, 0.565, -0.22], SHEET, 0.018),
             P("soft", [0, 0.565, 0.72], [width + 0.05, 0.06, 0.36], "#d99a32", style="knit")]
    pillows = [0.0] if width < 1.2 else [-width / 4, width / 4]
    parts += [P("cushion", [x, 0.58, -0.66], [0.6 if width < 1.2 else width / 2 - 0.14, 0.38, 0.2], SHEET, "#8fa596", "ticking",
                tilt=-78) for x in pillows]
    parts += legs(width - 0.08, 1.86, 0.55, WOOD_D, 0.11)
    return parts


canopy = bed(1.6) + [C(0.07, 2.2, 0.09, [x, 1.1, z], WOOD_D) for x in (-0.8, 0.8) for z in (-0.9, 0.9)]
canopy += [B([1.7, 0.07, 0.07], [0, 2.2, z], WOOD_D) for z in (-0.9, 0.9)]
canopy += [B([0.07, 0.07, 1.86], [x, 2.2, 0], WOOD_D) for x in (-0.8, 0.8)]
canopy += [P("curtain", [0, 2.18, -0.99], [1.5, 1.5, 0.1], CREAM, "#d99a32", "linen")]
add("bed.canopy", "Cama com dossel", "bedroom", 2400, (2, 2), "F4", ["bed.sleep", "bed.nap", "bed.try_baby"], canopy,
    [{"name": "sleep", "pos": [-0.38, 0.52, 0.02], "facing": 0, "kind": "lie"},
     {"name": "sleep_2", "pos": [0.38, 0.52, 0.02], "facing": 0, "kind": "lie"}], amb=5, q=1.3, tags=["bed"])

kid = bed(0.82, wood="#e9dcc0")
kid += [B([0.05, 0.3, 0.05], [x, 0.66, z], FAB, 0.02, tint=1) for x in (-0.43, 0.43) for z in (-0.5, -0.25, 0.0)]
kid += [B([0.06, 0.06, 0.62], [x, 0.82, -0.25], FAB, 0.02, tint=1) for x in (-0.43, 0.43)]
kid += [S(0.16, 0.18, [0.2, 0.68, -0.5], "#b0794a"), S(0.12, 0.12, [0.2, 0.82, -0.5], "#b0794a")]
add("bed.kid", "Cama infantil", "kids", 320, (1, 2), "F6", ["bed.sleep", "bed.nap"], kid,
    [{"name": "sleep", "pos": [0, 0.52, 0.02], "facing": 0, "kind": "lie"}], amb=2, tags=["bed"])

add("wardrobe", "Guarda-roupa", "bedroom", 380, (2, 1), "W4", ["wardrobe.change"],
    [B([1.6, 1.85, 0.55], [0, 1.02, -0.18], WOOD, 0.03, tint=1), B([1.72, 0.09, 0.62], [0, 1.98, -0.18], WOOD, tint=0.7),
     B([1.68, 0.1, 0.6], [0, 0.08, -0.18], WOOD, tint=0.7)] +
    [B([0.73, 1.6, 0.03], [x, 1.05, 0.1], WOOD, 0.015, tint=1.15) for x in (-0.39, 0.39)] +
    [B([0.55, 0.62, 0.02], [x, y, 0.12], WOOD, 0.01, tint=0.9) for x in (-0.39, 0.39) for y in (0.67, 1.43)] +
    [S(0.06, 0.06, [x, 1.05, 0.15], BRASS) for x in (-0.07, 0.07)] +
    [P("basket", [-0.45, 2.03, -0.18], [0.45, 0.18, 0.4], "#b0794a"), P("book_stack", [0.4, 2.03, -0.15], [0.2, 0.09, 0.15], seed=4)],
    amb=1)

add("dresser", "Cômoda", "bedroom", 220, (1, 1), "W4", ["wardrobe.change"],
    [B([0.88, 0.75, 0.48], [0, 0.48, -0.2], WOOD, tint=1), B([0.96, 0.05, 0.54], [0, 0.88, -0.2], WOOD, tint=0.75)] +
    [B([0.78, 0.2, 0.03], [0, y, 0.05], WOOD, 0.012, tint=1.15) for y in (0.25, 0.49, 0.73)] +
    [S(0.045, 0.045, [x, y, 0.09], BRASS) for x in (-0.18, 0.18) for y in (0.25, 0.49, 0.73)] +
    legs(0.76, 0.38, 0.12, WOOD_D, 0.07) +
    [P("frame", [-0.22, 1.02, -0.28], [0.17, 0.22, 0.02], BRASS, seed=3), P("vase", [0.2, 0.9, -0.24], color=BLUE),
     P("book_stack", [0.0, 0.9, -0.1], [0.2, 0.05, 0.15], seed=8)], amb=1)

add("vanity", "Penteadeira", "bedroom", 320, (1, 1), "W3", ["mirror.practice"],
    [B([0.92, 0.06, 0.5], [0, 0.74, -0.2], WOOD, tint=1), B([0.8, 0.13, 0.42], [0, 0.65, -0.2], WOOD, tint=0.85),
     S(0.04, 0.04, [0, 0.65, 0.03], BRASS),
     B([0.58, 0.76, 0.03], [0, 1.2, -0.43], WOOD, 0.24, tint=1)] +
    [P("turned", [x, 0, z], [0.06, 0.7, 0.06], WOOD_D, tint=0.75) for x in (-0.39, 0.39) for z in (-0.38, -0.02)] +
    [B([0.46, 0.62, 0.03], [0, 1.2, -0.4], "#bfe0ea", 0.2, glow=0.08), B([0.05, 0.2, 0.04], [0, 0.84, -0.42], WOOD_D),
     C(0.07, 0.13, 0.09, [-0.3, 0.84, -0.2], "#e7b9a8"), C(0.05, 0.17, 0.06, [-0.2, 0.86, -0.26], BLUE),
     P("flowers", [0.3, 0.77, -0.3], [0.2, 0.2, 0.2], "#d65f8e"), P("candle", [0.28, 0.77, -0.06])], amb=3)

# ---------------------------------------------------------------- banheiro

add("toilet.deluxe", "Vaso com caixa embutida", "bathroom", 750, (1, 1), "C3", ["toilet.use"],
    [B([0.62, 0.95, 0.18], [0, 0.48, -0.38], WOOD_L, 0.02), B([0.68, 0.05, 0.24], [0, 0.98, -0.37], CREAM),
     B([0.44, 0.3, 0.55], [0, 0.27, -0.05], CER, 0.14, tint=1), B([0.48, 0.06, 0.58], [0, 0.45, -0.04], CER, 0.03, tint=0.92),
     C(0.1, 0.012, 0.1, [0, 0.8, -0.28], METAL), P("succulent", [-0.18, 1.0, -0.37], color="#c8714d"),
     P("book_stack", [0.18, 1.0, -0.36], [0.2, 0.05, 0.15], seed=5)],
    [sit(0.45, z=0.02)], amb=1, q=1.2, tags=["toilet"])

add("shower.glass", "Box de vidro", "bathroom", 1100, (1, 1), "M3", ["shower.take"],
    [B([0.96, 0.08, 0.96], [0, 0.04, 0], "#cfd8dc", 0.02), B([0.03, 1.9, 0.94], [-0.46, 1.03, 0], "#bfe8f4aa", 0.006),
     B([0.94, 1.9, 0.03], [0, 1.03, -0.46], "#bfe8f4aa", 0.006),
     B([0.05, 1.98, 0.05], [-0.46, 1.0, 0.46], METAL, tint=1), B([0.05, 1.98, 0.05], [0.46, 1.0, -0.46], METAL, tint=1),
     B([0.05, 1.98, 0.05], [-0.46, 1.0, -0.46], METAL, tint=1), C(0.03, 1.0, 0.03, [0.2, 1.55, -0.4], METAL, tint=1),
     C(0.26, 0.04, 0.2, [0.2, 2.02, -0.27], METAL, tint=1), B([0.16, 0.08, 0.06], [0.2, 1.1, -0.41], METAL, tint=0.8),
     B([0.24, 0.03, 0.12], [-0.2, 1.15, -0.39], WOOD_L), C(0.06, 0.18, 0.07, [-0.26, 1.26, -0.39], "#e7b9a8"),
     C(0.05, 0.14, 0.05, [-0.14, 1.24, -0.39], GREEN), C(0.14, 0.01, 0.14, [0, 0.085, 0], DARK)],
    [{"name": "use", "pos": [0, 0.08, 0], "facing": 0, "kind": "stand"}], amb=2, q=1.25, tags=["shower"])

add("sink.cabinet", "Pia com gabinete", "bathroom", 340, (1, 1), "W4", ["sink.wash"],
    [B([0.9, 0.7, 0.5], [0, 0.42, -0.2], WOOD, tint=1), B([0.96, 0.07, 0.56], [0, 0.8, -0.19], CREAM, 0.02),
     B([0.5, 0.1, 0.34], [0, 0.88, -0.17], CER, 0.05), B([0.4, 0.02, 0.24], [0, 0.93, -0.17], WATER, 0.01),
     C(0.035, 0.18, 0.035, [0, 0.96, -0.39], BRASS), B([0.035, 0.035, 0.16], [0, 1.05, -0.33], BRASS, 0.012)] +
    [B([0.4, 0.54, 0.03], [x, 0.42, 0.06], WOOD, 0.012, tint=1.15) for x in (-0.21, 0.21)] +
    [S(0.04, 0.04, [x, 0.55, 0.09], BRASS) for x in (-0.05, 0.05)] +
    [C(0.06, 0.13, 0.07, [-0.35, 0.9, -0.2], BLUE), P("plant_fern", [0.36, 0.83, -0.25], [0.22, 0.18, 0.22], "#c8714d")],
    amb=2, q=1.2)

add("towel.rack", "Toalheiro", "bathroom", 60, (1, 1), "F4", ["tidy"],
    [B([0.7, 0.04, 0.05], [0, 1.3, -0.42], BRASS, 0.015), B([0.05, 0.06, 0.08], [-0.33, 1.3, -0.45], BRASS),
     B([0.05, 0.06, 0.08], [0.33, 1.3, -0.45], BRASS),
     P("soft", [-0.14, 1.04, -0.4], [0.3, 0.54, 0.07], FAB, CREAM, "stripes", tint=1),
     P("soft", [0.2, 1.1, -0.4], [0.26, 0.42, 0.07], CREAM, "#d99a32", "linen"),
     B([0.3, 0.04, 0.072], [-0.14, 0.86, -0.4], CREAM, 0.01)], amb=1, on_wall=True)

# ---------------------------------------------------------------- cozinha


def cabinet(color=MAC, tint=1):
    return [B([0.96, 0.84, 0.66], [0, 0.42, -0.14], "#7fa9a3" if color is None else color, 0.025, tint=tint),
            B([1.0, 0.07, 0.72], [0, 0.88, -0.12], "#e7d3b1", 0.02)] + \
        [B([0.4, 0.6, 0.02], [x, 0.42, 0.2], color, 0.008, tint=0.9) for x in (-0.23, 0.23)] + \
        [S(0.04, 0.04, [x, 0.55, 0.23], BRASS) for x in (-0.07, 0.07)]


add("microwave", "Micro-ondas no balcão", "kitchen", 250, (1, 1), "M3", ["stove.cook"],
    cabinet() + [B([0.66, 0.36, 0.42], [-0.05, 1.1, -0.2], DARK, 0.03), B([0.44, 0.26, 0.02], [-0.11, 1.1, 0.02], "#6a8a96", 0.01),
                 B([0.1, 0.26, 0.02], [0.2, 1.1, 0.02], METAL, 0.008), P("jars", [0.02, 1.28, -0.2], [0.4, 0.2, 0.1], seed=6),
                 P("mug", [0.38, 0.92, -0.05], color="#d9574c")], q=0.8)

add("sink.kitchen", "Pia de cozinha", "kitchen", 260, (1, 1), "M3", ["dishes.wash", "sink.wash"],
    cabinet() + [B([0.56, 0.05, 0.42], [-0.08, 0.93, -0.12], METAL, 0.02), B([0.46, 0.02, 0.32], [-0.08, 0.955, -0.12], WATER, 0.008),
                 C(0.035, 0.26, 0.035, [-0.08, 1.06, -0.4], METAL), B([0.035, 0.035, 0.2], [-0.08, 1.18, -0.32], METAL, 0.012),
                 P("plate", [0.34, 0.92, -0.2], seed=1), P("mug", [0.36, 0.92, 0.08], color=BLUE),
                 C(0.07, 0.14, 0.08, [-0.4, 0.98, -0.3], "#d99a32"), P("cloth", [0.33, 0.93, 0.05], [0.2, 0.01, 0.25], "#b4604a", CREAM)])

add("coffee.maker", "Cafeteira no balcão", "kitchen", 190, (1, 1), "M3", ["coffee"],
    cabinet() + [B([0.3, 0.06, 0.3], [-0.1, 0.94, -0.2], DARK), B([0.3, 0.42, 0.1], [-0.1, 1.15, -0.31], "#c8553d", 0.03),
                 B([0.3, 0.1, 0.3], [-0.1, 1.38, -0.2], "#c8553d", 0.035), C(0.15, 0.18, 0.2, [-0.1, 1.06, -0.14], "#7a4a2e"),
                 C(0.14, 0.02, 0.15, [-0.1, 1.16, -0.14], DARK), P("mug", [0.22, 0.92, -0.05], color=CREAM),
                 P("mug", [0.34, 0.92, -0.18], color="#d99a32"), P("jars", [0.22, 0.92, -0.33], [0.3, 0.2, 0.1], seed=2)], amb=1)

add("blender.stand", "Liquidificador no balcão", "kitchen", 140, (1, 1), "M3", ["drink"],
    cabinet() + [C(0.17, 0.14, 0.21, [-0.12, 0.99, -0.16], "#c8553d"), C(0.2, 0.3, 0.13, [-0.12, 1.21, -0.16], "#bfe8f4bb"),
                 C(0.15, 0.14, 0.11, [-0.12, 1.14, -0.16], "#e8913a"), C(0.2, 0.04, 0.2, [-0.12, 1.38, -0.16], DARK),
                 S(0.14, 0.13, [0.22, 0.98, -0.06], "#e8913a"), S(0.13, 0.12, [0.34, 0.975, -0.18], "#e7b93c"),
                 S(0.12, 0.12, [0.2, 0.975, -0.24], "#d9574c"), P("cloth", [0.28, 0.92, -0.12], [0.3, 0.01, 0.34], "#56714a", CREAM)])

# ---------------------------------------------------------------- jantar e sala

fam = [B([1.84, 0.06, 0.92], [0, 0.73, 0], WOOD, 0.025, tint=1), B([1.66, 0.07, 0.76], [0, 0.68, 0], WOOD, 0.012, tint=0.7)]
fam += legs(1.6, 0.68, 0.68, WOOD_D, 0.1, tint=0.7)
fam += [P("cloth", [0, 0.762, 0], [1.7, 0.01, 0.34], GREEN, CREAM)]
fam += [P("plate", [x, 0.765, z], seed=i) for i, (x, z) in enumerate([(-0.6, -0.28), (0, -0.28), (0.6, -0.28), (-0.6, 0.28), (0, 0.28), (0.6, 0.28)])]
fam += [P("vase", [-0.3, 0.77, 0], color=BLUE), P("candle", [0.32, 0.77, 0]), P("teapot", [0.75, 0.77, 0.02], color=CREAM, rot=40)]
add("table.family", "Mesa da família", "dining", 520, (2, 1), "W4", ["study.homework"], fam,
    [stand(1, -0.5, "use")], amb=2, tags=["surface"])

chair = [B([0.46, 0.06, 0.44], [0, 0.43, 0], WOOD_D, 0.025),
         P("soft", [0, 0.48, 0.01], [0.42, 0.09, 0.4], FAB, CREAM, "floral", tint=1),
         P("soft", [0, 0.82, -0.2], [0.4, 0.36, 0.08], FAB, CREAM, "floral", tint=1),
         B([0.45, 0.6, 0.045], [-0.2, 0.73, -0.22], WOOD_D, 0.02), B([0.045, 0.6, 0.045], [0.2, 0.73, -0.22], WOOD_D, 0.02),
         B([0.46, 0.07, 0.05], [0, 1.04, -0.22], WOOD_D, 0.02)]
chair[3]["size"] = [0.045, 0.6, 0.045]
chair += legs(0.38, 0.36, 0.41, WOOD_D, 0.055)
add("chair.cushion", "Cadeira estofada", "dining", 140, (1, 1), "F6", ["seat.sit"], chair,
    [sit(0.5, z=-0.02)], amb=1, q=1.15, tags=["seat"])

add("stool", "Banqueta", "dining", 55, (1, 1), "W3", ["seat.sit"],
    [C(0.42, 0.06, 0.4, [0, 0.54, 0], WOOD, tint=1), P("cushion", [0, 0.585, 0], [0.34, 0.34, 0.06], "#d99a32", CREAM, "knit", tilt=90),
     C(0.34, 0.025, 0.34, [0, 0.2, 0], WOOD, tint=0.7)] + legs(0.28, 0.28, 0.52, WOOD_D, 0.05, tint=0.8),
    [sit(0.6)], tags=["seat"])

plush = [P("soft", [0, 0.25, 0.01], [1.9, 0.28, 0.86], FAB, CREAM, "linen", tint=1),
         P("soft", [0, 0.66, -0.3], [1.82, 0.66, 0.28], FAB, CREAM, "linen", tint=1)]
plush += [P("soft", [x, 0.48, 0.02], [0.26, 0.46, 0.88], FAB, CREAM, "linen", tint=0.85) for x in (-0.84, 0.84)]
plush += [P("soft", [x, 0.43, 0.08], [0.47, 0.2, 0.66], FAB, CREAM, "linen", tint=1.12) for x in (-0.47, 0.0, 0.47)]
plush += [P("cushion", [x, 0.72, -0.12], [0.4, 0.36, 0.17], c, CREAM, s, tilt=-14, rot=r) for x, c, s, r in
          [(-0.52, "#d99a32", "knit", 12), (0.05, "#e9dcc0", "floral", -5), (0.55, "#4f7fa8", "plaid", -12)]]
plush += [P("cloth", [0.84, 0.72, 0.05], [0.24, 0.01, 0.6], "#56714a", CREAM)]
plush += legs(1.66, 0.66, 0.12, WOOD_D, 0.07)
add("sofa.plush", "Sofá fofão", "living", 1300, (2, 1), "F6", ["seat.sit", "sofa.nap"], plush,
    [sit(0.52, -0.38, -0.02), sit(0.52, 0.38, -0.02, "sit_2")], amb=3, q=1.35, tags=["seat"])

add("beanbag", "Pufe", "living", 90, (1, 1), "F5", ["seat.sit"],
    [S(0.86, 0.46, [0, 0.22, 0], FAB, tint=1), S(0.6, 0.36, [0, 0.4, -0.16], FAB, tint=1.1), S(0.5, 0.1, [0, 0.45, 0.08], FAB, tint=0.85),
     S(0.05, 0.03, [0, 0.5, 0.06], BRASS), P("book_stack", [0.33, 0, 0.3], [0.2, 0.07, 0.15], seed=13)],
    [sit(0.42, z=0.04)], amb=1, tags=["seat"])

add("shelf.wall", "Prateleira", "living", 75, (1, 1), "W3", ["admire"],
    [B([0.92, 0.045, 0.22], [0, 1.45, -0.38], WOOD, 0.012, tint=1),
     B([0.03, 0.14, 0.16], [-0.34, 1.37, -0.41], WOOD, tint=0.7), B([0.03, 0.14, 0.16], [0.34, 1.37, -0.41], WOOD, tint=0.7),
     P("books", [-0.24, 1.475, -0.38], [0.32, 0.2, 0.14], seed=3), P("frame", [0.08, 1.57, -0.4], [0.14, 0.18, 0.02], BRASS, seed=9),
     P("plant_trailing", [0.33, 1.475, -0.36], [0.3, 0.45, 0.3], "#c8714d")], amb=1, on_wall=True)

tank = [B([0.86, 0.55, 0.44], [0, 0.3, -0.1], WOOD, tint=1), B([0.94, 0.05, 0.5], [0, 0.6, -0.1], WOOD, tint=0.7),
        B([0.82, 0.07, 0.4], [0, 0.66, -0.1], "#d9b97a", 0.02), B([0.82, 0.46, 0.4], [0, 0.9, -0.1], "#7fd0ee66", 0.02),
        B([0.88, 0.06, 0.46], [0, 1.17, -0.1], DARK, 0.02), B([0.6, 0.015, 0.2], [0, 1.135, -0.1], "#fff2c0", 0.005, glow=1.0)]
for x, y, c in [(-0.2, 0.92, "#f08030"), (0.18, 1.0, "#f2c14e"), (0.05, 0.82, "#d9574c")]:
    tank += [S(0.11, 0.07, [x, y, 0.02], c, glow=0.35), B([0.05, 0.07, 0.012], [x - 0.075, y, 0.02], c, 0.004, glow=0.35)]
tank += [C(0.02, 0.24, 0.05, [x, 0.8, -0.2], "#4e8a45") for x in (-0.3, -0.24, 0.3)]
tank += [S(0.1, 0.08, [0.2, 0.72, -0.05], "#8a8f96")]
tank += [B([0.38, 0.4, 0.02], [x, 0.3, 0.13], WOOD, 0.01, tint=1.15) for x in (-0.2, 0.2)]
add("aquarium", "Aquário", "living", 420, (1, 1), "W2", ["pet.fish", "admire"], tank, amb=4)

# ---------------------------------------------------------------- eletrônicos

add("stereo", "Aparelho de som", "electronics", 650, (1, 1), "M3", ["music.listen"],
    [B([0.5, 0.42, 0.4], [0, 0.25, -0.2], WOOD), B([0.42, 0.14, 0.34], [0, 0.55, -0.2], DARK, 0.02, tint=0),
     B([0.3, 0.04, 0.02], [0, 0.58, -0.02], "#6fd6c8", 0.004, glow=0.8), P("record_player", [0, 0.63, -0.22], color="#7a4a2e")] +
    [B([0.22, 0.6, 0.24], [x, 0.32, -0.2], MAC, 0.04, tint=1) for x in (-0.36, 0.36)] +
    [C(0.15, 0.02, 0.15, [x, 0.42, -0.075], DARK) for x in (-0.36, 0.36)] +
    [C(0.07, 0.03, 0.07, [x, 0.22, -0.07], DARK) for x in (-0.36, 0.36)] +
    [B([0.12, 0.12, 0.02], [x, 0.42, -0.07], METAL, 0.06) for x in (-0.36, 0.36)], amb=2, q=1.3)
for part in ITEMS[-1]["parts"]:
    if "size" in part and part.get("shape") != "cylinder" and part["size"] == [0.12, 0.12, 0.02]:
        part["pos"][2] = -0.066
    if part.get("shape") == "cylinder" and part["size"][1] == 0.02:
        part["size"] = [0.15, 0.02, 0.15]

add("videogame", "Videogame", "electronics", 700, (1, 1), "M3", ["game"],
    [B([0.92, 0.4, 0.46], [0, 0.24, -0.18], WOOD), B([0.82, 0.5, 0.06], [0, 0.8, -0.3], DARK, 0.02),
     B([0.74, 0.42, 0.02], [0, 0.8, -0.26], "#6fb6e8", 0.008, glow=0.35), B([0.08, 0.1, 0.05], [0, 0.5, -0.3], DARK),
     B([0.34, 0.09, 0.24], [-0.2, 0.5, -0.1], MAC, 0.02, tint=1), B([0.04, 0.012, 0.02], [-0.32, 0.55, -0.0], "#6fd6c8", 0.003, glow=1.2)] +
    [B([0.19, 0.05, 0.12], [x, 0.47, 0.04], MAC, 0.022, tint=0.85) for x in (0.12, 0.34)] +
    [S(0.035, 0.035, [x + 0.04, 0.505, 0.04], "#d9574c") for x in (0.12, 0.34)] +
    [B([0.4, 0.22, 0.02], [x, 0.24, 0.06], WOOD_D, 0.008) for x in (-0.22, 0.22)] +
    [P("book_stack", [-0.34, 0.44, -0.3], [0.2, 0.08, 0.15], seed=2)])

# ---------------------------------------------------------------- escritório

add("desk", "Escrivaninha", "study", 200, (1, 1), "W4", ["study.homework"],
    [B([0.96, 0.05, 0.6], [0, 0.73, -0.14], WOOD, 0.02, tint=1), B([0.3, 0.2, 0.52], [0.3, 0.6, -0.14], WOOD, tint=0.85),
     B([0.26, 0.08, 0.02], [0.3, 0.64, 0.12], WOOD, 0.008, tint=1.15), S(0.035, 0.035, [0.3, 0.64, 0.145], BRASS)] +
    legs(0.86, 0.48, 0.7, WOOD_D, 0.06, tint=0.7) +
    [P("paper", [-0.08, 0.756, -0.02], rot=10), C(0.1, 0.03, 0.1, [-0.32, 0.77, -0.3], DARK),
     C(0.02, 0.28, 0.02, [-0.32, 0.9, -0.3], DARK), C(0.1, 0.1, 0.17, [-0.3, 1.06, -0.26], GREEN),
     P("book_stack", [0.24, 0.756, -0.26], [0.2, 0.09, 0.15], seed=11), P("mug", [0.36, 0.756, -0.02], color="#4f7fa8")],
    [stand(1, z=0.5)], tags=["surface"])
for part in ITEMS[-1]["parts"]:
    if part.get("prop") == "turned":
        part["pos"][2] -= 0.14

low = [B([1.84, 0.06, 0.4], [0, 0.88, -0.24], WOOD, tint=0.75), B([1.8, 0.04, 0.36], [0, 0.48, -0.24], WOOD, tint=1),
       B([1.8, 0.07, 0.38], [0, 0.07, -0.24], WOOD, tint=0.75), B([1.8, 0.82, 0.03], [0, 0.46, -0.43], WOOD, 0.008, tint=0.85)]
low += [B([0.05, 0.84, 0.38], [x, 0.45, -0.24], WOOD, tint=1) for x in (-0.9, 0.0, 0.9)]
low += [P("books", [x, y, -0.22], [0.76, h, 0.26], seed=i) for i, (x, y, h) in
        enumerate([(-0.45, 0.11, 0.33), (0.45, 0.11, 0.33), (-0.45, 0.5, 0.33), (0.45, 0.5, 0.33)], 2)]
low += [P("plant_fern", [-0.6, 0.91, -0.24], [0.3, 0.26, 0.3], "#c8714d"), P("frame", [0.05, 1.03, -0.3], [0.2, 0.24, 0.02], BRASS, seed=4),
        P("vase", [0.6, 0.91, -0.24], color=BLUE)]
add("bookcase.low", "Estante baixa", "study", 170, (2, 1), "W3", ["bookshelf.read"], low, amb=1)

add("globe", "Globo", "study", 120, (1, 1), "W2", ["admire"],
    [C(0.4, 0.05, 0.46, [0, 0.03, 0], WOOD, tint=0.75), P("turned", [0, 0.05, 0], [0.12, 0.66, 0.12], WOOD, tint=1),
     C(0.3, 0.03, 0.3, [0, 0.72, 0], WOOD, tint=1), S(0.44, 0.44, [0, 1.0, 0], "#4f86a8"),
     S(0.24, 0.2, [0.12, 1.08, 0.08], "#8a9a58"), S(0.2, 0.26, [-0.1, 0.95, 0.12], "#a8a060"), S(0.22, 0.16, [-0.04, 1.1, -0.12], "#8a9a58"),
     C(0.025, 0.56, 0.025, [0, 1.0, -0.0], BRASS), S(0.05, 0.05, [0, 1.29, 0], BRASS)], amb=2)

add("telescope", "Luneta", "study", 800, (1, 1), "M3", ["stargaze"],
    [C(0.02, 1.0, 0.06, [x, 0.48, z], WOOD_D) for x, z in [(-0.16, 0.12), (0.16, 0.12), (0, -0.2)]] +
    [C(0.1, 0.1, 0.12, [0, 1.0, 0], DARK), P("turned", [0, 1.02, 0], [0.06, 0.14, 0.06], BRASS),
     B([0.14, 0.14, 0.62], [0, 1.24, -0.02], MAC, 0.06, tint=1), B([0.17, 0.17, 0.08], [0, 1.24, -0.34], BRASS, 0.07),
     B([0.09, 0.09, 0.12], [0, 1.24, 0.34], DARK, 0.04), B([0.05, 0.05, 0.22], [0.09, 1.34, 0.05], BRASS, 0.02),
     P("paper", [0.22, 0.01, 0.3], rot=30)], amb=2)

# ---------------------------------------------------------------- lazer

cards = [C(0.95, 0.05, 0.95, [0, 0.73, 0], WOOD), C(0.84, 0.012, 0.84, [0, 0.762, 0], FAB, tint=1),
         C(0.14, 0.68, 0.18, [0, 0.36, 0], WOOD_D), C(0.5, 0.05, 0.56, [0, 0.03, 0], WOOD_D)]
cards += [B([0.09, 0.006, 0.13], [x, 0.773, z], "#fdfaf2", 0.004) for x, z in [(-0.2, 0.18), (-0.11, 0.2), (0.16, -0.18), (0.07, -0.2), (0.0, 0.01)]]
cards += [B([0.02, 0.008, 0.02], [x, 0.776, z], "#c8323c", 0.0) for x, z in [(-0.2, 0.18), (0.16, -0.18), (0.0, 0.01)]]
cards += [C(0.07, 0.02, 0.07, [x, 0.78, z], c) for x, z, c in [(0.22, 0.14, "#d9574c"), (0.28, 0.08, "#4f7fa8"), (-0.24, -0.14, "#f2c14e")]]
cards += [P("mug", [0.3, 0.77, -0.1], color=CREAM)]
add("table.cards", "Mesa de cartas", "hobby", 240, (1, 1), "F3", ["game"], cards, tags=["surface"])

foos = [B([1.4, 0.26, 0.74], [0, 0.78, 0], WOOD, tint=1), B([1.3, 0.02, 0.62], [0, 0.915, 0], "#4e8a45", 0.004)]
foos += [B([1.44, 0.08, 0.05], [0, 0.95, z], WOOD, tint=0.75) for z in (-0.36, 0.36)]
foos += [B([0.05, 0.08, 0.72], [x, 0.95, 0], WOOD, tint=0.75) for x in (-0.7, 0.7)]
for i, x in enumerate([-0.48, -0.16, 0.16, 0.48]):
    foos += [B([0.025, 0.025, 0.92], [x, 1.02, 0], METAL, 0.01), B([0.05, 0.05, 0.1], [x, 1.02, 0.47], DARK, 0.02)]
    foos += [B([0.05, 0.14, 0.05], [x, 0.99, z], "#d9574c" if i % 2 == 0 else "#4f7fa8", 0.02) for z in (-0.18, 0.02, 0.2)]
foos += [S(0.06, 0.06, [0.05, 0.955, 0.1], "#fdfaf2")] + legs(1.24, 0.58, 0.68, WOOD_D, 0.1)
add("foosball", "Pebolim", "hobby", 650, (2, 1), "W2", ["game"], foos, [stand(1, -0.3, z=0.75)])

add("sewing", "Máquina de costura", "hobby", 420, (1, 1), "M3", ["game"],
    [B([0.94, 0.06, 0.56], [0, 0.72, -0.16], WOOD, 0.02), B([0.5, 0.07, 0.2], [0, 0.79, -0.2], MAC, 0.025, tint=1),
     B([0.12, 0.26, 0.16], [0.2, 0.93, -0.2], MAC, 0.04, tint=1), B([0.5, 0.11, 0.14], [-0.0, 1.08, -0.2], MAC, 0.045, tint=1),
     B([0.09, 0.16, 0.12], [-0.21, 0.97, -0.2], MAC, 0.03, tint=1), C(0.012, 0.08, 0.012, [-0.21, 0.86, -0.2], METAL),
     C(0.14, 0.03, 0.14, [0.28, 0.98, -0.2], DARK), C(0.05, 0.09, 0.05, [0.05, 1.19, -0.2], "#d9574c"),
     P("cloth", [-0.2, 0.755, 0.0], [0.44, 0.01, 0.24], "#4f7fa8", CREAM), P("basket", [-0.3, 0, -0.2], [0.36, 0.22, 0.3], "#b0794a"),
     P("jars", [0.34, 0.75, -0.02], [0.2, 0.2, 0.1], seed=9)] + legs(0.82, 0.44, 0.69, WOOD_D, 0.06),
    [stand(1, z=0.5)], amb=1)
for part in ITEMS[-1]["parts"]:
    if part.get("prop") == "turned":
        part["pos"][2] -= 0.16

# ---------------------------------------------------------------- exercício

add("bike", "Bicicleta ergométrica", "exercise", 550, (1, 1), "M4", ["exercise"],
    [B([0.14, 0.07, 0.86], [0, 0.05, 0], DARK), B([0.44, 0.07, 0.1], [0, 0.05, -0.38], DARK), B([0.44, 0.07, 0.1], [0, 0.05, 0.38], DARK),
     B([0.1, 0.5, 0.5], [0, 0.34, 0.14], MAC, 0.22, tint=1), B([0.12, 0.14, 0.14], [0, 0.34, 0.14], METAL, 0.06),
     B([0.07, 0.62, 0.08], [0, 0.46, -0.18], MAC, 0.03, tint=0.85), B([0.18, 0.07, 0.28], [0, 0.8, -0.18], DARK, 0.035),
     B([0.07, 0.8, 0.08], [0, 0.55, 0.34], MAC, 0.03, tint=0.85), B([0.46, 0.05, 0.05], [0, 0.98, 0.34], DARK, 0.022),
     B([0.16, 0.1, 0.04], [0, 1.04, 0.3], "#6fd6c8", 0.01, glow=0.4), B([0.36, 0.035, 0.08], [0, 0.3, 0.14], DARK)],
    [{"name": "use", "pos": [0, 0.82, -0.18], "facing": 0, "kind": "sit"}])

add("weights", "Banco de pesos", "exercise", 480, (1, 2), "F3", ["exercise"],
    [B([0.34, 0.11, 1.15], [0, 0.45, 0.2], FAB, 0.05, tint=1), B([0.26, 0.05, 1.05], [0, 0.38, 0.2], DARK)] +
    [B([0.06, 0.38, 0.06], [x, 0.19, z], DARK) for x in (-0.13, 0.13) for z in (-0.25, 0.65)] +
    [B([0.07, 1.05, 0.07], [x, 0.52, -0.42], METAL) for x in (-0.3, 0.3)] +
    [B([0.96, 0.04, 0.04], [0, 1.07, -0.42], METAL, 0.015)] +
    [B([0.07, 0.34, 0.34], [x, 1.07, -0.42], DARK, 0.16) for x in (-0.4, 0.4)] +
    [B([0.06, 0.24, 0.24], [x, 1.07, -0.42], "#c8553d", 0.11) for x in (-0.46, 0.46)] +
    [B([0.3, 0.14, 0.14], [0.28, 0.07, 0.75], DARK, 0.06), B([0.3, 0.14, 0.14], [-0.28, 0.07, 0.6], DARK, 0.06)],
    [{"name": "use", "pos": [0, 0.0, 1.0], "facing": 180, "kind": "stand"}])

add("yoga.mat", "Tapete de ioga", "exercise", 60, (1, 2), "F5", ["stretch"],
    [B([0.66, 0.015, 1.6], [0, 0.01, -0.05], FAB, 0.006, tint=1), B([0.56, 0.004, 1.5], [0, 0.02, -0.05], FAB, 0.0, tint=1.2),
     B([0.66, 0.14, 0.14], [0, 0.07, 0.82], FAB, 0.065, tint=0.85), C(0.08, 0.22, 0.08, [0.38, 0.11, -0.7], BLUE),
     P("cloth", [-0.3, 0.02, -0.75], [0.26, 0.01, 0.3], CREAM, "#d99a32")],
    [{"name": "use", "pos": [0, 0, 0.0], "facing": 0, "kind": "stand"}], blocks=False)

add("punching.bag", "Saco de pancada", "exercise", 220, (1, 1), "F3", ["exercise"],
    [C(0.6, 0.1, 0.7, [0, 0.05, 0], DARK), C(0.08, 0.6, 0.08, [0, 0.4, 0], METAL),
     B([0.42, 0.92, 0.42], [0, 1.15, 0], FAB, 0.2, tint=1), C(0.43, 0.08, 0.43, [0, 1.3, 0], CREAM),
     C(0.43, 0.04, 0.43, [0, 0.9, 0], DARK), C(0.2, 0.06, 0.3, [0, 1.63, 0], DARK),
     B([0.14, 0.16, 0.12], [0.3, 0.14, 0.22], "#c8553d", 0.06), B([0.14, 0.16, 0.12], [0.14, 0.14, 0.34], "#c8553d", 0.06)])

# ---------------------------------------------------------------- música

add("guitar", "Violão no suporte", "music", 260, (1, 1), "W3", ["music.play"],
    [P("guitar", [0, 0.1, -0.05], color=WOOD_L, tint=1), C(0.02, 0.5, 0.02, [0, 0.3, -0.2], DARK),
     B([0.36, 0.03, 0.05], [0, 0.11, 0.0], DARK), B([0.04, 0.03, 0.4], [-0.16, 0.02, -0.05], DARK),
     B([0.04, 0.03, 0.4], [0.16, 0.02, -0.05], DARK), P("paper", [0.22, 0.01, 0.28], rot=-20),
     P("book_stack", [-0.3, 0, 0.25], [0.2, 0.06, 0.15], seed=17)], amb=2)

keys = [B([1.56, 0.11, 0.44], [0, 0.8, -0.12], MAC, 0.03, tint=1), B([1.3, 0.02, 0.2], [0, 0.865, -0.02], "#fdfaf2", 0.004)]
keys += [B([0.032, 0.02, 0.12], [-0.6 + i * 0.085, 0.882, -0.06], DARK, 0.004) for i in range(15) if i % 7 not in (2, 6)]
keys += [B([0.3, 0.06, 0.1], [-0.4, 0.88, -0.26], DARK, 0.015), B([0.1, 0.015, 0.02], [-0.4, 0.915, -0.22], "#6fd6c8", 0.003, glow=1.0)]
keys += [B([0.06, 0.88, 0.06], [x, 0.4, -0.12], DARK) for x in (-0.6, 0.6)] + [B([1.2, 0.05, 0.05], [0, 0.25, -0.12], DARK)]
keys += [P("paper", [0.35, 0.87, -0.25])]
keys[-4]["size"] = [0.06, 0.76, 0.06]
keys[-4]["pos"] = [-0.6, 0.38, -0.12]
keys[-3]["size"] = [0.06, 0.76, 0.06]
keys[-3]["pos"] = [0.6, 0.38, -0.12]
add("keyboard", "Teclado", "music", 580, (2, 1), "M3", ["music.play"], keys, [stand(1, z=0.55)], amb=1)

piano = [B([1.66, 1.16, 0.46], [0, 0.66, -0.22], WOOD, 0.04, tint=1), B([1.74, 0.07, 0.54], [0, 1.27, -0.22], WOOD, tint=0.7),
         B([1.6, 0.1, 0.34], [0, 0.72, 0.14], WOOD, 0.02, tint=1), B([1.42, 0.025, 0.2], [0, 0.782, 0.17], "#fdfaf2", 0.004),
         B([1.7, 0.1, 0.5], [0, 0.07, -0.2], WOOD, tint=0.7), B([0.9, 0.34, 0.02], [0, 1.02, 0.02], WOOD, 0.01, tint=0.85)]
piano += [B([0.032, 0.022, 0.11], [-0.65 + i * 0.08, 0.8, 0.13], DARK, 0.004) for i in range(17) if i % 7 not in (2, 6)]
piano += [B([0.08, 0.66, 0.08], [x, 0.34, 0.26], WOOD, 0.03, tint=0.75) for x in (-0.76, 0.76)]
piano += [B([0.04, 0.03, 0.1], [x, 0.14, 0.08], BRASS) for x in (-0.12, 0.0, 0.12)]
piano += [P("paper", [0, 1.02, 0.05], tilt=90), P("vase", [-0.55, 1.31, -0.22], color=BLUE),
          P("frame", [0.1, 1.43, -0.26], [0.18, 0.22, 0.02], BRASS, seed=6), P("candle", [0.55, 1.31, -0.2])]
add("piano", "Piano", "music", 2600, (2, 1), "W3", ["music.play"], piano, [stand(1, z=0.65)], amb=6, q=1.35)


def drum(x, y, z, d, h, tint=1):
    return [C(d, h, d, [x, y, z], FAB, tint=tint), C(d + 0.02, 0.03, d + 0.02, [x, y + h / 2, z], CREAM),
            C(d + 0.03, 0.025, d + 0.03, [x, y - h / 2, z], METAL)]


drums = drum(0, 0.36, -0.2, 0.66, 0.52) + drum(-0.52, 0.62, 0.15, 0.4, 0.2) + drum(0.55, 0.5, 0.18, 0.46, 0.36) + \
    drum(0.3, 0.86, -0.25, 0.32, 0.2)
drums += [C(0.025, 1.1, 0.025, [x, 0.56, z], METAL) for x, z in [(-0.72, -0.4), (0.72, -0.35)]]
drums += [C(0.46, 0.02, 0.5, [x, y, z], "#d9b15a") for x, y, z in [(-0.66, 1.12, -0.4), (0.66, 1.05, -0.35)]]
drums += [C(0.03, 0.4, 0.03, [x, 0.3, z], METAL) for x, z in [(-0.52, 0.15), (0.55, 0.18)]]
drums += [C(0.34, 0.08, 0.34, [0, 0.45, 0.55], DARK), C(0.04, 0.42, 0.1, [0, 0.21, 0.55], METAL)]
add("drums", "Bateria", "music", 900, (2, 2), "F4", ["music.play"], drums, [stand(2, z=0.9)], amb=1)

pand = [C(0.5, 0.05, 0.56, [0, 0.03, 0], WOOD_D), P("turned", [0, 0.05, 0], [0.07, 0.8, 0.07], WOOD_D)]
for i in range(28):
    a_ = i / 28 * 6.28318
    pand += [B([0.07, 0.07, 0.09], [0.23 * math.cos(a_), 1.08 + 0.23 * math.sin(a_), 0], WOOD, 0.03, tint=1)]
    if i % 5 == 0:
        pand += [B([0.075, 0.075, 0.11], [0.23 * math.cos(a_), 1.08 + 0.23 * math.sin(a_), 0], BRASS, 0.037)]
pand += [B([w, h, 0.05], [0, 1.08, 0], CREAM, 0.02) for w, h in [(0.42, 0.2), (0.2, 0.42), (0.34, 0.34)]]
pand += [P("paper", [0.2, 0.01, 0.3], rot=15)]
add("pandeiro.stand", "Pandeiro no suporte", "music", 90, (1, 1), "W2", ["music.play"], pand, amb=1)

# ---------------------------------------------------------------- crianças

add("toybox", "Baú de brinquedos", "kids", 130, (1, 1), "F5", ["play.kid"],
    [B([0.82, 0.38, 0.48], [0, 0.22, -0.16], FAB, 0.04, tint=1), B([0.86, 0.07, 0.52], [0, 0.44, -0.16], FAB, tint=0.75),
     B([0.82, 0.36, 0.05], [0, 0.66, -0.42], FAB, 0.02, tint=0.85), S(0.26, 0.26, [-0.2, 0.55, -0.14], "#f2c14e"),
     B([0.16, 0.16, 0.16], [0.14, 0.53, -0.18], "#4f7fa8"), S(0.2, 0.22, [0.3, 0.56, -0.1], "#b0794a"),
     S(0.14, 0.14, [0.3, 0.72, -0.1], "#b0794a"), B([0.14, 0.14, 0.14], [-0.22, 0.07, 0.28], "#d9574c"),
     B([0.12, 0.12, 0.12], [0.0, 0.06, 0.34], "#5e9a6e"), S(0.18, 0.18, [0.28, 0.09, 0.3], "#d9574c")], amb=1)

doll = [B([0.74, 0.06, 0.4], [0, 0.42, -0.14], WOOD_L), B([0.68, 0.5, 0.34], [0, 0.72, -0.16], "#f0ddb4", 0.012),
        B([0.3, 0.09, 0.46], [-0.21, 1.04, -0.16], FAB, 0.02, tint=1), B([0.3, 0.09, 0.46], [0.21, 1.04, -0.16], FAB, 0.02, tint=1),
        B([0.34, 0.09, 0.46], [0, 1.12, -0.16], FAB, 0.025, tint=0.85), B([0.07, 0.18, 0.08], [0.24, 1.18, -0.2], WOOD_D),
        B([0.14, 0.24, 0.02], [0, 0.59, 0.015], FAB, 0.02, tint=0.75)]
doll += [B([0.14, 0.13, 0.02], [x, y, 0.015], "#9fd0da", 0.008) for x, y in [(-0.2, 0.62), (0.2, 0.62), (-0.2, 0.84), (0.2, 0.84)]]
doll += legs(0.64, 0.3, 0.4, WOOD_D, 0.06)
for part in doll[-4:]:
    part["pos"][2] -= 0.14
doll += [S(0.1, 0.14, [0.34, 0.07, 0.28], "#d65f8e"), S(0.08, 0.08, [0.34, 0.18, 0.28], "#eab99a")]
add("dollhouse", "Casinha de bonecas", "kids", 280, (1, 1), "F4", ["play.kid"], doll, amb=3)

train = [B([1.7, 0.012, 0.05], [0, 0.012, z], METAL, 0.005) for z in (-0.3, 0.02)]
train += [B([1.7, 0.012, 0.05], [0, 0.012, z], METAL, 0.005) for z in (0.02,)]
train += [B([0.06, 0.008, 0.46], [-0.8 + i * 0.16, 0.006, -0.14], WOOD_D, 0.003) for i in range(11)]
train += [B([0.34, 0.2, 0.24], [-0.45, 0.15, -0.14], FAB, 0.05, tint=1), B([0.16, 0.18, 0.24], [-0.56, 0.32, -0.14], FAB, 0.03, tint=0.8),
          C(0.09, 0.14, 0.07, [-0.34, 0.32, -0.14], DARK)]
train += [B([0.32, 0.14, 0.22], [x, 0.13, -0.14], c, 0.025) for x, c in [(-0.03, "#4f7fa8"), (0.36, "#f2c14e")]]
train += [B([0.1, 0.1, 0.1], [0.34, 0.25, -0.14], "#5e9a6e"), S(0.14, 0.12, [-0.03, 0.26, -0.14], "#d9574c")]
train += [B([0.09, 0.09, 0.3], [x, 0.06, -0.14], DARK, 0.042) for x in (-0.54, -0.36, -0.12, 0.06, 0.28, 0.46)]
train += [P("pine", [0.7, 0, -0.34], [0.2, 0.32, 0.2], "#3f6e3c"), P("pine", [-0.72, 0, 0.28], [0.2, 0.26, 0.2], "#4e8a45")]
add("train.set", "Trenzinho", "kids", 240, (2, 1), "F3", ["play.kid"], train, amb=2)

blocks = [B([0.82, 0.05, 0.62], [0, 0.42, -0.08], FAB, 0.025, tint=1)] + legs(0.7, 0.5, 0.4, WOOD_L, 0.07)
for part in blocks[1:]:
    part["pos"][2] -= 0.08
blocks += [B([s, s, s], [x, 0.445 + s / 2 + y, z - 0.08], c, 0.015) for x, y, z, s, c in
           [(-0.2, 0, 0.0, 0.14, "#d9574c"), (-0.2, 0.14, 0.0, 0.12, "#f2c14e"), (-0.2, 0.26, 0.0, 0.1, "#4f7fa8"),
            (0.08, 0, 0.1, 0.12, "#5e9a6e"), (0.22, 0, -0.1, 0.12, "#8a6bb0"), (0.15, 0.12, -0.1, 0.1, "#d9574c")]]
blocks += [B([0.1, 0.1, 0.1], [0.3, 0.05, 0.3], "#f2c14e", 0.015), B([0.1, 0.1, 0.1], [-0.3, 0.05, 0.34], "#4f7fa8", 0.015)]
add("blocks.table", "Mesinha de blocos", "kids", 110, (1, 1), "F4", ["play.kid"], blocks, amb=1, tags=["surface"])

slide = [B([0.5, 0.06, 0.36], [0, 1.06, -0.45], FAB, 0.02, tint=0.8)]
slide += [B([0.07, 1.34, 0.07], [x, 0.67, z], WOOD) for x in (-0.24, 0.24) for z in (-0.62, -0.3)]
slide += [B([0.46, 0.04, 0.08], [0, y, -0.66 - (1.06 - y) * 0.22], WOOD_L, 0.015) for y in (0.22, 0.44, 0.66, 0.88)]
for i in range(9):
    t = i / 8
    y = 1.02 - 0.9 * (t * t * (3 - 2 * t))
    slide += [B([0.44, 0.07, 0.19], [0, y, -0.24 + i * 0.14], FAB, 0.02, tint=1)]
    slide += [B([0.04, 0.12, 0.19], [x, y + 0.07, -0.24 + i * 0.14], FAB, 0.015, tint=0.75) for x in (-0.23, 0.23)]
slide += [B([0.07, 0.3, 0.07], [x, 0.15, 0.72], WOOD) for x in (-0.18, 0.18)]
add("slide", "Escorregador", "kids", 340, (1, 2), "F4", ["play.kid"], slide, [stand(2, z=1.2)], amb=1)

swing = [B([0.08, 1.86, 0.08], [x, 0.93, z], WOOD) for x in (-0.86, 0.86) for z in (-0.32, 0.32)]
swing += [B([1.86, 0.1, 0.1], [0, 1.86, 0], WOOD_D)] + [B([0.08, 0.08, 0.72], [x, 1.84, 0], WOOD_D) for x in (-0.86, 0.86)]
swing += [C(0.02, 1.34, 0.02, [x, 1.16, 0], DARK) for x in (-0.28, 0.28)]
swing += [B([0.68, 0.07, 0.3], [0, 0.48, 0], FAB, 0.03, tint=1), P("flowers", [-0.86, 0, 0.3], [0.2, 0.2, 0.2], "#f2c14e")]
add("swing", "Balanço", "kids", 300, (2, 1), "F4", ["play.kid"], swing, amb=1)

# ---------------------------------------------------------------- área externa

bench = [B([1.72, 0.05, 0.13], [0, 0.46, z], WOOD, 0.015, tint=1) for z in (-0.12, 0.03, 0.18)]
bench += [B([1.72, 0.12, 0.04], [0, y, -0.24], WOOD, 0.015, tint=1) for y in (0.7, 0.87)]
bench += [B([0.08, 0.95, 0.08], [x, 0.47, -0.25], DARK, 0.03) for x in (-0.82, 0.82)]
bench += [B([0.08, 0.66, 0.08], [x, 0.33, 0.2], DARK, 0.03) for x in (-0.82, 0.82)]
bench += [B([0.09, 0.05, 0.54], [x, 0.66, -0.02], WOOD, 0.02, tint=0.8) for x in (-0.82, 0.82)]
bench += [P("cushion", [-0.55, 0.66, -0.12], [0.36, 0.32, 0.14], "#d99a32", CREAM, "plaid", tilt=-12, rot=14)]
add("bench", "Banco de jardim", "outdoor", 150, (2, 1), "W4", ["seat.sit"], bench,
    [sit(0.5, -0.38, 0.0), sit(0.5, 0.38, 0.0, "sit_2")], amb=1, tags=["seat"])

lounge = [B([0.68, 0.07, 1.2], [0, 0.34, 0.24], WOOD), P("soft", [0, 0.42, 0.24], [0.64, 0.11, 1.18], FAB, CREAM, "stripes", tint=1),
          P("soft", [0, 0.62, -0.55], [0.64, 0.11, 0.62], FAB, CREAM, "stripes", tint=1, tilt=38),
          P("cushion", [0, 0.82, -0.72], [0.46, 0.24, 0.14], CREAM, "#d99a32", "linen", tilt=-55),
          C(0.3, 0.04, 0.3, [0.36, 0.4, 0.66], WOOD_L), C(0.05, 0.38, 0.08, [0.36, 0.2, 0.66], WOOD_D),
          P("mug", [0.36, 0.42, 0.66], color="#4f7fa8")]
lounge += [B([0.07, 0.34, 0.07], [x, 0.17, z], WOOD_D) for x in (-0.3, 0.3) for z in (-0.3, 0.76)]
add("lounger", "Espreguiçadeira", "outdoor", 220, (1, 2), "F5", ["sunbathe", "seat.sit"], lounge,
    [sit(0.47, z=0.05, kind="lie", name="use"), sit(0.47, z=0.0)], amb=1, tags=["seat"])

grill = [B([0.72, 0.34, 0.48], [0, 0.78, -0.1], MAC, 0.16, tint=1), B([0.66, 0.03, 0.42], [0, 0.96, -0.1], DARK, 0.01),
         B([0.56, 0.015, 0.34], [0, 0.978, -0.1], "#e8632a", 0.005, glow=1.1)]
grill += [B([0.6, 0.015, 0.025], [0, 1.0, z], METAL, 0.005) for z in (-0.24, -0.15, -0.06, 0.03)]
grill += [B([0.34, 0.05, 0.07], [x, 1.025, -0.1], c, 0.022) for x, c in [(-0.1, "#8a4a2a")]]
grill += [B([0.05, 0.05, 0.24], [x, 1.03, -0.1], "#a5523a", 0.022) for x in (0.12, 0.2)]
grill += [B([0.05, 0.66, 0.05], [x, 0.33, z], DARK) for x in (-0.28, 0.28) for z in (-0.26, 0.06)]
grill += [B([0.62, 0.03, 0.36], [0, 0.22, -0.1], WOOD_L), B([0.26, 0.05, 0.4], [0.36, 0.88, -0.1], WOOD_L),
          P("plate", [0.36, 0.91, -0.1], seed=1), B([0.3, 0.14, 0.22], [-0.05, 0.31, -0.1], DARK, 0.04)]
add("grill", "Churrasqueira", "outdoor", 600, (1, 1), "M3", ["grill"], grill, amb=1)

umb = [C(1.1, 0.05, 1.1, [0, 0.73, 0], WOOD_L), C(0.07, 2.0, 0.07, [0, 1.0, 0], WOOD_D), C(0.7, 0.06, 0.8, [0, 0.03, 0], WOOD_D),
       P("parasol", [0, 0, 0], [1.9, 2.1, 1.9], FAB, CREAM, tint=1),
       P("plate", [0.3, 0.76, 0.1], seed=1), P("plate", [-0.3, 0.76, -0.1], seed=2), P("mug", [0.1, 0.76, 0.34], color=BLUE),
       P("teapot", [-0.2, 0.76, 0.28], color=CREAM)]
add("umbrella.table", "Mesa com guarda-sol", "outdoor", 330, (2, 2), "F4", ["study.homework"], umb, [stand(2, z=0.85)], amb=2,
    tags=["surface"])

add("flowerbed", "Canteiro de flores", "outdoor", 70, (1, 1), "F4", ["garden", "admire"],
    [B([0.94, 0.16, 0.94], [0, 0.08, 0], WOOD_D), B([0.84, 0.05, 0.84], [0, 0.17, 0], "#5a3a28"),
     P("flowerbed", [0, 0.18, 0], [0.76, 0.3, 0.76], FAB, tint=1.25)], amb=2)

veg = [B([1.9, 0.24, 0.86], [0, 0.12, 0], WOOD, tint=1), B([1.78, 0.05, 0.74], [0, 0.245, 0], "#5a3a28")]
veg += [P("plant_fern", [-0.6 + i * 0.4, 0.26, -0.18], [0.3, 0.26, 0.3], "#5a3a28", seed=i + 1) for i in range(4)]
for i in range(5):
    veg += [S(0.14, 0.12, [-0.68 + i * 0.34, 0.31, 0.18], "#d9574c" if i % 2 else "#e8913a"),
            S(0.16, 0.08, [-0.68 + i * 0.34, 0.37, 0.18], "#4e8a45")]
veg += [B([0.14, 0.1, 0.02], [0.86, 0.42, 0.4], CREAM, 0.008), C(0.02, 0.2, 0.02, [0.86, 0.3, 0.4], WOOD_D)]
add("veg.bed", "Horta", "outdoor", 120, (2, 1), "W2", ["garden"], veg, amb=1)

fount = [C(1.86, 0.3, 1.8, [0, 0.15, 0], CER, tint=1), C(1.66, 0.03, 1.66, [0, 0.31, 0], WATER),
         C(1.9, 0.07, 1.9, [0, 0.3, 0], CER, tint=0.85), C(0.22, 0.7, 0.34, [0, 0.62, 0], CER, tint=1),
         C(0.9, 0.12, 0.4, [0, 0.98, 0], CER, tint=1), C(0.78, 0.02, 0.78, [0, 1.045, 0], WATER),
         C(0.08, 0.34, 0.12, [0, 1.2, 0], CER, tint=0.9), S(0.2, 0.24, [0, 1.44, 0], "#c8ecf4", glow=0.15)]
fount[1], fount[2] = fount[2], fount[1]
fount[1]["size"] = [1.9, 0.07, 1.9]
fount[2]["pos"] = [0, 0.345, 0]
fount += [S(0.09, 0.03, [x, 0.36, z], "#4e8a45") for x, z in [(0.5, 0.3), (-0.45, -0.4), (-0.55, 0.35)]]
fount += [S(0.06, 0.05, [0.5, 0.39, 0.3], "#f4a6b8")]
add("fountain", "Fonte", "outdoor", 850, (2, 2), "C2", ["admire"], fount, [stand(2)], amb=6)

add("pool.float", "Boia de piscina", "outdoor", 45, (1, 1), "F4", ["swim"],
    [S(0.34, 0.2, [0.27 * a, 0.1, 0.27 * b], FAB, tint=1) for a, b in [(1, 0), (-1, 0), (0, 1), (0, -1)]] +
    [S(0.32, 0.2, [0.19 * a, 0.1, 0.19 * b], CREAM) for a, b in [(1, 1), (-1, 1), (1, -1), (-1, -1)]] +
    [S(0.14, 0.14, [0.28, 0.24, 0.0], "#f2c14e"), S(0.09, 0.09, [0.33, 0.33, 0.0], "#f2c14e"),
     B([0.06, 0.025, 0.05], [0.39, 0.32, 0.0], "#e8913a", 0.008)],
    [{"name": "use", "pos": [0, 0, 0.0], "facing": 0, "kind": "stand"}], amb=1, blocks=False)

# ---------------------------------------------------------------- luz

add("lamp.table", "Abajur de mesa com apoio", "lighting", 85, (1, 1), "C4", ["light.toggle"],
    [C(0.46, 0.04, 0.46, [0, 0.58, 0], WOOD_L)] + legs(0.3, 0.3, 0.56, WOOD_D, 0.05) +
    [P("table_lamp", [0, 0.6, 0], color="#f4dfae"), C(0.16, 0.05, 0.12, [0.14, 0.63, 0.1], CER, tint=1),
     S(0.12, 0.14, [0, 0.66, 0], CER, tint=1), P("book_stack", [0, 0.2, 0], [0.2, 0.08, 0.15], seed=14),
     C(0.34, 0.03, 0.34, [0, 0.19, 0], WOOD_L)], amb=2, tags=["light"])

add("lamp.ceiling", "Lustre", "lighting", 140, (1, 1), "M3", ["light.toggle"],
    [C(0.14, 0.04, 0.14, [0, 2.54, 0], MAC, tint=1), P("pendant", [0, 2.52, 0], [0.5, 0.35, 0.5], "#f4dfae"),
     C(0.2, 0.05, 0.14, [0, 2.17, 0], MAC, tint=1)], amb=3, tags=["light"], on_ceiling=True)

add("lamp.wall", "Arandela", "lighting", 55, (1, 1), "M3", ["light.toggle"],
    [B([0.14, 0.22, 0.04], [0, 1.6, -0.47], MAC, 0.02, tint=1), B([0.05, 0.05, 0.14], [0, 1.6, -0.41], MAC, 0.015, tint=1),
     C(0.24, 0.16, 0.12, [0, 1.68, -0.34], "#f4dfae", glow=0.6), C(0.26, 0.025, 0.26, [0, 1.76, -0.34], MAC, tint=0.8)],
    amb=1, tags=["light"], on_wall=True)

add("lamp.garden", "Poste de jardim", "lighting", 110, (1, 1), "M3", ["light.toggle"],
    [C(0.3, 0.12, 0.36, [0, 0.06, 0], MAC, tint=0.7), C(0.07, 1.6, 0.09, [0, 0.9, 0], MAC, tint=1),
     C(0.2, 0.04, 0.14, [0, 1.72, 0], MAC, tint=0.7), S(0.28, 0.3, [0, 1.88, 0], "#ffe6b0", glow=1.0),
     C(0.06, 0.1, 0.34, [0, 2.05, 0], MAC, tint=0.7), P("flowers", [0.18, 0, 0.18], [0.2, 0.2, 0.2], "#f4a6b8")],
    amb=2, tags=["light"])

add("string.lights", "Varal de luzinhas", "lighting", 90, (1, 1), "F3", ["light.toggle"],
    [P("string_lights", [0, 2.0, -0.46], [0.94, 0.14, 0.1], DARK),
     B([0.05, 0.12, 0.03], [-0.46, 2.03, -0.47], FAB, 0.01, tint=1), B([0.05, 0.12, 0.03], [0.46, 2.03, -0.47], FAB, 0.01, tint=1),
     P("frame", [-0.2, 1.68, -0.47], [0.16, 0.2, 0.02], CREAM, seed=2), P("frame", [0.18, 1.62, -0.47], [0.2, 0.15, 0.02], CREAM, seed=7)],
    amb=3, tags=["light"], on_wall=True)

# ---------------------------------------------------------------- decoração

add("clock.wall", "Relógio de parede", "decor", 65, (1, 1), "W3", ["admire"],
    [P("clock", [0, 1.7, -0.47], color=WOOD, tint=1), B([0.05, 0.22, 0.02], [0, 1.43, -0.465], WOOD, 0.008, tint=0.75),
     S(0.09, 0.09, [0, 1.3, -0.45], BRASS)], amb=1, on_wall=True)

add("vase.flowers", "Vaso de flores", "decor", 80, (1, 1), "C4", ["admire"],
    [C(0.46, 0.04, 0.46, [0, 0.56, 0], WOOD_L), C(0.36, 0.03, 0.36, [0, 0.2, 0], WOOD_L)] + legs(0.3, 0.3, 0.55, WOOD_D, 0.05) +
    [C(0.2, 0.3, 0.14, [0, 0.73, 0], CER, tint=1), C(0.13, 0.06, 0.19, [0, 0.9, 0], CER, tint=0.9),
     P("flowers", [0, 0.9, 0], [0.34, 0.3, 0.34], "#d65f8e"), P("flowers", [0.06, 0.86, 0.04], [0.26, 0.26, 0.26], "#f2c14e", seed=5),
     P("book_stack", [0, 0.215, 0], [0.2, 0.07, 0.15], seed=19)], amb=3)

add("filtro.barro", "Filtro de barro", "decor", 120, (1, 1), "1", ["drink"],
    [C(0.46, 0.05, 0.46, [0, 0.7, -0.14], WOOD_L)] + legs(0.34, 0.34, 0.68, WOOD_D, 0.055) +
    [C(0.3, 0.26, 0.26, [0, 0.855, -0.14], "#b8643c"), C(0.33, 0.04, 0.33, [0, 1.0, -0.14], "#9a4e2e"),
     C(0.28, 0.24, 0.3, [0, 1.14, -0.14], "#c87248"), C(0.16, 0.05, 0.3, [0, 1.29, -0.14], "#9a4e2e"),
     S(0.07, 0.06, [0, 1.335, -0.14], "#9a4e2e"), B([0.03, 0.03, 0.08], [0, 0.82, 0.02], METAL, 0.01),
     P("cloth", [0, 0.728, -0.14], [0.4, 0.01, 0.4], CREAM, "#b4604a"), P("mug", [0.16, 0.73, 0.0], color="#b8643c")], amb=2)
for part in ITEMS[-1]["parts"]:
    if part.get("prop") == "turned":
        part["pos"][2] -= 0.14

add("curtain", "Cortina", "decor", 70, (1, 1), "F6", ["tidy"],
    [P("curtain", [0, 2.15, -0.5], [0.76, 1.85, 0.1], FAB, CREAM, "floral", tint=1)], amb=2, on_wall=True)

# ---------------------------------------------------------------- antigos

OLD = {  # id -> (variants, interações a acrescentar, tags, categoria)
    "bed.single": ("F6",), "bed.double": ("F6",), "nightstand.lamp": ("W3", ["light.toggle"]), "bookshelf": ("W4",),
    "crib": ("W3", ["admire"]), "toilet.basic": ("C3",), "shower.basic": ("1",), "sink.basic": ("C3",),
    "fridge.basic": ("M3",), "stove.basic": ("M3",), "counter.basic": ("M5", ["counter.snack"]), "fridge.good": ("M4",),
    "stove.good": ("M4",), "tv.basic": ("W3",), "tv.big": ("W2",), "bathtub": ("C3",), "armchair": ("F6",),
    "radio": ("M4",), "computer": ("W3",), "easel": ("W3",), "treadmill": ("M3", [], None, "exercise"),
    "chess": ("W3",), "lamp.floor": ("F5", ["light.toggle"], None, "lighting"), "plant.tall": ("C3", ["garden"]),
    "plant.pot": ("C4", ["garden"]), "rug.round": ("F5", ["admire"]), "rug.living": ("F5", ["admire"]),
    "painting": ("W3", ["admire"]), "mirror": ("W3", ["mirror.practice"]), "table.small": ("W4",), "chair.wood": ("W5",),
    "sofa.basic": ("F8",), "phone.table": ("M3",), "table.coffee": ("W4", ["tidy"]), "table.side": ("W4", ["music.listen"]),
    "fireplace": ("C3", ["admire"]), "garden.tree": ("1", ["garden"]), "garden.bush": ("1", ["garden"]),
    "garden.flowers": ("F4", ["garden"]), "garden.pond": ("1", ["admire"]), "pool.kids": ("F4",),
    "party.balloons": ("F4", ["admire"]), "party.table": ("F3",), "party.arch": ("1",),
    "pet.bowl": ("F4", ["tidy"]), "pet.bed": ("F4", ["tidy"]), "pet.litter": ("M3", ["tidy"]),
    "pet.ball": ("F5", ["tidy"]), "pet.scratcher": ("F3", ["tidy"]),
}
TINT_PROPS = {"bed.single", "bed.double", "sofa.basic", "armchair", "rug.living", "rug.round", "lamp.floor"}


def patch_old():
    library = {}
    for path in glob.glob(os.path.join(ROOT, "interactions", "*.json")):
        for d in json.load(open(path, encoding="utf-8")):
            library[d["id"]] = d
    for path in glob.glob(os.path.join(ROOT, "objects", "*.json")):
        if path.endswith("catalog.json"):
            continue
        items = json.load(open(path, encoding="utf-8"))
        for d in items:
            key = d["id"][4:]
            if key not in OLD:
                continue
            spec = OLD[key]
            d["variants"] = spec[0]
            for act in (spec[1] if len(spec) > 1 else []):
                ident = "int." + act
                if ident not in d.setdefault("interactions", []):
                    d["interactions"].append(ident)
                names = [s["name"] for s in d.setdefault("slots", [])]
                if not any(n in names for n in library[ident]["slots"]):
                    z = 0.2 if d.get("on_wall") else (0.0 if d.get("blocks") is False else d["footprint"][1] * 0.5 + 0.25)
                    d["slots"].append({"name": "use", "pos": [0, 0, z], "facing": 180, "kind": "stand"})
            if len(spec) > 3:
                d["category"] = spec[3]
            if key in TINT_PROPS:
                main = None
                for part in d["parts"]:
                    if part.get("prop") in ("soft", "rug", "floor_lamp"):
                        main = main or part.get("color")
                        if part.get("color") == main:
                            part["tint"] = 1.0
        with open(path, "w", encoding="utf-8", newline="\n") as out:
            out.write("[\n" + ",\n".join("\t" + json.dumps(d, ensure_ascii=False) for d in items) + "\n]\n")


with open(os.path.join(ROOT, "objects", "catalog.json"), "w", encoding="utf-8", newline="\n") as out:
    out.write("[\n" + ",\n".join("\t" + json.dumps(d, ensure_ascii=False) for d in ITEMS) + "\n]\n")
patch_old()

SHOP = [("Quarto", ["bedroom"]), ("Banheiro", ["bathroom"]), ("Cozinha", ["kitchen", "dining"]), ("Sala", ["living"]),
        ("Eletrônicos", ["electronics"]), ("Escritório", ["study"]), ("Externo", ["outdoor", "garden"]), ("Crianças", ["kids"]),
        ("Lazer", ["hobby"]), ("Exercício", ["exercise"]), ("Música", ["music"]), ("Luz", ["lighting"]),
        ("Decoração", ["decor"]), ("Escadas", ["structure"]), ("Animais", ["pets"]), ("Festa", ["party"])]
json.dump({"id": "config.shop", "tabs": [{"name": n, "categories": c} for n, c in SHOP]},
          open(os.path.join(ROOT, "config", "shop.json"), "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")

shop_cats = {c for _, cats in SHOP for c in cats}
total = models = 0
for path in glob.glob(os.path.join(ROOT, "objects", "*.json")):
    for d in json.load(open(path, encoding="utf-8")):
        if d.get("category") in shop_cats:
            v = d.get("variants", "1")
            models += 1
            total += int(v[1:]) if len(v) > 1 else 1
print("novos:", len(ITEMS), "| modelos na loja:", models, "| itens contando cores:", total)
