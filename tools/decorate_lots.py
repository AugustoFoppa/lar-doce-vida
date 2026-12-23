# Lotes prontos: cores por cômodo e enfeites. Uso: python tools/decorate_lots.py
import json

def D(prop, pos, rot=0, size=None, color="#a87a52", edge=None, **k):
    d = {"prop": prop, "pos": pos, "rot": rot, "size": size or [0.3, 0.3, 0.3], "color": color}
    if edge: d["edge"] = edge
    d.update(k); return d

def save(name, lot):
    keys = list(lot)
    out = ["{"]
    for i, k in enumerate(keys):
        comma = "," if i < len(keys) - 1 else ""
        v = lot[k]
        if isinstance(v, list) and v and isinstance(v[0], dict):
            out.append('\t"%s": [\n' % k + ",\n".join("\t\t" + json.dumps(x, ensure_ascii=False) for x in v) + "\n\t]" + comma)
        else:
            out.append('\t"%s": %s%s' % (k, json.dumps(v, ensure_ascii=False), comma))
    out.append("}")
    open("data/lots/%s.json" % name, "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")

# ---- vitrine: sala 8 x 6 (x 6..14, z 4..10); paredes visíveis: fundo z=4 e esquerda x=6 ----
show = json.load(open("data/lots/showcase.json", encoding="utf-8"))
show["objects"] = [{"def": d, "cell": c, "rot": r} for d, c, r in [
    ("obj.plant.tall", [6, 4], 0), ("obj.sofa.basic", [6, 6], 1), ("obj.rug.living", [8, 6], 1),
    ("obj.table.coffee", [8, 6], 1), ("obj.armchair", [9, 4], 0), ("obj.bookshelf", [11, 4], 0),
    ("obj.bookshelf", [12, 4], 0), ("obj.lamp.floor", [10, 4], 0), ("obj.plant.pot", [13, 4], 0),
    ("obj.painting", [6, 5], 1), ("obj.table.side", [6, 8], 1), ("obj.lamp.floor", [6, 5], 0),
    ("obj.table.small", [11, 7], 0), ("obj.chair.wood", [11, 8], 2), ("obj.chair.wood", [12, 7], 3),
    ("obj.plant.tall", [13, 9], 0)]]
TOP = 2.3
show["decor"] = [
    D("gallery", [6.07, 1.62, 7.0], 90, [1.25, 1, 0.1], "#9c6238", [6, 7, 1], seed=4),
    D("shelf", [6.07, 1.92, 8.45], 90, [1.1, 0.1, 0.2], edge=[6, 8, 1], seed=9),
    D("clock", [6.07, 2.05, 5.5], 90, color="#9c6238", edge=[6, 5, 1]),
    D("frame", [6.07, 1.35, 8.4], 90, [0.42, 0.52, 0.03], "#c9a35a", [6, 8, 1], seed=9),
    D("shelf", [10.0, 1.95, 4.07], 0, [0.9, 0.1, 0.2], edge=[9, 4, 0], seed=2),
    D("frame", [9.45, 1.52, 4.07], 0, [0.44, 0.34, 0.03], "#c9a35a", [9, 4, 0], seed=1),
    D("frame", [10.05, 1.46, 4.07], 0, [0.34, 0.44, 0.03], "#9c6238", [10, 4, 0], seed=2),
    D("frame", [13.45, 1.6, 4.07], 0, [0.5, 0.66, 0.03], "#e9ded0", [13, 4, 0], seed=6),
    D("string_lights", [10.0, 2.52, 4.07], 0, [7.8, 0.22, 0.1], edge=[9, 4, 0]),
    D("string_lights", [6.07, 2.52, 7.0], 90, [5.8, 0.22, 0.1], edge=[6, 7, 1]),
    D("plant_trailing", [10.95, 1.98, 4.16], 0, [0.3, 0.7, 0.3], "#c8714d", [10, 4, 0], seed=12),
    D("pendant", [11.5, 2.9, 7.5], 0, [0.5, 0.75, 0.5], "#f2d9a0"),
    D("rug", [11.8, 0.002, 7.9], 0, [2.2, 0.012, 2.0], "#4f6f72", color2="#e3c48a"),
    D("plant_palm", [6.55, 0, 9.45], 0, [0.8, 1.5, 0.8], "#c8714d", seed=7),
    D("plant_snake", [13.55, 0, 5.3], 0, [0.4, 0.8, 0.4], "#e9dcc0", seed=3),
    D("basket", [7.5, 0, 8.55], 0, [0.46, 0.3, 0.46], "#b0794a"),
    D("guitar", [10.75, 0, 4.3], 0, color="#c08250"),
    D("slippers", [7.35, 0.02, 6.95], 70, color="#8fa596"),
    D("backpack", [13.6, 0, 6.6], -80, color="#4f6f8f"),
    D("book_stack", [9.75, 0, 5.15], 0, [0.2, 0.16, 0.15], seed=33),
    D("cushion", [8.0, 0.09, 8.85], 25, [0.52, 0.5, 0.16], "#d99a32", style="plaid", color2="#8a5a2b"),
]
save("showcase", show)

