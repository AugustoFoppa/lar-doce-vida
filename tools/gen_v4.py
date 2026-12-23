# Dados da V4 (pisos, pinturas, portas, janelas, jardim, colunas, piscina). Idempotente.
import json

def load(p):
    return json.load(open(p, encoding="utf-8"))

def dump(p, items):
    body = ",\n".join("\t" + json.dumps(i, ensure_ascii=False) for i in items)
    open(p, "w", encoding="utf-8", newline="\n").write("[\n" + body + "\n]\n")

def upsert(p, new):
    items = load(p)
    index = {i["id"]: n for n, i in enumerate(items)}
    for item in new:
        if item["id"] in index:
            items[index[item["id"]]] = item
        else:
            index[item["id"]] = len(items)
            items.append(item)
    dump(p, items)

def surf(i, name, price, color, color2, pattern, **k):
    return dict(id=i, display_name=name, price=price, color=color, color2=color2, pattern=pattern, **k)

upsert("data/floors/floors.json", [
    surf("floor.caquinho", "Caquinho vermelho", 6, "#A87263", "#C7BBA8", "caquinho"),
    surf("floor.parquet", "Tacos", 10, "#B9834F", "#7A4F2E", "parquet"),
    surf("floor.porcelain", "Porcelanato", 12, "#E8E2D6", "#C4BBAA", "porcelain"),
    surf("floor.checker_green", "Xadrez verde", 8, "#E9DFC4", "#5C7A5A", "checker"),
    surf("floor.concrete", "Cimento queimado", 5, "#A9A49B", "#8D887F", "concrete"),
    surf("floor.deck", "Deck", 9, "#A9744A", "#6A452B", "deck"),
    surf("floor.hydraulic_wine", "Ladrilho vinho", 9, "#EFE6D6", "#8E3B46", "hydraulic"),
    surf("floor.carpet_blue", "Carpete azul", 10, "#5C7FA6", "#4A6A8E", "speckle"),
    surf("floor.carpet_raw", "Carpete cru", 10, "#D8CBB0", "#C2B296", "speckle"),
    surf("floor.sand", "Areia", 2, "#DCC391", "#C9AE7A", "speckle"),
    surf("floor.gravel", "Pedrisco", 3, "#B7AFA2", "#8A8377", "gravel"),
    surf("floor.pool", "Piscina", 60, "#4FA9C9", "#9BD6E4", "water"),
])

upsert("data/paints/paints.json", [
    surf("paint.panel_wood", "Lambril de madeira", 8, "#A9744A", "#6A452B", "panel"),
    surf("paint.panel_white", "Lambril branco", 8, "#E8E1D2", "#B9AF9C", "panel"),
    surf("paint.mosaic_green", "Pastilha verde", 7, "#7FA892", "#E4DCC8", "mosaic"),
    surf("paint.mosaic_coral", "Pastilha coral", 7, "#C97262", "#EFE3D0", "mosaic"),
    surf("paint.pinstripes", "Listras finas", 6, "#D9C7A0", "#8E6B52", "pinstripes"),
    surf("paint.pink_dots", "Poá rosa", 6, "#D99AA0", "#F6E6DC", "dots"),
    surf("paint.leaves", "Folhagem", 7, "#E5DBC0", "#5E7F52", "leaves"),
    surf("paint.navy", "Azul-marinho", 4, "#3C5573", "#FFFFFF", "plain"),
    surf("paint.moss", "Verde-musgo", 4, "#5E6E48", "#FFFFFF", "plain"),
    surf("paint.clay", "Argila", 4, "#B7795C", "#FFFFFF", "plain"),
    surf("paint.lilac", "Lilás", 4, "#A893B0", "#FFFFFF", "plain"),
])

def opening(i, name, price, color, kind, **k):
    d = dict(id=i, display_name=name, price=price, color=color, color2="#ffffff", pattern="plain", kind=kind)
    if kind == "door":
        d["head"] = 2.2
    d.update(k)
    return d

