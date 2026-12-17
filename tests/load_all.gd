extends Node
## Загружает все скрипты проекта и сообщает об ошибках разбора. Запуск как сцены (нужен autoload State):
## godot --headless --path . res://tests/load_all.tscn
func _ready() -> void:
	var bad := 0
	for p in ["res://scripts/state.gd", "res://scripts/story_engine.gd", "res://scripts/story_view.gd", "res://scripts/main.gd",
			"res://scripts/office/game.gd", "res://scripts/office/data.gd", "res://scripts/office/office_view.gd", "res://scripts/office/mini_dictation.gd",
			"res://scripts/office/mini_phone.gd", "res://scripts/bar/bar_view.gd", "res://scripts/bar/bar_data.gd", "res://ui/coach.gd", "res://ui/art.gd", "res://ui/city_transition.gd", "res://ui/textbox.gd", "res://scripts/sfx.gd", "res://template/DialogicFantasyMenu/main_menu.gd"]:
		var s = load(p)
		if s == null or not s.can_instantiate():
			print("ОШИБКА: ", p)
			bad += 1
	print("ИТОГ: ", "ok" if bad == 0 else "ошибок %d" % bad)
	get_tree().quit(bad)
