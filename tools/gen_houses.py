# Casas prontas da V4 (data/lots). Uso: python tools/gen_houses.py
# Também põe cadeiras à mesa nas casas antigas. Os enfeites vêm de decorate_lots.py.
import json

_src = open("tools/decorate_lots.py", encoding="utf-8").read()
exec(_src[:_src.index("# ---- vitrine")])
exec(_src[_src.index("import random"):_src.index("house_rooms =")])

DOOR, FRONT, GLASS = "opening.door_wood", "opening.door_green", "opening.door_glass"
SMALL, LARGE, ROUND, TILT = "opening.window_small", "opening.window_large", "opening.window_round", "opening.window_tilt"
VG, VB, VR = "opening.window_shutter_green", "opening.window_shutter_blue", "opening.window_shutter_red"


class House:
    def __init__(self, key, name, price, choice, size, desc, facade, roof):
        self.d = {"id": "lot." + key, "name": name, "choice": choice, "price": price, "description": desc,
                  "size": list(size), "neighborhood": {"type": "house", "land": 4000}, "facade": facade,
                  "roof": {"type": roof[0], "color": roof[1]}, "room_paints": [], "floors": [], "walls": [],
                  "openings": [], "objects": [], "fences": []}
        self.key, self.up = key, size[1] + 2
        self.decor_rooms, self.extra = [], []

    def y(self, level):
        return level * self.up

    def floor(self, rect, floor, level=0):
        x, z, w, h = rect
        self.d["floors"].append({"rect": [x, z + self.y(level), w, h], "floor": floor})

    def room(self, rect, paint, floor=None, kind=None, level=0):
        x, z, w, h = rect
        z += self.y(level)
        self.d["room_paints"].insert(0 if w * h < 40 else len(self.d["room_paints"]), {"rect": [x, z, w, h], "paint": paint})
        if floor:
            self.floor(rect, floor, level)
        if kind:
            self.decor_rooms.append((kind, (x, z, w, h)))

    def wall(self, a, b, level=0):
        self.d["walls"].append({"a": [a[0], a[1] + self.y(level)], "b": [b[0], b[1] + self.y(level)]})

    def box(self, x0, z0, x1, z1, level=0):
        for a, b in [((x0, z0), (x1, z0)), ((x0, z0), (x0, z1)), ((x1, z0), (x1, z1)), ((x0, z1), (x1, z1))]:
            self.wall(a, b, level)

    def open(self, x, z, axis, what, level=0):
        self.d["openings"].append({"edge": [x, z + self.y(level), axis], "def": what})

    def put(self, obj, x, z, rot=0, level=0, color=0):
        item = {"def": "obj." + obj, "cell": [x, z + self.y(level)], "rot": rot}
        if color:
            item["color"] = color
        self.d["objects"].append(item)

    def table(self, x, z, seats, chair="chair.cushion", level=0):
        """Mesa da família em (x, z)-(x+1, z) com cadeiras dos dois lados e, se preciso, nas pontas."""
        self.put("table.family", x, z, 0, level)
        spots = [(x, z - 1, 0), (x + 1, z - 1, 0), (x, z + 1, 2), (x + 1, z + 1, 2), (x - 1, z, 1), (x + 2, z, 3)]
        for cx, cz, rot in spots[:seats]:
            self.put(chair, cx, cz, rot, level)

    def fence(self, a, b, style, gate=None):
        (ax, az), (bx, bz) = a, b
        edges = [(x, az, 0) for x in range(ax, bx)] if az == bz else [(ax, z, 1) for z in range(az, bz)]
        for e in edges:
            self.d["fences"].append({"edge": list(e), "def": "gate" if e == gate else style})

    def plant(self, obj, spots):
        for x, z in spots:
            self.put(obj, x, z)

    def save(self):
        self.d["decor"] = decorate(self.d, self.decor_rooms, len(self.key) * 7) + self.extra
        save(self.key, self.d)


# ---------------- Casinha da Amora ----------------
h = House("small", "Casinha da Amora", 14500, 0, (20, 15), "Pequena e cheia de flor: um quarto, banheiro e sala com cozinha.",
          "paint.facade_coral", ("gable", "wine"))
