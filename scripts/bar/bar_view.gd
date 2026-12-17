extends Control
## Бар v4 — эскиз финального экрана: одна картина из-за стойки, управление встроено в окружение.
## Два режима камеры: «разговор» (гость крупно, стойка узкой полосой) и «стойка» (камера опускается,
## бутылки и бокал занимают низ экрана, гость говорит в маленьком окне).
## Разговор идёт по сценарию dialogue/<день>.txt (дни — в bar_data.gd, DAYS). Пробел/Enter/клик по окну — дальше, 1–4 — вариант,
## N — блокнот, M — меню, P — телефон, L — журнал, Esc — закрыть, F2 — разметка ассетов (ART_SPEC.md).

const Engine3 = preload("res://scripts/story_engine.gd")
const Fonts = preload("res://ui/fonts.gd")
const Data = preload("res://scripts/bar/bar_data.gd")
const Bubble = preload("res://scripts/bar/speech_bubble.gd")
const Coach = preload("res://ui/coach.gd")
const Art = preload("res://ui/art.gd")
var script_path := "res://scripts/bar/dialogue/monday.txt"
var day_index := 0
## Подсказки для новичка: по одной, в момент, когда они нужны. Показанные не повторяются за запуск.
signal finished(result: Dictionary)
## true — смена внутри недели (без титула и экрана оценки).
var embedded := false
var coach_on := true
var coach_done := {}
var coach_now := ""
var show_rules := false
var adv_count := 0
var choose_count := 0
var served_count := 0
var touched_extras := false
var nodes := {}
## Флаги сыгранных в этом запуске смен: гости помнят прошлые встречи.
var week_flags := {}
var played: Array = []

const W := 1600.0
const H := 900.0
const C_BG := Color("#140f1c")
const C_WALL := Color("#241a3a")
const C_PANEL := Color("#231a33")
const C_PANEL2 := Color("#2e2242")
const C_EDGE := Color("#4a3868")
const C_INK := Color("#efe7fb")
const C_MUTED := Color("#a796c2")
const C_PINK := Color("#ff5fa2")
const C_VIOLET := Color("#b26bff")
const C_CYAN := Color("#5ff3ff")
const C_AMBER := Color("#ffc66b")
const C_PAPER := Color("#e9dec6")
const C_PAPER_INK := Color("#2b211b")
const C_ART := Color("#ff2fb0")
const TYPE_CPS := 60.0

## Размеры текста: основной не меньше 23 px на холсте 1600×900 (≈28 px на 1080p).
const F_TEXT := 24
const F_CHOICE := 23
const F_SMALLBOX := 22
const F_NAME := 20
const F_PROP := 18

## Где на экране что стоит. Разговор: стойка на 640, мешать: камера ниже, стойка на 410.
const COUNTER_TALK := 640.0
const COUNTER_MIX := 410.0
const CAMERA_DROP := 230.0
const BOX_TALK := Rect2(380, 300, 840, 588)
const BOX_MIX := Rect2(980, 24, 596, 420)
const BOTTLES := {
	"honey": Rect2(440, 512, 120, 300),
	"zest": Rect2(580, 512, 120, 300),
	"worm": Rect2(720, 512, 120, 300),
	"alc": Rect2(870, 492, 130, 320),
}

var e
var screen := "title"
var drink := {}
var overlay := ""
var art_mode := false
var art_regions: Array = []
var bub := {}
var feed_seen := 0
var bubble_slots := {}
var shown_upto := 0
var beat_start := 0
var last_gi := -99
var anim_labels: Array = []
var anim_start := 0
var menu_scroll := 0


var scene_ctl: Control


func _ready() -> void:
	theme = Fonts.theme(20)
	_reset_drink()
	if not embedded:
		_show_title()


func _reset_drink() -> void:
	drink = {"honey": 0, "zest": 0, "worm": 0, "ice": false, "soda": false, "alc": 0}


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var k: int = ev.physical_keycode
	if k == KEY_F2:
		art_mode = not art_mode
		if screen == "shift":
			_build_shift()
		return
	if screen != "shift":
		return
	if k == KEY_ESCAPE:
		if overlay != "":
			_set_overlay("")
	elif k in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		if overlay != "":
			_set_overlay("")
		else:
			_next()
	elif k >= KEY_1 and k <= KEY_4 and overlay == "" and e.state == "choice":
		_choose(k - KEY_1)
	elif k == KEY_N:
		_toggle_overlay("notebook")
	elif k == KEY_M:
		_toggle_overlay("menu")
	elif k == KEY_P:
		_toggle_overlay("phone")
	elif k == KEY_L:
		_toggle_overlay("log")


# ---------------------------------------------------------------- помощники

func _clear(bg: Color = C_BG) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	art_regions = []
	bubble_slots = {}
	anim_labels = []
	var r := ColorRect.new()
	r.color = bg
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)


func _sb(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, r: int = 8, pad: int = 10, glow: Color = Color(0, 0, 0, 0), glow_size: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(r)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	if glow_size > 0:
		s.shadow_color = glow
		s.shadow_size = glow_size
	return s


func _lbl(text: String, size: int = F_TEXT, color: Color = C_INK, wrap: bool = false) -> Label:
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


func _btn(text: String, cb: Callable, enabled: bool = true, tip: String = "", primary: bool = false, size: int = F_CHOICE) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	b.add_theme_font_size_override("font_size", size)
	var bg := C_PANEL2
	var edge := C_EDGE
	var glow := Color(0, 0, 0, 0)
	if primary:
		bg = Color("#7a2f6a")
		edge = C_PINK
		glow = Color(1, 0.37, 0.64, 0.35)
	b.add_theme_stylebox_override("normal", _sb(bg, edge, 2 if primary else 1, 10, 14, glow, 6 if primary else 0))
	b.add_theme_stylebox_override("hover", _sb(bg.lightened(0.12), C_PINK, 2, 10, 14, Color(1, 0.37, 0.64, 0.3), 6))
	b.add_theme_stylebox_override("pressed", _sb(bg.darkened(0.1), C_PINK, 2, 10, 14))
	b.add_theme_stylebox_override("disabled", _sb(C_PANEL, Color("#33284a"), 1, 10, 14))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, C_INK)
	b.add_theme_color_override("font_disabled_color", Color("#7a6c92"))
	return b


## Вариант ответа: строка в окне разговора, при наведении — фиолетовая подсветка.
func _choice_btn(text: String, cb: Callable, enabled: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", F_CHOICE)
	b.add_theme_font_override("font", Fonts.body())
	b.add_theme_stylebox_override("normal", _sb(Color(0.2, 0.13, 0.3, 0.55), Color(0.7, 0.42, 1, 0.35), 1, 10, 16))
	b.add_theme_stylebox_override("hover", _sb(Color(0.36, 0.2, 0.52, 0.9), C_VIOLET, 2, 10, 16, Color(0.7, 0.42, 1, 0.35), 8))
	b.add_theme_stylebox_override("pressed", _sb(Color(0.3, 0.16, 0.44, 0.9), C_PINK, 2, 10, 16))
	b.add_theme_stylebox_override("disabled", _sb(Color(0.12, 0.09, 0.17, 0.5), Color("#33284a"), 1, 10, 16))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, C_INK)
	b.add_theme_color_override("font_disabled_color", Color("#7a6c92"))
	return b


func _vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func _margin(m: int) -> MarginContainer:
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, m)
	return mc


func _place(c: Control, r: Rect2) -> Control:
	c.position = r.position
	c.size = r.size
	add_child(c)
	return c


func _art(ctrl: Control, id: String, desc: String) -> Control:
	art_regions.append([ctrl, id, desc])
	return ctrl


## Невидимая область для разметки F2 там, где ассет нарисован движком (фон, персонажи).
func _region(r: Rect2, id: String, desc: String) -> void:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(c, r)
	_art(c, id, desc)


## Предмет в сцене, который можно нажать: подсвечивается при наведении, рисуется функцией drawer(c, hover, …).
func _prop(r: Rect2, drawer: Callable, left: Callable, right: Callable = Callable(), tip: String = "", enabled: bool = true) -> Control:
	var c := Control.new()
	c.tooltip_text = tip
	c.set_meta("hover", false)
	c.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	if enabled:
		c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.mouse_entered.connect(_set_hover.bind(c, true))
	c.mouse_exited.connect(_set_hover.bind(c, false))
	c.gui_input.connect(_prop_input.bind(left, right))
	c.draw.connect(func(): drawer.call(c, bool(c.get_meta("hover")) and enabled))
	_place(c, r)
	return c


func _set_hover(c: Control, v: bool) -> void:
	if is_instance_valid(c):
		c.set_meta("hover", v)
		c.queue_redraw()


func _prop_input(ev: InputEvent, left: Callable, right: Callable) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_LEFT and left.is_valid():
			accept_event()
			left.call()
		elif ev.button_index == MOUSE_BUTTON_RIGHT and right.is_valid():
			accept_event()
			right.call()


func _text(c: Control, pos: Vector2, s: String, size: int, col: Color, width: float = -1, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	# светлые подписи лежат прямо на рисунках — обводка держит их читаемыми
	if col.get_luminance() > 0.3 and Art.tex("backgrounds/bar") != null:
		c.draw_string_outline(get_theme_default_font(), pos, s, align, width, size, 7, Color(0.06, 0.03, 0.1, 0.9))
	c.draw_string(get_theme_default_font(), pos, s, align, width, size, col)


func _glow_rect(c: Control, r: Rect2, col: Color, rounds: int = 4) -> void:
	for i in rounds:
		c.draw_rect(r.grow(2 + i * 3), Color(col.r, col.g, col.b, 0.16 - i * 0.03), false, 3.0)
	c.draw_rect(r, col, false, 2.0)


func _grad(c: Control, r: Rect2, top: Color, bot: Color) -> void:
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bot, bot]))


