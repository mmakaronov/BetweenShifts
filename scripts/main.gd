extends Control
## Неделя Алекса: собирает дни из шагов (сцена, офис, бар, утро, вечер, сон) и ведёт игрока по ним.
## Правила и числа — в State (scripts/state.gd), тексты — в story/*.txt и bar/dialogue/*.txt.

const StoryView = preload("res://scripts/story_view.gd")
const OfficeView = preload("res://scripts/office/office_view.gd")
const BarView = preload("res://scripts/bar/bar_view.gd")
const Coach = preload("res://ui/coach.gd")
const CityTransition = preload("res://ui/city_transition.gd")
const Fonts = preload("res://ui/fonts.gd")

const W := 1600.0
const H := 900.0
const C_BG := Color("#151a26")
const C_PANEL := Color("#1f2636")
const C_EDGE := Color("#3a4660")
const C_INK := Color("#eef2fa")
const C_MUTED := Color("#9aa6bf")
const C_ACCENT := Color("#7fd6e0")
const C_WARN := Color("#ff8a7e")
const C_GOOD := Color("#9fe3a8")
const C_GOLD := Color("#ffd27a")

var steps: Array = []
var view: Node
## Автоигрок для тестов: если задан, сам выбирает на экранах недели.
var autoplay: Callable
var picked_big := ""
var office_start_energy := 0


func _ready() -> void:
	size = Vector2(W, H)
	# персонажи в рост выходят за нижний край кадра — за кадром их не видно и на полосах по краям
	clip_contents = true
	_fit_to_viewport()
	get_viewport().size_changed.connect(_fit_to_viewport)
	# полосы по краям при другом соотношении сторон — чёрные, как в кино
	RenderingServer.set_default_clear_color(Color.BLACK)
	theme = Fonts.theme(20)
	_hide_dialogic_layers()
	if State.test_jump != "":
		var where: String = State.test_jump
		State.test_jump = ""
		if where == "new":
			_begin_week()
		else:
			_jump_tuesday(where)
		return
	if SaveManager.has_any_slot() and State.save_stage != "":
		_resume_stage(State.save_stage)
	else:
		_title()


## Экраны свёрстаны под 1600×900. Масштаб одинаковый по обеим осям, чтобы текст не растягивался
## на мониторах не 16:9; лишнее место остаётся полосами по краям. Пересчитывается при смене размера окна.
func _fit_to_viewport() -> void:
	var vp := get_viewport_rect().size
	var k: float = min(vp.x / W, vp.y / H)
	scale = Vector2(k, k)
	position = ((vp - Vector2(W, H) * k) / 2.0).floor()


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.physical_keycode == KEY_F11:
		var m := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif ev.physical_keycode == KEY_ESCAPE and pause_layer != null:
		_pause_close()
	elif ev.physical_keycode == KEY_F5:
		# пишется начало текущего этапа, поэтому F5 можно нажимать где угодно
		if SaveManager.save_to_slot("slot_0") == OK:
			print("Сохранено в slot_0: ", State.checkpoint_data.get("save_stage", ""))

func _open_main_menu() -> void:
	get_tree().change_scene_to_file("res://template/DialogicFantasyMenu/main_menu.tscn")

func _hide_dialogic_layers() -> void:
	if Dialogic.has_method("end_timeline"):
		Dialogic.end_timeline()
	if Dialogic.has_method("clear"):
		Dialogic.clear()
	_hide_dialogic_canvas_layers(get_tree().root)

func _hide_dialogic_canvas_layers(node: Node) -> void:
	for c in node.get_children():
		if c is CanvasLayer:
			var nm := String(c.name).to_lower()
			if nm.contains("dialogic") or nm.contains("fantasy") or nm.contains("textbox") or nm.contains("style"):
				c.visible = false
		_hide_dialogic_canvas_layers(c)
# ---------------------------------------------------------------- помощники интерфейса

func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	view = null
	pause_layer = null
	var r := ColorRect.new()
	r.color = C_BG
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)


func _sb(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, r: int = 12, pad: int = 18) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(r)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s


func _lbl(text: String, size: int = 21, color: Color = C_INK, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if size >= 26:
		l.add_theme_font_override("font", Fonts.bold())
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _btn(text: String, cb: Callable, enabled: bool = true, tip: String = "", primary: bool = false, size: int = 21) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	var bg := C_ACCENT if primary else Color("#2a3348")
	b.add_theme_stylebox_override("normal", _sb(bg, C_EDGE if not primary else bg, 1, 10, 18))
	b.add_theme_stylebox_override("hover", _sb(bg.lightened(0.12), C_ACCENT, 2, 10, 18))
	b.add_theme_stylebox_override("pressed", _sb(bg.lightened(0.2), C_ACCENT, 2, 10, 18))
	b.add_theme_stylebox_override("disabled", _sb(Color("#1d2230"), Color("#2a3142"), 1, 10, 18))
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, Color("#10202a") if primary else C_INK)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	b.pressed.connect(cb)
	return b