# ---- casas prontas: cores, pisos e enfeites por cômodo ----
import random

OBJS = {}
import glob
for path in glob.glob("data/objects/*.json"):
    for item in json.load(open(path, encoding="utf-8")):
        OBJS[item["id"]] = item

def wall_edges(lot):
    edges = set()
    for w in lot["walls"]:
        (ax, ay), (bx, by) = w["a"], w["b"]
        if ay == by:
            edges |= {(x, ay, 0) for x in range(min(ax, bx), max(ax, bx))}
        else:
            edges |= {(ax, y, 1) for y in range(min(ay, by), max(ay, by))}
    return edges

def occupied(lot):
    cells = {}
    for o in lot["objects"]:
        d = OBJS[o["def"]]
        fx, fz = d["footprint"]
        if o["rot"] % 2:
            fx, fz = fz, fx
        for dx in range(fx):
            for dz in range(fz):
                if d.get("blocks", not d.get("on_wall")) or d.get("on_wall"):
                    cells[(o["cell"][0] + dx, o["cell"][1] + dz)] = o["def"]
    return cells

TALL = {"obj.bookshelf", "obj.fridge.basic", "obj.fridge.good", "obj.shower.basic", "obj.plant.tall", "obj.painting", "obj.mirror", "obj.tv.basic", "obj.lamp.floor"}

WALL_SETS = {
    "living": ["gallery", "shelf", "frame", "clock", "frame", "shelf", "gallery", "frame"],
    "bedroom": ["frame", "shelf", "gallery", "frame", "shelf", "clock", "frame"],
    "kitchen": ["shelf", "shelf", "clock", "frame", "shelf", "shelf"],
    "bath": ["frame", "shelf", "frame", "shelf"],
    "cafe": ["shelf", "gallery", "frame", "shelf", "clock", "frame", "gallery", "shelf"],
}
FLOOR_SETS = {
    "living": [("plant_palm", [0.7, 1.35, 0.7]), ("basket", [0.42, 0.26, 0.42]), ("book_stack", [0.2, 0.2, 0.15]), ("plant_snake", [0.3, 0.7, 0.3]), ("guitar", None), ("cushion", [0.5, 0.45, 0.16])],
    "bedroom": [("plant_monstera", [0.6, 0.95, 0.6]), ("slippers", None), ("backpack", None), ("basket", [0.42, 0.26, 0.42]), ("book_stack", [0.2, 0.2, 0.15])],
    "kitchen": [("basket", [0.4, 0.28, 0.4]), ("plant_fern", [0.4, 0.3, 0.4])],
    "bath": [("plant_snake", [0.3, 0.7, 0.3]), ("basket", [0.36, 0.3, 0.36])],
    "cafe": [("plant_palm", [0.8, 1.6, 0.8]), ("plant_fig", [0.8, 1.8, 0.8]), ("plant_monstera", [0.7, 1.1, 0.7]), ("basket", [0.4, 0.3, 0.4])],
}
CLOTH = ["#d99a32", "#6f8a5a", "#4f6f8f", "#b4604a", "#8e3b3f"]
TRIMS = ["#9c6238", "#c9a35a", "#e9ded0", "#6f4428"]

