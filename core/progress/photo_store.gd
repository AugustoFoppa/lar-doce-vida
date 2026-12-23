class_name PhotoStore
extends RefCounted
## Fotos em user://fotos: um PNG e um .json com os dados de cada uma.

static var folder: String = "user://fotos"


## Grava e devolve o nome (sem extensão), ou "" se não deu.
static func save(image: Image, meta: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var base: String = "foto_" + Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	var name_: String = base
	var extra: int = 1
	while FileAccess.file_exists(path(name_)):
		extra += 1
		name_ = "%s_%d" % [base, extra]
	if image.save_png(path(name_)) != OK:
		return ""
	var file := FileAccess.open(folder.path_join(name_ + ".json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(meta, "\t"))
	return name_


static func path(name_: String) -> String:
	return folder.path_join(name_ + ".png")


## Nomes, da mais nova para a mais antiga.
static func list() -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open(folder)
	if dir == null:
		return result
	for file: String in dir.get_files():
		if file.ends_with(".png"):
			result.append(file.get_basename())
	result.sort_custom(func(a: String, b: String) -> bool:
		var ta: int = FileAccess.get_modified_time(path(a))
		var tb: int = FileAccess.get_modified_time(path(b))
		return a > b if ta == tb else ta > tb)
	return result


static func remove(name_: String) -> void:
	DirAccess.remove_absolute(path(name_))
	DirAccess.remove_absolute(folder.path_join(name_ + ".json"))


static func texture(name_: String, width: int = 0) -> Texture2D:
	if not FileAccess.file_exists(path(name_)):
		return null
	var image := Image.load_from_file(path(name_))
	if image == null:
		return null
	if width > 0 and image.get_width() > width:
		image.resize(width, maxi(image.get_height() * width / image.get_width(), 1), Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(image)
