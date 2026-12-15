extends Node
## Разбирает все сценарии (story/*.txt и bar/dialogue/*.txt): ошибки синтаксиса, переходы в несуществующие
## сцены и сцены, до которых нельзя дойти ни с одной точки входа. Запуск: godot --headless --path . res://tests/lint_story.tscn
const StoryEngine = preload("res://scripts/story_engine.gd")
const ENTRIES := {
	"call_parents": ["mon", "tue", "wed", "thu", "fri", "sat", "sun"],
	"city_walk": ["first", "again"],
	"home": ["rest", "snack", "overtime"],
	"hanna_close": ["tue", "thu", "fri"],
	"ending": ["office", "bar", "balance", "pause"],
}

func _ready() -> void:
	var bad := 0
	var files := []
	for dir in ["res://data/story/", "res://scripts/bar/dialogue/"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".txt"):
				files.append(dir + f)
	for p in files:
		var e = StoryEngine.new()
		e.load_file(p)
		var name: String = p.get_file().get_basename()
		var entries: Array = ENTRIES.get(name, ["shift.start" if p.contains("/bar/") else "start"])
		var seen := {}
		var todo: Array = entries.duplicate()
		while todo.size() > 0:
			var k: String = todo.pop_back()
			if seen.has(k) or not e.knots.has(k):
				continue
			seen[k] = true
			for st in e.knots[k]:
				if st.has("to"):
					todo.append(st["to"])
		var unreach := []
		for k in e.knots:
			if not seen.has(k):
				unreach.append(k)
		for en in entries:
			if not e.knots.has(en):
				e.errors.append("нет точки входа «%s»" % en)
		if not unreach.is_empty():
			e.errors.append("недостижимы: " + ", ".join(unreach))
		if e.errors.is_empty():
			print("ok   %s (%d сцен)" % [p.get_file(), e.knots.size()])
		else:
			bad += 1
			print("FAIL %s" % p)
			for er in e.errors:
				print("     ", er)
	print("ИТОГ: ", "ok" if bad == 0 else "файлов с ошибками: %d" % bad)
	get_tree().quit(bad)