upsert("data/openings/openings.json", [
    opening("opening.door_blue", "Porta azul", 130, "#4F7FA8", "door"),
    opening("opening.door_green", "Porta verde", 130, "#5F8061", "door"),
    opening("opening.door_red", "Porta vermelha", 130, "#A8473C", "door"),
    opening("opening.door_yellow", "Porta amarela", 130, "#D9A23A", "door"),
    opening("opening.door_sliding", "Porta de correr", 220, "#6F5A48", "door", glass=True, style="sliding"),
    opening("opening.door_arch", "Arco", 100, "#EFE4D2", "door", style="arch"),
    opening("opening.window_round", "Janela redonda", 160, "#f4f1ea", "window", sill=1.15, head=2.05, glass=True, style="round"),
    opening("opening.window_tilt", "Basculante", 90, "#f4f1ea", "window", sill=1.5, head=2.1, glass=True, style="tilt"),
    opening("opening.window_shutter_green", "Veneziana verde", 180, "#72885A", "window", sill=0.9, head=2.1, glass=True, style="shutter"),
    opening("opening.window_shutter_blue", "Veneziana azul", 180, "#3E5C7E", "window", sill=0.9, head=2.1, glass=True, style="shutter"),
    opening("opening.window_shutter_red", "Veneziana vinho", 180, "#8A3A34", "window", sill=0.9, head=2.1, glass=True, style="shutter"),
])

# --- objetos de jardim, colunas e piscina ---
def box(size, pos, color, **k):
    d = dict(size=size, pos=pos, color=color); d.update(k); return d
def cyl(d, h, pos, color, d2=None):
    return dict(shape="cylinder", size=[d, h, d2 or d], pos=pos, color=color)
def ball(d, h, pos, color):
    return dict(shape="sphere", size=[d, h, d], pos=pos, color=color)
def prop(name, pos, size, color, **k):
    d = dict(prop=name, pos=pos, size=size, color=color); d.update(k); return d
def obj(i, name, cat, price, parts, amb=2, **k):
    d = dict(id=i, display_name=name, category=cat, price=price, footprint=[1, 1], ambience=amb, parts=parts)
    d.update(k); return d
def tend(z=0.75):
    return dict(interactions=["int.garden"], slots=[dict(name="use", pos=[0, 0, z], facing=180, kind="stand")])

stone, wood = "#D9D0BE", "#8A5A38"
pine = [cyl(0.2, 0.7, [0, 0.35, 0], "#6f4428", 0.28)] + [
    cyl(0.04, 0.85, [0, y, 0], c, d) for y, d, c in [(0.95, 1.5, "#35603A"), (1.45, 1.2, "#3F6E3C"), (1.95, 0.9, "#4A7C44")]]