h.floor((9, 11, 3, 1), "floor.caquinho"); h.floor((10, 12, 1, 3), "floor.path")
h.floor((6, 3, 8, 8), "floor.parquet")
h.room((6, 3, 8, 8), "paint.damask")
h.room((6, 7, 4, 4), "paint.butter", "floor.checker", "kitchen")
h.room((6, 3, 5, 4), "paint.pink_dots", None, "bedroom")
h.room((11, 3, 3, 4), "paint.mosaic_green", "floor.tile_blue", "bath")
h.decor_rooms.append(("living", (10, 7, 4, 4)))
h.box(6, 3, 14, 11); h.wall((6, 7), (14, 7)); h.wall((11, 3), (11, 7))
h.open(10, 11, 0, "opening.door_red"); h.open(9, 7, 0, DOOR); h.open(12, 7, 0, DOOR)
h.open(9, 3, 0, VG); h.open(12, 3, 0, TILT); h.open(6, 5, 1, SMALL); h.open(7, 11, 0, VG); h.open(12, 11, 0, VG)
h.open(6, 9, 1, SMALL); h.open(14, 9, 1, ROUND)
h.put("bed.double", 7, 3); h.put("nightstand.lamp", 6, 3); h.put("wardrobe", 10, 4, 3); h.put("rug.round", 8, 5)
h.put("shower.basic", 11, 3); h.put("toilet.basic", 13, 3); h.put("sink.basic", 13, 5, 3)
h.put("fridge.basic", 6, 7); h.put("stove.basic", 7, 7); h.put("sink.kitchen", 8, 7); h.put("counter.basic", 6, 10, 1)
h.put("table.small", 8, 9); h.put("chair.cushion", 9, 9, 3); h.put("chair.cushion", 8, 10, 2)
h.put("sofa.basic", 13, 8, 3, color=2); h.put("tv.basic", 10, 8, 1); h.put("rug.living", 11, 8, 1)
h.put("bookshelf", 13, 7); h.put("lamp.floor", 13, 10); h.put("plant.tall", 6, 9)
h.fence((3, 14), (17, 14), "fence", (10, 14, 0))
h.fence((3, 1), (17, 1), "hedge"); h.fence((3, 1), (3, 14), "hedge"); h.fence((17, 1), (17, 14), "hedge")
h.plant("garden.roses", [(6, 11), (7, 11), (13, 11)]); h.plant("garden.hydrangea", [(5, 11), (14, 11)])
h.plant("garden.ipe_pink", [(15, 4)]); h.plant("garden.mango", [(4, 3)]); h.plant("garden.lavender", [(8, 12), (12, 12)])
h.plant("veg.bed", [(4, 8)]); h.put("bench", 4, 12, 0); h.put("lamp.garden", 9, 12)
h.save()

# ---------------- Sobrado dos Ipês ----------------
h = House("medium", "Sobrado dos Ipês", 23500, 2, (30, 20), "Dois andares, dois quartos e um quintal com ipês.",
          "paint.facade_mustard", ("hip", "clay"))
h.floor((8, 12, 10, 2), "floor.deck"); h.floor((12, 14, 1, 6), "floor.path")
h.floor((8, 3, 10, 9), "floor.herringbone")
h.room((8, 3, 10, 9), "paint.damask")
h.room((13, 6, 5, 6), "paint.butter", "floor.hydraulic", "kitchen")
h.room((15, 3, 3, 3), "paint.mosaic_coral", "floor.tile_cream", "bath")
h.decor_rooms.append(("living", (8, 3, 5, 9)))
h.box(8, 3, 18, 12); h.wall((15, 3), (15, 6)); h.wall((15, 6), (18, 6))
h.open(12, 12, 0, "opening.door_blue"); h.open(15, 4, 1, DOOR)
for x, what in [(9, VB), (15, VB)]:
    h.open(x, 12, 0, what)