static func pips(n: int, total: int) -> String:
	return "●".repeat(n) + "○".repeat(total - n)


# ---------------------------------------------------------------- титул

func _show_title() -> void:
	screen = "title"
	overlay = ""
	_clear()
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(C_PANEL, C_PINK, 2, 18, 36, Color(1, 0.37, 0.64, 0.25), 18))
	p.custom_minimum_size = Vector2(1080, 0)
	cc.add_child(p)
	var v := _vbox(12)
	p.add_child(v)
	v.add_child(_lbl("Between Shifts — бар", 40, C_PINK))
	v.add_child(_lbl("Ты — Алекс. Вечерами ты стоишь за стойкой бара: разговариваешь с гостями и готовишь им напитки.", 24, C_INK, true))
	v.add_child(_lbl("Играть нужно только мышью. Когда что-то понадобится в первый раз, игра подсветит нужное место и подскажет, что делать.", 21, C_INK, true))
	var rules := _btn("Скрыть правила" if show_rules else "Все правила коротко", _toggle_rules, true, "", false, 19)
	var coach_btn := _btn("Подсказки: включены" if coach_on else "Подсказки: выключены", _toggle_coach, true, "Подсказки показываются по одной, когда нужны", false, 19)
	var hr := _hbox(10)
	hr.add_child(rules)
	hr.add_child(coach_btn)
	v.add_child(hr)
	if show_rules:
		for r in [
			"Читать дальше — нажать на окно разговора или пробел.",
			"Ответить — нажать на вариант. Правильного ответа нет: от выбора зависит, как пойдёт разговор.",
			"Жёлтые бирки «Замечено» — то, что Алекс увидел в госте. Они открывают новые ответы.",
			"Когда гость заказал, нажимай на бутылки: левая кнопка мыши — налить порцию, правая — убрать. Меню слева.",
			"Готовый напиток — «Подать гостю». Переделать после этого нельзя.",
			"Запас вечера на часах — минуты, чтобы подольше поговорить. Кого-то дослушал — другой подождёт.",
			"На стойке: блокнот (N), меню (M), телефон с обещаниями (P). Журнал разговора — L.",
			"Гости помнят прошлые смены, если играть дни по порядку, не закрывая игру.",
		]:
			v.add_child(_lbl("•  " + r, 19, C_INK, true))
	v.add_child(_lbl("Выбери день (новичкам — с понедельника):", 19, C_MUTED, true))
	var days := GridContainer.new()
	days.columns = 5
	days.add_theme_constant_override("h_separation", 10)
	days.add_theme_constant_override("v_separation", 6)
	v.add_child(days)
	for i in Data.DAYS.size():
		var d: Dictionary = Data.DAYS[i]
		var mark := "  ✓" if played.has(d["id"]) else ""
		var b := _btn(d["name"] + mark, _pick_day.bind(i), true, d["about"], i == day_index)
		b.custom_minimum_size = Vector2(196, 50)
		days.add_child(b)
	v.add_child(_lbl("%s: %s" % [Data.DAYS[day_index]["name"], Data.DAYS[day_index]["about"]], 19, C_MUTED, true))
	var mem := "Гости ничего не помнят — это первая смена запуска." if played.is_empty() else \
		"Сыграно: %s. Гости это помнят." % ", ".join(_played_names())
	v.add_child(_lbl(mem, 19, C_CYAN, true))
	var h := _hbox(12)
	v.add_child(h)
	var b1 := _btn("Начать смену", _start.bind(55), true, "", true)
	b1.custom_minimum_size = Vector2(280, 56)
	h.add_child(b1)
	var b2 := _btn("Прийти уставшим (для проверки)", _start.bind(20))
	b2.custom_minimum_size = Vector2(0, 56)
	h.add_child(b2)
	if not played.is_empty():
		var b3 := _btn("Забыть прошлые смены", _forget_week)
		b3.custom_minimum_size = Vector2(0, 56)
		h.add_child(b3)


func _toggle_rules() -> void:
	show_rules = not show_rules
	_show_title()


func _toggle_coach() -> void:
	coach_on = not coach_on
	_show_title()


func _played_names() -> Array:
	var out := []
	for d in Data.DAYS:
		if played.has(d["id"]):
			out.append(d["name"].to_lower())
	return out


func _pick_day(i: int) -> void:
	day_index = i
	_show_title()


func _forget_week() -> void:
	week_flags = {}
	played = []
	_show_title()


func _start(energy: int) -> void:
	script_path = Data.DAYS[day_index]["file"]
	e = Engine3.new()
	e.load_file(script_path)
	if not e.errors.is_empty():
		_show_errors()
		return
	e.start(energy, "shift.start", week_flags)
	screen = "shift"
	overlay = ""
	_reset_drink()
	bub = {}
	for who in Data.STATIONS:
		bub[who] = {"active": {}, "queue": []}
	feed_seen = 0
	shown_upto = 0
	beat_start = 0
	last_gi = -99
	anim_start = 0
	_build_shift()


func _show_errors() -> void:
	_clear()
	var mc := _margin(40)
	add_child(mc)
	var v := _vbox(8)
	mc.add_child(v)
	v.add_child(_lbl("В сценарии ошибки — исправьте " + script_path.replace("res://", ""), 26, C_PINK))
	for er in e.errors:
		v.add_child(_lbl("• " + er, 19, C_INK, true))


# ---------------------------------------------------------------- реальное время: пузыри и печать

func _process(_d: float) -> void:
	if screen != "shift" or e == null:
		return
	for item in e.bubble_feed:
		if item["id"] > feed_seen:
			feed_seen = item["id"]
			if bub.has(item["who"]):
				bub[item["who"]]["queue"].append(item)
	var now := State.now_ms()
	for who in bub:
		var st: Dictionary = bub[who]
		var a: Dictionary = st["active"]
		var over: bool = a.is_empty() or (now - int(a["start"])) / 1000.0 >= Bubble.duration(a["text"])
		if over:
			if st["queue"].size() > 0:
				var nxt: Dictionary = st["queue"].pop_front()
				st["active"] = {"text": nxt["text"], "start": now}
				_spawn_bubble(who)
				_redraw_scene()
			elif not a.is_empty():
				st["active"] = {}
				_redraw_scene()
	if anim_start > 0:
		var n := int((now - anim_start) / 1000.0 * TYPE_CPS)
		var done := true
		for lab in anim_labels:
			if not is_instance_valid(lab):
				continue
			var ln: int = lab.text.length()
			if n >= ln:
				lab.visible_characters = -1
				n -= ln
			else:
				lab.visible_characters = n
				n = 0
				done = false
		if done:
			_finish_typing()


func _redraw_scene() -> void:
	if is_instance_valid(scene_ctl):
		scene_ctl.queue_redraw()


func _finish_typing(rebuild: bool = true) -> void:
	for lab in anim_labels:
		if is_instance_valid(lab):
			lab.visible_characters = -1
	anim_labels = []
	anim_start = 0
	shown_upto = e.chat.size()
	# пересобрать: появятся варианты ответа и подсказка «дальше»
	if rebuild:
		_build_shift()


func _spawn_bubble(who: String) -> void:
	var slot = bubble_slots.get(who)
	if slot == null or not is_instance_valid(slot):
		return
	for c in slot.get_children():
		c.queue_free()
	var a: Dictionary = bub[who]["active"]
	if a.is_empty():
		return
	var b = Bubble.new()
	b.setup(a["text"], int(a["start"]), Data.STATION_INFO[who]["color"])
	slot.add_child(b)


func _typing() -> bool:
	return anim_start > 0


func _next() -> void:
	if _typing():
		_finish_typing()
		return
	if e.state in ["line", "left"]:
		if e.state == "left":
			_reset_drink()
			Sfx.play("coins")
		beat_start = e.chat.size()
		adv_count += 1
		e.advance()
		_build_shift()
	elif e.state == "end":
		_show_end()


func _choose(i: int) -> void:
	if _typing():
		_finish_typing()
		return
	if i < 0 or i >= e.options.size() or not e.option_ok(e.options[i])[0]:
		return
	beat_start = e.chat.size()
	choose_count += 1
	e.choose(i)
	_build_shift()


func _set_overlay(id: String) -> void:
	overlay = id
	_build_shift()


func _toggle_overlay(id: String) -> void:
	if id in ["notebook", "phone"]:
		coach_done[id] = true
	_set_overlay("" if overlay == id else id)


# ---------------------------------------------------------------- экран смены

func _build_shift() -> void:
	if e.state == "end" and e.chat.is_empty():
		_show_end()
		return
	_clear()
	nodes = {}
	Sfx.set_bed("bar")
	if e.guest_index != last_gi:
		last_gi = e.guest_index
		if e.guest_here():
			Sfx.play("колокольчик")
		shown_upto = 0
		beat_start = 0
		menu_scroll = 0
	if shown_upto > e.chat.size():
		shown_upto = 0
	var mixing: bool = e.state == "mix"
	var sc := Control.new()
	sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc.draw.connect(func(): _draw_scene(sc, mixing))
	scene_ctl = sc
	_place(sc, Rect2(0, 0, W, H))
	if mixing:
		_mix_layer()
	else:
		_talk_layer()
	_clock()
	_station_slots(mixing)
	if e.tired():
		_vignette()
	if overlay != "":
		_overlay_layer()
	for who in bub:
		if not bub[who]["active"].is_empty():
			_spawn_bubble(who)
	if anim_labels.is_empty():
		anim_start = 0
		shown_upto = e.chat.size()
	elif anim_start == 0:
		anim_start = State.now_ms()
	if art_mode:
		_art_overlay()
	else:
		_coach_layer()


