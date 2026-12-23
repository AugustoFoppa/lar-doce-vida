extends SceneTree
## Junta capturas numa folha de contato:
##   godot --headless --path . -s res://tools/sheet.gd -- saida.png colunas largura img...


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var columns: int = args[1].to_int()
	var width: int = args[2].to_int()
	var images: Array[Image] = []
	for i: int in range(3, args.size()):
		images.append(Image.load_from_file(args[i]))
	var height: int = roundi(float(width) * images[0].get_height() / images[0].get_width())
	@warning_ignore("integer_division")
	var rows: int = (images.size() + columns - 1) / columns
	var sheet := Image.create_empty(columns * width, rows * height, false, Image.FORMAT_RGB8)
	sheet.fill(Color("#3c322e"))
	for i: int in images.size():
		var image: Image = images[i]
		image.convert(Image.FORMAT_RGB8)
		image.resize(width - 4, height - 4, Image.INTERPOLATE_LANCZOS)
		@warning_ignore("integer_division")
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(i % columns * width + 2, i / columns * height + 2))
	sheet.save_png(args[0])
	print("folha: ", args[0])
	quit()
