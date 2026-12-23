extends Node
## Ponta a ponta COM janela. A cena principal vira a cena atual (como no jogo
## normal) e um piloto na raiz mexe no jogo por cliques e teclas.
##   godot --path . res://tests/qa/e2e_boot.tscn -- --fase=1 --out=C:/pasta


func _ready() -> void:
	var driver: Node = (load("res://tests/qa/e2e_driver.gd") as GDScript).new()
	driver.name = "E2EDriver"
	get_tree().root.add_child.call_deferred(driver)
	get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