# ---------------------------------------------------------------- подсказки для новичка

## Шаги обучения по порядку: [id, когда показать, когда шаг выполнен, цель, (не используется), текст].
## Пока подсказка открыта, смена стоит; закрывается она всегда кнопкой «Понятно».
## Показывается первый невыполненный шаг, который сейчас уместен. Выполненные не повторяются до конца запуска.
func _coach_steps() -> Array:
	var mixing: bool = e.state == "mix"
	var pending: bool = shown_upto < e.chat.size()
	var poured: bool = drink["honey"] + drink["zest"] + drink["worm"] + drink["alc"] > 0
	var choosing: bool = e.state == "choice" and not pending
	var locked := false
	var costly := false
	if choosing:
		for o in e.options:
			if not e.option_ok(o)[0]:
				locked = true
			if e.option_cost(o) > 0:
				costly = true
	return [
		["read", e.state in ["line", "left"] and not mixing, adv_count >= 3, "box", false,
			"Это окно разговора. Прочитай фразу, а потом нажми левой кнопкой мыши в любом месте этого окна — появится следующая. Можно нажимать и пробел."],
		["tells", not mixing and e.guest_here() and e.tells.size() > 0, false, "tells", true,
			"Алекс кое-что заметил в госте — это жёлтые бирки «Замечено». Наведи на бирку мышь и подожди секунду, чтобы прочитать подробнее. Замеченное иногда открывает новые варианты ответа."],
		["choose", choosing, choose_count >= 1, "box", false,
			"Теперь отвечаешь ты. Нажми на один из вариантов в окне. Правильного ответа нет: от выбора зависит только то, как пойдёт разговор."],
		["locked", choosing and locked, false, "box", true,
			"Серый вариант сейчас выбрать нельзя. В конце строки написано почему — например, Алекс чего-то не заметил."],
		["cost", choosing and costly, false, "clock", true,
			"Это часы. «Запас вечера» — минуты, которые можно потратить, чтобы подольше поговорить с гостем. Варианты с пометкой «мин запаса» тратят эти минуты, и на других гостей их останется меньше."],
		["order", mixing, poured or served_count > 0, "menu", true,
			"Гость сделал заказ, и мы опустились к стойке. Слева лежит меню: в нём написано, из чего сделан каждый напиток. Найди в меню то, что заказал гость."],
		["pour", mixing, poured or served_count > 0, Rect2(440, 492, 560, 320), false,
			"Чтобы налить, нажми на бутылку левой кнопкой мыши — это одна порция. Нажми ещё раз — будет две. Налил лишнего — нажми на бутылку правой кнопкой мыши. Последняя бутылка — алкоголь: чем больше порций, тем крепче."],
		["extras", mixing and poured, touched_extras or served_count > 0, "extras", true,
			"Лёд и содовая добавляются одним нажатием, повторное нажатие их убирает. Что уже в бокале, написано под ним."],
		["serve", mixing and poured, served_count >= 1, "serve_btn", false,
			"Когда напиток готов, нажми «Подать гостю». Переделать его потом нельзя, так что сначала сверься с меню. Ошибся — нажми «Вылить» и начни заново."],
		["notebook", not mixing and e.notes.size() > 0, false, "notebook", true,
			"Алекс записал важное в блокнот. Блокнот лежит на стойке слева внизу: нажми на него, если что-то забудешь. Там же всё, что Алекс заметил."],
		["phone", not mixing and _promises().size() > 0, false, "phone", true,
			"Ты что-то пообещал, и это сохранилось в телефоне справа внизу. Обещаний может быть не больше трёх, а выполнить их нужно в другие дни недели."],
		["left", e.state == "left" and not pending, null, "box", false,
			"Гость ушёл. Чаевые зависят от того, как прошёл разговор и понравился ли напиток. Нажми на окно разговора, чтобы продолжить."],
	]


func _coach_layer() -> void:
	coach_now = ""
	if not coach_on or overlay != "" or e == null or e.state == "end":
		return
	for st in _coach_steps():
		var id: String = st[0]
		if coach_done.has(id):
			continue
		if st[2] != null and st[2]:
			coach_done[id] = true
			continue
		if not st[1]:
			continue
		var tgt = nodes.get(st[3]) if st[3] is String else st[3]
		if tgt == null:
			continue
		coach_now = id
		var c := Coach.new()
		add_child(c)
		c.setup(tgt, st[5], _coach_ok.bind(id), _coach_off, C_CYAN, C_INK, Color("#1b1428"))
		return


func _coach_ok(id: String) -> void:
	coach_done[id] = true
	_build_shift()


func _coach_off() -> void:
	coach_on = false
	State.coach_on = false
	_build_shift()


## Фон: зал бара, каким его видит Алекс из-за стойки. В режиме «стойка» камера опущена на CAMERA_DROP.
func _draw_scene(c: Control, mixing: bool) -> void:
	var drop := CAMERA_DROP if mixing else 0.0
	var ct := COUNTER_MIX if mixing else COUNTER_TALK
	c.draw_set_transform(Vector2(0, -drop))
	var hall := Art.tex("backgrounds/bar")
	if hall != null:
		c.draw_texture_rect(hall, Rect2(0, 0, W, H), false)
		c.draw_rect(Rect2(0, 0, W, H), Color(0.05, 0.02, 0.1, 0.28))
	else:
		_draw_hall(c)
	c.draw_set_transform(Vector2.ZERO)
	# гость
	if e.guest_here():
		var g: Dictionary = Data.GUESTS[e.guest]
		var col: Color = g["color"]
		var hy := 150.0 if mixing else 262.0
		var r := 60.0 if mixing else 76.0
		var shw := 300.0 if mixing else 380.0
		# силуэт сидит за стойкой: видно от пояса, остальное закрывает столешница
		var sil_top := 84.0 if mixing else 168.0
		var sil_h := 820.0 if mixing else 1050.0
		if g.has("pair"):
			var ca: Color = Data.SPEAKERS[g["pair"][0]]
			var cb: Color = Data.SPEAKERS[g["pair"][1]]
			var ph := 350.0 if mixing else 440.0
			if not Art.draw_character(c, g["pair"][0], 675, ct + 4, ph) and not Art.draw_silhouette(c, g["pair"][0], 690, sil_top + 14, sil_h * 0.94, ca):
				_person(c, Vector2(700, hy + 10), r * 0.85, ct + 4, ca.darkened(0.66), ca, shw * 0.8)
			if not Art.draw_character(c, g["pair"][1], 925, ct + 4, ph) and not Art.draw_silhouette(c, g["pair"][1], 915, sil_top + 22, sil_h * 0.92, cb, true):
				_person(c, Vector2(905, hy + 16), r * 0.82, ct + 4, cb.darkened(0.66), cb, shw * 0.78)
		elif not Art.draw_character(c, g["name"], 800, ct + 4, 372.0 if mixing else 470.0) and not Art.draw_silhouette(c, g["name"], 800, sil_top, sil_h, col):
			_person(c, Vector2(800, hy), r, ct + 4, col.darkened(0.66), col, shw)
	elif hall == null:
		# пустой табурет
		c.draw_rect(Rect2(760, ct - 60, 80, 14), Color("#3a2a44"))
	# Миса и Ханна — по краям, за стойкой. Видны, только пока говорят.
	if not mixing:
		for st in [["Миса", 200.0], ["Ханна", 1400.0]]:
			if _on_stage(st[0]) and not Art.draw_character(c, st[0], st[1], ct + 4, 370):
				var sc: Color = Data.STATION_INFO[st[0]]["color"]
				_person(c, Vector2(st[1], 336), 58, ct + 4, sc.darkened(0.7), sc, 290)
				_text(c, Vector2(st[1] - 70, 480), st[0], F_PROP, sc, 140, HORIZONTAL_ALIGNMENT_CENTER)
	# стойка: столешница со стороны гостя и рабочая зона Алекса
	var counter := Art.tex("bar/counter")
	if counter != null:
		c.draw_texture_rect(counter, Rect2(0, ct, W, 490), false)
	else:
		_grad(c, Rect2(0, ct, W, 70), Color("#6b4430"), Color("#3b2419"))
		c.draw_line(Vector2(0, ct), Vector2(W, ct), Color(1, 0.37, 0.64, 0.55), 2.0)
		c.draw_line(Vector2(0, ct + 70), Vector2(W, ct + 70), Color("#22140e"), 4.0)
		_grad(c, Rect2(0, ct + 70, W, H - ct - 70), Color("#1f1629"), Color("#110b18"))
	if mixing:
		if counter != null:
			return
		c.draw_rect(Rect2(420, 820, 600, 8), Color("#3a2c52"))
		c.draw_rect(Rect2(1020, 812, 560, 76), Color("#211a2c"))
		for i in 28:
			c.draw_circle(Vector2(1040 + i * 19.5, 850), 3, Color("#2e2440"))
	else:
		if Art.tex("backgrounds/bar") == null:
			_text(c, Vector2(350, 512), "компания у окна", 16, Data.STATION_INFO["Зал"]["color"], 260, HORIZONTAL_ALIGNMENT_CENTER)


