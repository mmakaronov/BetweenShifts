extends Node
## Загружает все скрипты проекта и сообщает об ошибках разбора. Запуск как сцены (нужен autoload State):
## godot --headless --path . res://tests/load_all.tscn
func _ready() -> void:
	var bad := 0
	for p in ["res://scripts/state.gd", "res://scripts/story_engine.gd", "res://scripts/story_view.gd", "res://scripts/main.gd",
			"res://office/game.gd", "res://office/data.gd", "res://office/office_view.gd", "res://office/mini_dictation.gd",
			"res://office/mini_phone.gd", "res://bar/bar_view.gd", "res://bar/bar_data.gd", "res://ui/coach.gd", "res://ui/art.gd"]:
		var s = load(p)
		if s == null or not s.can_instantiate():
			print("ОШИБКА: ", p)
			bad += 1
	print("ИТОГ: ", "ok" if bad == 0 else "ошибок %d" % bad)
	get_tree().quit(bad)