func _vbox(sep: int = 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


func _hbox(sep: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


func _panel(min_w: float, bg: Color = C_PANEL, edge: Color = C_EDGE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(bg, edge, 2, 18, 34))
	p.custom_minimum_size = Vector2(min_w, 0)
	return p


func _centered(min_w: float) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var p := _panel(min_w)
	cc.add_child(p)
	var v := _vbox(14)
	p.add_child(v)
	return v


func _status_line() -> HBoxContainer:
	var h := _hbox(26)
	h.add_child(_lbl("%s · %s" % [State.day_name(), State.hm(State.time)], 21, C_INK))
	h.add_child(_lbl("силы %d · %s" % [State.energy, State.state_name()], 21, C_GOLD if State.energy >= 30 else C_WARN))
	h.add_child(_lbl("деньги %d" % State.money, 21, C_GOOD))
	return h


func _coach_at(target, id: String, text: String) -> void:
	if not State.coach_on or State.coach_done.has(id):
		return
	var c := Coach.new()
	add_child(c)
	c.setup(target, text, _coach_ok.bind(id), _coach_off, C_ACCENT, C_INK, Color("#1b2232"))


func _coach_ok(id: String) -> void:
	State.coach_done[id] = true
	for c in get_children():
		if c is Coach:
			c.queue_free()


func _coach_off() -> void:
	State.coach_on = false
	for c in get_children():
		if c is Coach:
			c.queue_free()


# ---------------------------------------------------------------- титул

var show_how := false


func _title() -> void:
	_clear()
	Sfx.set_bed("calm")
	var v := _centered(1120)
	v.add_child(_lbl("Between Shifts", 46, C_ACCENT))
	v.add_child(_lbl("Одна неделя Алекса. Он только переехал в большой город: днём испытательный срок в отделе претензий, вечером — стойка бара у дома. Сил, времени и денег всегда меньше, чем людей, которых не хочется подвести.", 23, C_INK, true))
	v.add_child(_lbl("Играть нужно только мышью. Когда что-то понадобится впервые, игра подсветит нужное место и подскажет, что делать.", 20, C_MUTED, true))
	if SaveManager.has_any_slot():
		var cont := _btn("Продолжить неделю", _continue, true, "", true, 22)
		cont.custom_minimum_size = Vector2(0, 54)
		v.add_child(cont)
	v.add_child(_lbl("Новая неделя — выбери, какой она будет:", 21, C_INK))
	var row := _hbox(14)
	v.add_child(row)
	for id in ["calm", "normal", "hard"]:
		var d: Dictionary = State.DIFF[id]
		var card := _vbox(8)
		card.custom_minimum_size = Vector2(340, 0)
		var b := _btn(d["name"], _new_game.bind(id), true, "", id == "normal", 22)
		b.custom_minimum_size = Vector2(340, 56)
		card.add_child(b)
		card.add_child(_lbl(d["about"], 18, C_MUTED, true))
		row.add_child(card)
	var jump := _hbox(12)
	v.add_child(jump)
	jump.add_child(_lbl("Сразу ко дню:", 18, C_MUTED))
	jump.add_child(_btn("Вторник · офис", _jump_tuesday.bind("office"), true, "Обычная неделя с вторника: понедельник пропущен, все смены у Ханны взяты", false, 18))
	jump.add_child(_btn("Вторник · бар", _jump_tuesday.bind("bar"), true, "Обычная неделя со смены во вторник, 19:00", false, 18))
	var h := _hbox(12)
	v.add_child(h)
	h.add_child(_btn("Скрыть, как играть" if show_how else "Как играть", _toggle_how, true, "", false, 18))
	h.add_child(_btn("В главное меню", _open_main_menu, true, "Перейти в главное меню", false, 18))
	h.add_child(_btn("Подсказки: включены" if State.coach_on else "Подсказки: выключены", _toggle_coach, true, "", false, 18))
	if show_how:
		for r in [
			"Неделя идёт с понедельника по воскресенье. Будни — офис днём, вечер — твой выбор.",
			"Вечером успеваешь одно большое дело (смена в баре, встреча, отдых) и одно маленькое (перекус, прогулка, звонок домой).",
			"Силы — общие для офиса и бара. Чем раньше ляжешь, тем больше их будет утром.",
			"В субботу в полночь — аренда, 300. Деньги приходят из бара сразу, а из офиса — авансом в пятницу.",
			"Обещания лежат в телефоне, больше трёх не помещается (смены в баре не в счёт). Предупредить заранее всегда дешевле, чем в последний момент.",
			"Доверие людей не показывается числами — его слышно по тому, как с тобой говорят.",
			"В воскресенье ты сам решаешь, какой будет следующая неделя. Правильного финала нет.",
		]:
			v.add_child(_lbl("•  " + r, 19, C_INK, true))


func _toggle_how() -> void:
	show_how = not show_how
	_title()


func _toggle_coach() -> void:
	State.coach_on = not State.coach_on
	_title()


func _new_game(diff: String) -> void:
	var coach_on: bool = State.coach_on
	State.new_game(diff)
	State.coach_on = coach_on
	_begin_week()


## Новая неделя: пролог (поезд и квартира накануне), потом понедельник.
func _begin_week() -> void:
	StoryView.clear_history()
	steps = [{"t": "story", "file": "res://data/story/prologue.txt", "label": "start", "hud": false}, {"t": "start_day"}]
	_next_step()


## Быстрый вход во вторник с титула — чтобы не проходить понедельник ради проверки офиса или бара.
## Неделя обычная, как после понедельника с полным расписанием. Сохранение не трогаем до первого сна.
func _jump_tuesday(where: String) -> void:
	var coach_on: bool = State.coach_on
	State.new_game("normal")
	State.coach_on = coach_on
	State.next_day()
	State.event("смены_все")
	State.add_trust("Ханна", 1)
	State.flags["took_tuesday"] = true
	if where == "office":
		State.time = 9 * 60
		steps = [{"t": "office"}, {"t": "evening"}, {"t": "sleep"}]
	else:
		State.time = State.shift_start("tue")
		steps = [{"t": "bar", "day": "tuesday"}, {"t": "evening"}, {"t": "sleep"}]
	_next_step()


func _continue() -> void:
	var latest: String = SaveManager.get_latest_slot()
	if latest != "" and SaveManager.load_from_slot(latest):
		_resume_stage(State.save_stage)

func _is_saveable(stage: String) -> bool:
	if stage.begins_with("bar_"):
		return true
	return stage in ["card", "morning", "office", "close", "evening", "schedule"]

func _stage_for_step(s: Dictionary) -> String:
	match s["t"]:
		"card": return "card"
		"morning": return "morning"
		"office": return "office"
		"bar": return "bar_" + String(s["day"])
		"close": return "close"
		"evening": return "evening"
		"sleep": return "sleep"
		"schedule": return "schedule"
		"ending": return "ending"
		"final": return "final"
		"story": return "story_" + String(s["file"]).get_file().get_basename()
	return ""


func _stage_id(stage: String) -> int:
	## Возвращает индекс этапа в steps для продолжения. Используется в _resume_stage.
	## card=0, morning=1, office=2, evening=3, sleep=4, close=5, schedule=6, ending=7, final=8
	## bar_* и story_* обрабатываются в _resume_stage отдельно
	match stage:
		"card": return 0
		"morning": return 1
		"office": return 2
		"evening": return 3
		"sleep": return 4
		"close": return 5
		"schedule": return 6
		"ending": return 7
		"final": return 8
	return 0


# ---------------------------------------------------------------- дни недели

func _start_day(save: bool = true) -> void:
	if save:
		State.save_stage = "card"
		State.office_entry_energy = 0
		State.office_entry_time = 0
		State.bar_entry_energy = 0
		State.bar_entry_time = 0
		State.checkpoint()
		SaveManager.save_to_slot("autosave")
	steps = _day_steps(State.day())
	_next_step()


## Восстанавливает игру с указанной стадии. Используется при загрузке слота.
func _resume_stage(stage: String) -> void:
	if stage == "":
		_title()
		return
	var day := State.day()

	if stage == "card":
		steps = _day_steps(day)
		_next_step()
		return

	if stage.begins_with("bar_"):
		var day_id := stage.substr(4)
		if State.bar_entry_time > 0:
			State.energy = State.bar_entry_energy
			State.time = State.bar_entry_time
		match day_id:
			"monday":
				steps = [{"t": "bar", "day": "monday"}, _st("mon_night"), {"t": "sleep"}]
			"saturday":
				steps = [{"t": "bar", "day": "saturday"}, {"t": "evening"},
					{"t": "do", "f": State.pay_rent}, _st("sat_rent"), {"t": "sleep"}]
			_:
				steps = [{"t": "bar", "day": day_id}, {"t": "close"}, {"t": "evening"}, {"t": "sleep"}]
		_next_step()
		return

	if stage == "office":
		if State.office_entry_time > 0:
			State.energy = State.office_entry_energy
			State.time = State.office_entry_time
		steps = _day_steps(day)
		var office_idx := -1
		for i in range(steps.size()):
			if steps[i]["t"] == "office":
				office_idx = i
				break
		if office_idx >= 0:
			steps = steps.slice(office_idx)
		else:
			steps = [{"t": "office"}, {"t": "evening"}, {"t": "sleep"}]
		_next_step()
		return

	if stage == "close":
		steps = [{"t": "close"}, {"t": "evening"}, {"t": "sleep"}]
		_next_step()
		return

	# morning, evening, schedule, ending, final — ищем шаг в _day_steps
	steps = _day_steps(day)
	var idx := -1
	for i in range(steps.size()):
		if steps[i]["t"] == stage:
			idx = i
			break
	if idx >= 0:
		steps = steps.slice(idx)
		_next_step()
	else:
		steps = _day_steps(day)
		_next_step()


func _st(file: String, label: String = "start") -> Dictionary:
	return {"t": "story", "file": "res://data/story/%s.txt" % file, "label": label}


func _day_steps(d: String) -> Array:
	var s: Array = [{"t": "card"}]
	match d:
		"mon":
			s += [_st("mon_morning"), {"t": "office"}, {"t": "do", "f": _to_bar_monday},
				{"t": "bar", "day": "monday"}, _st("mon_night"), {"t": "sleep"}]
		"tue":
			s += [{"t": "morning"}, _st("tue_morning"), {"t": "office"}, {"t": "evening"}, {"t": "sleep"}]
		"wed":
			s += [{"t": "morning"}, _st("wed_office"), {"t": "evening"},
				{"t": "if", "c": _thu_taken, "then": [{"t": "do", "f": _to_2230}, _st("wed_night")]}, {"t": "sleep"}]
		"thu":
			s += [{"t": "morning"}, {"t": "office"},
				{"t": "if", "c": _thu_taken, "then": [{"t": "bar", "day": "thursday"}, {"t": "close"}]},
				{"t": "evening"}, {"t": "sleep"}]
		"fri":
			s += [{"t": "morning"}, {"t": "office"}, {"t": "evening"}, {"t": "sleep"}]
		"sat":
			s += [{"t": "morning"}, _st("sat_morning"), {"t": "evening"},
				{"t": "do", "f": State.pay_rent}, _st("sat_rent"), {"t": "sleep"}]
		"sun":
			s += [_st("sun_morning"), {"t": "if", "c": _irina_letter, "then": [_st("sun_irina")]},
				_st("sun_hanna"), _st("sun_julian"), {"t": "schedule"}, {"t": "ending"}, _st("people"), {"t": "final"}]
	return s


func _thu_taken() -> bool:
	return State.shifts.get("thu", "") == "taken"


func _irina_letter() -> bool:
	return State.office_offer()


func _to_2230() -> void:
	State.time = max(State.time, 22 * 60 + 30)


func _to_bar_monday() -> void:
	State.time = 20 * 60 + 10


func _next_step() -> void:
	if steps.is_empty():
		return
	var s: Dictionary = steps.pop_front()
	var st := _stage_for_step(s)
	if st != "":
		State.save_stage = st
		# офис и бар берут контрольную точку сами, когда запомнят силы и время входа
		if _is_saveable(st) and st != "office" and not st.begins_with("bar_"):
			State.checkpoint()
	if autoplay.is_valid():
		if s["t"] == "card":
			print("  ~ %s: силы %d, деньги %d, Ирина %d, Ханна %d, Джулиан %d, Вера %d, умения %s" % [State.day(), State.energy, State.money,
				State.trust("Ирина"), State.trust("Ханна"), State.trust("Джулиан"), State.trust("Вера"), str(State.skills.keys())])
		print("  · %s %s %s %s" % [State.day(), State.hm(State.time), s["t"], s.get("file", s.get("day", ""))])
	match s["t"]:
		"card":
			_day_card()
		"story":
			_story(s["file"], s.get("label", "start"), s.get("hud", true))
		"start_day":
			_start_day()
		"office":
			_go("Офис", "%s · %s" % [State.day_name(), State.hm(State.time)], _office)
		"bar":
			_go("Бар", "%s · %s" % [State.day_name(), State.hm(State.time)], _bar.bind(s["day"]))
		"close":
			_close_offer()
		"morning":
			_morning()
		"evening":
			_evening()
		"sleep":
			_sleep()
		"do":
			s["f"].call()
			_next_step()
		"if":
			if s["c"].call():
				steps = s["then"] + steps
			_next_step()
		"schedule":
			_schedule()
		"ending":
			_story("res://data/story/ending.txt", State.ending)
		"final":
			_final()


func _day_card() -> void:
	_clear()
	var sub := {"mon": "Первый день на новом месте.", "tue": "Первый настоящий рабочий день.",
		"wed": "Середина недели. Тихо — пока.", "thu": "Сводка для директора. И особый вечер в баре.",
		"fri": "Аванс. И разговор с Ириной.", "sat": "Большая ночь в баре. В полночь — аренда.",
		"sun": "Последний день недели. И первый — следующей."}
	if autoplay.is_valid():
		_next_step.call_deferred()
		return
	var tr := CityTransition.new()
	tr.setup(State.day_name(), "%s\n%s" % [State.DAY_DATES[State.day()], sub[State.day()]], "Начать день")
	view = tr
	add_child(tr)
	tr.finished.connect(_next_step)


## Дорога между местами: город и машины на пару секунд, клик — пропустить.
func _go(title: String, sub: String, then: Callable) -> void:
	if autoplay.is_valid():
		then.call()
		return
	_clear()
	var tr := CityTransition.new()
	tr.setup(title, sub, "", 2600)
	view = tr
	add_child(tr)
	tr.finished.connect(then)


# ---------------------------------------------------------------- меню паузы

var pause_layer: Control
var pause_from := 0


func _pause_menu() -> void:
	if pause_layer != null:
		_pause_close()
		return
	if is_instance_valid(view):
		view.set_process(false)
		view.set_process_unhandled_input(false)
	pause_from = Time.get_ticks_msec()
	pause_layer = Control.new()
	pause_layer.size = Vector2(W, H)
	pause_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(pause_layer)
	_pause_fill()


func _pause_fill() -> void:
	for c in pause_layer.get_children():
		c.queue_free()
	var dark := ColorRect.new()
	dark.color = Color(0.02, 0.03, 0.07, 0.78)
	dark.size = Vector2(W, H)
	pause_layer.add_child(dark)
	var p := _panel(520)
	pause_layer.add_child(p)
	var v := _vbox(12)
	p.add_child(v)
	v.add_child(_lbl("Пауза", 34, C_ACCENT))
	v.add_child(_btn("Продолжить", _pause_close, true, "", true, 22))
	var saved := _lbl("", 18, C_GOOD)
	v.add_child(_btn("Сохранить", func():
		var ok := SaveManager.save_to_slot("slot_0") == OK
		saved.text = "Сохранено: игра продолжится с начала этой сцены." if ok else "Здесь сохранить нельзя — подожди следующей сцены.", true, "", false, 22))
	v.add_child(saved)
	var sp: Array = StoryView.SPEEDS[StoryView.speed_i]
	v.add_child(_btn("Скорость текста: " + sp[1], func():
		StoryView.speed_i = (StoryView.speed_i + 1) % StoryView.SPEEDS.size()
		_pause_fill(), true, "", false, 22))
	v.add_child(_btn("Подсказки: включены" if State.coach_on else "Подсказки: выключены", func():
		State.coach_on = not State.coach_on
		_pause_fill(), true, "", false, 22))
	v.add_child(_btn("Во весь экран (F11)", func():
		var m := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN), true, "", false, 22))
	v.add_child(_btn("В главное меню", _open_main_menu, true, "Несохранённый прогресс этой сцены пропадёт", false, 22))
	var keys := _lbl("Пробел — дальше · колесо вверх — история · правая кнопка — скрыть окно · Ctrl — пропуск · A — авто", 16, C_MUTED, true)
	keys.custom_minimum_size = Vector2(452, 0)
	v.add_child(keys)
	p.position = Vector2((W - 520) / 2.0, 170)


func _pause_close() -> void:
	if pause_layer == null:
		return
	State.paused_ms += Time.get_ticks_msec() - pause_from
	pause_layer.queue_free()
	pause_layer = null
	if is_instance_valid(view):
		view.set_process(true)
		view.set_process_unhandled_input(true)
		if view is StoryView:
			view._build()


# ---------------------------------------------------------------- сцены, офис, бар

func _story(file: String, label: String, hud: bool = true) -> void:
	_clear()
	var sv := StoryView.new()
	sv.show_hud = hud
	view = sv
	add_child(sv)
	sv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sv.finished.connect(_next_step)
	sv.menu_requested.connect(_pause_menu)
	sv.play(file, label)
	if autoplay.is_valid():
		autoplay.call("story", sv)


func _office() -> void:
	_clear()
	office_start_energy = State.energy
	## Сохраняем точку входа для resume
	State.office_entry_energy = State.energy
	State.office_entry_time = State.time
	State.save_stage = "office"
	State.checkpoint()
	var ov := OfficeView.new()
	ov.embedded = true
	view = ov
	add_child(ov)
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.finished.connect(_office_done)
	ov.begin(State.day())
	if autoplay.is_valid():
		autoplay.call("office", ov)


func _office_done(res: Dictionary) -> void:
	if autoplay.is_valid():
		var stt: Dictionary = State.office.stats.get(State.office.day, {})
		print("  офис %s: конец %s, силы %d, чистых %d, красных %d, неверных связей %d, скрепки %s, развилка %s" % [State.office.day, State.hm(int(res["end_t"])), int(res["energy"]),
			int(stt.get("green", 0)), int(stt.get("red", 0)), int(stt.get("wrong", 0)), str(stt.get("clips", [])), str(State.office.outcome.get("office", ""))])
	# офисный день стоит не меньше E_OFFICE_DAY (раздел 13.15), даже если ушёл рано
	var min_cost := int(round(State.CFG["E_OFFICE_DAY"] * float(State.diff()["mult"])))
	State.energy = min(int(res["energy"]), office_start_energy - min_cost)
	State.time = int(res["end_t"])
	var of: Dictionary = State.office.flags
	for k in of:
		if typeof(of[k]) == TYPE_BOOL and of[k]:
			State.flags[k] = true
	if State.day() == "fri":
		var adv := int(State.office.stats.get("fri", {}).get("advance", 0))
		if adv > 0:
			State.add_money(adv, "Аванс")
		if State.office.promises.any(func(p): return p["id"] == "julian_coffee"):
			State.flags["julian_coffee"] = true
	if State.day() == "thu":
		var arr: String = of.get("thu_arrive", "")
		State.time = 16 * 60 + 50 if arr == "ontime" else 18 * 60 + 30
		if arr == "":
			State.time = max(State.time, int(res["end_t"]))
	State.note("Офис: до %s." % State.hm(int(res["end_t"])))
	_next_step()


func _bar(day_id: String) -> void:
	_clear()
	## Сохраняем точку входа для resume
	State.bar_entry_energy = State.energy
	State.bar_entry_time = State.time
	State.save_stage = "bar_" + day_id
	State.checkpoint()
	
	var label := "shift.start"
	if day_id == "thursday":
		var arr: String = State.office.flags.get("thu_arrive", "silent")
		label = {"ontime": "arrive.ontime", "warned": "arrive.warned"}.get(arr, "arrive.silent")
	if day_id != "monday":
		var start: int = State.shift_start()
		if day_id == "thursday":
			start = 17 * 60 if label == "arrive.ontime" else 18 * 60 + 30
		var late: int = State.time - start
		if late > 15 and day_id != "thursday":
			State.add_trust("Ханна", -1)
			State.note("Опоздал на смену на %d мин." % late)
		State.time = max(State.time, start)
	var bv := BarView.new()
	bv.embedded = true
	view = bv
	add_child(bv)
	bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bv.finished.connect(_bar_done.bind(day_id))
	bv.begin(day_id, label)
	if autoplay.is_valid():
		autoplay.call("bar", bv)


func _bar_done(res: Dictionary, day_id: String) -> void:
	for k in res["flags"]:
		if not State.flags.has(k):
			State.flags[k] = true
	var pay: int = int(res["pay"]) + int(res["tips"])
	State.add_money(pay, "Бар: смена и чаевые")
	if day_id == "monday":
		State.add_trust("Ханна", 1)
		State.time = 21 * 60 + 10
		State.add_energy(-10)
		if State.flags.has("took_tuesday"):
			State.event("смена_вт")
	else:
		var d := State.day()
		State.shifts[d] = "done"
		State.flags["shift_done_" + d] = true
		State.bar_done += 1
		State.remove_promise("shift_" + d)
		State.remove_promise("hanna17")
		State.remove_promise("hanna1830")
		State.add_trust("Ханна", 1)
		State.add_energy(-State.CFG["E_BAR_BIG"] if d == "sat" else -State.CFG["E_BAR_SHIFT"])
		State.time = 26 * 60 if d == "sat" else 23 * 60
		State.big_done = "bar"
		State.flags["big_count_" + d] = max(int(State.flags.get("big_count_" + d, 0)), 1)
	State.note("Бар: %d за вечер." % pay)
	_next_step()


## После смены — можно остаться закрывать бар с Ханной.
func _close_offer() -> void:
	if State.day() == "sat":
		_next_step()
		return
	_clear()
	var v := _centered(900)
	v.add_child(_status_line())
	v.add_child(_lbl("Последний гость ушёл. Ханна переворачивает стулья на столы.", 24, C_INK, true))
	v.add_child(_lbl("Можно остаться и помочь закрыть бар: ещё час, немного денег и разговор с Ханной. Или уйти домой и лечь пораньше.", 20, C_MUTED, true))
	var h := _hbox(14)
	v.add_child(h)
	h.add_child(_btn("Остаться закрывать · +60 мин, +%d" % State.CFG["M_BAR_CLOSE"], _do_close, true, "", true))
	h.add_child(_btn("Домой", _next_step))
	if autoplay.is_valid():
		autoplay.call("close", self)


func _do_close() -> void:
	State.add_time(60)
	State.add_energy(-State.CFG["E_BAR_CLOSE"])
	State.add_money(State.CFG["M_BAR_CLOSE"], "Закрытие бара")
	State.add_trust("Ханна", 1)
	steps.push_front(_st("hanna_close", State.day()))
	_next_step()


# ---------------------------------------------------------------- утро: телефон

func _morning() -> void:
	_clear()
	State.time = 7 * 60
	var msgs: Array = []
	var bill_key := "bill_" + State.day()
	match State.day():
		"tue":
			if not State.flags.has(bill_key):
				State.add_money(-State.CFG["M_BILL_1"], "Связь и интернет")
			msgs.append(["Банк", "Списано %d: связь и интернет." % State.CFG["M_BILL_1"]])
		"thu":
			if not State.flags.has(bill_key):
				State.add_money(-State.CFG["M_BILL_2"], "Коммунальные")
			msgs.append(["Банк", "Списано %d: коммунальные и быт." % State.CFG["M_BILL_2"]])
	State.flags[bill_key] = true
	if State.overslept:
		msgs.append(["Будильник", "Три пропущенных будильника. Уже 9:15."])
	msgs += _morning_messages()
	var v := _centered(1060)
	v.add_child(_status_line())
	v.add_child(_lbl("Утро. Телефон", 30, C_ACCENT))
	for m in msgs:
		var row := _hbox(14)
		var who := _lbl(m[0], 20, C_GOLD)
		who.custom_minimum_size = Vector2(120, 0)
		who.add_theme_font_override("font", Fonts.semibold())
		row.add_child(who)
		row.add_child(_lbl(m[1], 21, C_INK, true))
		v.add_child(row)
	if msgs.is_empty():
		v.add_child(_lbl("Новых сообщений нет.", 20, C_MUTED))
	v.add_child(_lbl("Смены и обещания (обещаний %d из %d)" % [State.office.personal_promises().size(), State.CFG["PROMISES_MAX"]], 22, C_ACCENT))
	var plist := _vbox(8)
	v.add_child(plist)
	for p in State.promises():
		var row := _hbox(12)
		row.add_child(_lbl("●  " + p["text"], 21, C_INK, true))
		var pid: String = p["id"]
		if pid.begins_with("shift_"):
			var d := pid.substr(6)
			row.add_child(_btn("Отказаться заранее", _refuse.bind(d), true, "Ханна найдёт замену, если сказать сегодня до 16:00", false, 18))
		plist.add_child(row)
	if State.promises().is_empty():
		plist.add_child(_lbl("Пока ничего не обещал.", 20, C_MUTED))
	var dh := _hbox(10)
	v.add_child(dh)
	dh.add_child(_lbl("Неделя:", 19, C_MUTED))
	for id in ["calm", "normal", "hard"]:
		var b := _btn(State.DIFF[id]["name"], _set_diff.bind(id), id != State.difficulty, "Уровень можно поменять только утром", false, 17)
		dh.add_child(b)
	var go := _btn("Собираться на работу" if State.is_office_day() and State.day() != "wed" else "Дальше", _next_step, true, "", true, 22)
	go.custom_minimum_size = Vector2(320, 56)
	v.add_child(go)
	if State.promises().any(func(p): return String(p["id"]).begins_with("shift_")):
		_coach_at(plist, "morning_phone", "Это телефон Алекса: сообщения, смены и обещания. От смены можно отказаться кнопкой рядом с ней. Если сказать Ханне до 16:00 того же дня, она найдёт замену и не обидится. Позже — обидится.")
	else:
		_coach_at(plist, "morning_phone_plain", "Это телефон Алекса: сообщения и то, что ты успел пообещать. Обещаний может быть не больше трёх, смены в баре не в счёт.")
	if autoplay.is_valid():
		autoplay.call("morning", self)


func _morning_messages() -> Array:
	var out: Array = []
	var f: Dictionary = State.flags
	match State.day():
		"tue":
			out.append(["Мама", "Доброе утро! Ты там ешь хоть что-нибудь?"])
			if f.has("took_tuesday"):
				out.append(["Ханна", "Вторник, к семи. Не опаздывай."])
			else:
				out.append(["Ханна", "Ну что, надумал?"])
		"wed":
			if State.shifts.get("tue", "") == "done":
				out.append(["Миса", "Новенький, ты забыл у нас шарф. Повесила на крючок."])
			out.append(["Мама", "Папа спрашивает, как работа. Я сказала — хорошо. Правильно сказала?"])
		"thu":
			if _thu_taken():
				out.append(["Ханна", "Сегодня особый вечер. Сбор в пять. Скажи заранее, если что, — перенесём."])
		"fri":
			if f.has("lie_hannah"):
				out.append(["Миса", "Ханна вчера спрашивала, где ты был. Я сказала, что не знаю."])
			out.append(["Мама", "Пятница! Отдохни на выходных, ладно?"])
		"sat":
			out.append(["Хозяйка квартиры", "Алекс, добрый день. Напоминаю: аренда сегодня, до полуночи. 300."])
	out += _missed_messages()
	out += _hanna_replies()
	return out


## Ответ Ханны на отказ от смены, отправленный этим утром.
func _hanna_replies() -> Array:
	var out: Array = []
	var names := {"tue": "во вторник", "thu": "в четверг", "fri": "в пятницу"}
	for d in ["tue", "thu", "fri", "sat"]:
		if State.flags.get("hanna_ok_" + d, "") != State.day():
			continue
		if d == "sat":
			out.append(["Ханна", "Суббота? Ладно. Без тебя будет тяжелее, но справимся. Спасибо, что не в последний день."])
		elif d == State.day():
			out.append(["Ханна", "Сегодня? Хорошо, что утром сказал. Найду кого-нибудь."])
		else:
			out.append(["Ханна", "Поняла. Позову Мису %s, она давно просила лишнюю смену." % names[d]])
	return out


## Что прошло без Алекса вчера вечером: гости бара (пишет Миса) и вечер Ирины (пишет Джулиан).
## Так игрок видит, какую часть недели он отдал, когда выбрал другое.
func _missed_messages() -> Array:
	var out: Array = []
	if State.day_i < 1:
		return out
	var y: String = State.DAYS[State.day_i - 1]
	var f: Dictionary = State.flags
	if y in ["tue", "thu", "fri"] and State.shifts.get(y, "") != "done":
		match y:
			"tue":
				out.append(["Миса", "Новенький, а ты где был? Вчера приходила девушка с огромной папкой, рисует вывески. И парень всё спрашивал, когда у нас живая музыка."])
			"thu":
				out.append(["Миса", "Пропустил живой вечер, знаешь? Шеф опять учил всех своему «Таксисту», а Велосипед полвечера рассказывал про какой-то офис с фикусом."])
			"fri":
				if f.has("met_nina"):
					out.append(["Миса", "Вчера приходила твоя художница, с мамой. Спрашивала новенького. Что ей сказать в следующий раз?"])
				else:
					out.append(["Миса", "Вчера девушка с мамой праздновала новую работу. Мама заказала «Праздник» на весь стол. Угадаешь, что заказала дочь?"])
	if y in ["tue", "wed", "thu"] and State.is_office_day() and not f.has("ot_noticed_" + y) and not f.has("office_eve_3"):
		if f.has("office_eve_1"):
			out.append(["Джулиан", "Ирина вчера уходила и посмотрела на твой стол. Ты где был? Я так, считаю."])
		else:
			out.append(["Джулиан", "Я вчера до восьми сидел, закрыл девять. Ирина осталась после меня, когда я уходил, у неё ещё горел свет. Это я к слову."])
	return out


func _refuse(d: String) -> void:
	State.refuse_shift(d)
	# Ханна отвечает в том же телефоне, сразу под сообщениями
	State.flags["hanna_ok_" + d] = State.day()
	_morning_refresh()


func _set_diff(id: String) -> void:
	State.difficulty = id
	_morning_refresh()


## Перерисовать утро без повторного списания счетов.
func _morning_refresh() -> void:
	_morning()


# ---------------------------------------------------------------- вечер

## Действия вечера: [id, название, большое?, минуты, силы, деньги, доступно?, причина, сцена].
func _actions() -> Array:
	var d := State.day()
	var t := State.time
	var out: Array = []
	var shift: bool = State.shift_today() == "taken"
	if shift:
		var st: int = State.shift_start()
		out.append(["bar", "Смена в баре, %s — обещал Ханне" % State.hm(st), true, 0,
			-(State.CFG["E_BAR_BIG"] if d == "sat" else State.CFG["E_BAR_SHIFT"]), 0, t <= st + 60, "смена уже идёт без тебя", ""])
	if d in ["tue", "wed", "thu", "fri"] and t <= 18 * 60 + 30:
		var ot_name := "Остаться в офисе до 20:00"
		if not State.flags.has("office_eve_3"):
			ot_name += " — Ирина тоже задерживается"
		out.append(["ot", ot_name, true, 20 * 60 - t, -State.CFG["E_OFFICE_OT"], State.CFG["M_OFFICE_OT"],
			State.ot_week < State.CFG["OT_PER_WEEK"] and State.energy >= State.CFG["OT_ENERGY_MIN"] and not shift,
			"сегодня смена в баре" if shift else ("нет сил" if State.energy < State.CFG["OT_ENERGY_MIN"] else "за неделю хватит"), ""])
	if d == "wed" and State.flags.has("julian_asked"):
		out.append(["julian_help", "Помочь Джулиану с презентацией", true, 90, -State.CFG["E_SOC_HELP"], 0, true, "", "wed_julian"])
	if d == "wed" and State.trust("Ханна") >= 3 and not State.meal_with.has("Ханна"):
		out.append(["hanna_dinner", "Поужинать с Ханной на кухне бара", true, 60, State.CFG["E_MEAL_WITH"], -State.CFG["M_MEAL_WITH"],
			State.meals_today < 1, "сегодня уже ел", "wed_hanna"])
	if d == "fri" and State.flags.has("julian_coffee"):
		out.append(["julian_coffee", "Кофе с Джулианом в «Лампе», 19:00", true, 60, -State.CFG["E_SOC_COFFEE"], -State.CFG["M_COFFEE"],
			t <= 19 * 60 + 15, "уже поздно, он ушёл", "fri_julian"])
	out.append(["rest", "Отдохнуть дома", true, 90, State.CFG["E_REST"], 0, true, "", "home"])
	out.append(["snack", "Перекусить дома", false, 20, State.CFG["E_MEAL_HOME"], -State.CFG["M_MEAL_HOME"],
		State.meals_today < 1, "сегодня уже ел", "home"])
	out.append(["walk", "Пройтись по городу", false, 40, -State.CFG["E_WALK"], 0, true, "", "city_walk"])
	out.append(["call", "Позвонить родителям", false, 20, 0, 0, not State.flags.has("called_" + d), "уже звонил сегодня", "call_parents"])
	return out


func _evening() -> void:
	_clear()
	if State.day() == "sat" and State.time < 10 * 60:
		State.time = 11 * 60
	var v := _centered(1180)
	v.add_child(_status_line())
	var head := "Вечер" if State.day() != "sat" else "Суббота"
	v.add_child(_lbl(head + ". Что дальше?", 30, C_ACCENT))
	v.add_child(_lbl("Успеваешь одно большое дело и одно маленькое. Чем раньше ляжешь, тем больше сил к утру: до 23:00 — +40, до 01:00 — +30, позже — +15.", 19, C_MUTED, true))
	var acts := _actions()
	var big_box := _vbox(8)
	var small_box := _vbox(8)
	var cols := _hbox(28)
	v.add_child(cols)
	var lc := _vbox(10)
	lc.custom_minimum_size = Vector2(560, 0)
	lc.add_child(_lbl("Большое дело" + ("  ✓" if State.big_done != "" else ""), 22, C_GOLD))
	lc.add_child(big_box)
	cols.add_child(lc)
	var rc := _vbox(10)
	rc.custom_minimum_size = Vector2(520, 0)
	rc.add_child(_lbl("Маленькое дело" + ("  ✓" if State.small_done != "" else ""), 22, C_GOLD))
	rc.add_child(small_box)
	cols.add_child(rc)
	var big_limit := 2 if State.day() == "sat" else 1
	var big_count := int(State.flags.get("big_count_" + State.day(), 0))
	for a in acts:
		var is_big: bool = a[2]
		var free: bool = (big_count < big_limit) if is_big else State.small_done == ""
		var ok: bool = a[6] and free
		var why: String = a[7] if not a[6] else ("уже сделал большое дело" if is_big else "уже сделал маленькое")
		var cost := []
		if a[3] > 0:
			cost.append("%d мин" % a[3])
		if a[4] != 0:
			cost.append("силы %+d" % (a[4] if a[4] > 0 else -int(round(-a[4] * float(State.diff()["mult"])))))
		if a[5] != 0:
			cost.append("деньги %+d" % a[5])
		var t: String = a[1] + ("\n" + " · ".join(cost) if cost.size() > 0 else "")
		if not ok:
			t += "\n— " + why
		var b := _btn(t, _do_action.bind(a), ok, "", a[0] == "bar" and ok, 20)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(540 if is_big else 500, 0)
		(big_box if is_big else small_box).add_child(b)
	if State.promises().size() > 0:
		var pl := _vbox(4)
		pl.add_child(_lbl("В телефоне:", 19, C_MUTED))
		for p in State.promises():
			pl.add_child(_lbl("●  " + p["text"], 19, C_INK, true))
		v.add_child(pl)
	var sleep_t := "Лечь спать (%s)" % State.hm(State.time)
	if State.shift_today() == "taken":
		sleep_t = "Остаться дома — и не пойти на смену (Ханна обидится)"
	var sl := _btn(sleep_t, _go_sleep, true, "", State.big_done != "" or State.shift_today() != "taken", 22)
	sl.custom_minimum_size = Vector2(380, 56)
	v.add_child(sl)
	_coach_at(cols, "evening", "Это вечер Алекса. Слева большие дела, справа маленькие, под каждым написано, сколько оно стоит времени, сил и денег. Успеешь одно большое и одно маленькое. Когда закончишь, нажми кнопку внизу.")
	if autoplay.is_valid():
		autoplay.call("evening", self)


func _do_action(a: Array) -> void:
	var id: String = a[0]
	var is_big: bool = a[2]
	if is_big:
		State.flags["big_count_" + State.day()] = int(State.flags.get("big_count_" + State.day(), 0)) + 1
		State.big_done = id
	else:
		State.small_done = id
	match id:
		"bar":
			var d := State.day()
			if d in ["tue", "fri"] and State.time < 18 * 60 + 40:
				State.time = 18 * 60 + 40
			steps.push_front({"t": "evening"})
			if d != "sat":
				steps.push_front({"t": "close"})
			steps.push_front({"t": "bar", "day": {"tue": "tuesday", "thu": "thursday", "fri": "friday", "sat": "saturday"}[d]})
			if d == "sat" and State.flags.has("lie_irina"):
				steps.push_front(_st("sat_lies"))
			_next_step()
			return
		"ot":
			State.time = 20 * 60
			State.ot_week += 1
			State.add_energy(a[4])
			State.add_money(a[5], "Переработка")
			# доверие Ирины теперь дают сами вечера «Офиса после шести», а не факт переработки
			State.flags["ot_noticed_" + State.day()] = true
			steps.push_front({"t": "evening"})
			steps.push_front(_st("office_evening"))
			_next_step()
			return
	State.add_time(a[3])
	State.add_energy(a[4])
	if a[5] != 0:
		State.add_money(a[5], a[1])
	if id in ["snack", "hanna_dinner"]:
		State.meals_today += 1
	if id == "hanna_dinner":
		State.meal_with["Ханна"] = true
		State.add_trust("Ханна", 1)
	if id == "call":
		State.flags["called_" + State.day()] = true
	var scene: String = a[8]
	steps.push_front({"t": "evening"})
	if scene == "home":
		steps.push_front(_st("home", id))
	elif scene == "city_walk":
		steps.push_front(_st("city_walk", "first" if not State.walked else "again"))
		State.walked = true
	elif scene == "call_parents":
		steps.push_front(_st("call_parents", State.day()))
	elif scene != "":
		steps.push_front(_st(scene))
	_next_step()


func _go_sleep() -> void:
	if State.shift_today() == "taken":
		# не пришёл без слова
		State.shifts[State.day()] = "missed"
		State.remove_promise("shift_" + State.day())
		State.add_trust("Ханна", -2)
		State.flags["missed_shift_" + State.day()] = true
		State.note("Не пришёл на смену и не предупредил.")
	# вечер дома доживается до десяти: лечь в обед нельзя
	State.time = max(State.time, 22 * 60)
	_next_step()


# ---------------------------------------------------------------- сон

func _sleep() -> void:
	_clear()
	var bed := State.time
	var missed: bool = State.flags.has("missed_shift_" + State.day())
	var gain := State.sleep()
	if missed:
		State.energy -= 5
	var v := _centered(820)
	v.add_child(_lbl("Ночь", 40, C_ACCENT))
	v.add_child(_lbl("Лёг в %s. Сон: силы +%d." % [State.hm(bed), gain], 23, C_INK, true))
	if missed:
		v.add_child(_lbl("Телефон молчит. Ханна не пишет — и это хуже, чем если бы писала.", 21, C_WARN, true))
	if State.energy <= State.CFG["BURN_THRESHOLD"] + 25 and not State.burned:
		v.add_child(_lbl("Алекс засыпает, не раздеваясь. Так долго не протянуть.", 21, C_WARN, true))
	if State.day() == "sat" and State.burned:
		v.add_child(_lbl("Он не помнит, как дошёл до кровати.", 21, C_WARN, true))
	v.add_child(_lbl("Утром: силы %d · деньги %d%s" % [State.energy, State.money, (" · долг по аренде %d" % State.debt) if State.debt > 0 else ""], 20, C_MUTED))
	var b := _btn("Утро", _wake, true, "", true, 22)
	b.custom_minimum_size = Vector2(240, 56)
	v.add_child(b)
	if autoplay.is_valid():
		_wake.call_deferred()


func _wake() -> void:
	State.next_day()
	_start_day()


# ---------------------------------------------------------------- воскресенье: расписание и финал

var sched := {}


func _schedule() -> void:
	State.energy_sunday = State.energy
	if sched.is_empty():
		sched = {"office": true, "home": false, "eve": ["free", "free", "free", "free", "free"]}
	_clear()
	var opts := State.ending_options()
	var v := _centered(1220)
	v.add_child(_lbl("Воскресенье, вечер. Следующая неделя", 32, C_ACCENT))
	v.add_child(_lbl("Алекс садится с телефоном и расписывает будни. Нажимай на вечера, чтобы поменять, что в них.", 20, C_MUTED, true))
	var oh := _hbox(14)
	v.add_child(oh)
	oh.add_child(_btn("Днём: офис" if sched["office"] else "Днём: уйти из офиса", _toggle_office, not sched["home"], "", false, 20))
	oh.add_child(_btn("Взять паузу и уехать домой" if not sched["home"] else "Нет, остаться в городе", _toggle_home, true, "", false, 20))
	if not sched["home"]:
		var grid := _hbox(10)
		v.add_child(grid)
		var names := ["Пн", "Вт", "Ср", "Чт", "Пт"]
		for i in 5:
			var e: String = sched["eve"][i]
			var label: String = {"free": "свободно", "bar": "бар"}[e]
			var b := _btn("%s\n%s" % [names[i], label], _cycle_eve.bind(i), true, "", e == "bar", 20)
			b.custom_minimum_size = Vector2(0, 80)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(b)
	var kind := _plan_kind()
	var verdict := ""
	var ok := true
	var why := ""
	match kind:
		"office":
			verdict = "Офис, вечера свои."
			ok = opts["office"][0]
			why = "" if ok else opts["office"][1]
		"bar":
			verdict = "Бар — главная работа, из офиса уйти."
			ok = opts["bar"][0]
			why = "" if ok else opts["bar"][1]
		"balance":
			verdict = "Офис днём, бар один-два вечера, остальное — себе."
			ok = opts["balance"][0]
			why = "" if ok else opts["balance"][1]
		"pause":
			verdict = "Пауза: уехать домой и решить потом." if sched["home"] else "Такое расписание не выдержать — значит, пауза."
	var vl := _lbl(verdict, 23, C_INK, true)
	vl.add_theme_font_override("font", Fonts.semibold())
	v.add_child(vl)
	if why != "":
		v.add_child(_lbl(why, 21, C_WARN, true))
	var go := _btn("Так и будет", _confirm_plan, ok, "", true, 22)
	go.custom_minimum_size = Vector2(300, 56)
	v.add_child(go)
	if State.debt > 0:
		v.add_child(_lbl("Аренда не закрыта: долг %d. Пока он есть, остаётся только пауза." % State.debt, 20, C_WARN, true))
	_coach_at(v, "schedule", "Это финал недели. Ты сам решаешь, какой будет следующая: офис, бар, понемногу и того и другого или пауза. Закрытые варианты подписаны словами Алекса — почему так не выйдет.")
	if autoplay.is_valid():
		autoplay.call("schedule", self)


func _plan_kind() -> String:
	if sched["home"] or State.debt > 0:
		return "pause"
	var bars := 0
	for e in sched["eve"]:
		if e == "bar":
			bars += 1
	var free := 5 - bars
	if sched["office"] and bars == 0:
		return "office"
	if not sched["office"] and bars >= 3:
		return "bar"
	if sched["office"] and bars >= 1 and bars <= 2 and free >= 2:
		return "balance"
	return "pause"


func _toggle_office() -> void:
	sched["office"] = not sched["office"]
	_schedule()


func _toggle_home() -> void:
	sched["home"] = not sched["home"]
	_schedule()


func _cycle_eve(i: int) -> void:
	sched["eve"][i] = "bar" if sched["eve"][i] == "free" else "free"
	_schedule()


func _confirm_plan() -> void:
	State.ending = _plan_kind()
	State.plan = sched.duplicate(true)
	_next_step()


func _final() -> void:
	_clear()
	if FileAccess.file_exists(State.SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(State.SAVE))
	var v := _centered(1000)
	var names := {"office": "Офис", "bar": "Бар", "balance": "Баланс", "pause": "Пауза"}
	v.add_child(_lbl("Конец недели · " + names.get(State.ending, ""), 36, C_ACCENT))
	v.add_child(_lbl("Деньги: %d. Силы в воскресенье: %d. Смен в баре: %d." % [State.money, State.energy_sunday, State.bar_done], 21, C_INK, true))
	v.add_child(_lbl("Ни один финал не правильный. Можно сыграть неделю ещё раз и решить иначе — люди запомнят другое.", 20, C_MUTED, true))
	var b := _btn("К началу", _title, true, "", true, 22)
	b.custom_minimum_size = Vector2(260, 56)
	v.add_child(b)
	if autoplay.is_valid():
		autoplay.call("final", self)