def decorate(lot, rooms, seed):
    rnd = random.Random(seed)
    walls = wall_edges(lot)
    openings = {tuple(o["edge"]) for o in lot["openings"]}
    cells = occupied(lot)
    decor = []
    for kind, (x0, z0, w, h) in rooms:
        x1, z1 = x0 + w, z0 + h
        sides = [
            [((x, z0, 0), (x + 0.5, z0 + 0.07), 0, (x, z0)) for x in range(x0, x1)],
            [((x0, z, 1), (x0 + 0.07, z + 0.5), 90, (x0, z)) for z in range(z0, z1)],
            [((x, z1, 0), (x + 0.5, z1 - 0.07), 180, (x, z1 - 1)) for x in range(x0, x1)],
            [((x1, z, 1), (x1 - 0.07, z + 0.5), 270, (x1 - 1, z)) for z in range(z0, z1)],
        ]
        wall_set = WALL_SETS[kind]
        n = rnd.randrange(len(wall_set))
        count = 0
        for side in sides:
            for i, (edge, pos, rot, cell) in enumerate(side):
                if edge not in walls or edge in openings:
                    continue
                under = cells.get(cell, "")
                if under in TALL:
                    continue
                prop = wall_set[n % len(wall_set)]
                n += 1
                e = list(edge)
                seed_i = rnd.randrange(1000)
                if prop == "gallery":
                    decor.append(D("gallery", [pos[0], 1.65, pos[1]], rot, [0.85, 1, 0.1], rnd.choice(TRIMS), e, seed=seed_i))
                elif prop == "shelf":
                    y = 1.45 if under in ("obj.counter.basic",) else 1.75
                    decor.append(D("shelf", [pos[0], y, pos[1]], rot, [0.85, 0.1, 0.2], edge=e, seed=seed_i))
                    if y > 1.6 and under == "" and kind != "bath":
                        decor.append(D("frame", [pos[0], 1.22, pos[1]], rot, [0.36, 0.44, 0.03], rnd.choice(TRIMS), e, seed=seed_i + 1))
                elif prop == "clock":
                    decor.append(D("clock", [pos[0], 1.85, pos[1]], rot, color=rnd.choice(TRIMS), edge=e))
                else:
                    decor.append(D("frame", [pos[0], 1.6, pos[1]], rot, [0.5, 0.62, 0.03], rnd.choice(TRIMS), e, seed=seed_i))
                count += 1
        # Varal de luzes na parede do fundo.
        back = [s for s in sides[0] if s[0] in walls]
        if kind in ("living", "bedroom", "cafe") and len(back) >= 3:
            a, b = back[0][1][0] - 0.5, back[-1][1][0] + 0.5
            decor.append(D("string_lights", [(a + b) / 2, 2.55, z0 + 0.07], 0, [b - a - 0.1, 0.2, 0.1], edge=list(back[len(back) // 2][0])))
        # Coisas no chão, rente às paredes e longe das portas.
        spots = []
        for side in sides:
            for edge, pos, rot, cell in side:
                if edge not in walls or edge in openings or cell in cells:
                    continue
                if any(o in {(cell[0], cell[1], 0), (cell[0], cell[1], 1), (cell[0] + 1, cell[1], 1), (cell[0], cell[1] + 1, 0)} for o in openings if o != edge and o in walls):
                    continue
                px = pos[0] + (0.2 if rot == 90 else -0.2 if rot == 270 else 0)
                pz = pos[1] + (0.2 if rot == 0 else -0.2 if rot == 180 else 0)
                if all(abs(px - s[0]) + abs(pz - s[1]) > 0.8 for s in spots):
                    spots.append((px, pz, rot))
        rnd.shuffle(spots)
        for (px, pz, rot), (prop, size) in zip(spots, FLOOR_SETS[kind]):
            extra = {"seed": rnd.randrange(1000)}
            y = 0.0
            if prop == "cushion":
                y = 0.09
                extra["style"] = "plaid"
            colors = "#c8714d" if prop.startswith("plant") else "#b0794a" if prop == "basket" else "#c08250" if prop == "guitar" else rnd.choice(CLOTH)
            decor.append(D(prop, [round(px, 2), y, round(pz, 2)], rot, size, colors, **extra))
        if kind in ("living", "cafe"):
            decor.append(D("pendant", [x0 + w / 2.0, 2.95, z0 + h / 2.0], 0, [0.5, 0.55, 0.5], "#f2d9a0"))
        if kind == "bedroom":
            decor.append(D("rug", [x0 + w / 2.0, 0.003, z0 + h / 2.0 + 0.3], 0, [1.8, 0.012, 1.2], "#8a4f62", color2="#e3c48a"))
        if kind == "kitchen":
            decor.append(D("rug", [x0 + w / 2.0, 0.003, z0 + h / 2.0], 0, [1.4, 0.012, 0.8], "#56714a", color2="#e9dcc0"))
        if kind == "bath":
            decor.append(D("rug", [x0 + w / 2.0, 0.003, z0 + h / 2.0], 0, [0.8, 0.012, 0.55], "#c9a35a", color2="#f1e6cf"))
    return decor

def repaint(lot, room_paints, floors):
    lot["room_paints"] = [{"rect": r, "paint": p} for r, p in room_paints]
    for f in lot["floors"]:
        key = tuple(f["rect"])
        if key in floors:
            f["floor"] = floors[key]

def apply(name, rooms, paints, floors, seed, extra=None):
    lot = json.load(open("data/lots/%s.json" % name, encoding="utf-8"))
    repaint(lot, paints, floors)
    lot["decor"] = decorate(lot, rooms, seed) + (extra or [])
    save(name, lot)

house_rooms = [("bath", (12, 3, 3, 3)), ("kitchen", (5, 8, 4, 3)), ("bedroom", (5, 3, 7, 5)), ("living", (9, 6, 6, 5))]
house_paint = [([12, 3, 3, 3], "paint.aqua"), ([5, 8, 4, 3], "paint.butter"), ([5, 3, 7, 5], "paint.green_flowers"), ([5, 3, 10, 8], "paint.damask")]
house_floor = {(5, 3, 10, 8): "floor.herringbone", (5, 8, 4, 3): "floor.checker"}
apply("starter", house_rooms, house_paint, house_floor, 3)
apply("jasmine", house_rooms, [([12, 3, 3, 3], "paint.aqua"), ([5, 8, 4, 3], "paint.butter"), ([5, 3, 7, 5], "paint.blue_dots"), ([5, 3, 10, 8], "paint.terracotta")], house_floor, 5)
apply("sunflower", [("bath", (13, 2, 4, 5)), ("bath", (14, 9, 3, 3)), ("kitchen", (3, 7, 5, 5)), ("bedroom", (3, 2, 5, 5)), ("bedroom", (8, 2, 5, 5)), ("living", (8, 7, 6, 5))],
      [([13, 2, 4, 5], "paint.aqua"), ([14, 9, 3, 3], "paint.aqua"), ([3, 7, 5, 5], "paint.butter"), ([3, 2, 5, 5], "paint.green_flowers"), ([8, 2, 5, 5], "paint.blue_dots"), ([3, 2, 14, 10], "paint.damask")],
      {(3, 2, 14, 10): "floor.herringbone", (3, 7, 5, 5): "floor.checker"}, 11)
apply("neighbor", [("kitchen", (16, 4, 4, 4)), ("living", (8, 4, 8, 9)), ("living", (16, 8, 4, 5))],
      [([16, 4, 4, 4], "paint.butter"), ([8, 4, 12, 9], "paint.stripes")], {(8, 4, 12, 9): "floor.herringbone", (16, 4, 4, 4): "floor.checker"}, 17,
      [D("rug", [10.9, 0.003, 9.6], 0, [2.6, 0.012, 1.8], "#9a4a3c", color2="#e3c48a")])

cafe_extra = [D("rug", [6.5, 0.003, 8.5], 0, [2.6, 0.012, 1.9], "#4f6f72", color2="#e3c48a"), D("rug", [13.5, 0.003, 8.5], 0, [2.6, 0.012, 1.9], "#9a4a3c", color2="#e3c48a")]
for x in (6.0, 9.0, 11.5, 14.0):
    cafe_extra.append(D("pendant", [x, 2.95, 7.0], 0, [0.5, 0.45, 0.5], "#f2d9a0"))
apply("cafe", [("cafe", (4, 4, 12, 8))], [([4, 4, 12, 8], "paint.wine")], {(4, 4, 12, 8): "floor.herringbone"}, 23, cafe_extra)

# ---- café: fachada com toldo, mesas com guarda-sol e placa; praça: jardim ----
cafe = json.load(open("data/lots/cafe.json", encoding="utf-8"))
front = [D("awning", [10.0, 2.62, 12.08], 0, [2.4, 0.4, 0.85], "#56714a", [9, 12, 0], color2="#e9dcc0"),
    D("awning", [6.5, 2.62, 12.08], 0, [1.3, 0.35, 0.7], "#56714a", [6, 12, 0], color2="#e9dcc0"),
    D("awning", [13.5, 2.62, 12.08], 0, [1.3, 0.35, 0.7], "#56714a", [13, 12, 0], color2="#e9dcc0"),
    D("parasol", [6.5, 0, 14.5], 0, color="#b4483c", color2="#e9dcc0"),
    D("parasol", [13.5, 0, 14.5], 0, color="#b4483c", color2="#e9dcc0"),
    D("sandwich_board", [11.3, 0, 12.9], -20, color="#9c6238"),
    D("string_lights", [10.0, 2.45, 16.9], 0, [11.6, 0.3, 0.1])]
for x, z in [(4.3, 12.5), (8.6, 12.45), (11.4, 12.45), (15.7, 12.5), (4.3, 16.6), (15.7, 16.6)]:
    front.append(D("plant_palm" if x in (4.3, 15.7) else "bush", [x, 0, z], 0, [0.7, 1.2, 0.7] if x in (4.3, 15.7) else [0.6, 0.5, 0.6], "#c8714d" if x in (4.3, 15.7) else "#4E8A45", seed=int(x + z)))
for x in (5.5, 7.5, 12.5, 14.5):
    front.append(D("flowerbed", [x, 0, 17.3], 0, [1.6, 0.2, 0.5], "#d9574c", seed=int(x)))
cafe["decor"] += front
save("cafe", cafe)

park = json.load(open("data/lots/park.json", encoding="utf-8"))
rnd = random.Random(5)
decor = []
for x in (12.6, 17.4):
    for z in (2.0, 5.0, 8.0, 22.0, 25.0, 28.0):
        decor.append(D("flowerbed", [x, 0, z], 0, [0.8, 0.2, 2.2], rnd.choice(["#d9574c", "#c8607a", "#e2a13c"]), seed=rnd.randrange(999)))
for z in (12.4, 17.6):
    for x in (2.0, 5.0, 8.0, 22.0, 25.0, 28.0):
        decor.append(D("bush", [x, 0, z], rnd.randrange(360), [1.0, 0.8, 1.0], "#4E8A45", seed=rnd.randrange(999)))
for x, z in [(10.0, 7.0), (20.5, 9.0), (8.5, 21.0), (21.0, 22.0), (2.0, 9.0), (27.0, 10.0), (3.0, 20.0), (27.5, 21.0), (11.0, 27.0), (19.0, 2.0)]:
    decor.append(D("tree", [x, 0, z], rnd.randrange(360), [2.4, 3.3, 2.4], rnd.choice(["#4E8A45", "#3F6E3C", "#5c8f3f"]), seed=rnd.randrange(999)))
for x, z in [(10.4, 10.4), (19.6, 10.4), (10.4, 19.6), (19.6, 19.6)]:
    decor.append(D("flowerbed", [x, 0, z], 45, [1.2, 0.2, 1.2], "#b45a8a", seed=int(x * z)))
for x in (-0.0,):
    decor.append(D("string_lights", [15.0, 2.7, 10.6], 0, [8.0, 0.4, 0.1]))
    decor.append(D("string_lights", [15.0, 2.7, 19.4], 0, [8.0, 0.4, 0.1]))
park["decor"] = decor
save("park", park)
