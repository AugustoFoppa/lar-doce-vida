class_name ScreenshotTaker
extends Node
## Espera alguns quadros, salva a tela em PNG e fecha o jogo (precisa de janela).

var path: String
var frames: int = 90


func _ready() -> void:
	_capture.call_deferred()


func _capture() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Captura de tela precisa de janela: rode sem --headless.")
		get_tree().quit(1)
		return
	for i: int in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var target: String = path
	if target.is_relative_path():
		# No editor, relativo ao projeto; no jogo exportado, à pasta do executável.
		var root: String = "res://" if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
		target = root.path_join(target)
	target = ProjectSettings.globalize_path(target)
	var folder: String = target.get_base_dir()
	DirAccess.make_dir_recursive_absolute(folder)
	if folder.get_file() == "screenshots":
		var ignore := FileAccess.open(folder.path_join(".gdignore"), FileAccess.WRITE)
		if ignore != null:
			ignore.close()
	var error: Error = get_viewport().get_texture().get_image().save_png(target)
	if error != OK:
		push_error("Falha ao salvar captura em %s (erro %d)" % [target, error])
		get_tree().quit(1)
		return
	print("Captura salva em ", target)
	get_tree().quit(0)
