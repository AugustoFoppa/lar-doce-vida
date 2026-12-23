"""Dados da V5 (personagens). Pode rodar de novo: python -I tools/gen_v5.py"""
import copy
import glob
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def path(*parts):
    return os.path.join(ROOT, "data", *parts)


def load(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def save_list(p, items):
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write("[\n" + ",\n".join("\t" + json.dumps(i, ensure_ascii=False) for i in items) + "\n]\n")


def save_dict(p, data):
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


def outfit(top, bottom, shoes, top_color, bottom_color, shoe_color):
    return {"top": top, "bottom": bottom, "shoes": shoes, "top_color": top_color,
            "bottom_color": bottom_color, "shoe_color": shoe_color}


# --- Criador -----------------------------------------------------------------
p = path("config", "creator.json")
creator = load(p)
creator["skin_colors"] = ["efc4a3", "ecba98", "e8b28e", "e2a884", "daa17c", "d9a07a", "c68e6b", "b87f58",
                          "a9714b", "8a5a3c", "6f4530", "5f3d2b", "43291d", "35201a"]
creator["occasions"] = [["daily", "Dia a dia"], ["work", "Trabalho e escola"], ["sleep", "Pijama"],
                        ["exercise", "Exercício"], ["party", "Festa"], ["swim", "Piscina"]]
creator["occasion_outfits"] = {
    "work": outfit("shirt", "pants", "formal", "fff4e2", "4a4458", "33302e"),
    "sleep": outfit("pajama", "pants", "slippers", "8ecae6", "8ecae6", "f4a6b8"),
    "exercise": outfit("sport_tank", "leggings", "high_sneakers", "f2b63c", "4a4458", "fff4e2"),
    "party": outfit("blazer", "pants", "formal", "7a5ba6", "33302e", "33302e"),
    "swim": outfit("swimsuit", "swim_briefs", "barefoot", "c8553d", "c8553d", "c8553d"),
}
creator["sliders"] = [
    ["head", "Cabeça", "Menor", "Maior"], ["chin", "Queixo", "Curto", "Longo"],
    ["eye_size", "Tamanho dos olhos", "Pequenos", "Grandes"], ["eye_distance", "Distância dos olhos", "Juntos", "Afastados"],
    ["eye_height", "Altura dos olhos", "Baixos", "Altos"], ["brows", "Sobrancelhas", "Caídas", "Arqueadas"],
    ["nose_size", "Nariz", "Delicado", "Marcante"], ["mouth_width", "Largura da boca", "Estreita", "Larga"],
    ["mouth_height", "Altura da boca", "Baixa", "Alta"], ["ears", "Orelhas", "Pequenas", "Grandes"],
    ["shoulders", "Ombros", "Estreitos", "Largos"], ["hips", "Quadril", "Estreito", "Largo"],
]
save_dict(p, creator)

# --- Uniformes por carreira --------------------------------------------------
p = path("careers", "careers.json")
careers = load(p)
UNIFORMS = {
    "career.culinary": outfit("shirt", "pants", "formal", "fff4e2", "33302e", "33302e"),
    "career.sport": outfit("sport_tank", "bermuda", "high_sneakers", "c8553d", "33302e", "fff4e2"),
    "career.tech": outfit("sweatshirt", "jeans", "sneakers", "3f8f7b", "3f5f8a", "33302e"),
    "career.media": outfit("blazer", "pants", "formal", "3f5f8a", "4a4458", "6f4e37"),
    "career.art": outfit("striped_sweater", "overalls", "boots", "e2665a", "3f5f8a", "6f4e37"),
}
for career in careers:
    if career["id"] in UNIFORMS:
        career["uniform"] = UNIFORMS[career["id"]]
save_list(p, careers)

# --- Traços e aspirações -----------------------------------------------------
p = path("traits", "traits.json")
traits = upsert(load(p), [
    {"id": "trait.homebody", "display_name": "Amor pelo lar", "description": "Diverte-se mais dentro de casa.", "conflicts": ["trait.adventurer"], "gain": {"need.fun": 1.2}, "gain_where": "home"},
    {"id": "trait.adventurer", "display_name": "Espírito aventureiro", "description": "Diverte-se mais ao ar livre.", "conflicts": ["trait.homebody"], "gain": {"need.fun": 1.3}, "gain_where": "outdoor"},
    {"id": "trait.musical", "display_name": "Musical", "description": "Aprende música depressa e não larga o instrumento.", "xp": {"skill.music": 1.3}, "ads": {"int.music.play": 1.6}},
    {"id": "trait.gardener", "display_name": "Dedo verde", "description": "Mão boa para planta.", "xp": {"skill.gardening": 1.3}, "ads": {"int.garden": 1.6}},
    {"id": "trait.night_owl", "display_name": "Coruja", "description": "De noite cansa bem menos.", "conflicts": ["trait.early_bird"], "decay_when": {"from": 20, "to": 5, "factors": {"need.energy": 0.8}}},
    {"id": "trait.early_bird", "display_name": "Galo da manhã", "description": "De manhã cansa bem menos.", "conflicts": ["trait.night_owl"], "decay_when": {"from": 5, "to": 11, "factors": {"need.energy": 0.8}}},
    {"id": "trait.tidy", "display_name": "Ordem na casa", "description": "Arruma a bagunça sem ninguém pedir.", "conflicts": ["trait.slob"], "chore": 2.5},
    {"id": "trait.dreamer", "display_name": "Cabeça nas nuvens", "description": "Tem sempre um desejo a mais e muita imaginação.", "xp": {"skill.creativity": 1.2}, "extra_wants": 1},
])
save_list(p, traits)

p = path("aspirations", "aspirations.json")
aspirations = load(p)


def skill_goal(skill, level, label):
    return {"type": "skill", "skill": skill, "level": level, "text": "%s nível %d" % (label, level)}


upsert(aspirations, [
    {"id": "asp.athlete", "display_name": "Atleta", "description": "Quer o corpo em forma e o pódio.", "ads": {"int.treadmill.run": 1.3, "int.exercise": 1.3}, "goals": [
        skill_goal("skill.fitness", 3, "Fitness"), skill_goal("skill.fitness", 7, "Fitness"), {"type": "career_level", "level": 3, "text": "Chegar ao 3º cargo"}]},
    {"id": "asp.green", "display_name": "Dedo verde", "description": "Sonha com um jardim de dar inveja.", "ads": {"int.garden": 1.3}, "goals": [
        skill_goal("skill.gardening", 3, "Jardinagem"), skill_goal("skill.gardening", 6, "Jardinagem"), {"type": "friend", "text": "Fazer um amigo para mostrar o jardim"}]},
    {"id": "asp.music", "display_name": "Estrela da música", "description": "Quer ser ouvido por todo o bairro.", "ads": {"int.music.play": 1.3}, "goals": [
        skill_goal("skill.music", 3, "Música"), skill_goal("skill.music", 6, "Música"), skill_goal("skill.charisma", 3, "Carisma")]},
    {"id": "asp.home", "display_name": "Casa dos sonhos", "description": "Quer uma casa grande, bonita e paga.", "goals": [
        {"type": "funds", "amount": 10000, "text": "Juntar ƒ 10.000"}, {"type": "home_objects", "count": 45, "text": "Ter 45 objetos em casa"},
        {"type": "home_value", "amount": 30000, "text": "Casa e móveis valendo ƒ 30.000"}]},
])
REWARDS = {"asp.chef": ("obj.stove.good", "obj.reward.stove", "Fogão dourado"),
           "asp.heart": ("obj.armchair", "obj.reward.armchair", "Poltrona do coração"),
           "asp.artist": ("obj.easel", "obj.reward.easel", "Cavalete de ouro"),
           "asp.mind": ("obj.chess", "obj.reward.chess", "Xadrez de mestre"),
           "asp.athlete": ("obj.treadmill", "obj.reward.treadmill", "Esteira campeã"),
           "asp.green": ("obj.garden.tree", "obj.reward.tree", "Árvore dourada"),
           "asp.music": ("obj.piano", "obj.reward.piano", "Piano de estrela"),
           "asp.home": ("obj.fountain", "obj.reward.fountain", "Fonte dos sonhos")}
for entry in aspirations:
    entry["reward_object"] = REWARDS[entry["id"]][1]
save_list(p, aspirations)

# Objetos exclusivos: o móvel base em tons de ouro (ou rosa), liberado pela aspiração.
catalog = {}
for f in glob.glob(path("objects", "*.json")):
    if not f.endswith("rewards.json"):
        for o in load(f):
            catalog[o["id"]] = o
MAIN = ["#D9A93C", "#F2CC5C", "#B8862B"]
rewards = []
for asp, (base, new_id, name) in REWARDS.items():
    obj = copy.deepcopy(catalog[base])
    obj.update({"id": new_id, "display_name": name, "price": 900, "quality": 1.6, "variants": "1", "unlock": asp,
                "ambience": obj.get("ambience", 0) + 4})
    obj.pop("colors", None)
    tint = ["#D65F7E", "#E88AA0", "#B84A68"] if asp == "asp.heart" else MAIN
    for i, part in enumerate(obj["parts"]):
        if part.get("glow") or part.get("color", "").lower() in ("#2d2d33", "#cfe8ee", "#9fd0da"):
            continue
        part["color"] = tint[i % 3]
        part.pop("color2", None)
        if "style" in part:
            part["color2"] = "#FBE6C8"
    rewards.append(obj)
save_list(path("objects", "rewards.json"), rewards)

# --- Interações: que roupa cada uma pede, e "Editar aparência" ---------------
OUTFITS = {"int.bed.sleep": "sleep", "int.pool.dive": "swim", "int.pool.splash": "swim",
           "int.treadmill.run": "exercise", "int.exercise": "exercise", "int.stretch": "exercise"}
for f in glob.glob(path("interactions", "*.json")):
    with open(f, encoding="utf-8") as handle:
        text = handle.read()
    items = json.loads(text)
    changed = False
    for item in items:
        want = OUTFITS.get(item["id"])
        if want and item.get("outfit") != want:
            item["outfit"] = want
            changed = True
    if f.endswith("catalog.json"):
        upsert(items, [{"id": "int.look.edit", "display_name": "Editar aparência", "slots": ["use"], "anim": "use",
                        "max_minutes": 2, "autonomous": False, "optional_access": True, "edits_look": True}])
        changed = True
    if changed:
        save_list(f, items)

LOOK_OBJECTS = ("obj.wardrobe", "obj.dresser", "obj.vanity", "obj.mirror")
for f in glob.glob(path("objects", "*.json")):
    items = load(f)
    changed = False
    for item in items:
        if (item["id"] in LOOK_OBJECTS or "int.wardrobe.change" in item.get("interactions", [])) \
                and "int.look.edit" not in item["interactions"]:
            item["interactions"].append("int.look.edit")
            changed = True
    if changed:
        save_list(f, items)
print("ok")
