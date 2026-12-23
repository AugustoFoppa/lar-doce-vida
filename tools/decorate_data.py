# Reescreve as "parts" dos móveis principais e a decoração dos lotes prontos.
# Uso: python tools/decorate_data.py   (rode na raiz do projeto)
import json, glob, collections

def B(size, pos, color, rnd=0.015, **k):
    d = {"size": size, "pos": pos, "color": color, "round": rnd}; d.update(k); return d
def C(size, pos, color, **k):
    d = {"shape": "cylinder", "size": size, "pos": pos, "color": color}; d.update(k); return d
def P(prop, pos, size=None, color="#a87a52", **k):
    d = {"prop": prop, "pos": pos, "size": size or [0.3, 0.3, 0.3], "color": color}; d.update(k); return d

WOOD, DARK, MID = "#9c6238", "#6f4428", "#b0794a"

def legs(x, z, h, color=DARK, r=0.07):
    return [P("turned", [sx * x, 0, sz * z], [r, h, r], color) for sx in (-1, 1) for sz in (-1, 1)]

def sofa(width, color, style, c2):
    seats = 2
    half = width / 2
    parts = [P("soft", [0, 0.24, 0.01], [width, 0.24, 0.8], color, style=style, color2=c2),
             P("soft", [0, 0.64, -0.31], [width - 0.16, 0.62, 0.22], color, style=style, color2=c2)]
    for s in (-1, 1):
        parts.append(P("soft", [s * (half - 0.09), 0.45, 0.02], [0.22, 0.36, 0.82], color, style=style, color2=c2))
        parts.append(P("soft", [s * (half - 0.22) / 2, 0.39, 0.07], [half - 0.22, 0.17, 0.62], color, style=style, color2=c2))
    return parts + legs(half - 0.1, 0.32, 0.13)

objects = {}
objects["obj.sofa.basic"] = sofa(1.86, "#8e3b3f", "linen", "#f1e6cf") + [
    P("cushion", [-0.55, 0.66, -0.13], [0.4, 0.34, 0.16], "#d8b36a", style="stripes", color2="#f1e6cf", tilt=-14, rot=12),
    P("cushion", [0.56, 0.65, -0.13], [0.38, 0.32, 0.16], "#6f8a5a", style="linen", tilt=-14, rot=-14),
    P("cushion", [0.28, 0.63, -0.17], [0.3, 0.28, 0.13], "#e9dcc0", style="floral", color2="#b4604a", tilt=-12, rot=8)]
objects["obj.armchair"] = [
    P("soft", [0, 0.25, 0.0], [0.78, 0.25, 0.74], "#56714a", style="plaid", color2="#e9dcc0"),
    P("soft", [0, 0.7, -0.29], [0.66, 0.7, 0.2], "#56714a", style="plaid", color2="#e9dcc0"),
    P("soft", [-0.34, 0.47, 0.02], [0.17, 0.3, 0.74], "#56714a", style="plaid", color2="#e9dcc0"),
    P("soft", [0.34, 0.47, 0.02], [0.17, 0.3, 0.74], "#56714a", style="plaid", color2="#e9dcc0"),
    P("soft", [0, 0.39, 0.07], [0.52, 0.16, 0.56], "#56714a", style="plaid", color2="#e9dcc0"),
    P("cushion", [-0.06, 0.62, -0.15], [0.32, 0.28, 0.13], "#d99a32", style="knit", tilt=-14, rot=9)] + legs(0.3, 0.28, 0.13)

objects["obj.chair.wood"] = [
    B([0.46, 0.055, 0.44], [0, 0.43, 0], MID, 0.025),
    P("cushion", [0, 0.475, 0.01], [0.38, 0.38, 0.06], "#b4604a", style="ticking", color2="#e9dcc0", tilt=90),
    B([0.46, 0.09, 0.05], [0, 0.99, -0.21], MID, 0.02),
    B([0.42, 0.05, 0.035], [0, 0.7, -0.21], MID, 0.012)] + \
    [B([0.028, 0.29, 0.022], [x, 0.84, -0.21], MID, 0.008) for x in (-0.1, 0, 0.1)] + \
    [B([0.045, 0.6, 0.045], [s * 0.2, 0.73, -0.2], WOOD, 0.02) for s in (-1, 1)] + legs(0.18, 0.17, 0.41, WOOD, 0.055)

objects["obj.table.small"] = [
    B([0.94, 0.05, 0.94], [0, 0.73, 0], "#a86c3e", 0.02),
    B([0.84, 0.07, 0.84], [0, 0.68, 0], DARK, 0.012)] + legs(0.37, 0.37, 0.68, DARK, 0.08) + [
    P("cloth", [0, 0.756, 0], [0.34, 0.01, 0.9], "#56714a", color2="#e9dcc0"),
    P("plate", [0.26, 0.756, 0.06], seed=0), P("mug", [0.28, 0.756, -0.2], color="#4f7fa8"),
    P("plate", [-0.26, 0.756, -0.04], seed=1), P("vase", [0, 0.762, -0.12], color="#4f7fa8"),
    P("teapot", [-0.05, 0.762, 0.24], color="#e9dcc0", rot=30)]