h.open(11, 3, 0, LARGE); h.open(14, 3, 0, SMALL); h.open(16, 3, 0, TILT); h.open(8, 10, 1, SMALL); h.open(18, 10, 1, VB)
h.put("stairs", 9, 4)
h.put("shower.basic", 17, 3); h.put("toilet.basic", 16, 3); h.put("sink.basic", 17, 5, 3)
h.put("fridge.basic", 17, 6, 3); h.put("stove.basic", 17, 7, 3); h.put("counter.basic", 17, 8, 3); h.put("sink.kitchen", 17, 9, 3)
h.table(13, 9, 4)
h.put("sofa.plush", 10, 11, 2); h.put("tv.basic", 10, 8); h.put("table.coffee", 10, 9); h.put("lamp.floor", 8, 11)
h.put("bookshelf", 12, 3); h.put("bookshelf", 13, 3); h.put("plant.tall", 17, 11); h.put("armchair", 8, 9, 1)
# 1º andar
h.floor((8, 3, 10, 9), "floor.parquet", 1)
h.room((8, 3, 5, 9), "paint.leaves", None, "bedroom", 1)
h.room((13, 3, 5, 9), "paint.blue_dots", None, "bedroom", 1)
h.box(8, 3, 18, 12, 1); h.wall((13, 3), (13, 12), 1)
h.open(13, 6, 1, DOOR, 1); h.open(10, 12, 0, VB, 1); h.open(15, 12, 0, VB, 1); h.open(11, 3, 0, ROUND, 1); h.open(15, 3, 0, SMALL, 1)
h.put("bed.double", 10, 10, 2, 1); h.put("nightstand.lamp", 9, 11, 2, 1); h.put("nightstand.lamp", 12, 11, 2, 1)
h.put("wardrobe", 8, 8, 1, 1); h.put("vanity", 12, 3, 0, 1); h.put("rug.living", 10, 8, 0, 1)
h.put("bed.single", 15, 3, 0, 1); h.put("bed.single", 17, 3, 0, 1); h.put("nightstand.lamp", 16, 3, 0, 1)
h.put("desk", 17, 9, 3, 1); h.put("toybox", 14, 11, 2, 1); h.put("bookcase.low", 15, 11, 2, 1); h.put("rug.round", 15, 7, 0, 1)
h.fence((4, 18), (27, 18), "fence", (12, 18, 0)); h.fence((4, 1), (27, 1), "fence"); h.fence((4, 1), (4, 18), "fence"); h.fence((27, 1), (27, 18), "fence")
h.plant("garden.ipe_yellow", [(6, 15), (20, 16), (24, 4)]); h.plant("garden.ipe_pink", [(6, 4)])
h.plant("garden.roses", [(9, 14), (10, 14), (14, 14), (15, 14)]); h.plant("garden.boxwood", [(11, 14), (13, 14)])
h.floor((19, 7, 7, 6), "floor.deck")
h.put("bench", 21, 7); h.put("grill", 24, 8, 3); h.put("umbrella.table", 21, 9); h.put("stool", 20, 9, 1); h.put("stool", 23, 10, 3)
h.plant("veg.bed", [(20, 4), (20, 2)]); h.plant("garden.rock", [(25, 16)]); h.plant("garden.pond", [(24, 15)]); h.put("lamp.garden", 11, 16)
h.save()

# ---------------- Ateliê da Colina ----------------
h = House("studio", "Ateliê da Colina", 23000, 4, (25, 20), "Dois andares para quem pinta e toca: cavalete, piano e muita luz.",
          "paint.facade_sage", ("gable", "graphite"))
h.floor((7, 13, 10, 2), "floor.gravel"); h.floor((12, 15, 1, 5), "floor.path")
h.floor((7, 4, 10, 9), "floor.wood_dark")
h.room((7, 4, 10, 9), "paint.panel_white")
h.room((14, 7, 3, 6), "paint.mosaic_green", "floor.hydraulic_wine", "kitchen")
h.room((14, 4, 3, 3), "paint.mosaic_coral", "floor.tile_cream", "bath")
h.decor_rooms.append(("living", (7, 4, 7, 9)))
h.box(7, 4, 17, 13); h.wall((14, 4), (14, 7)); h.wall((14, 7), (17, 7))
h.open(12, 13, 0, "opening.door_yellow"); h.open(14, 5, 1, DOOR)
h.open(8, 13, 0, LARGE); h.open(10, 13, 0, LARGE); h.open(14, 13, 0, LARGE); h.open(9, 4, 0, LARGE); h.open(12, 4, 0, ROUND)
h.open(7, 11, 1, LARGE); h.open(17, 11, 1, VG); h.open(15, 4, 0, TILT)
h.put("stairs", 7, 5)
h.put("easel", 9, 4); h.put("easel", 10, 4); h.put("piano", 12, 4)
h.put("shower.basic", 16, 4); h.put("toilet.basic", 15, 4); h.put("sink.basic", 16, 6, 3)
h.put("fridge.basic", 16, 7, 3); h.put("stove.basic", 16, 8, 3); h.put("counter.basic", 16, 9, 3); h.put("sink.kitchen", 16, 10, 3)
h.table(11, 9, 4, "chair.wood")
h.put("sofa.basic", 8, 12, 2, color=3); h.put("guitar", 10, 12, 2); h.put("lamp.floor", 7, 12); h.put("plant.tall", 13, 12); h.put("rug.living", 8, 10)
h.floor((7, 4, 10, 9), "floor.parquet", 1)
h.room((7, 4, 10, 9), "paint.clay", None, "bedroom", 1)
h.box(7, 4, 17, 13, 1)
for x in (9, 12, 14):
    h.open(x, 13, 0, VG, 1)
