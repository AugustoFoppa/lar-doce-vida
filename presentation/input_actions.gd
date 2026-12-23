class_name InputActions
extends RefCounted
## Atalhos registrados por código (mais legível que o formato do project.godot).

const KEYS: Dictionary[StringName, Array] = {
	&"camera_forward": [KEY_W, KEY_UP],
	&"camera_back": [KEY_S, KEY_DOWN],
	&"camera_left": [KEY_A, KEY_LEFT],
	&"camera_right": [KEY_D, KEY_RIGHT],
	&"camera_rotate_left": [KEY_Q],
	&"camera_rotate_right": [KEY_E],
	&"clock_pause": [KEY_P, KEY_0],
	&"clock_speed_1": [KEY_1],
	&"clock_speed_2": [KEY_2],
	&"clock_speed_3": [KEY_3],
	&"clock_speed_ultra": [KEY_4],
	&"next_resident": [KEY_SPACE],
	&"center_resident": [KEY_C],
	&"close_menu": [KEY_ESCAPE],
	&"help": [KEY_F12],
	&"photo_mode": [KEY_F],
	&"photo_shot": [KEY_P],
	&"quick_save": [KEY_F5],
	&"quick_load": [KEY_F9],
	&"mode_live": [KEY_F1],
	&"mode_buy": [KEY_F2],
	&"mode_build": [KEY_F3],
	&"open_map": [KEY_F4, KEY_M],
	&"floor_up": [KEY_PAGEUP],
	&"floor_down": [KEY_PAGEDOWN],
	&"eyedropper": [KEY_I],
	&"walls_up": [KEY_HOME],
	&"walls_down": [KEY_END],
	&"rotate_piece_left": [KEY_COMMA],
	&"rotate_piece_right": [KEY_PERIOD],
	&"delete_piece": [KEY_DELETE, KEY_BACKSPACE],
}

## Atalhos com Ctrl.
const CTRL_KEYS: Dictionary[StringName, Array] = {
	&"undo": [KEY_Z],
	&"redo": [KEY_Y],
}


static func ensure_registered() -> void:
	for action: StringName in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for code: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = code
			InputMap.action_add_event(action, event)
	for action: StringName in CTRL_KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for code: Key in CTRL_KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = code
			event.ctrl_pressed = true
			InputMap.action_add_event(action, event)
