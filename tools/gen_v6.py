"""Dados da V6 (vida e diversão). Pode rodar de novo: python -I tools/gen_v6.py"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def path(*parts):
    return os.path.join(ROOT, "data", *parts)


def load(p, default=None):
    if default is not None and not os.path.exists(p):
        return default
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def save_list(p, items):
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write("[\n" + ",\n".join("\t" + json.dumps(i, ensure_ascii=False) for i in items) + "\n]\n")


def rounded(v):
    """Duas casas: números quebrados não voltam iguais do JSON do save."""
    if isinstance(v, float):
        return round(v, 2)
    if isinstance(v, list):
        return [rounded(x) for x in v]
    if isinstance(v, dict):
        return {k: rounded(x) for k, x in v.items()}
    return v


def save_dict(p, data):
    data = rounded(data)
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(data, ensure_ascii=False, indent="\t") + "\n")


def upsert(items, new):
    for entry in new:
        for i, old in enumerate(items):
            if old["id"] == entry["id"]:
                items[i] = entry
                break
        else:
            items.append(entry)
    return items


def merge(name, entries):
    p = path(*name)
    save_list(p, upsert(load(p, []), entries))


def outfit(top, bottom, shoes, a, b, c):
    return {"top": top, "bottom": bottom, "shoes": shoes, "top_color": a, "bottom_color": b, "shoe_color": c}


# --- Habilidade e carreiras ----------------------------------------------------
merge(("skills", "skills.json"), [{"id": "skill.handiness", "display_name": "Consertos", "order": 8, "color": "#8a6a4a",
                                   "description": "Conserta o que quebra em casa mais depressa."}])


def career(cid, name, titles, start, end, days, pay, skill, uniform):
    return {"id": cid, "display_name": name, "titles": titles, "start_hour": start, "end_hour": end, "days": days,
            "base_pay": pay, "skill": skill, "uniform": uniform}


merge(("careers", "careers.json"), [
    career("career.health", "Saúde", ["Voluntário", "Auxiliar", "Enfermagem", "Medicina", "Direção"], 7, 15, 5, 190,
           "skill.logic", outfit("shirt", "pants", "sneakers", "fff4e2", "8ecae6", "fff4e2")),
    career("career.education", "Educação", ["Monitoria", "Auxiliar", "Docência", "Coordenação", "Reitoria"], 7, 13, 5, 160,
           "skill.charisma", outfit("sweater", "pants", "formal", "81b29a", "4a4458", "6f4e37")),
    career("career.garden", "Jardinagem", ["Regador", "Jardinagem", "Floricultura", "Paisagismo", "Botânica"], 8, 14, 4, 135,
           "skill.gardening", outfit("tshirt", "overalls", "boots", "f4e3b5", "3f8f7b", "6f4e37")),
    career("career.music", "Palco", ["Palco aberto", "Músico", "Banda", "Turnê", "Maestria"], 18, 23, 4, 145,
           "skill.music", outfit("blazer", "jeans", "high_sneakers", "33302e", "3f5f8a", "c8553d")),
    career("career.repair", "Oficina", ["Ajudante", "Eletricista", "Mecânica", "Engenharia", "Invenção"], 9, 17, 5, 155,
           "skill.handiness", outfit("sweatshirt", "overalls", "boots", "f2b63c", "3f5f8a", "33302e")),
])

# --- Conversas novas ----------------------------------------------------------


def social(sid, name, friendship, romance, soc, fun, chance, icon, weight, requires=None, **extra):
    d = {"id": "int.social." + sid, "display_name": name, "friendship": friendship, "romance": romance, "social": soc,
         "fun": fun, "chance": chance, "icon": icon, "weight": weight}
    if requires:
        d["requires"] = requires
    d.update(extra)
    return d


merge(("social", "social.json"), [
    social("secret", "Contar segredo", 8, 0, 14, 4, 0.75, "whisper", 0.8, {"friendship_at_least": 40}),
    social("advice", "Pedir conselho", 4, 0, 12, 2, 0.9, "chat", 1.0, {"friendship_at_least": 15}),
    social("dance", "Dançar junto", 6, 2, 16, 18, 0.8, "star", 2.0, {"radio": True}),
    social("highfive", "Toca aqui", 3, 0, 8, 8, 0.95, "smile", 1.0, {"friendship_at_least": 10}),
    social("gift", "Dar presente (ƒ 30)", 10, 0, 12, 8, 0.9, "flower", 0.0, friendly=False, price=30),
    social("story", "Contar causo", 4, 0, 12, 10, 0.8, "laugh", 1.5),
    social("tickle", "Fazer cócegas", 5, 0, 10, 14, 0.75, "laugh", 0.6, {"friendship_at_least": 30}),
    social("hands", "Andar de mãos dadas", 2, 6, 16, 8, 0.9, "heart", 1.0, {"bonds": ["dating", "married"]}, romantic=True),
    social("serenade", "Fazer serenata", 3, 10, 14, 10, 0.65, "heart", 0.6, {"skill": {"skill.music": 3}}, romantic=True),
    social("comfort", "Consolar", 8, 0, 18, 2, 0.85, "hug", 3.0, {"target_emotion": "sad"}),
])

# --- Emoções ------------------------------------------------------------------
p = path("config", "mood.json")
mood = load(p)


def emotion(name, color, tone, mouth, tilt, lift, eye, slouch):
    return {"name": name, "color": color, "tone": tone, "slouch": slouch,
            "face": {"mouth": mouth, "brow_tilt": tilt, "brow_lift": lift, "eye_open": eye}}


mood["emotions"]["tired"] = emotion("Com sono", "#b7aed0", "bad", "small", 0.18, -0.008, 0.45, 0.22)
mood["emotions"]["in_love"] = emotion("Nas nuvens", "#f28fb1", "good", "smile", 0.14, 0.012, 0.85, -0.05)
for key, value in {"sad": 0.16, "embarrassed": 0.14, "uncomfortable": 0.08, "energized": -0.06, "happy": -0.03}.items():
    mood["emotions"][key]["slouch"] = value
mood["thought_seconds"] = 4
mood["thought_interval_minutes"] = 30
save_dict(p, mood)

p = path("buffs", "buffs.json")
buffs = load(p)
for b in buffs:
    if b["id"] == "buff.tired":
        b["emotion"] = "tired"
upsert(buffs, [{"id": "buff.in_love", "display_name": "Coração disparado", "emotion": "in_love", "weight": 3, "duration_min": 180}])
save_list(p, buffs)

# --- Objetos e interações dos lugares -------------------------------------------


def stand(*names, z=0.85):
    return [{"name": n, "pos": [dx, 0, z], "facing": 180, "kind": "stand"} for n, dx in names]


def box(size, pos, color, r=0.03):
    return {"size": size, "pos": pos, "color": color, "round": r}


def cyl(size, pos, color):
    return {"shape": "cylinder", "size": size, "pos": pos, "color": color}


def ball(size, pos, color):
    return {"shape": "sphere", "size": size, "pos": pos, "color": color}


def obj(oid, name, category, price, footprint, interactions, slots, parts, **extra):
    if oid.startswith("obj.reward.") or oid == "obj.village.dig":
        extra.setdefault("variants", "1")
    d = {"id": oid, "display_name": name, "category": category, "price": price, "footprint": footprint,
         "interactions": interactions, "slots": slots, "parts": parts}
    d.update(extra)
    return d


stall_parts = [box([1.9, 0.9, 0.7], [0, 0.45, -0.1], "#a87a52"), box([0.08, 1.4, 0.08], [-0.92, 1.4, -0.4], "#6f4e37"),
               box([0.08, 1.4, 0.08], [0.92, 1.4, -0.4], "#6f4e37")]
for i in range(8):
    stall_parts.append(box([0.25, 0.06, 0.95], [-0.875 + i * 0.25, 2.12, -0.1], "#c8553d" if i % 2 == 0 else "#fff4e2", 0.02))
for i, c in enumerate(["#e8913a", "#7ab648", "#d9574c", "#f2c14e", "#7a5ba6", "#e8913a"]):
    stall_parts.append(ball([0.22, 0.2, 0.22], [-0.7 + i * 0.28, 1.0, -0.05], c))
merge(("objects", "village.json"), [
    obj("obj.village.stall", "Barraca da feira", "community", 400, [2, 1], ["int.fair.eat"], stand(("use", -0.45), ("use_2", 0.45)), stall_parts, ambience=2),
    obj("obj.village.newsstand", "Banca de figurinhas", "community", 500, [2, 1], ["int.fair.stickers"], stand(("use", 0)),
        [box([1.8, 1.8, 0.7], [0, 0.9, -0.15], "#3f8f7b"), box([2.0, 0.14, 0.95], [0, 1.88, -0.1], "#c8553d"),
         box([1.3, 0.7, 0.04], [0, 1.15, 0.22], "#fff4e2")] + [box([0.24, 0.3, 0.03], [-0.5 + 0.33 * i, 1.15, 0.25], c) for i, c in
                                                              enumerate(["#e07a5f", "#8ecae6", "#f2c14e", "#7a5ba6"])], ambience=2),
    obj("obj.village.dock", "Deque de pesca", "community", 250, [2, 1], ["int.lake.fish"], stand(("use", -0.45), ("use_2", 0.45), z=0.7),
        [box([1.9, 0.1, 0.9], [0, 0.05, 0], "#c99a6b"), cyl([0.14, 0.4, 0.14], [-0.85, 0.2, -0.35], "#8a5a3c"),
         cyl([0.14, 0.4, 0.14], [0.85, 0.2, -0.35], "#8a5a3c"), cyl([0.3, 0.25, 0.26], [0.55, 0.22, -0.1], "#81b29a")], blocks=False),
    obj("obj.village.dig", "Monte de pedrinhas", "outdoor", 40, [1, 1], ["int.dig"], stand(("use", 0), z=0.75),
        [ball([0.75, 0.24, 0.7], [0, 0.06, 0], "#b08a62"), ball([0.18, 0.12, 0.16], [-0.18, 0.18, 0.1], "#9a958c"),
         ball([0.14, 0.1, 0.14], [0.2, 0.16, -0.08], "#8ecae6"), ball([0.12, 0.09, 0.12], [0.08, 0.18, 0.18], "#e7d8c0")]),
])
merge(("objects", "rewards.json"), [
    obj("obj.reward.shell_lamp", "Abajur de conchas", "lighting", 200, [1, 1], ["int.light.toggle"], stand(("use", 0), z=0.75),
        [cyl([0.3, 0.06, 0.34], [0, 0.03, 0], "#d9b99a"), cyl([0.06, 0.8, 0.06], [0, 0.45, 0], "#d9b99a"),
         ball([0.46, 0.34, 0.46], [0, 0.95, 0], "#f8cdbd")], tags=["light"], ambience=4, unlock="col.shells"),
    obj("obj.reward.butterfly", "Viveiro de borboletas", "decor", 300, [1, 1], ["int.admire"], stand(("use", 0), z=0.8),
        [box([0.6, 0.6, 0.6], [0, 0.3, 0], "#8a5a3c"), ball([0.62, 0.8, 0.62], [0, 0.98, 0], "#dff1f4"),
         ball([0.14, 0.04, 0.1], [0.12, 1.05, 0.3], "#e8913a"), ball([0.14, 0.04, 0.1], [-0.15, 0.9, 0.3], "#7a5ba6"),
         ball([0.12, 0.04, 0.09], [0.0, 1.22, 0.27], "#4f86c6")], ambience=6, unlock="col.butterflies"),
    obj("obj.reward.album", "Pôster das figurinhas", "decor", 120, [1, 1], ["int.admire"], stand(("use", 0), z=0.7),
        [box([0.85, 1.0, 0.05], [0, 1.4, -0.42], "#6f4e37"), box([0.75, 0.9, 0.02], [0, 1.4, -0.38], "#fff4e2")] +
        [box([0.2, 0.24, 0.01], [-0.24 + 0.24 * (i % 3), 1.66 - 0.29 * (i // 3), -0.365], c) for i, c in enumerate(
            ["#e07a5f", "#8ecae6", "#f2c14e", "#7a5ba6", "#81b29a", "#f4a6b8", "#4f86c6", "#c8553d", "#f2b63c"])],
        on_wall=True, ambience=4, unlock="col.stickers"),
    obj("obj.reward.gem", "Redoma de pedrinhas", "decor", 350, [1, 1], ["int.admire"], stand(("use", 0), z=0.75),
        [box([0.5, 0.8, 0.5], [0, 0.4, 0], "#a87a52"), ball([0.3, 0.42, 0.3], [0, 1.0, 0], "#8ecae6"),
         ball([0.18, 0.26, 0.18], [0.14, 0.92, 0.08], "#b59ad9"), ball([0.16, 0.2, 0.16], [-0.14, 0.9, 0.06], "#f4a6b8")],
        ambience=6, unlock="col.pebbles"),
    obj("obj.reward.cookbook", "Estante da grande chef", "decor", 300, [1, 1], ["int.admire"], stand(("use", 0), z=0.75),
        [box([0.8, 1.5, 0.3], [0, 0.75, -0.3], "#9c6238")] + [box([0.09, 0.32, 0.2], [-0.3 + 0.1 * i, 0.55 + 0.42 * j, -0.16], c)
                                                             for j in range(3) for i, c in enumerate(["#c8553d", "#3f8f7b", "#f2c14e", "#3f5f8a", "#7a5ba6", "#e8913a"])],
        ambience=5, unlock="col.recipes"),
])


def action(aid, name, anim, minutes, **extra):
    d = {"id": aid, "display_name": name, "slots": ["use", "use_2"], "anim": anim, "per_minute": {}, "max_minutes": minutes}
    d.update(extra)
    return d


merge(("interactions", "village.json"), [
    action("int.fair.eat", "Comer na barraca (ƒ 10)", "snack", 15, price=10, tags=["guest", "food"],
           per_minute={"need.hunger": 3.0, "need.fun": 0.6}, advertisements={"need.hunger": 45}),
    action("int.fair.stickers", "Comprar figurinha (ƒ 5)", "use", 4, price=5, tags=["guest"], per_minute={"need.fun": 2.0}),
    action("int.lake.fish", "Pescar", "use", 45, tags=["guest"], per_minute={"need.fun": 0.9}, until_full="need.fun",
           advertisements={"need.fun": 45}),
    action("int.dig", "Cavar pedrinhas", "use", 20, tags=["guest"], per_minute={"need.fun": 1.0, "need.hygiene": -0.6},
           advertisements={"need.fun": 25}),
    {"id": "int.fix", "display_name": "Consertar", "slots": ["use", "use_2", "use_3", "use_4", "watch", "sit", "sleep"], "anim": "use",
     "skill": "skill.handiness", "per_minute": {"need.fun": -0.1}, "max_minutes": 30, "autonomous": False,
     "optional_access": True, "ages": ["teen", "young", "adult", "elder"]},
])

# --- Coleções -----------------------------------------------------------------


def collection(cid, name, hint, color, names, source, chance, reward):
    return {"id": "col." + cid, "name": name, "hint": hint, "color": color, "items": names, "source": source,
            "chance": chance, "reward": reward, "prize": 500}


save_list(path("collections", "collections.json"), [
    collection("shells", "Conchas", "Pesque no Lago das Garças.", "#f4a6b8",
               ["Concha rosada", "Leque-do-mar", "Caramujo listrado", "Búzio", "Concha-lua", "Vieira dourada", "Espiralzinha", "Madrepérola"],
               "int.lake.fish", 0.4, "obj.reward.shell_lamp"),
    collection("butterflies", "Borboletas", "Cuide das plantas em dias bonitos.", "#e8913a",
               ["Borboleta-monarca", "Azul-seda", "Amarelinha", "Olho-de-coruja", "Borboleta-folha", "Asa-de-vidro", "Capitão-do-mato", "Borboleta-zebra"],
               "int.garden", 0.25, "obj.reward.butterfly"),
    collection("stickers", "Figurinhas", "Compre na banca da Feira.", "#4f86c6",
               ["O ipê", "O colibri", "A fonte", "O coreto", "A capivara", "O tucano", "O trenzinho", "O balão", "A sanfona", "A pipa", "O vaga-lume", "A lua cheia"],
               "int.fair.stickers", 1.0, "obj.reward.album"),
    collection("pebbles", "Pedrinhas", "Cave nos montinhos da praça e do lago.", "#8ecae6",
               ["Quartzo", "Ametista", "Pedra-sabão", "Ágata", "Citrino", "Turmalina", "Seixo coração", "Cristal de rio"],
               "int.dig", 0.6, "obj.reward.gem"),
    collection("recipes", "Receitas", "Cada prato cozido entra no caderno.", "#d9574c", [], "int.stove.cook", 1.0,
               "obj.reward.cookbook"),
])

# --- Vila: rotinas, quebras, telefone, lugares --------------------------------
save_dict(path("config", "village.json"), {
    "id": "config.village",
    "routines": [
        [[0, "home"], [8, "lot.cafe"], [10, "work"], [17, "lot.park"], [20, "home"]],
        [[0, "home"], [7, "lot.gym"], [9, "work"], [16, "lot.library"], [19, "home"]],
        [[0, "home"], [9, "lot.park"], [12, "lot.fair"], [14, "lot.lake"], [18, "lot.cafe"], [21, "home"]],
        [[0, "home"], [10, "lot.library"], [13, "lot.cafe"], [15, "lot.park"], [19, "home"]],
        [[0, "home"], [8, "lot.lake"], [11, "lot.fair"], [15, "lot.gym"], [18, "lot.park"], [22, "home"]],
    ],
    "place_names": {"home": "em casa", "work": "no trabalho", "lot.park": "na Praça do Ipê", "lot.cafe": "no Café Colibri",
                    "lot.library": "na Biblioteca", "lot.gym": "na Academia", "lot.fair": "na Feira", "lot.lake": "no Lago"},
    "call": {"hour": 19, "chance": 0.35, "friendship": 3, "social": 8},
    "breakable": ["obj.stove.basic", "obj.stove.good", "obj.tv.basic", "obj.tv.big", "obj.shower.basic", "obj.shower.glass",
                  "obj.sink.basic", "obj.sink.cabinet", "obj.sink.kitchen", "obj.computer", "obj.radio", "obj.stereo"],
    "break_chance": 0.02, "break_hour": 6,
    "radios": ["obj.radio", "obj.stereo"],
    "tip_per_level": 10, "harvest_per_level": 5, "harvest_objects": ["obj.veg.bed"],
    "market_weekday": 5, "market_factor": 0.7,
})

p = path("config", "neighborhood.json")
hood = load(p)
for lot, at in [("lot.library", [-68, -16]), ("lot.gym", [68, -18]), ("lot.fair", [-68, 16]), ("lot.lake", [68, 16])]:
    if not any(s["lot"] == lot for s in hood["slots"]):
        hood["slots"].append({"lot": lot, "map": at})
save_dict(p, hood)


def lot(lid, name, kind, description, size, **extra):
    d = {"id": lid, "name": name, "description": description, "size": size,
         "neighborhood": {"type": "community", "kind": kind}, "walls": [], "openings": [], "floors": [], "objects": []}
    d.update(extra)
    return d


def place(oid, x, y, rot=0):
    return {"def": oid, "cell": [x, y], "rot": rot}


def decor(prop, x, z, size, color, seed, rot=0):
    return {"prop": prop, "pos": [x, 0, z], "rot": rot, "size": size, "color": color, "seed": seed}


def garden(width, depth, seed):
    out = []
    for i in range(8):
        out.append(decor("bush", 1.5 + (width - 3) * (i % 2), 2.0 + (depth - 4) * (i // 2) / 3.0, [1.0, 0.8, 1.0], "#4E8A45", seed + i))
    for i in range(6):
        out.append(decor("flowerbed", 4.0 + i * (width - 8) / 5.0, depth - 1.2, [1.6, 0.2, 0.7],
                         ["#d9574c", "#e2a13c", "#c8607a"][i % 3], seed + 20 + i))
    return out


def house(x0, y0, x1, y1, paint):
    """Sala única com porta dupla na frente e janelas."""
    walls = [{"a": [x0, y0], "b": [x1, y0], "front": paint}, {"a": [x0, y0], "b": [x0, y1]},
             {"a": [x1, y0], "b": [x1, y1]}, {"a": [x0, y1], "b": [x1, y1]}]
    mid = (x0 + x1) // 2
    openings = [{"edge": [mid - 1, y1, 0], "def": "opening.door_glass"}, {"edge": [mid, y1, 0], "def": "opening.door_glass"}]
    openings += [{"edge": [x, y1, 0], "def": "opening.window_large"} for x in (x0 + 2, x1 - 3)]
    openings += [{"edge": [x, y, 1], "def": "opening.window_large"} for x in (x0, x1) for y in (y0 + 2, y1 - 3)]
    return walls, openings


def save_lot(name, data):
    save_dict(path("lots", name + ".json"), data)


walls, openings = house(4, 3, 16, 13, "paint.sage")
save_lot("library", lot("lot.library", "Biblioteca Sabiá", "library", "Estantes até o teto, silêncio e mesas de estudo.", [20, 20],
    walls=walls, openings=openings,
    floors=[{"rect": [4, 3, 12, 10], "floor": "floor.herringbone"}, {"rect": [9, 13, 2, 7], "floor": "floor.stone"}],
    objects=[place("obj.bookshelf", x, 3) for x in (5, 6, 7, 8, 11, 12, 13, 14)] +
            [place("obj.table.family", 6, 7), place("obj.chair.wood", 6, 8, 2), place("obj.chair.wood", 7, 8, 2),
             place("obj.table.family", 12, 7), place("obj.chair.wood", 12, 8, 2), place("obj.chair.wood", 13, 8, 2),
             place("obj.armchair", 5, 11, 1), place("obj.armchair", 14, 11, 3), place("obj.computer", 9, 3),
             place("obj.globe", 10, 3), place("obj.plant.tall", 5, 12), place("obj.plant.tall", 14, 12),
             place("obj.lamp.floor", 4, 7), place("obj.lamp.floor", 15, 7)],
    decor=garden(20, 20, 300)))
walls, openings = house(3, 3, 17, 13, "paint.wine")
save_lot("gym", lot("lot.gym", "Academia Pé de Vento", "gym", "Esteiras, pesos, saco de pancada e um bom chuveiro.", [20, 20],
    walls=walls, openings=openings,
    floors=[{"rect": [3, 3, 14, 10], "floor": "floor.herringbone"}, {"rect": [9, 13, 2, 7], "floor": "floor.stone"}],
    objects=[place("obj.treadmill", x, 4) for x in (4, 6, 8)] +
            [place("obj.weights", 11, 4), place("obj.weights", 13, 4), place("obj.punching.bag", 15, 4),
             place("obj.yoga.mat", 4, 9), place("obj.yoga.mat", 6, 9), place("obj.bike", 9, 9), place("obj.bike", 11, 9),
             place("obj.shower.basic", 15, 11, 3), place("obj.shower.basic", 15, 9, 3), place("obj.radio", 13, 12, 2),
             place("obj.plant.tall", 3, 12)],
    decor=garden(20, 20, 400)))
save_lot("fair", lot("lot.fair", "Feira da Vila", "fair", "Barracas coloridas, banca de figurinhas e cheiro de pastel. Sábado a comida sai mais barata.", [24, 24],
    floors=[{"rect": [4, 4, 16, 16], "floor": "floor.stone"}, {"rect": [11, 20, 2, 4], "floor": "floor.stone"}],
    objects=[place("obj.village.stall", x, 6) for x in (5, 9, 13, 17)] +
            [place("obj.village.stall", x, 16, 2) for x in (5, 17)] +
            [place("obj.village.newsstand", 11, 6), place("obj.park.bench", 7, 11), place("obj.park.bench", 15, 11),
             place("obj.toilet.basic", 20, 19, 3), place("obj.sink.basic", 20, 17, 3), place("obj.radio", 12, 11),
             place("obj.string.lights", 4, 4), place("obj.string.lights", 19, 4), place("obj.park.ipe", 2, 2),
             place("obj.park.ipe", 21, 2), place("obj.park.lamp", 4, 19), place("obj.park.lamp", 19, 19)],
    decor=garden(24, 24, 500)))
save_lot("lake", lot("lot.lake", "Lago das Garças", "lake", "Água calma para pescar, nadar e catar conchas.", [24, 24],
    floors=[{"rect": [5, 3, 14, 9], "floor": "floor.pool"}, {"rect": [4, 12, 16, 3], "floor": "floor.stone"},
            {"rect": [11, 15, 2, 9], "floor": "floor.stone"}],
    objects=[place("obj.village.dock", 6, 12), place("obj.village.dock", 10, 12), place("obj.village.dock", 14, 12),
             place("obj.pool.ladder", 17, 12), place("obj.park.bench", 6, 16, 0), place("obj.park.bench", 16, 16, 0),
             place("obj.village.dig", 3, 17), place("obj.village.dig", 20, 17), place("obj.grill", 8, 19),
             place("obj.park.ipe", 2, 5), place("obj.park.ipe", 21, 5), place("obj.park.ipe", 2, 12),
             place("obj.park.ipe", 21, 12), place("obj.park.lamp", 13, 16), place("obj.toilet.basic", 21, 21, 3),
             place("obj.park.flowers", 4, 11), place("obj.park.flowers", 19, 11)],
    decor=garden(24, 24, 600)))

# cava também na praça
p = path("lots", "park.json")
park = load(p)
if not any(o["def"] == "obj.village.dig" for o in park["objects"]):
    with open(p, encoding="utf-8") as f:
        text = f.read()
    text = text.replace('{"def": "obj.park.lamp", "cell": [16, 16], "rot": 0}',
                        '{"def": "obj.park.lamp", "cell": [16, 16], "rot": 0},\n\t\t{"def": "obj.village.dig", "cell": [8, 21], "rot": 0}')
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)

# --- Festa Junina ---------------------------------------------------------------
p = path("config", "seasons.json")
seasons = load(p)
upsert(seasons["holidays"], [{"id": "junina", "season": "autumn", "day": 6, "name": "Festa Junina", "gift_hour": 17, "gift_fun": 20}])
save_dict(p, seasons)

p = path("config", "parties.json")
parties = load(p)
upsert(parties["events"], [{
    "id": "party.junina", "name": "Festa Junina", "hours": 5, "cost": 130, "venues": ["home", "lot.park", "lot.fair"],
    "host_ages": ["teen", "young", "adult", "elder"],
    "props": ["obj.party.table", "obj.party.balloons", "obj.party.balloons", "obj.radio"],
    "goals": [{"text": "Quadrilha: 3 dançam", "actions": ["int.radio.dance"], "count": 3, "distinct": True},
              {"text": "3 comem quitutes", "actions": ["int.party.snack"], "count": 3, "distinct": True},
              {"text": "3 conversas", "actions": ["@social"], "count": 3}],
    "gold": {"buff": "buff.party_joy", "funds": 180}, "silver": {"buff": "buff.party_joy", "buff_factor": 0.5, "funds": 90}}])
parties["venues"]["lot.fair"] = "Feira"
save_dict(p, parties)

p = path("recipes", "recipes.json")
recipes = load(p)
upsert(recipes, [{"id": "recipe.pamonha", "name": "Pamonha", "level": 3, "cost": 9, "servings": 4, "hunger": 35, "prep": 25,
                  "meal": "lanche", "look": "bread", "colors": ["#e8d36a", "#7ab648"]}])
save_list(p, recipes)