## Зал, нарисованный кодом, — пока нет art/backgrounds/bar.
## Говорит сейчас: участвует в последних репликах или над стойкой висит её пузырь.
func _on_stage(who: String) -> bool:
	if bub.has(who) and not bub[who]["active"].is_empty():
		return true
	for i in range(max(0, e.chat.size() - 4), e.chat.size()):
		if e.chat[i].get("who", "") == who:
			return true
	return false


func _promises() -> Array:
	if e.host == null:
		return e.promises
	return State.office.personal_promises().map(func(p): return p["text"])


func _draw_hall(c: Control) -> void:
	# стена и пол
	_grad(c, Rect2(0, 0, W, 560), Color("#2a1e44"), Color("#1a1329"))
	_grad(c, Rect2(0, 560, W, 200), Color("#150e20"), Color("#0f0a17"))
	for x in range(0, int(W), 80):
		c.draw_line(Vector2(x, 0), Vector2(x, 560), Color(1, 1, 1, 0.025), 2.0)
	# окно в город (слева, за столиком компании)
	var win := Rect2(330, 60, 300, 240)
	c.draw_rect(win, Color("#141a36"))
	for i in 9:
		var bx := win.position.x + i * 34.0
		var bh := 60.0 + float((i * 37) % 90)
		c.draw_rect(Rect2(bx, win.end.y - bh, 30, bh), Color("#222a52"))
		for j in 4:
			if (i + j) % 3 != 0:
				c.draw_rect(Rect2(bx + 6 + (j % 2) * 12, win.end.y - bh + 10 + j * 14, 6, 6), Color(1, 0.82, 0.48, 0.55))
	for i in 14:
		var rx := win.position.x + i * 22.0
		c.draw_line(Vector2(rx, win.position.y), Vector2(rx - 18, win.end.y), Color(0.37, 0.95, 1, 0.08), 1.0)
	c.draw_rect(win, Color("#3a2c52"), false, 8.0)
	c.draw_line(Vector2(win.get_center().x, win.position.y), Vector2(win.get_center().x, win.end.y), Color("#3a2c52"), 6.0)
	# подвесные лампы
	for lx in [560.0, 1060.0]:
		c.draw_line(Vector2(lx, 0), Vector2(lx, 70), Color("#4a3868"), 2.0)
		c.draw_colored_polygon(PackedVector2Array([Vector2(lx - 22, 70), Vector2(lx + 22, 70), Vector2(lx + 120, 520), Vector2(lx - 120, 520)]), Color(1, 0.8, 0.5, 0.035))
		c.draw_circle(Vector2(lx, 76), 12, Color(1, 0.8, 0.5, 0.9))
	# дверь и афиша справа
	c.draw_rect(Rect2(1080, 250, 150, 310), Color("#160f22"))
	c.draw_rect(Rect2(1080, 250, 150, 310), Color("#3a2c52"), false, 4.0)
	c.draw_rect(Rect2(1086, 254, 6, 300), Color(1, 0.75, 0.45, 0.25))
	c.draw_rect(Rect2(1250, 90, 110, 150), Color("#2e2242"))
	c.draw_rect(Rect2(1250, 90, 110, 150), Color(1, 0.37, 0.64, 0.5), false, 2.0)
	_text(c, Vector2(1250, 170), "АФИША", 16, Color(1, 0.37, 0.64, 0.6), 110, HORIZONTAL_ALIGNMENT_CENTER)
	# неоновая вывеска над гостем
	var sg := Rect2(620, 22, 360, 74)
	_glow_rect(c, sg, C_CYAN, 5)
	_text(c, Vector2(sg.position.x, sg.position.y + 50), "[ ВЫВЕСКА ]", 32, C_CYAN, sg.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	# компания у окна
	c.draw_rect(Rect2(350, 470, 260, 14), Color("#3a2a44"))
	var zc: Color = Data.STATION_INFO["Зал"]["color"]
	for p in [Vector2(395, 400), Vector2(480, 388), Vector2(565, 402)]:
		_person(c, p, 24, 472, zc.darkened(0.62), zc.darkened(0.2), 92)


func _person(c: Control, head: Vector2, r: float, base_y: float, col: Color, rim: Color, sh_w: float) -> void:
	var ty := head.y + r * 0.95
	var pts := PackedVector2Array([
		Vector2(head.x - sh_w * 0.30, ty), Vector2(head.x + sh_w * 0.30, ty),
		Vector2(head.x + sh_w * 0.5, ty + r * 0.9), Vector2(head.x + sh_w * 0.46, base_y),
		Vector2(head.x - sh_w * 0.46, base_y), Vector2(head.x - sh_w * 0.5, ty + r * 0.9)])
	c.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	c.draw_polyline(pts, Color(rim.r, rim.g, rim.b, 0.8), 2.5, true)
	c.draw_rect(Rect2(head.x - r * 0.3, head.y + r * 0.55, r * 0.6, r * 0.5), col)
	c.draw_circle(head, r, col)
	c.draw_arc(head, r, 0, TAU, 48, rim, 2.5, true)


## Неоновые часы на стене: время, запас вечера, силы Алекса.
func _clock() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(Color(0.05, 0.03, 0.08, 0.85), C_PINK, 2, 16, 14, Color(1, 0.37, 0.64, 0.3), 10))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.tooltip_text = "Запас вечера: минуты, которые можно потратить, чтобы дослушать гостя"
	var v := _vbox(2)
	p.add_child(v)
	var low: bool = e.slack < 15
	v.add_child(_lbl(e.hm(e.clock()), 44, C_PINK))
	v.add_child(_lbl("запас вечера %d мин" % e.slack, F_PROP, C_PINK if low else C_INK))
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = max(e.slack_max, 1)
	bar.value = e.slack
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(230, 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("fill", _sb(C_PINK, Color(0, 0, 0, 0), 0, 4, 0))
	bar.add_theme_stylebox_override("background", _sb(Color("#3a2c52"), Color(0, 0, 0, 0), 0, 4, 0))
	v.add_child(bar)
	v.add_child(_lbl("силы %d · %s" % [e.energy, e.state_name()], F_PROP, C_PINK if e.tired() else C_MUTED))
	_place(p, Rect2(28, 20, 262, 0))
	nodes["clock"] = p
	_art(p, "neon_clock", "неоновые часы на стене зала + полоска запаса вечера; силы Алекса — мелко под ними")


## Места для пузырей Мисы, Ханны и зала. В разговоре — над их головами, у стойки — столбиком слева.
func _station_slots(mixing: bool) -> void:
	var rects := {
		"Миса": Rect2(24, 170, 340, 100), "Зал": Rect2(340, 190, 340, 160), "Ханна": Rect2(1230, 170, 340, 100)}
	if mixing:
		rects = {"Миса": Rect2(28, 150, 380, 108), "Ханна": Rect2(28, 262, 380, 108), "Зал": Rect2(28, 374, 380, 108)}
	for who in rects:
		var slot := _vbox(0)
		slot.alignment = BoxContainer.ALIGNMENT_END
		_place(slot, rects[who])
		bubble_slots[who] = slot
		_art(slot, "bubble_" + Data.STATION_INFO[who]["art"], "пузырь фоновой реплики: " + who)


# ---------------------------------------------------------------- режим «разговор»

func _talk_layer() -> void:
	var has_guest: bool = e.guest_here()
	_region(Rect2(0, 0, W, COUNTER_TALK), "bg_hall", "зал бара из-за стойки: окно в город, лампы, дверь, афиша; поздний вечер теплее")
	_region(Rect2(620, 22, 360, 74), "neon_sign", "неоновая вывеска (название — за командой); одна буква не горит — сюжет Нины")
	_region(Rect2(340, 370, 290, 120), "patrons", "компания у окна (фоновые реплики «Зал»)")
	_region(Rect2(50, 270, 300, 370), "misa", "Миса: за стойкой слева, видна, только пока говорит")
	_region(Rect2(1250, 270, 300, 370), "hanna", "Ханна: за стойкой справа, видна, только пока говорит")
	_region(Rect2(0, COUNTER_TALK, W, 70), "counter_top", "столешница: тёмное дерево, розовый отблеск неона на кромке")
	_region(Rect2(0, COUNTER_TALK + 70, W, H - COUNTER_TALK - 70), "counter_front", "рабочая зона Алекса под столешницей (в разговоре — узкая полоса)")
	if has_guest:
		_region(Rect2(600, 180, 400, COUNTER_TALK - 180), "guest_portrait", "гость по пояс, крупно, по центру; выражение меняется по строке состояния")
		_guest_plate(Rect2(500, 118, 600, 46))
		_tells(Rect2(1040, 290, 220, 200))
	_talk_props()
	_dialogue_box(BOX_TALK, false)


## Тёмная обводка: текст читается на любом рисунке зала.
func _outlined(l: Label) -> Label:
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.1, 0.95))
	l.add_theme_constant_override("outline_size", 10)
	return l


func _guest_plate(r: Rect2) -> void:
	var g: Dictionary = Data.GUESTS[e.guest]
	var col: Color = g["color"]
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := _hbox(10)
	cc.add_child(h)
	h.add_child(_outlined(_lbl(g["name"], 26, col)))
	if e.guest_state != "":
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_stylebox_override("panel", _sb(col.darkened(0.7), col, 1, 12, 12))
		chip.add_child(_lbl(e.guest_state, 19, col.lightened(0.3)))
		h.add_child(chip)
	_place(cc, r)
	_art(h, "guest_state", "имя и состояние гостя (в финале состояние — выражение лица и поза)")


