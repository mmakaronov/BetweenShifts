extends Control
## Автопрохождение недели целиком: несколько стилей игрока проходят все семь дней — сцены, офис, бар,
## вечера, воскресное расписание — и доходят до финала. Проверяет, что нигде не застревает и не падает.
## Запуск: godot --headless --path . res://tests/week_test.tscn
## С окном и папкой снимков: godot --path . res://tests/week_test.tscn -- <папка>

const Main = preload("res://scripts/main.gd")

## Стили: какие смены взять, как отвечать, что делать вечером, какой финал собрать.
const POLICIES := [
	{"name": "жадный: все смены, переработки", "diff": "normal", "pick": "first", "shifts": 0, "fork": 4,
		"close": true, "big": ["bar", "julian_help", "julian_coffee", "ot", "rest"], "small": ["snack", "call"],
		"plan": ["bar", "balance", "office", "pause"]},
	{"name": "осторожный: две смены, отдых, звонки", "diff": "calm", "pick": "last", "shifts": 1, "fork": 1,
		"close": false, "big": ["bar", "julian_help", "hanna_dinner", "rest"], "small": ["call", "walk", "snack"],
		"plan": ["balance", "office", "bar", "pause"]},
	{"name": "сбалансированный: вт и чт, предупредил заранее", "diff": "normal", "pick": "first", "shifts": 2, "fork": 0,
		"close": true, "big": ["bar", "julian_help", "julian_coffee", "rest"], "small": ["walk", "call", "snack"],
		"plan": ["balance", "office", "bar", "pause"],
		"choose": {"wed_night.txt:start": 1, "mon_night.txt:call.money": 0, "sat_morning.txt:start": 1}},
	{"name": "офисный: без бара", "diff": "hard", "pick": "first", "shifts": 4, "fork": 0,
		"close": false, "big": ["julian_help", "ot", "julian_coffee", "rest"], "small": ["walk", "snack", "call"],
		"plan": ["office", "balance", "pause"]},
]

## Режим баланса (аргумент «balance»): игроки как люди — часть несостыковок в офисе пропускают,
## ответы выбирают по-разному. В конце печатается сводка: какие финалы открыты, сколько было сил и денег.
const BALANCE := [
	{"name": "барный: все смены, без переработок", "diff": "normal", "pick": "random", "miss": 0.35, "shifts": 0, "fork": 1,
		"close": true, "big": ["bar", "hanna_dinner", "rest"], "small": ["snack", "call"],
		"plan": ["bar", "balance", "office", "pause"]},
	{"name": "офисный: без бара, переработки", "diff": "normal", "pick": "random", "miss": 0.35, "shifts": 4, "fork": 0,
		"close": false, "big": ["ot", "julian_help", "julian_coffee", "rest"], "small": ["snack", "call", "walk"],
		"plan": ["office", "balance", "bar", "pause"]},
	{"name": "смешанный: вт и чт в баре, остальное офис", "diff": "normal", "pick": "random", "miss": 0.35, "shifts": 2, "fork": 0,
		"close": false, "big": ["bar", "ot", "julian_help", "julian_coffee", "rest"], "small": ["snack", "call"],
		"plan": ["balance", "office", "bar", "pause"]},
	{"name": "всё подряд: все смены и переработки", "diff": "normal", "pick": "random", "miss": 0.35, "shifts": 0, "fork": 1,
		"close": true, "big": ["bar", "ot", "julian_help", "julian_coffee", "rest"], "small": ["snack", "call"],
		"plan": ["balance", "bar", "office", "pause"]},
	{"name": "отдыхающий: одна смена, вечера дома", "diff": "normal", "pick": "random", "miss": 0.5, "shifts": 3, "fork": 0,
		"close": false, "big": ["bar", "rest"], "small": ["walk", "snack", "call"],
		"plan": ["balance", "bar", "office", "pause"]},
	{"name": "внимательный смешанный: вт и чт, почти без ошибок", "diff": "normal", "pick": "first", "miss": 0.1, "shifts": 2, "fork": 0,
		"close": true, "big": ["bar", "ot", "julian_help", "julian_coffee", "rest"], "small": ["snack", "call"],
		"plan": ["balance", "office", "bar", "pause"]},
	{"name": "осознанный баланс: вт и чт, предупреждает заранее, отдыхает", "diff": "normal", "pick": "random", "miss": 0.2, "shifts": 2, "fork": 0,
		"close": false, "big": ["bar", "julian_help", "ot", "rest"], "small": ["snack", "call"],
		"plan": ["balance", "office", "bar", "pause"],
		"choose": {"wed_night.txt:start": 1, "mon_night.txt:call.money": 0, "sat_morning.txt:start": 1}},
]

