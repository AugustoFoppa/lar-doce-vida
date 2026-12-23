class_name MeshCache
extends RefCounted
## Guarda as malhas já montadas (juntar malhas é caro). Móveis iguais e a mesma
## casa refeita (cada compra ou obra) reaproveitam o resultado.

static var _store: Dictionary[String, Array] = {}


## Preenche `parent` com as malhas de `key`; na primeira vez chama `build`, que
## deve pôr os nós em `parent`. Só guarda quando tudo são malhas simples.
static func fill(key: String, parent: Node3D, build: Callable) -> void:
	if _store.has(key):
		for entry: Dictionary in _store[key]:
			var node := MeshInstance3D.new()
			node.mesh = entry["mesh"]
			node.material_override = entry["material"]
			node.transform = entry["at"]
			node.cast_shadow = entry["shadow"]
			if entry["keep"]:
				node.set_meta(&"keep", true)
			parent.add_child(node)
		return
	var before: int = parent.get_child_count()
	build.call()
	var entries: Array = []
	for i: int in range(before, parent.get_child_count()):
		var child: Node = parent.get_child(i)
		# Sobra vazia de um enfeite cujas malhas já foram juntadas.
		if child.get_class() == "Node3D" and child.get_child_count() == 0:
			continue
		var mesh := child as MeshInstance3D
		if mesh == null or mesh.get_child_count() > 0 or not mesh.get_groups().is_empty():
			return
		entries.append({"mesh": mesh.mesh, "material": mesh.material_override, "at": mesh.transform,
				"shadow": mesh.cast_shadow, "keep": mesh.has_meta(&"keep")})
	_store[key] = entries