h.open(12, 4, 0, ROUND, 1); h.open(17, 8, 1, LARGE, 1)
h.put("bed.double", 13, 4, 0, 1); h.put("nightstand.lamp", 12, 4, 0, 1); h.put("nightstand.lamp", 15, 4, 0, 1)
h.put("wardrobe", 16, 6, 3, 1); h.put("desk", 16, 10, 3, 1); h.put("bookshelf", 9, 4, 0, 1); h.put("bookshelf", 10, 4, 0, 1)
h.put("telescope", 16, 12, 3, 1); h.put("armchair", 9, 11, 2, 1); h.put("lamp.floor", 8, 12, 0, 1); h.put("rug.living", 12, 8, 0, 1)
h.fence((3, 18), (22, 18), "fence_rustic", (12, 18, 0)); h.fence((3, 2), (3, 18), "fence_rustic"); h.fence((22, 2), (22, 18), "fence_rustic")
h.plant("garden.pine", [(4, 3), (5, 6), (20, 3), (19, 6), (21, 10)]); h.plant("garden.sunflowers", [(8, 15), (9, 15), (15, 15)])
h.plant("garden.lavender", [(10, 15), (14, 15), (16, 15)]); h.plant("garden.rock", [(5, 14), (19, 14)])
h.put("bench", 18, 12, 3); h.put("lamp.garden", 11, 16); h.put("lamp.garden", 14, 16)
h.save()

# ---------------- Casa Maré ----------------
h = House("pool", "Casa Maré", 26000, 5, (30, 20), "Três quartos, piscina, espreguiçadeiras e mesa no sol.",
          "paint.facade_blue", ("hip", "blue"))
h.floor((8, 11, 3, 3), "floor.deck"); h.floor((9, 14, 1, 6), "floor.path")
h.floor((17, 3, 12, 14), "floor.deck"); h.floor((20, 5, 6, 6), "floor.pool")
h.floor((3, 2, 14, 9), "floor.porcelain")
h.room((3, 2, 14, 9), "paint.cream")
h.room((3, 2, 5, 4), "paint.pink_dots", "floor.parquet", "bedroom")
h.room((8, 2, 3, 4), "paint.leaves", "floor.carpet_blue", "bedroom")
h.room((11, 2, 3, 4), "paint.pinstripes", "floor.carpet_raw", "bedroom")
h.room((14, 2, 3, 4), "paint.mosaic_green", "floor.tile_blue", "bath")
h.room((3, 6, 7, 5), "paint.aqua", None, "kitchen")
h.decor_rooms.append(("living", (10, 6, 7, 5)))
h.box(3, 2, 17, 11); h.wall((3, 6), (17, 6))
for x in (8, 11, 14):
    h.wall((x, 2), (x, 6))
for x in (5, 9, 12, 15):
    h.open(x, 6, 0, DOOR)
h.open(9, 11, 0, "opening.door_blue"); h.open(17, 8, 1, "opening.door_sliding")
for x, what in [(5, VB), (9, VB), (12, VB), (15, TILT)]:
    h.open(x, 2, 0, what)