upsert("data/objects/garden.json", [
    obj("obj.garden.ipe_yellow", "Ipê amarelo", "garden", 160, [prop("tree", [0, 0, 0], [2.3, 3.2, 2.3], "#d9a327", seed=9, color2="#f7d44c")], 3, **tend()),
    obj("obj.garden.ipe_pink", "Ipê rosa", "garden", 160, [prop("tree", [0, 0, 0], [2.2, 3.0, 2.2], "#c9638f", seed=12, color2="#eea2bd")], 3, **tend()),
    obj("obj.garden.mango", "Mangueira", "garden", 140, [prop("tree", [0, 0, 0], [2.6, 3.0, 2.6], "#3F6E3C", seed=21, color2="#5c8f3f")] + [
        ball(0.13, 0.17, [x, y, z], "#E3A13C") for x, y, z in [(0.6, 1.85, 0.5), (-0.55, 2.0, 0.55), (0.2, 1.7, 0.75), (-0.7, 1.8, -0.2), (0.75, 2.1, -0.15)]], 3, **tend()),
    obj("obj.garden.pine", "Pinheiro", "garden", 130, pine, 2, **tend()),
    obj("obj.garden.hydrangea", "Hortênsia", "garden", 45, [prop("bush", [0, 0, 0], [0.8, 0.6, 0.8], "#4E8A45", seed=2)] + [
        ball(0.2, 0.17, [x, y, z], "#8FA7D9") for x, y, z in [(0.18, 0.55, 0.15), (-0.2, 0.5, 0.1), (0.0, 0.66, -0.05), (0.1, 0.42, 0.3), (-0.1, 0.45, -0.28)]], 2, **tend()),
    obj("obj.garden.boxwood", "Buxinho redondo", "garden", 55, [cyl(0.42, 0.28, [0, 0.14, 0], "#c8714d", 0.32), ball(0.6, 0.58, [0, 0.55, 0], "#4A7C44"), ball(0.4, 0.38, [0, 0.95, 0], "#558A4C")], 2, **tend()),
    obj("obj.garden.roses", "Roseiras", "garden", 40, [prop("flowerbed", [0, 0, 0], [0.86, 0.34, 0.86], "#b8283c", seed=14)], 1, blocks=False, **tend(0.0)),
    obj("obj.garden.sunflowers", "Girassóis", "garden", 35, [cyl(0.035, 0.9, [x, 0.45, z], "#56714a") for x, z in [(-0.2, 0.0), (0.15, 0.18), (0.18, -0.2)]] + [
        part for x, z in [(-0.2, 0.0), (0.15, 0.18), (0.18, -0.2)] for part in (ball(0.26, 0.09, [x, 0.95, z], "#F0B82E"), ball(0.11, 0.1, [x, 0.97, z + 0.01], "#6B4423"))], 2, **tend()),
    obj("obj.garden.lavender", "Lavandas", "garden", 30, [prop("flowerbed", [0, 0, 0], [0.86, 0.45, 0.86], "#8A6FC0", seed=23)], 1, blocks=False, **tend(0.0)),
    obj("obj.garden.rock", "Pedras", "garden", 30, [ball(0.62, 0.42, [-0.08, 0.15, 0], "#9C958A"), ball(0.36, 0.26, [0.25, 0.09, 0.15], "#B2AB9E"), ball(0.22, 0.16, [0.18, 0.06, -0.25], "#8A8377")], 1),
])

def column(i, name, parts):
    return obj(i, name, "structure", 60, parts, 1, variants="1")
upsert("data/objects/structure.json", [
    column("obj.column.square", "Coluna quadrada", [box([0.34, 0.12, 0.34], [0, 0.06, 0], stone), box([0.24, 2.46, 0.24], [0, 1.35, 0], "#F1E9DA", round=0.02), box([0.36, 0.14, 0.36], [0, 2.63, 0], stone)]),
    column("obj.column.round", "Coluna redonda", [cyl(0.38, 0.12, [0, 0.06, 0], stone), cyl(0.22, 2.46, [0, 1.35, 0], "#F1E9DA", 0.28), cyl(0.36, 0.14, [0, 2.63, 0], stone)]),
    column("obj.column.wood", "Coluna de madeira", [box([0.28, 0.14, 0.28], [0, 0.07, 0], "#6f4428"), box([0.18, 2.44, 0.18], [0, 1.35, 0], wood, round=0.015), box([0.3, 0.12, 0.3], [0, 2.63, 0], "#6f4428")]),
    dict(id="obj.pool.ladder", display_name="Escada de piscina", category="structure", price=120, footprint=[1, 1], ambience=1, variants="1",
         tags=["pool_ladder"], interactions=["int.pool.dive"], slots=[dict(name="swim", pos=[0, -1.0, 1.15], facing=0, kind="lie")],
         parts=[cyl(0.05, 0.95, [x, 0.45, 0.42], "#D7DCE0") for x in (-0.22, 0.22)] + [box([0.05, 0.05, 0.42], [x, 0.93, 0.58], "#D7DCE0", round=0.02) for x in (-0.22, 0.22)]
               + [box([0.44, 0.03, 0.09], [0, y, 0.47], "#C9CFD4", round=0.01) for y in (0.08, 0.3)]),
])
upsert("data/interactions/catalog.json", [
    dict(id="int.pool.dive", display_name="Nadar", slots=["swim"], anim="swim", weather="warm", tags=["guest"],
         per_minute={"need.fun": 1.3, "need.hygiene": 0.3, "need.energy": -0.15}, max_minutes=60,
         advertisements={"need.fun": 50}, until_full="need.fun", skill="skill.fitness"),
])