## Замеченные детали: короткие янтарные бирки рядом с гостем. Полный текст — в подсказке и в блокноте.
func _tells(r: Rect2) -> void:
	var v := _vbox(6)
	v.add_child(_outlined(_lbl("👁  Замечено", F_NAME, C_AMBER)))
	for t in e.tells:
		var b := _btn(String(t["id"]).capitalize(), _toggle_overlay.bind("notebook"), true, t["text"], false, 19)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_stylebox_override("normal", _sb(Color(0.12, 0.08, 0.05, 0.85), C_AMBER.darkened(0.25), 1, 8, 12))
		b.add_theme_color_override("font_color", C_AMBER.lightened(0.2))
		v.add_child(b)
	if e.tells.is_empty():
		v.add_child(_outlined(_lbl("пока ничего", F_PROP, C_INK)))
	if e.tired():
		v.add_child(_lbl("Ты устал: мелочи ускользают.", F_PROP, C_PINK, true))
	_place(v, r)
	nodes["tells"] = v
	_art(v, "tells", "замеченные детали: бирки-предметы (папка, телефон, краска); в финале — маленькие крупные планы; наведение — полный текст")


## Предметы в углах стойки: блокнот и меню слева, телефон и банка чаевых справа.
func _talk_props() -> void:
	var y := COUNTER_TALK + 92
	nodes["notebook"] = _art(_prop(Rect2(28, y, 150, 150), _draw_notebook, _toggle_overlay.bind("notebook"), Callable(), "Блокнот Алекса: замеченное и записи (N)"),
		"prop_notebook", "потёртый блокнот на стойке; клик открывает разворот")
	nodes["phone"] = Rect2(1248, y + 6, 134, 144)
	_art(_prop(Rect2(192, y, 166, 150), _draw_menu_card, _toggle_overlay.bind("menu"), Callable(), "Меню с рецептами (M)"),
		"prop_menu", "ламинированное меню; клик открывает")
	_art(_prop(Rect2(1248, y + 6, 134, 144), _draw_phone, _toggle_overlay.bind("phone"), Callable(), "Телефон: обещания (P)"),
		"prop_phone", "телефон Алекса экраном вверх; число обещаний на экране")
	_art(_prop(Rect2(1398, y + 6, 176, 144), _draw_tipjar, Callable(), Callable(), "Чаевые за смену", false),
		"prop_tipjar", "банка для чаевых; монеты прибавляются")


## Картинка предмета, если художник её уже нарисовал.
func _prop_tex(c: Control, id: String, r: Rect2) -> bool:
	var t := Art.tex(id)
	if t == null:
		return false
	var k: float = min(r.size.x / t.get_width(), r.size.y / t.get_height())
	var sz := t.get_size() * k
	c.draw_texture_rect(t, Rect2(r.position + (r.size - sz) / 2.0, sz), false)
	return true


