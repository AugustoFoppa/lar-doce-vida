class_name LaunchOptions
extends RefCounted
## Argumentos de usuário (depois de `--`):
##   --screenshot=caminho.png  --scenario=nome  --yaw=30  --zoom=14  --frames=90  --hour=18.5

var screenshot_path: String = ""
var scenario: String = "default"
var yaw: float = NAN
var zoom: float = NAN
var frames: int = 90
var hour: float = NAN  ## força a hora do jogo (capturas de luz)


static func parse(args: PackedStringArray) -> LaunchOptions:
	var options := LaunchOptions.new()
	for arg: String in args:
		var key: String = arg.get_slice("=", 0)
		var value: String = arg.substr(key.length() + 1)
		match key:
			"--screenshot":
				options.screenshot_path = value
			"--scenario":
				options.scenario = value
			"--yaw":
				options.yaw = value.to_float()
			"--zoom":
				options.zoom = value.to_float()
			"--hour":
				options.hour = value.to_float()
			"--frames":
				options.frames = maxi(value.to_int(), 1)
	return options