h.open(5, 11, 0, VB); h.open(12, 11, 0, LARGE); h.open(15, 11, 0, LARGE); h.open(3, 4, 1, ROUND); h.open(17, 10, 1, LARGE)
h.put("bed.double", 4, 2); h.put("nightstand.lamp", 3, 2); h.put("nightstand.lamp", 6, 2); h.put("wardrobe", 7, 3, 3)
h.put("bed.single", 8, 2); h.put("toybox", 10, 2); h.put("lamp.floor", 10, 4)
h.put("bed.single", 11, 2); h.put("desk", 13, 2); h.put("lamp.floor", 13, 4)
h.put("shower.basic", 14, 2); h.put("toilet.basic", 16, 2); h.put("sink.basic", 16, 4, 3)
h.put("fridge.good", 3, 6, 1); h.put("stove.good", 3, 7, 1); h.put("counter.basic", 3, 8, 1); h.put("sink.kitchen", 3, 9, 1)
h.table(6, 8, 5)
h.put("sofa.plush", 12, 10, 2, color=2); h.put("tv.big", 12, 7); h.put("table.coffee", 12, 8); h.put("lamp.floor", 16, 10)
h.put("plant.tall", 10, 10); h.put("aquarium", 16, 6)
h.put("pool.ladder", 19, 7, 1); h.put("lounger", 27, 5); h.put("lounger", 27, 8); h.put("umbrella.table", 21, 13)
h.put("stool", 20, 13, 1); h.put("stool", 23, 14, 3); h.put("grill", 18, 14, 1); h.put("lamp.garden", 19, 4); h.put("lamp.garden", 27, 12)
h.fence((1, 18), (29, 18), "fence", (9, 18, 0)); h.fence((29, 1), (29, 18), "hedge"); h.fence((17, 1), (29, 1), "hedge")
h.plant("garden.hydrangea", [(4, 11), (6, 11), (13, 11), (14, 11)]); h.plant("garden.boxwood", [(17, 17), (24, 17), (28, 16)])
h.plant("garden.ipe_pink", [(3, 15), (15, 15)]); h.plant("garden.flowers", [(7, 15), (8, 15), (11, 15), (12, 15)])
h.save()

# ---------------- Casarão Figueira ----------------
h = House("family", "Casarão Figueira", 39500, 6, (30, 30), "Para a família grande: quatro quartos, sala de brincar e uma mesa enorme.",
          "paint.facade_coral", ("hip", "wine"))
h.floor((9, 16, 5, 2), "floor.caquinho"); h.floor((11, 18, 1, 12), "floor.path")
h.floor((6, 4, 14, 12), "floor.herringbone")
h.room((6, 4, 14, 12), "paint.damask")
h.room((10, 4, 7, 6), "paint.butter", "floor.hydraulic", "kitchen")
h.room((17, 4, 3, 3), "paint.mosaic_coral", "floor.tile_cream", "bath")
h.room((14, 11, 6, 5), "paint.leaves", "floor.carpet_raw", "bedroom")
h.decor_rooms.append(("living", (6, 9, 8, 7)))
h.box(6, 4, 20, 16); h.wall((17, 4), (17, 7)); h.wall((17, 7), (20, 7)); h.wall((14, 11), (14, 16)); h.wall((14, 11), (20, 11))
h.open(11, 16, 0, "opening.door_red"); h.open(17, 5, 1, DOOR); h.open(14, 13, 1, "opening.door_arch")
for x in (7, 9, 13, 16, 18):
    h.open(x, 16, 0, VR)
for x, what in [(8, SMALL), (12, LARGE), (15, LARGE), (18, TILT)]:
    h.open(x, 4, 0, what)
h.open(6, 10, 1, SMALL); h.open(20, 9, 1, ROUND); h.open(20, 13, 1, LARGE)
h.put("stairs", 7, 5)
h.put("fridge.good", 10, 4); h.put("stove.good", 11, 4); h.put("counter.basic", 12, 4); h.put("sink.kitchen", 13, 4); h.put("counter.basic", 14, 4)
h.put("shower.basic", 19, 4); h.put("toilet.basic", 18, 4); h.put("sink.basic", 19, 6, 3)
h.put("table.family", 11, 8); h.put("table.family", 13, 8)
for x in (11, 12, 13, 14):
    h.put("chair.cushion", x, 7, 0); h.put("chair.cushion", x, 9, 2)
h.put("sofa.plush", 9, 14, 2); h.put("armchair", 7, 13, 1); h.put("tv.big", 9, 11); h.put("table.coffee", 9, 12)
h.put("fireplace", 6, 11, 1); h.put("lamp.floor", 13, 15); h.put("piano", 6, 15, 2); h.put("plant.tall", 19, 10); h.put("bookshelf", 16, 10)
h.put("dollhouse", 19, 11); h.put("train.set", 15, 11); h.put("blocks.table", 19, 14, 3); h.put("beanbag", 15, 15, 2); h.put("lamp.floor", 19, 15)
# 1º andar: hall à esquerda, corredor no meio, quatro quartos
h.floor((6, 4, 14, 12), "floor.parquet", 1)
h.room((6, 4, 14, 12), "paint.cream", None, None, 1)
h.room((9, 4, 5, 5), "paint.pink_dots", None, "bedroom", 1)
h.room((14, 4, 6, 5), "paint.blue_dots", "floor.carpet_blue", "bedroom", 1)
h.room((9, 11, 5, 5), "paint.leaves", None, "bedroom", 1)
h.room((14, 11, 6, 5), "paint.lilac", "floor.carpet_raw", "bedroom", 1)
h.room((6, 13, 3, 3), "paint.mosaic_green", "floor.tile_blue", "bath", 1)
h.box(6, 4, 20, 16, 1)
h.wall((9, 4), (9, 9), 1); h.wall((9, 11), (9, 16), 1); h.wall((9, 9), (20, 9), 1); h.wall((9, 11), (20, 11), 1)
h.wall((14, 4), (14, 9), 1); h.wall((14, 11), (14, 16), 1); h.wall((6, 13), (9, 13), 1)
for x in (11, 16):
    h.open(x, 9, 0, DOOR, 1); h.open(x, 11, 0, DOOR, 1)