var policies: Array = POLICIES
var only := -1
var balance := false
var rng := RandomNumberGenerator.new()
var skip := {}
var m_min_energy := 999
var m_tired := 0
var m_opts := {}

var main
var run := 0
var out := ""
var shots := 0
var results: Array = []
var stuck_guard := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "balance":
			balance = true
			policies = BALANCE
		elif a.begins_with("only="):
			# только один стиль из списка баланса, номер с единицы
			only = int(a.substr(5)) - 1
		else:
			out = a
	if only >= 0:
		policies = [policies[only]]
	_start_run()


func _policy() -> Dictionary:
	return policies[run]


func _start_run() -> void:
	if main != null:
		main.queue_free()
	main = Main.new()
	add_child(main)
	main.autoplay = _auto
	State.coach_on = false
	rng.seed = 1000 + run
	skip = {}
	m_min_energy = 999
	m_tired = 0
	m_opts = {}
	print("\n=== Прогон %d: %s ===" % [run + 1, _policy()["name"]])
	main._new_game(_policy()["diff"])


func _auto(kind: String, node) -> void:
	call_deferred("_drive", kind, node)


func _shot(name: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await get_tree().create_timer(0.25).timeout
	shots += 1
	get_viewport().get_texture().get_image().save_png(out.path_join("w%d_%02d_%s.png" % [run + 1, shots, name]))


func _pick_index(opts: Array, ok_fn: Callable) -> int:
	var ok := []
	for i in opts.size():
		if ok_fn.call(opts[i]):
			ok.append(i)
	if ok.is_empty():
		return -1
	match _policy()["pick"]:
		"first":
			return ok[0]
		"random":
			return ok[rng.randi() % ok.size()]
	return ok[ok.size() - 1]


func _drive(kind: String, node) -> void:
	if not is_instance_valid(node):
		return
	match kind:
		"story":
			_drive_story(node)
		"office":
			_drive_office(node)
		"bar":
			_drive_bar(node)
		"morning":
			if State.energy < 45:
				m_tired += 1
			if State.day() == "tue":
				await _shot("morning")
			main._next_step()
		"close":
			if _policy()["close"]:
				main._do_close()
			else:
				main._next_step()
		"evening":
			_drive_evening()
		"schedule":
			_drive_schedule()
		"final":
			_finish_run()


func _drive_story(sv) -> void:
	var file: String = sv.path.get_file()
	for i in 600:
		if sv.e == null or not is_instance_valid(sv):
			return
		if sv.e.state == "choice":
			sv._finish_typing()
			var idx := -1
			if file == "tue_morning.txt" and sv.e.label == "start":
				idx = min(_policy()["shifts"], sv.e.options.size() - 1)
			var key: String = file + ":" + sv.e.label
			if _policy().get("choose", {}).has(key):
				idx = min(int(_policy()["choose"][key]), sv.e.options.size() - 1)
			if idx < 0:
				idx = _pick_index(sv.e.options, func(o): return sv.e.option_ok(o)[0])
			sv._choose(idx)
		else:
			sv._next()
	push_error("сцена %s не закончилась" % file)


func _drive_bar(bv) -> void:
	var e = bv.e
	for i in 3000:
		if not is_instance_valid(bv):
			return
		if bv.screen == "end":
			bv._finish_week()
			return
		bv.anim_start = 0
		match e.state:
			"choice":
				bv._finish_typing(false)
				var idx := _pick_index(e.options, func(o): return e.option_ok(o)[0])
				bv._choose(idx)
			"mix":
				var rec: Dictionary = e.recipe(e.order["recipes"][0])
				bv.drink = {"honey": rec["taste"][0], "zest": rec["taste"][1], "worm": rec["taste"][2],
					"ice": rec["ice"], "soda": rec["soda"], "alc": int(e.order["min"])}
				bv._serve()
			_:
				bv._next()
	push_error("смена не закончилась")


func _mini(ov) -> Node:
	if ov.g.mini.is_empty():
		return null
	for c in ov.get_children():
		if (c.get_script() == ov.MiniDict or c.get_script() == ov.MiniPhone) and not c.is_queued_for_deletion():
			return c
	return null


func _drive_office(ov) -> void:
	var g = ov.g
	var tries := {}
	for i in 900:
		if not is_instance_valid(ov) or ov.screen == "done":
			return
		var m := _mini(ov)
		if m == null and not g.mini.is_empty():
			ov._refresh()
			continue
		if m != null:
			if m.get("answer") != null and m.has_method("_pick"):
				m._pick(m.answer)
			elif m.get("input") != null:
				m.input.text = m.target
				m._finish()
			continue
		if g.pending.size() > 0:
			var ev: Dictionary = g.build_event(g.pending[0])
			var opts: Array = ev["options"]
			var idx := 0
			if g.pending[0]["id"] == "K15":
				idx = _policy()["fork"]
				if idx >= opts.size() or not opts[idx]["ok"]:
					idx = 0
			else:
				idx = max(0, _pick_index(opts, func(o): return o["ok"]))
			ov._pick(idx)
			continue
		# как сделал бы внимательный игрок: сначала Сводка, потом папки с ближайшим сроком
		var f = null
		for ff in g.folders:
			if ff["visible"] and not ff["closed"] and ff["with"] == "":
				if f == null or ff.get("summary", false) or (not f.get("summary", false) and int(ff["deadline"]) < int(f["deadline"])):
					f = ff
		if f == null:
			ov._on_end()
			ov._confirm_yes()
			continue
		if g.current != f["id"]:
			ov._act("folder", f["id"])
			continue
		var acted := false
		for d in f["docs"]:
			if not f["read"].has(d["id"]):
				ov._act("doc", d["id"])
				acted = true
				break
		if acted:
			continue
		var n := int(tries.get(f["id"], 0))
		if i > 880:
			print("  iter ", i, " folder ", f["id"], " n=", n, " found=", f["found"], " sel=", ov.sel)
		for ci in f["contras"].size():
			if f["found"][ci] or n > 6 or _missed(f, ci):
				continue
			var p: Array = f["contras"][ci]["pairs"][min(n / 2, f["contras"][ci]["pairs"].size() - 1)]
			if (String(p[0]).begins_with("J.") or String(p[1]).begins_with("J.")) and not f["journal_req"]:
				ov._act("journal")
			else:
				ov.sel = ""
				ov._act("fact", p[0])
				if String(p[1]).begins_with("P"):
					ov._act("rule", p[1])
				else:
					ov._act("fact", p[1])
			tries[f["id"]] = n + 1
			acted = true
			break
		if acted:
			continue
		var k: String = f["correct"]
		var missed_any := false
		for ci in f["contras"].size():
			if not f["found"][ci] and _missed(f, ci):
				missed_any = true
		# пропустил несостыковку — значит, думает, что всё в порядке
		if missed_any and g.can_stamp(f, "approve")[0]:
			k = "approve"
		if not g.can_stamp(f, k)[0]:
			k = "done" if f.get("summary", false) else "irina"
		if i > 880:
			print("  stamp ", f["id"], " ", k, " ", g.can_stamp(f, k), " blocked=", g.blocked(), " n=", n)
		ov._act("stamp", k)
	push_error("день в офисе не закончился: " + g.day)
	print("  t=%d pending=%s mini=%s current=%s over=%s screen=%s" % [g.t, str(g.pending), str(g.mini), g.current, str(g.day_over), ov.screen])
	for ff in g.folders:
		print("  ", ff["id"], " vis=", ff["visible"], " closed=", ff["closed"], " with=", ff["with"], " found=", ff["found"], " read=", ff["read"].keys())


## Пропустит ли этот игрок несостыковку: решается один раз на папку и несостыковку.
func _missed(f: Dictionary, ci: int) -> bool:
	var key := "%s#%d#%s" % [f["id"], ci, State.day()]
	if not skip.has(key):
		skip[key] = rng.randf() < float(_policy().get("miss", 0.0))
	return skip[key]


func _drive_evening() -> void:
	m_min_energy = min(m_min_energy, State.energy)
	stuck_guard += 1
	if stuck_guard > 40:
		push_error("вечер зациклился")
		main._go_sleep()
		return
	var acts: Array = main._actions()
	var big_limit := 2 if State.day() == "sat" else 1
	var big_count := int(State.flags.get("big_count_" + State.day(), 0))
	var avail := {}
	for a in acts:
		var free: bool = (big_count < big_limit) if a[2] else State.small_done == ""
		if a[6] and free:
			avail[a[0]] = a
	if State.day() == "wed" and not State.flags.has("shot_evening"):
		State.flags["shot_evening"] = true
		await _shot("evening")
	for id in _policy()["big"]:
		if avail.has(id):
			if id == "bar" and State.shift_today() != "taken":
				continue
			stuck_guard = 0
			main._do_action(avail[id])
			return
	for id in _policy()["small"]:
		if avail.has(id):
			stuck_guard = 0
			main._do_action(avail[id])
			return
	stuck_guard = 0
	main._go_sleep()


func _drive_schedule() -> void:
	await _shot("schedule")
	var opts: Dictionary = State.ending_options()
	m_opts = opts
	for kind in _policy()["plan"]:
		var s := {"office": true, "home": false, "eve": ["free", "free", "free", "free", "free"]}
		match kind:
			"office":
				pass
			"bar":
				s = {"office": false, "home": false, "eve": ["bar", "bar", "bar", "bar", "free"]}
			"balance":
				s["eve"] = ["bar", "free", "bar", "free", "free"]
			"pause":
				s["home"] = true
		if kind == "pause" or opts.get(kind, [false])[0]:
			main.sched = s
			main._confirm_plan()
			return
	main.sched = {"office": true, "home": true, "eve": ["free", "free", "free", "free", "free"]}
	main._confirm_plan()


func _finish_run() -> void:
	await _shot("final")
	var r := {"name": _policy()["name"], "ending": State.ending, "money": State.money, "energy": State.energy_sunday,
		"debt": State.debt, "bar": State.bar_done, "skills": State.skills.keys(),
		"trust": {"Ирина": State.trust("Ирина"), "Ханна": State.trust("Ханна"), "Джулиан": State.trust("Джулиан"), "Вера": State.trust("Вера")}}
	r["open"] = m_opts.keys().filter(func(k): return m_opts[k][0])
	r["min_energy"] = m_min_energy
	r["tired"] = m_tired
	results.append(r)
	print("финал: %s · деньги %d · силы в вс %d · долг %d · смен %d · умения %s · доверие %s" % [
		r["ending"], r["money"], r["energy"], r["debt"], r["bar"], str(r["skills"]), str(r["trust"])])
	if balance:
		print("баланс: открыто %s · меньше всего сил вечером %d · усталых утр %d" % [str(r["open"]), r["min_energy"], r["tired"]])
	run += 1
	if run < policies.size():
		_start_run()
		return
	if balance:
		print("\nСВОДКА БАЛАНСА")
		for x in results:
			print("  %-50s финал %-8s открыто %-28s сил: мин %3d, вс %3d, усталых утр %d · деньги %4d · Ирина %d, Ханна %d, Вера %d · смен %d" % [
				x["name"], x["ending"], ",".join(x["open"]), x["min_energy"], x["energy"], x["tired"], x["money"],
				x["trust"]["Ирина"], x["trust"]["Ханна"], x["trust"]["Вера"], x["bar"]])
	var ok := results.size() == policies.size()
	for x in results:
		if x["ending"] == "":
			ok = false
	print("\nИТОГ: ", "ok — все прогоны дошли до финала" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