func _draw_notebook(c: Control, hover: bool) -> void:
	var r := Rect2(18, 8, 114, 104)
	if not _prop_tex(c, "bar/notebook", Rect2(15, 2, 120, 120)):
		c.draw_rect(r, Color("#6a4a3a"))
		c.draw_rect(Rect2(r.end.x - 4, r.position.y + 4, 6, r.size.y - 8), C_PAPER)
		c.draw_rect(Rect2(r.position.x + 82, r.position.y, 8, r.size.y), Color("#2e1f1a"))
		_text(c, Vector2(r.position.x, r.position.y + 58), "N", 22, Color(1, 1, 1, 0.25), 80, HORIZONTAL_ALIGNMENT_CENTER)
	if hover:
		_glow_rect(c, r, C_PINK)
	var n: int = e.notes.size() + e.tells.size()
	_text(c, Vector2(0, 140), "Блокнот" + (" · %d" % n if n > 0 else ""), F_PROP, C_INK if hover else C_MUTED, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_menu_card(c: Control, hover: bool) -> void:
	var r := Rect2(24, 4, 118, 110)
	var has_menu := _prop_tex(c, "bar/menu", Rect2(23, 0, 120, 120))
	if not has_menu:
		c.draw_rect(r, Color("#efe3c8"))
		c.draw_rect(Rect2(r.position.x + 70, r.position.y + 60, 30, 22), Color(0.6, 0.4, 0.2, 0.18))
		_text(c, Vector2(r.position.x, r.position.y + 28), "МЕНЮ", 18, Color("#7a2a4a"), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	for i in (0 if has_menu else 5):
		c.draw_line(Vector2(r.position.x + 14, r.position.y + 44 + i * 13), Vector2(r.end.x - 14 - (i % 2) * 20, r.position.y + 44 + i * 13), Color(0.3, 0.2, 0.15, 0.4), 2.0)
	if hover:
		_glow_rect(c, r, C_PINK)
	_text(c, Vector2(0, 140), "Меню", F_PROP, C_INK if hover else C_MUTED, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_phone(c: Control, hover: bool) -> void:
	var r := Rect2(30, 2, 74, 112)
	if not _prop_tex(c, "office/phone", Rect2(r.position.x, r.position.y, r.size.x, r.size.y + 6)):
		c.draw_rect(r, Color("#0b0810"))
		c.draw_rect(r.grow(-6), Color("#14202a"))
	var n: int = _promises().size()
	_text(c, Vector2(r.position.x, r.position.y + 50), "%d/%d" % [n, Data.PROMISES_MAX], 22, C_CYAN, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(c, Vector2(r.position.x, r.position.y + 74), "обещ.", 15, C_CYAN.darkened(0.3), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if hover:
		_glow_rect(c, r, C_PINK)
	_text(c, Vector2(0, 136), "Телефон", F_PROP, C_INK if hover else C_MUTED, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_tipjar(c: Control, _hover: bool) -> void:
	var r := Rect2(44, 8, 88, 104)
	var t: int = e.total_tips()
	for i in min(t / 3, 14):
		c.draw_circle(Vector2(r.position.x + 16 + (i % 4) * 19, r.end.y - 12 - (i / 4) * 14), 8, C_AMBER.darkened(0.1))
	if not _prop_tex(c, "bar/tipjar", Rect2(28, 0, 120, 120)):
		c.draw_rect(r, Color(0.8, 0.9, 1, 0.08))
		c.draw_rect(r, Color(0.8, 0.9, 1, 0.5), false, 2.0)
		c.draw_rect(Rect2(r.position.x - 4, r.position.y - 6, r.size.x + 8, 8), Color(0.8, 0.9, 1, 0.5))
	_text(c, Vector2(0, 136), "чаевые %d" % t, F_PROP, C_AMBER, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


## Окно разговора. В режиме «стойка» — маленькое, справа сверху: гость говорит, пока Алекс мешает.
func _dialogue_box(r: Rect2, small: bool) -> void:
	var region := _vbox(0)
	region.alignment = BoxContainer.ALIGNMENT_BEGIN if small else BoxContainer.ALIGNMENT_END
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _sb(Color(0.07, 0.04, 0.11, 0.93), C_VIOLET, 2, 16, 24, Color(0.7, 0.42, 1, 0.25), 12))
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.gui_input.connect(_box_input.bind(small))
	region.add_child(box)
	nodes["box"] = box
	var v := _vbox(12)
	box.add_child(v)
	var fs := F_SMALLBOX if small else F_TEXT
	var n: int = e.chat.size()
	var idx := []
	var list: VBoxContainer = v
	var sc: ScrollContainer = null
	if small:
		# пока мешаешь напиток, разговор идёт дальше: окно листается колесом, новое внизу
		sc = ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size = Vector2(0, r.size.y - 150)
		v.add_child(sc)
		list = _vbox(12)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(list)
		for i in range(max(0, n - 40), n):
			idx.append(i)
	else:
		for i in range(beat_start, n):
			idx.append(i)
		if idx.is_empty() and n > 0:
			idx.append(n - 1)
		while idx.size() > 3:
			idx.pop_front()
	var pending: bool = shown_upto < n
	for i in idx:
		list.add_child(_entry(e.chat[i], i, fs))
	if small:
		v.add_child(_lbl("Мешай напиток — гость продолжает с каждым действием. Поданное не переделать.", F_PROP, C_MUTED, true))
	else:
		_box_footer(v, pending)
	_place(region, r)
	if sc != null:
		# окно пересобирается на каждый клик по бутылке: сразу ставим прокрутку вниз, как только
		# раскладка посчитана (до отрисовки кадра), иначе на миг видно начало разговора
		var bar := sc.get_v_scroll_bar()
		bar.changed.connect(func():
			if is_instance_valid(sc):
				sc.scroll_vertical = int(bar.max_value))
	_art(box, "dialogue_box" if not small else "dialogue_box_small", "окно разговора: тёмное стекло, фиолетовая неоновая кромка; растёт вверх под варианты")


func _box_input(ev: InputEvent, small: bool) -> void:
	# колесо вверх над большим окном — журнал разговора, как история в рассказе;
	# маленькое окно у бутылок листается само и журнал не открывает
	if ev is InputEventMouseButton and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and small:
		accept_event()
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP and screen == "shift" and overlay == "":
		accept_event()
		_toggle_overlay("log")
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if _typing() or e.state in ["line", "left"]:
			accept_event()
			_next()


func _entry(st: Dictionary, i: int, fsz: int) -> Control:
	var v := _vbox(2)
	var t: String = st["t"]
	var text: String = st["text"]
	var nm := ""
	var ncol := C_MUTED
	var tcol := C_INK
	match t:
		"say":
			nm = st["who"]
			ncol = Data.SPEAKERS.get(nm, C_INK)
			if nm == "Алекс":
				tcol = Color("#e4d6ff")
		"thought":
			nm = "Алекс, про себя"
			ncol = Color("#b9a6e6")
			tcol = Color("#cdbdf0")
		"action":
			text = "▸ " + text
			tcol = Color("#cdb8ff")
		"tell":
			nm = "👁  Замечено"
			ncol = C_AMBER
			tcol = C_AMBER
		_:
			tcol = C_MUTED
	if nm != "":
		var nl := _lbl(nm, F_NAME, ncol)
		nl.add_theme_font_override("font", Fonts.bold())
		v.add_child(nl)
	var lab := _lbl(text, fsz, tcol, true)
	lab.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	v.add_child(lab)
	if i >= shown_upto:
		lab.visible_characters = 0
		anim_labels.append(lab)
	return v


func _box_footer(v: VBoxContainer, pending: bool) -> void:
	if e.state == "choice" and not pending:
		for i in e.options.size():
			var o: Dictionary = e.options[i]
			var ok: Array = e.option_ok(o)
			var t: String = o["text"]
			if t.begins_with("* "):
				t = "▸ " + t.substr(2)
			var cost: int = e.option_cost(o)
			if cost > 0:
				t += "   · %d мин запаса" % cost
			if not ok[0] and ok[1] != "":
				t += "   — " + ok[1]
			var b := _choice_btn("%d   %s" % [i + 1, t], _choose.bind(i), ok[0])
			b.custom_minimum_size = Vector2(0, 48)
			if i == 0:
				_art(b, "choice_button", "вариант ответа: «…» — реплика, ▸ — действие; серый — с причиной")
			v.add_child(b)
	if e.state == "left" and not pending:
		var last: Dictionary = e.visits[e.visits.size() - 1] if e.visits.size() > 0 else {}
		v.add_child(_lbl("Гость ушёл.  Чаевые: %d" % int(last.get("tips", 0)), F_TEXT, Color("#7fe0b0")))
	if e.state == "end" and not pending:
		var b3 := _btn("Итоги смены", _show_end, true, "", true)
		b3.custom_minimum_size = Vector2(240, 50)
		v.add_child(b3)
	var h := _hbox(8)
	var lb := LinkButton.new()
	lb.text = "журнал · L"
	lb.focus_mode = Control.FOCUS_NONE
	lb.add_theme_font_size_override("font_size", F_PROP)
	lb.add_theme_color_override("font_color", C_MUTED)
	lb.add_theme_color_override("font_hover_color", C_INK)
	lb.pressed.connect(_toggle_overlay.bind("log"))
	h.add_child(lb)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(sp)
	var hint := ""
	if pending:
		hint = "▶  пробел — допечатать"
	elif e.state in ["line", "left"]:
		hint = "▶  пробел или клик — дальше"
	elif e.state == "choice":
		hint = "1–%d или клик" % e.options.size()
	h.add_child(_lbl(hint, F_PROP, C_PINK if e.state in ["line", "left"] else C_MUTED))
	v.add_child(h)


# ---------------------------------------------------------------- режим «стойка»

func _mix_layer() -> void:
	_region(Rect2(0, 0, W, COUNTER_MIX), "bg_hall_low", "тот же зал, камера опущена: видны голова и плечи гостя")
	if e.guest_here():
		_region(Rect2(640, 80, 320, COUNTER_MIX - 80), "guest_portrait_mix", "гость в режиме «стойка»: тот же арт, мельче")
		_guest_plate(Rect2(500, 14, 600, 46))
	_region(Rect2(0, COUNTER_MIX + 70, W, H - COUNTER_MIX - 70), "workspace", "рабочая зона за стойкой: рейка с бутылками, ведёрко со льдом, сифон, коврик")
	_dialogue_box(BOX_MIX, true)
	_mix_menu(Rect2(24, 488, 384, 400))
	var hint := _lbl("Бутылка: клик — порция, правый клик — убрать", F_PROP, C_MUTED)
	_place(hint, Rect2(440, 484, 560, 26))
	var names := {"honey": "бутылка мёда (янтарь)", "zest": "бутылка цедры (лимонная)", "worm": "бутылка полыни (зелёная)", "alc": "ржаная: крепость 0–4"}
	for key in BOTTLES:
		var top: int = 4 if key == "alc" else Data.MAX_PORTION
		var tip := "%s: клик +1, правый клик −1 (сейчас %d из %d)" % [Data.ALC_LABEL if key == "alc" else Data.ING_LABEL[key], drink[key], top]
		_art(_prop(BOTTLES[key], _draw_bottle.bind(key), _step.bind(key, 1), _step.bind(key, -1), tip), "bottle_" + key, names[key])
	_art(_prop(Rect2(1024, 600, 124, 200), _draw_ice, _toggle.bind("ice"), Callable(), "Лёд: клик — положить / убрать"), "ice_bucket", "ведёрко со льдом; горит голубым, когда лёд в бокале")
	_art(_prop(Rect2(1156, 540, 116, 260), _draw_soda, _toggle.bind("soda"), Callable(), "Содовая: клик — долить / убрать"), "soda_siphon", "сифон с содовой; горит, когда содовая в бокале")
	var glass := Control.new()
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var d := drink.duplicate()
	glass.draw.connect(func(): _draw_glass(glass, d))
	_place(glass, Rect2(1290, 520, 286, 270))
	_art(glass, "glass", "бокал на коврике: слои по порциям, оттенок от крепости, лёд, пузырьки; после подачи уезжает к гостю")
	var parts := []
	for ing in Data.INGREDIENTS:
		if drink[ing] > 0:
			parts.append("%s %d" % [Data.ING_LABEL[ing], drink[ing]])
	if drink["ice"]:
		parts.append("лёд")
	if drink["soda"]:
		parts.append("содовая")
	var gl := _lbl((" · ".join(parts) if parts.size() > 0 else "бокал пуст") + "  ·  " + Data.ALC_WORDS[drink["alc"]], F_PROP, C_INK, true)
	gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(gl, Rect2(1290, 784, 286, 50))
	var sink := _btn("Вылить", _empty, true, "Вылить и начать заново", false, 21)
	_place(sink, Rect2(1024, 838, 248, 52))
	_art(sink, "btn_sink", "раковина / «вылить»")
	var empty: bool = parts.is_empty()
	var sv := _btn("Подать гостю  →", _serve, not empty, "Бокал пуст" if empty else "Поданное не переделать", true, 22)
	_place(sv, Rect2(1290, 838, 286, 52))
	nodes["serve_btn"] = sv
	nodes["extras"] = Rect2(1024, 540, 248, 260)
	_art(sv, "btn_serve", "подать: бокал скользит по стойке к гостю")


## Меню в режиме «стойка» лежит раскрытым слева: состав и обычная крепость.
func _mix_menu(r: Rect2) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(Color("#efe3c8"), Color("#c9a46a"), 2, 8, 18))
	var v := _vbox(6)
	p.add_child(v)
	var hh := _hbox(8)
	hh.add_child(_lbl("Меню", 24, Color("#7a2a4a")))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(sp)
	var nb := LinkButton.new()
	nb.text = "блокнот · N"
	nb.focus_mode = Control.FOCUS_NONE
	nb.add_theme_font_size_override("font_size", 17)
	nb.add_theme_color_override("font_color", Color("#7a5a4a"))
	nb.pressed.connect(_toggle_overlay.bind("notebook"))
	hh.add_child(nb)
	v.add_child(hh)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var list := _vbox(12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	for rec in Data.RECIPES:
		var item := _vbox(2)
		item.add_child(_lbl(rec["name"], 21, Color("#7a2a4a")))
		item.add_child(_lbl(_recipe_line(rec) + "  ·  обычно " + Data.ALC_WORDS[rec["alc"]], 17, C_PAPER_INK, true))
		item.add_child(_lbl(", ".join(rec["tags"]) + ". " + rec["desc"], 16, Color("#6a5a4a"), true))
		list.add_child(item)
	_place(p, r)
	nodes["menu"] = p
	_art(p, "menu_open", "ламинированное меню, раскрыто на стойке: название, состав, обычная крепость, теги и подпись")
	# экран пересобирается после каждого действия — возвращаем меню туда, где игрок его оставил
	_restore_menu_scroll.call_deferred(sc, 0)


## Ставит прежнюю позицию, когда меню уже разложено (иначе прокрутка обрежется), и только потом начинает
## запоминать новую. Вызывается отложенно в том же кадре, до отрисовки, поэтому меню не прыгает.
func _restore_menu_scroll(sc, tries: int) -> void:
	# экран мог пересобраться ещё раз до отложенного вызова — тогда старое меню уже удалено
	if not is_instance_valid(sc) or sc.is_queued_for_deletion():
		return
	var bar: VScrollBar = sc.get_v_scroll_bar()
	if bar.max_value - bar.page < menu_scroll and tries < 3:
		_restore_menu_scroll.call_deferred(sc, tries + 1)
		return
	sc.scroll_vertical = menu_scroll
	bar.value_changed.connect(func(val: float): menu_scroll = int(val))


func _recipe_line(rec: Dictionary) -> String:
	var t: Array = rec["taste"]
	var parts := []
	for i in Data.INGREDIENTS.size():
		if t[i] > 0:
			parts.append("%s %d" % [Data.ING_LABEL[Data.INGREDIENTS[i]].to_lower(), t[i]])
	if rec["ice"]:
		parts.append("лёд")
	if rec["soda"]:
		parts.append("содовая")
	return " · ".join(parts)


func _draw_bottle(c: Control, hover: bool, key: String) -> void:
	var w := c.size.x
	var h := c.size.y
	var col: Color = C_AMBER.darkened(0.15) if key == "alc" else Data.ING_COLOR[key]
	var n: int = drink[key]
	var total: int = 4 if key == "alc" else Data.MAX_PORTION
	var body := Rect2(w * 0.17, h * 0.28, w * 0.66, h * 0.50)
	var neck := Rect2(w * 0.39, h * 0.07, w * 0.22, h * 0.22)
	if hover:
		_glow_rect(c, body.merge(neck).grow(4), C_PINK)
	var band := Rect2(body.position.x, body.position.y + body.size.y * 0.38, body.size.x, 40)
	if _prop_tex(c, "bar/bottle_" + key, Rect2((w - 120) / 2.0, 6, 120, 233)):
		# этикетка на рисунке пустая, название пишет игра
		band = Rect2((w - 84) / 2.0, 6 + 125, 84, 40)
	else:
		c.draw_rect(Rect2(w * 0.37, h * 0.03, w * 0.26, h * 0.05), Color("#2a1f30"))
		c.draw_rect(neck, col.darkened(0.55))
		c.draw_rect(body, col.darkened(0.55))
		c.draw_rect(Rect2(body.position.x + 4, body.position.y + body.size.y * 0.25, body.size.x - 8, body.size.y * 0.75 - 4), Color(col.r, col.g, col.b, 0.85))
		c.draw_rect(Rect2(body.position.x + 6, body.position.y + 6, 6, body.size.y - 12), Color(1, 1, 1, 0.18))
		c.draw_rect(band, C_PAPER)
	var nm: String = Data.ALC_LABEL if key == "alc" else Data.ING_LABEL[key]
	_text(c, Vector2(band.position.x, band.position.y + 27), nm, F_PROP, C_PAPER_INK, band.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var py := h * 0.86
	var step := 20.0
	var x0 := w * 0.5 - step * (total - 1) * 0.5
	for i in total:
		if i < n:
			c.draw_circle(Vector2(x0 + i * step, py), 7, col)
		else:
			c.draw_arc(Vector2(x0 + i * step, py), 7, 0, TAU, 20, col.darkened(0.2), 2.0, true)
	var word: String = Data.ALC_WORDS[n] if key == "alc" else Data.ING_HINT[key]
	_text(c, Vector2(0, h * 0.97), word, 17, C_INK if key == "alc" and n > 0 else C_MUTED, w, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_ice(c: Control, hover: bool) -> void:
	var on: bool = drink["ice"]
	var r := Rect2(10, 60, c.size.x - 20, 100)
	if hover or on:
		_glow_rect(c, r.grow(2), C_PINK if hover else C_CYAN)
	var has_ice := _prop_tex(c, "bar/ice", Rect2(0, 44, 124, 124))
	if not has_ice:
		c.draw_rect(r, Color("#3a4252"))
	for i in (0 if has_ice else 5):
		c.draw_rect(Rect2(r.position.x + 10 + i * 18, r.position.y - 12 + (i % 2) * 6, 16, 16), Color(0.8, 0.95, 1, 0.75))
	_text(c, Vector2(0, 190), "Лёд" + (" ✓" if on else ""), F_PROP, C_CYAN if on else C_MUTED, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_soda(c: Control, hover: bool) -> void:
	var on: bool = drink["soda"]
	var r := Rect2(28, 70, c.size.x - 56, 150)
	if hover or on:
		_glow_rect(c, r.grow(2), C_PINK if hover else C_CYAN)
	var has_soda := _prop_tex(c, "bar/siphon", Rect2(0, 4, 116, 226))
	if not has_soda:
		c.draw_rect(r, Color("#3a5a6a"))
		c.draw_rect(Rect2(r.position.x + 10, r.position.y - 46, r.size.x - 20, 46), Color("#2a2f3a"))
		c.draw_rect(Rect2(r.end.x - 10, r.position.y - 40, 26, 10), Color("#2a2f3a"))
	for i in (0 if has_soda else 5):
		c.draw_circle(Vector2(r.position.x + 14 + (i * 13) % 32, r.end.y - 20 - i * 22), 4, Color(1, 1, 1, 0.5))
	_text(c, Vector2(0, 250), "Содовая" + (" ✓" if on else ""), F_PROP, C_CYAN if on else C_MUTED, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_glass(c: Control, d: Dictionary) -> void:
	var w := c.size.x
	var top := 16.0
	var bottom := c.size.y - 12.0
	var cx := w * 0.5
	var tw := w * 0.58
	var bw := w * 0.40
	var pts := PackedVector2Array([Vector2(cx - tw / 2, top), Vector2(cx + tw / 2, top), Vector2(cx + bw / 2, bottom), Vector2(cx - bw / 2, bottom)])
	var y := bottom
	var unit := (bottom - top) / 13.0
	for ing in Data.INGREDIENTS:
		var n: int = d[ing]
		if n <= 0:
			continue
		var y0 := y - unit * n
		var f0 := (y0 - top) / (bottom - top)
		var f1 := (y - top) / (bottom - top)
		var x0 := tw / 2 + (bw / 2 - tw / 2) * f0
		var x1 := tw / 2 + (bw / 2 - tw / 2) * f1
		var col: Color = Data.ING_COLOR[ing]
		col = col.lerp(Color("#5a2a1a"), 0.12 * d["alc"])
		c.draw_colored_polygon(PackedVector2Array([Vector2(cx - x0, y0), Vector2(cx + x0, y0), Vector2(cx + x1, y), Vector2(cx - x1, y)]), col)
		y = y0
	if d["soda"]:
		for i in 7:
			c.draw_circle(Vector2(cx - 40 + i * 13, max(y - 8 - (i % 3) * 9, top + 8)), 3.5, Color(1, 1, 1, 0.6))
	if d["ice"]:
		for i in 3:
			c.draw_rect(Rect2(Vector2(cx - 48 + i * 34, max(y - 24, top + 6)), Vector2(24, 22)), Color(0.8, 0.95, 1, 0.55))
	if _prop_tex(c, "bar/glass", Rect2(Vector2.ZERO, c.size)):
		return
	c.draw_polyline(PackedVector2Array([pts[0], pts[3], pts[2], pts[1]]), Color(0.9, 0.85, 1, 0.9), 2.5, true)
	c.draw_line(Vector2(cx - bw / 2 - 16, bottom + 6), Vector2(cx + bw / 2 + 16, bottom + 6), Color(0.9, 0.85, 1, 0.5), 3.0)


func _step(key: String, dlt: int) -> void:
	var top: int = 4 if key == "alc" else Data.MAX_PORTION
	var nv: int = clamp(drink[key] + dlt, 0, top)
	if nv == drink[key]:
		return
	Sfx.play("pour" if key == "alc" and dlt > 0 else "drop", 0.08)
	drink[key] = nv
	_finish_typing(false)
	e.mix_tick()
	_build_shift()


func _toggle(key: String) -> void:
	touched_extras = true
	drink[key] = not drink[key]
	if drink[key]:
		Sfx.play("ice" if key == "ice" else "pour", 0.06)
	_finish_typing(false)
	e.mix_tick()
	_build_shift()


func _empty() -> void:
	_reset_drink()
	_build_shift()


func _serve() -> void:
	beat_start = e.chat.size()
	served_count += 1
	Sfx.play("serve")
	e.serve(drink.duplicate())
	_build_shift()


# ---------------------------------------------------------------- слои поверх сцены

## Усталость — мета-слой: тёмная виньетка по краям экрана.
func _vignette() -> void:
	var v := Control.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.draw.connect(func():
		for i in 12:
			v.draw_rect(Rect2(i * 14, i * 14, W - i * 28, H - i * 28), Color(0.02, 0, 0.04, 0.6 * (1.0 - i / 12.0)), false, 14.0))
	_place(v, Rect2(0, 0, W, H))
	_art(v, "fx_tired", "усталость: виньетка по краям (в финале — плюс лёгкая расфокусировка)")


func _overlay_layer() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			_set_overlay(""))
	_place(dim, Rect2(0, 0, W, H))
	match overlay:
		"notebook":
			_ov_notebook()
		"menu":
			_ov_menu()
		"phone":
			_ov_phone()
		"log":
			_ov_log()


func _ov_panel(r: Rect2, bg: Color, edge: Color, id: String, desc: String, radius: int = 8) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(bg, edge, 2, radius, 30))
	var v := _vbox(10)
	p.add_child(v)
	_place(p, r)
	_art(p, id, desc)
	return v


## Запись почерком Алекса.
func _hand(text: String) -> Label:
	var l := _lbl(text, 27, C_PAPER_INK, true)
	l.add_theme_font_override("font", Fonts.hand())
	return l


func _ov_scroll(v: VBoxContainer) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var list := _vbox(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	return list


func _close_hint(v: VBoxContainer, col: Color) -> void:
	v.add_child(_lbl("Esc, пробел или клик мимо — закрыть", 17, col))


func _ov_notebook() -> void:
	var v := _ov_panel(Rect2(28, 70, 680, 660), C_PAPER, Color("#b49a72"), "notebook_open", "блокнот раскрыт: бумага в клетку, почерк Алекса")
	v.add_child(_lbl("Блокнот Алекса", 28, Color("#3a2a20")))
	var list := _ov_scroll(v)
	list.add_child(_lbl("Замечено" + (" — " + e.guest_name() if e.guest_name() != "" else ""), 22, Color("#8a4a10")))
	if e.tells.is_empty():
		list.add_child(_lbl("пока ничего", 20, Color("#7a6a5a")))
	for t in e.tells:
		list.add_child(_hand("—  " + t["text"]))
	list.add_child(_lbl("Записи", 22, Color("#8a4a10")))
	if e.notes.is_empty():
		list.add_child(_lbl("Пока пусто. Всё, что узнаешь о людях, Алекс запишет сюда.", 20, Color("#7a6a5a"), true))
	for n in e.notes:
		list.add_child(_hand("—  " + n["text"]))
	_close_hint(v, Color("#7a6a5a"))


func _ov_menu() -> void:
	var v := _ov_panel(Rect2(28, 70, 680, 660), Color("#f3e7cc"), Color("#c9a46a"), "menu_full", "меню целиком: название, состав, теги, подпись")
	v.add_child(_lbl("Меню", 30, Color("#7a2a4a")))
	var list := _ov_scroll(v)
	for rec in Data.RECIPES:
		list.add_child(_lbl(rec["name"], 22, Color("#7a2a4a")))
		list.add_child(_lbl(_recipe_line(rec) + "  ·  обычно " + Data.ALC_WORDS[rec["alc"]], 19, C_PAPER_INK, true))
		list.add_child(_lbl(", ".join(rec["tags"]) + ". " + rec["desc"], 18, Color("#6a5a4a"), true))
	_close_hint(v, Color("#7a6a5a"))


func _ov_phone() -> void:
	var v := _ov_panel(Rect2(1170, 260, 400, 470), Color("#0e0a14"), C_EDGE, "phone_open", "экран телефона: заметки-обещания", 30)
	v.add_child(_lbl("Обещания %d/%d" % [_promises().size(), Data.PROMISES_MAX], 24, C_CYAN))
	for i in Data.PROMISES_MAX:
		var has: bool = i < _promises().size()
		v.add_child(_lbl(("●  " + _promises()[i]) if has else "○  — свободно —", 20, C_INK if has else Color("#6d5f86"), true))
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	_close_hint(v, C_MUTED)


func _ov_log() -> void:
	var v := _ov_panel(Rect2(380, 60, 840, 660), Color(0.07, 0.04, 0.11, 0.97), C_VIOLET, "log_open", "журнал разговора с текущим гостем", 16)
	v.add_child(_lbl("Журнал" + (" — " + e.guest_name() if e.guest_name() != "" else ""), 24, C_VIOLET))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var list := _vbox(10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	for st in e.chat:
		var t: String = st["t"]
		var who := ""
		var col := C_MUTED
		if t == "say":
			who = st["who"] + ":  "
			col = Data.SPEAKERS.get(st["who"], C_INK)
		elif t == "thought":
			who = "(про себя)  "
			col = Color("#cdbdf0")
		elif t == "action":
			who = "▸ "
			col = Color("#cdb8ff")
		elif t == "tell":
			who = "👁  "
			col = C_AMBER
		list.add_child(_lbl(who + st["text"], 20, col, true))
	_close_hint(v, C_MUTED)
	_scroll_bottom(sc)


func _scroll_bottom(sc: ScrollContainer) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(sc):
		sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)


# ---------------------------------------------------------------- разметка для художника

func _art_overlay() -> void:
	for i in 4:
		await get_tree().process_frame
	if not art_mode or screen != "shift":
		return
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	for reg in art_regions:
		var ctrl: Control = reg[0]
		if not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
			continue
		var r := get_global_transform().affine_inverse() * ctrl.get_global_transform() * Rect2(Vector2.ZERO, ctrl.size)
		var box := Panel.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var s := StyleBoxFlat.new()
		s.bg_color = Color(1, 0.18, 0.69, 0.05)
		s.border_color = C_ART
		s.set_border_width_all(2)
		box.add_theme_stylebox_override("panel", s)
		box.position = r.position
		box.size = r.size
		layer.add_child(box)
		var tag := Label.new()
		tag.text = " %s · %d×%d " % [reg[1], int(r.size.x), int(r.size.y)]
		tag.add_theme_font_size_override("font_size", 13)
		tag.add_theme_color_override("font_color", Color.WHITE)
		var ts := StyleBoxFlat.new()
		ts.bg_color = C_ART
		tag.add_theme_stylebox_override("normal", ts)
		tag.position = box.position
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(tag)
	var hint := _lbl(" F2 — разметка для художника (подробно в ART_SPEC.md) ", 14, Color.WHITE)
	hint.add_theme_stylebox_override("normal", _sb(C_ART, C_ART, 0, 4, 4))
	hint.position = Vector2(size.x - 440, size.y - 28)
	layer.add_child(hint)


# ---------------------------------------------------------------- итоги

func _show_end() -> void:
	if embedded:
		_show_end_week()
		return
	screen = "end"
	overlay = ""
	var day_id: String = Data.DAYS[day_index]["id"]
	for k in e.flags:
		week_flags[k] = true
	if not played.has(day_id):
		played.append(day_id)
	_clear()
	var mc := _margin(40)
	add_child(mc)
	var v := _vbox(10)
	mc.add_child(v)
	v.add_child(_lbl("%s: смена закрыта" % Data.DAYS[day_index]["name"], 34, C_PINK))
	v.add_child(_lbl("Ханна отсчитывает: база %d + чаевые %d = %d." % [e.base_pay, e.total_tips(), e.base_pay + e.total_tips()], 22, C_INK))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var lv := _vbox(8)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(lv)
	lv.add_child(_lbl("Как прошло с каждым (в игре этого экрана не будет — он для оценки)", 18, C_MUTED, true))
	for vis in e.visits:
		var d: Dictionary = vis["drink"]
		var dn: String = "«%s»" % d.get("name", "") if d.get("name", "") != "" else ("своё" if not d.is_empty() else "без напитка")
		var alc: String = Data.ALC_WORDS[int(d.get("alc", 0))] if not d.is_empty() else "—"
		lv.add_child(_lbl("%s:  %s, %s (%s) · состояние: %s · чаевые %d" % [vis["name"], dn, alc, d.get("cat", "—"), vis["state"], vis["tips"]], 20, Data.GUESTS[vis["guest"]]["color"], true))
	lv.add_child(_lbl("Что случилось", 22, C_AMBER))
	for s in e.summary:
		lv.add_child(_lbl("•  " + s, 20, C_INK, true))
	if e.summary.is_empty():
		lv.add_child(_lbl("•  Ничего особенного. Тоже вечер.", 20, C_INK, true))
	lv.add_child(_lbl("Обещания: " + ("; ".join(PackedStringArray(_promises())) if _promises().size() > 0 else "нет"), 20, C_CYAN, true))
	lv.add_child(_lbl("Запас: потрачено %d из %d мин." % [e.spent, e.slack_max], 18, C_MUTED))
	lv.add_child(_lbl("Вопросы себе: гости ощущались людьми? Хотелось узнать, что с ними дальше? Где ты выбирал, а где просто листал? Был ли момент, когда напиток стал твоим решением, а не ответом на заказ?", 19, C_MUTED, true))
	var h := _hbox(12)
	v.add_child(h)
	if day_index < Data.DAYS.size() - 1:
		var nb := _btn("Следующая смена: " + Data.DAYS[day_index + 1]["name"].to_lower(), _next_day, true, "", true)
		nb.custom_minimum_size = Vector2(360, 52)
		h.add_child(nb)
	var b := _btn("К выбору дня", _show_title, true, "", day_index == Data.DAYS.size() - 1)
	b.custom_minimum_size = Vector2(260, 52)
	h.add_child(b)


## Итог смены внутри недели: деньги, что случилось. Числа гостей не показываем — это игра, а не оценка.
func _show_end_week() -> void:
	screen = "end"
	overlay = ""
	_clear()
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(C_PANEL, C_PINK, 2, 18, 36, Color(1, 0.37, 0.64, 0.25), 18))
	p.custom_minimum_size = Vector2(980, 0)
	cc.add_child(p)
	var v := _vbox(12)
	p.add_child(v)
	var pay: int = e.base_pay + e.total_tips()
	v.add_child(_lbl("Смена закрыта · %s" % e.hm(e.clock()), 34, C_PINK))
	v.add_child(_lbl("Ханна отсчитывает деньги: %d за смену и %d чаевых. Всего %d." % [e.base_pay, e.total_tips(), pay], 23, C_INK, true))
	if not e.summary.is_empty():
		v.add_child(_lbl("Что было за вечер", 21, C_AMBER))
		for s in e.summary:
			v.add_child(_lbl("•  " + s, 21, C_INK, true))
	var b := _btn("Дальше", _finish_week, true, "", true)
	b.custom_minimum_size = Vector2(240, 54)
	v.add_child(b)


func _finish_week() -> void:
	finished.emit({"tips": e.total_tips(), "pay": e.base_pay, "flags": e.flags, "summary": e.summary,
		"end_min": e.clock(), "promises": e.promises})


## Смена внутри недели: день, с какой сцены начать (в четверг — по развилке), силы Алекса.
func begin(day_id: String, start_label: String = "shift.start") -> void:
	embedded = true
	coach_done = State.coach_done
	coach_on = State.coach_on
	for i in Data.DAYS.size():
		if Data.DAYS[i]["id"] == day_id:
			day_index = i
	script_path = Data.DAYS[day_index]["file"]
	e = Engine3.new()
	e.host = State
	e.slack_mult = float(State.diff()["slack"]) / 60.0
	e.load_file(script_path)
	if not e.errors.is_empty():
		_show_errors()
		return
	e.start(State.energy, start_label, State.flags)
	screen = "shift"
	overlay = ""
	_reset_drink()
	bub = {}
	for who in Data.STATIONS:
		bub[who] = {"active": {}, "queue": []}
	feed_seen = 0
	shown_upto = 0
	beat_start = 0
	last_gi = -99
	anim_start = 0
	_build_shift()


func _next_day() -> void:
	day_index += 1
	_start(55)