def bookcase():
    parts = [B([0.98, 1.98, 0.05], [0, 0.99, -0.42], DARK, 0.008),
             B([0.05, 1.98, 0.34], [-0.475, 0.99, -0.25], WOOD), B([0.05, 1.98, 0.34], [0.475, 0.99, -0.25], WOOD),
             B([1.02, 0.07, 0.4], [0, 2.0, -0.24], WOOD, 0.025), B([1.0, 0.12, 0.37], [0, 0.06, -0.25], DARK, 0.012)]
    for i, y in enumerate([0.12, 0.52, 0.98, 1.44]):
        parts.append(B([0.92, 0.035, 0.33], [0, y, -0.25], WOOD, 0.008))
    rows = [(0.138, 0.9, 0, 3), (0.538, 0.58, -0.16, 11), (0.998, 0.9, 0, 23), (1.458, 0.6, 0.15, 37)]
    for y, w, x, seed in rows:
        parts.append(P("books", [x, y, -0.22], [w, 0.33, 0.2], seed=seed))
    parts += [P("succulent", [0.3, 0.538, -0.2], color="#c8714d"),
              P("frame", [-0.31, 1.58, -0.3], [0.2, 0.24, 0.03], "#c9a35a", seed=7, tilt=-8),
              P("vase", [-0.25, 2.035, -0.24], color="#4f7fa8"),
              P("plant_trailing", [0.28, 2.035, -0.2], [0.3, 0.8, 0.3], "#c8714d", seed=5),
              P("book_stack", [0.02, 2.035, -0.24], [0.2, 0.09, 0.15], seed=4)]
    return parts
objects["obj.bookshelf"] = bookcase()

objects["obj.lamp.floor"] = [P("floor_lamp", [0, 0, 0], [0.45, 1.65, 0.45], "#f2d9a0")]
objects["obj.plant.tall"] = [P("plant_fig", [0, 0, 0], [0.8, 1.85, 0.8], "#c8714d", seed=2)]
objects["obj.plant.pot"] = [P("plant_monstera", [0, 0, 0], [0.7, 1.05, 0.7], "#4f7fa8", seed=3)]
objects["obj.rug.living"] = [P("rug", [0, 0.002, 0], [2.3, 0.012, 1.55], "#9a4a3c", color2="#e3c48a")]
objects["obj.rug.round"] = [P("rug", [0, 0.002, 0], [1.5, 0.012, 1.5], "#4f6f72", color2="#e3c48a")]
objects["obj.painting"] = [P("frame", [0, 1.55, -0.44], [0.72, 0.56, 0.04], "#9c6238", seed=3)]

def nightstand():
    return [B([0.55, 0.46, 0.46], [0, 0.27, -0.16], WOOD, 0.02), B([0.6, 0.04, 0.5], [0, 0.52, -0.16], MID, 0.015),
            B([0.45, 0.16, 0.02], [0, 0.36, 0.08], MID, 0.008), B([0.1, 0.025, 0.03], [0, 0.36, 0.1], "#c9a35a", 0.01),
            P("book_stack", [-0.02, 0.12, -0.14], [0.2, 0.07, 0.15], seed=8),
            P("table_lamp", [-0.1, 0.54, -0.18], [0.3, 0.42, 0.3], "#f2d9a0"),
            P("mug", [0.17, 0.54, -0.04], color="#b4604a")] + legs(0.23, 0.18, 0.05, DARK, 0.06)
objects["obj.nightstand.lamp"] = nightstand()

def bed(width, color, style, c2):
    half = width / 2
    parts = [B([width + 0.04, 0.2, 1.98], [0, 0.22, 0], WOOD, 0.03),
             B([width, 0.18, 1.9], [0, 0.4, 0.01], "#f1e9da", 0.08),
             B([width + 0.06, 0.5, 0.09], [0, 0.75, -0.96], WOOD, 0.04),
             B([width + 0.1, 0.07, 0.13], [0, 1.02, -0.96], DARK, 0.03),
             P("soft", [0, 0.5, 0.34], [width + 0.05, 0.12, 1.26], color, style=style, color2=c2),
             B([width + 0.07, 0.04, 0.2], [0, 0.565, -0.22], "#f4ecdc", 0.018),
             P("soft", [0, 0.565, 0.72], [width + 0.09, 0.06, 0.36], "#d99a32", style="knit")]
    for x in ([0] if width < 1.2 else [-0.38, 0.38]):
        parts.append(P("cushion", [x, 0.58, -0.66], [0.6, 0.38, 0.2], "#f4ecdc", style="ticking", color2="#8fa596", tilt=-78))
    for s in (-1, 1):
        parts.append(P("turned", [s * (half - 0.02), 0, -0.93], [0.11, 1.12, 0.11], DARK))
        parts.append(P("turned", [s * (half - 0.02), 0, 0.93], [0.11, 0.55, 0.11], DARK))
    return parts
