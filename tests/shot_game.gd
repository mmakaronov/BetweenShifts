extends Control
## Снимки экранов игры: титул, сцена, утро, офис с артом, вечер, расписание.
## godot --path . res://tests/shot_game.tscn -- <папка>
const Main = preload("res://scripts/main.gd")
var out := "user://"
var main

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	main = Main.new()
	add_child(main)
	await _snap("g0_title")
	State.new_game("normal")
	State.coach_on = false
	main._story("res://data/story/mon_morning.txt", "start")
	for i in 7:
		main.view._next()
		main.view._finish_typing()
	await _snap("g1_story")
	main._office()
	var ov = main.view
	for i in 6:
		if ov.g.pending.size() > 0:
			ov._pick(0)
	ov._act("folder", ov.g.folders[1]["id"])
	ov._act("doc", "A")
	ov._act("doc", "B")
	await get_tree().create_timer(0.6).timeout
	await _snap("g2_office")
	State.day_i = 1
	State.time = 7 * 60
	State.event("смены_все")
	main._morning()
	await _snap("g3_morning")
	State.time = 18 * 60
	main._evening()
	await _snap("g4_evening")
	State.day_i = 6
	main._schedule()
	await _snap("g5_schedule")
	get_tree().quit()

func _snap(n: String) -> void:
	for i in 4:
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(out.path_join(n + ".png"))
	print("снимок ", n)