h.open(7, 13, 0, DOOR, 1)
for x in (10, 17):
    h.open(x, 4, 0, VR, 1); h.open(x, 16, 0, VR, 1)
h.open(20, 6, 1, LARGE, 1); h.open(20, 13, 1, LARGE, 1); h.open(6, 10, 1, ROUND, 1); h.open(6, 14, 1, TILT, 1)
h.put("bed.double", 11, 4, 0, 1); h.put("nightstand.lamp", 10, 4, 0, 1); h.put("nightstand.lamp", 13, 4, 0, 1); h.put("wardrobe", 9, 6, 1, 1)
h.put("bed.single", 15, 4, 0, 1); h.put("bed.single", 19, 4, 0, 1); h.put("nightstand.lamp", 16, 4, 0, 1); h.put("desk", 19, 7, 3, 1)
h.put("bed.single", 9, 14, 0, 1); h.put("desk", 13, 14, 3, 1); h.put("lamp.floor", 13, 15, 0, 1); h.put("bookcase.low", 10, 15, 2, 1)
h.put("bed.single", 19, 14, 0, 1); h.put("computer", 14, 15, 2, 1); h.put("lamp.floor", 16, 15, 0, 1); h.put("wardrobe", 17, 15, 2, 1)
h.put("shower.basic", 6, 15, 1, 1); h.put("toilet.basic", 6, 13, 1, 1); h.put("sink.basic", 8, 15, 2, 1)
h.fence((2, 27), (28, 27), "fence_iron", (11, 27, 0)); h.fence((2, 1), (28, 1), "hedge"); h.fence((2, 1), (2, 27), "hedge"); h.fence((28, 1), (28, 27), "hedge")
h.plant("garden.mango", [(24, 6), (4, 22)]); h.plant("garden.ipe_yellow", [(23, 22), (4, 4)])
h.plant("garden.roses", [(8, 17), (9, 17), (13, 17), (14, 17)]); h.plant("garden.hydrangea", [(7, 17), (15, 17)])
h.put("swing", 23, 12); h.put("slide", 24, 15); h.put("bench", 6, 20); h.put("pool.kids", 22, 18); h.put("lamp.garden", 10, 21); h.put("lamp.garden", 13, 21)
h.put("fountain", 17, 21)
h.save()

# ---------------- cadeiras nas casas antigas ----------------
def add_chairs(name, extra):
    lot = json.load(open("data/lots/%s.json" % name, encoding="utf-8"))
    for def_id, cell, rot in extra:
        item = {"def": def_id, "cell": cell, "rot": rot}
        if not any(o["def"] == def_id and o["cell"] == cell for o in lot["objects"]):
            lot["objects"].append(item)
    save(name, lot)


add_chairs("jasmine", [("obj.chair.wood", [7, 8], 0)])
add_chairs("starter", [("obj.chair.wood", [7, 8], 0)])

sun = json.load(open("data/lots/sunflower.json", encoding="utf-8"))
if any(o["def"] == "obj.table.small" for o in sun["objects"]):
    sun["objects"] = [o for o in sun["objects"] if o["def"] not in ("obj.table.small", "obj.chair.wood")]
    sun["objects"].append({"def": "obj.table.family", "cell": [5, 9], "rot": 0})
    for cell, rot in [([5, 8], 0), ([6, 8], 0), ([5, 10], 2), ([6, 10], 2), ([7, 9], 3)]:
        sun["objects"].append({"def": "obj.chair.wood", "cell": cell, "rot": rot})
    save("sunflower", sun)