objects["obj.bed.single"] = bed(0.9, "#4f6f8f", "floral", "#e9dcc0")
objects["obj.bed.double"] = bed(1.56, "#8e3b3f", "floral", "#e9dcc0")

# extras acrescentados (só somam às parts que já existem)
extra = {
 "obj.fridge.basic": [P("frame", [-0.18, 1.48, 0.245], [0.16, 0.2, 0.02], "#e9ded0", seed=5), P("succulent", [0.15, 1.78, -0.1], color="#c8714d"), P("jars", [-0.15, 1.775, -0.15], [0.3, 0.2, 0.1], seed=2)],
 "obj.fridge.good": [P("frame", [-0.18, 1.42, 0.245], [0.18, 0.22, 0.02], "#e9ded0", seed=8), P("basket", [0, 1.78, -0.1], [0.4, 0.16, 0.3], "#b0794a")],
 "obj.counter.basic": [P("jars", [0.0, 0.94, -0.3], [0.6, 0.2, 0.1], seed=3), P("plant_fern", [0.33, 0.94, -0.05], [0.3, 0.22, 0.3], "#c8714d"), P("cloth", [-0.2, 0.94, 0.08], [0.24, 0.01, 0.2], "#b4604a", color2="#e9dcc0")],
 "obj.tv.basic": [P("succulent", [0.66, 0.46, -0.02], color="#c8714d"), P("book_stack", [-0.62, 0.46, -0.02], [0.2, 0.1, 0.15], seed=12), P("candle", [0.45, 0.46, 0.04])],
 "obj.tv.big": [P("plant_fern", [0.66, 0.46, -0.05], [0.3, 0.24, 0.3], "#c8714d"), P("book_stack", [-0.62, 0.46, -0.02], [0.2, 0.1, 0.15], seed=12)],
 "obj.sink.basic": [P("mug", [0.22, 0.9, -0.2], color="#4f7fa8"), P("succulent", [-0.22, 0.9, -0.2], color="#e9dcc0")],
 "obj.phone.table": [P("book_stack", [0.12, 0.75, -0.26], [0.2, 0.06, 0.15], seed=9)],
}

def dump(path, items):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("[\n" + ",\n".join("\t" + json.dumps(i, ensure_ascii=False) for i in items) + "\n]\n")

NEW = [
 {"id": "obj.table.coffee", "display_name": "Mesa de centro", "category": "living", "ambience": 2, "price": 140, "footprint": [1, 1],
  "tags": ["surface"], "parts": [B([1.0, 0.05, 0.62], [0, 0.4, 0], "#a86c3e", 0.03), B([0.84, 0.025, 0.46], [0, 0.16, 0], WOOD, 0.01)]
  + legs(0.4, 0.22, 0.38, DARK, 0.065) + [P("book_stack", [-0.26, 0.426, -0.08], [0.2, 0.08, 0.15], seed=6), P("teapot", [0.08, 0.426, -0.06], color="#4f7fa8", rot=-20),
  P("mug", [0.28, 0.426, 0.1], color="#e9dcc0"), P("paper", [-0.05, 0.426, 0.14]), P("plate", [0.3, 0.426, -0.14], seed=2),
  P("book_stack", [0.1, 0.174, 0], [0.2, 0.1, 0.15], seed=21), P("basket", [-0.22, 0.174, 0], [0.3, 0.1, 0.25], "#b0794a")]},
 {"id": "obj.table.side", "display_name": "Aparador com vitrola", "category": "living", "ambience": 2, "price": 220, "footprint": [1, 1],
  "tags": ["surface"], "parts": [B([0.8, 0.42, 0.42], [0, 0.36, -0.18], WOOD, 0.02), B([0.86, 0.04, 0.46], [0, 0.59, -0.18], MID, 0.015),
  B([0.02, 0.34, 0.02], [0, 0.36, 0.035], DARK, 0.005)] + legs(0.34, 0.15, 0.16, DARK, 0.06)
  + [P("record_player", [-0.14, 0.61, -0.18], color="#7a4a2e"), P("plant_fern", [0.28, 0.61, -0.2], [0.3, 0.24, 0.3], "#e9dcc0"),
     P("book_stack", [0.25, 0.61, -0.02], [0.2, 0.05, 0.15], seed=15)]},
]

for path in glob.glob("data/objects/*.json"):
    items = json.load(open(path, encoding="utf-8"))
    for it in items:
        oid = it["id"]
        if oid in objects:
            it["parts"] = objects[oid]
        elif oid in extra:
            it["parts"] = [p for p in it["parts"] if "prop" not in p] + extra[oid]
    if path.endswith("living.json"):
        ids = {i["id"] for i in items}
        for n in NEW:
            if n["id"] in ids:
                items = [n if i["id"] == n["id"] else i for i in items]
            else:
                items.append(n)
    dump(path, items)
