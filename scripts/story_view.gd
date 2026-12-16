extends Control
## Экран сцены в духе визуальной новеллы: фон места, персонажи в рост, окно текста внизу.
## Рассказчик (строки «* ») идёт без имени, реплики — с именем на плашке окна.
## Сценарий — тот же формат, что у бара (story/*.txt), движок — story_engine.gd с host = State.
## Всё, что обычно есть в новеллах: печать текста, клик — показать сразу, история (колесо вверх, L),
## авто (A), пропуск (Ctrl или кнопка), скрыть окно (H или правая кнопка), меню (Esc).

signal finished
signal menu_requested

const Fonts = preload("res://ui/fonts.gd")
const StoryEngine = preload("res://scripts/story_engine.gd")
const Coach = preload("res://ui/coach.gd")
const Art = preload("res://ui/art.gd")
const W := 1600.0
const H := 900.0
const C_INK := Color("#1d2433")
const C_MUTED := Color("#5b6478")
const C_LIGHT := Color("#f3eefa")
const SPEAKERS := {
	"Ирина": Color("#ff8a7e"), "Джулиан": Color("#7fb1ff"), "Вера": Color("#6fd6a0"), "Ханна": Color("#ff7fa4"),
	"Миса": Color("#c9a0ff"), "Мама": Color("#f2c27a"), "Папа": Color("#b9c8d6"), "Алекс": Color("#d9c6ff"),
	"Марк": Color("#ff9a5f"), "Лев": Color("#ffd27a"), "Соня": Color("#7fe0ff"), "Нина": Color("#ff8fc8"),
	"Хозяйка": Color("#d6c2a0"), "Голос": Color("#c8c8c8"),
}
## Места: [верх неба, низ, цвет окон/огней, подпись]. Цвета — запасной фон, если рисунка нет.
const PLACES := {
	"квартира": [Color("#2b3346"), Color("#1a1f2c"), Color("#f1c27a"), "Квартира. Вечер"],
	"квартира_утро": [Color("#cfd9e6"), Color("#8e9cb4"), Color("#ffffff"), "Квартира. Утро"],
	"улица": [Color("#2a2340"), Color("#5a3a3a"), Color("#ffb45a"), "Улица"],
	"улица_утро": [Color("#a9c1d9"), Color("#d8d2c8"), Color("#ffffff"), "Улица. Утро"],
	"офис": [Color("#d9f3f6"), Color("#b4dde5"), Color("#ffffff"), "Отдел претензий"],
	"офис_холл": [Color("#d9f3f6"), Color("#b4dde5"), Color("#ffffff"), "Бизнес-центр"],
	"кабинет": [Color("#e6f4f6"), Color("#bcd6dc"), Color("#ffffff"), "Кабинет Ирины"],
	"кафе": [Color("#3a2a24"), Color("#20160f"), Color("#ffcf7a"), "Кафе «Лампа»"],
	"бар": [Color("#241a3a"), Color("#140f1c"), Color("#ff5fa2"), "Бар"],
	"бар_пустой": [Color("#1c1628"), Color("#0e0b14"), Color("#b26bff"), "Бар. После закрытия"],
	"город": [Color("#141a30"), Color("#2c2238"), Color("#ffd27a"), "Город"],
	"телефон": [Color("#10161c"), Color("#05080a"), Color("#5ff3ff"), "Телефон"],
	"ночь": [Color("#0c0f18"), Color("#05060a"), Color("#6a7aa0"), "Ночь"],
	"поезд": [Color("#cfe4ee"), Color("#b98a72"), Color("#ffffff"), "Поезд"],
	"поезд_вечер": [Color("#3a3560"), Color("#2a2030"), Color("#ffb45a"), "Поезд. Вечер"],
	"поезд_окно": [Color("#3a3560"), Color("#2a2030"), Color("#ffb45a"), "Поезд. Вечер"],
	"поезд_вещи": [Color("#3a3560"), Color("#2a2030"), Color("#ffb45a"), "Поезд. Вечер"],
	"темнота": [Color("#000000"), Color("#000000"), Color("#000000"), ""],
}
## Место → [картинка в art/backgrounds/, оттенок]: один рисунок служит и утром, и вечером.
## Если отдельного рисунка улицы нет, берётся середина панорамы города из перехода.
const BACKDROPS := {
	"квартира": [["backgrounds/apartment_night"], Color.WHITE], "квартира_утро": [["backgrounds/apartment"], Color.WHITE],
	"ночь": [["backgrounds/apartment_night"], Color(0.55, 0.58, 0.75)], "телефон": [["backgrounds/apartment_night"], Color(0.45, 0.47, 0.6)],
	"улица": [["backgrounds/street_night", "city/city_night"], Color.WHITE], "улица_утро": [["backgrounds/street", "city/city_day"], Color.WHITE],
	"город": [["backgrounds/river", "city/city_night"], Color.WHITE], "кафе": [["backgrounds/cafe"], Color.WHITE],
	"поезд": [["backgrounds/train"], Color.WHITE], "поезд_вечер": [["backgrounds/train/train"], Color.WHITE],
	"поезд_окно": [["backgrounds/train/train-window"], Color.WHITE], "поезд_вещи": [["backgrounds/train/train-items"], Color.WHITE],
	"офис": [["backgrounds/office"], Color.WHITE], "офис_холл": [["backgrounds/office_hall"], Color.WHITE],
	"кабинет": [["backgrounds/office_irina"], Color.WHITE],
	"бар": [["backgrounds/bar"], Color.WHITE], "бар_пустой": [["backgrounds/bar"], Color(0.5, 0.46, 0.66)],
}
## Где собеседник стоит рядом. В остальных местах он пишет или звонит — персонажа не видно.
const FACE_TO_FACE := ["офис", "офис_холл", "кабинет", "кафе", "бар", "бар_пустой"]
## Рамка окна текста по месту: art/ui/textbox_<вид>.png (1280×332, плашка имени слева сверху).
const BOX_KIND := {"офис": "office", "офис_холл": "office", "кабинет": "office", "бар": "bar", "бар_пустой": "bar"}
## Скорость печати, знаков в секунду (0 — сразу), и пауза авто-режима на знак.
const SPEEDS := [[30.0, "медленно"], [55.0, "обычно"], [95.0, "быстро"], [0.0, "сразу"]]
const BOX := Rect2(150, 555, 1300, 337)

## История реплик за игру: [{who, text, t}]. Общая для всех сцен, очищается с новой игрой.
static var history: Array = []
static var speed_i := 1
static var auto_on := false

var last_place := ""
var stage_who := ""
var e
var path := ""
var show_hud := true
var box: Control
var text_label: Label
var type_start := 0
var typing := false
var shown_upto := 0
var hist_from := 0
var beat_start := 0
var skip_on := false
var ui_hidden := false
var overlay := ""
var next_at := 0
var hist_scroll: ScrollContainer


func play(file: String, label: String = "start") -> void:
	path = file
	State.scene_bg = ""
	e = StoryEngine.new()
	e.host = State
	e.load_file(file)
	if not e.errors.is_empty():
		_show_errors()
		return
	e.start(State.energy, label, State.flags)
	_build()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Fonts.theme(20)
	mouse_filter = Control.MOUSE_FILTER_STOP


static func clear_history() -> void:
	history = []


# ---------------------------------------------------------------- ввод

func _gui_input(ev: InputEvent) -> void:
	if e == null or not (ev is InputEventMouseButton) or not ev.pressed:
		return
	if overlay != "":
		if ev.button_index == MOUSE_BUTTON_RIGHT or (overlay == "history" and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and _hist_at_end()):
			_close_overlay()
		return
	match ev.button_index:
		MOUSE_BUTTON_LEFT:
			if ui_hidden:
				_toggle_hide()
			elif e.state != "choice" or typing:
				_next()
		MOUSE_BUTTON_RIGHT:
			_toggle_hide()
		MOUSE_BUTTON_WHEEL_UP:
			_open_history()
		MOUSE_BUTTON_WHEEL_DOWN:
			if not ui_hidden and e.state != "choice":
				_next()
	accept_event()


func _unhandled_input(ev: InputEvent) -> void:
	if e == null or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var k: int = ev.physical_keycode
	if overlay != "":
		if k in [KEY_ESCAPE, KEY_L, KEY_SPACE, KEY_ENTER]:
			_close_overlay()
			get_viewport().set_input_as_handled()
		return
	match k:
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			if ui_hidden:
				_toggle_hide()
			else:
				_next()
		KEY_H:
			_toggle_hide()
		KEY_A:
			_toggle_auto()
		KEY_L:
			_open_history()
		KEY_ESCAPE:
			menu_requested.emit()
		_:
			if k >= KEY_1 and k <= KEY_5 and e.state == "choice" and not ui_hidden:
				_choose(k - KEY_1)
			else:
				return
	get_viewport().set_input_as_handled()


func _process(_d: float) -> void:
	if e == null or overlay != "":
		return
	var now := State.now_ms()
	if typing:
		var cps: float = SPEEDS[speed_i][0]
		var n: int = text_label.text.length() if cps <= 0.0 else int((now - type_start) / 1000.0 * cps)
		if is_instance_valid(text_label):
			text_label.visible_characters = n
		if not is_instance_valid(text_label) or n >= text_label.text.length():
			_finish_typing()
		return
	var fast: bool = skip_on or Input.is_key_pressed(KEY_CTRL)
	if fast and e.state in ["line", "end"] and now >= next_at and not _coach_open():
		next_at = now + 60
		_next()
	elif auto_on and e.state in ["line", "end"] and next_at > 0 and now >= next_at and not _coach_open():
		next_at = 0
		_next()
	elif fast and e.state == "choice" and skip_on:
		skip_on = false
		_build()


func _coach_open() -> bool:
	for c in get_children():
		if c is Coach:
			return true
	return false


# ---------------------------------------------------------------- ход сцены

func _finish_typing() -> void:
	typing = false
	if is_instance_valid(text_label):
		text_label.visible_characters = -1
	if e != null:
		shown_upto = e.chat.size()
		var ln := text_label.text.length() if is_instance_valid(text_label) else 0
		next_at = State.now_ms() + 900 + ln * 28
		_build()


func _next() -> void:
	if e == null:
		return
	if typing:
		_finish_typing()
		return
	if e.state == "line":
		beat_start = e.chat.size()
		State.coach_done["story_read_n"] = int(State.coach_done.get("story_read_n", 0)) + 1
		e.advance()
		_after_step()
	elif e.state == "end":
		_merge_and_finish()


func _choose(i: int) -> void:
	if typing:
		_finish_typing()
		return
	if i < 0 or i >= e.options.size() or not e.option_ok(e.options[i])[0]:
		return
	beat_start = e.chat.size()
	State.coach_done["story_choose"] = true
	e.choose(i)
	_after_step()


func _after_step() -> void:
	if e.state == "end" and e.chat.size() <= beat_start:
		_merge_and_finish()
		return
	_build()


func _merge_and_finish() -> void:
	_log_history()
	for k in e.flags:
		if not State.flags.has(k):
			State.flags[k] = true
	e = null
	finished.emit()


func _log_history() -> void:
	if e == null:
		return
	for i in range(hist_from, e.chat.size()):
		var st: Dictionary = e.chat[i]
		history.append({"t": st["t"], "who": st.get("who", ""), "text": st["text"]})
	hist_from = e.chat.size()
	while history.size() > 400:
		history.pop_front()


# ---------------------------------------------------------------- отрисовка

func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()


func _lbl(text: String, size: int, color: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _sb(bg: Color, border: Color, bw: int, r: int, pad: int) -> StyleBoxFlat:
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


func _place() -> String:
	return State.scene_bg if PLACES.has(State.scene_bg) else "квартира"


func _build() -> void:
	if e == null:
		return
	_clear()
	text_label = null
	var place := _place()
	var bg := Control.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.draw.connect(_draw_place.bind(bg, place))
	add_child(bg)
	var n: int = e.chat.size()
	var cur: Dictionary = e.chat[n - 1] if n > 0 else {}
	_cast(place, cur)
	if place == "телефон" and Art.tex("ui/phone") != null:
		_phone_feed(n)
	if ui_hidden:
		var hint := _lbl("Окно скрыто — нажми, чтобы вернуть", 17, Color(1, 1, 1, 0.75))
		hint.position = Vector2(W - 420, H - 40)
		add_child(hint)
		return
	if show_hud:
		_hud(place)
	_box(place, cur, n)
	_controls()
	if e.state == "choice" and not typing:
		_choices()
	_log_history()
	_coach()


## Персонажи: собеседник — последний, кто говорил в этом месте; Алекс выходит, когда говорит или выбирает.
func _cast(place: String, cur: Dictionary) -> void:
	if place != last_place:
		last_place = place
		stage_who = ""
	if not FACE_TO_FACE.has(place):
		return
	for i in range(beat_start, e.chat.size()):
		var st: Dictionary = e.chat[i]
		if st["t"] == "say" and st["who"] != "Алекс" and Art.CHARS.has(st["who"]) and Art.character(st["who"]) != null:
			stage_who = st["who"]
	var alex_talks: bool = (cur.get("t", "") == "say" and cur.get("who", "") == "Алекс") or e.state == "choice"
	var alex := _alex_look(place)
	var show_alex: bool = alex_talks and Art.character(alex) != null
	if stage_who == "" and not show_alex:
		return
	var other_talks: bool = cur.get("who", "") == stage_who
	var p := Control.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := Color(0.62, 0.64, 0.74)
	var who := stage_who
	p.draw.connect(func():
		if show_alex:
			Art.draw_character(p, alex, 430, 1230, 1150, Color.WHITE if alex_talks and not other_talks else dim)
		if who != "":
			Art.draw_character(p, who, 1120 if show_alex else W / 2.0, 1230, 1150, Color.WHITE if (other_talks or not show_alex) else dim))
	add_child(p)


## Переписка на экране телефона: последние реплики пузырями, Алекс справа.
func _phone_feed(n: int) -> void:
	var msgs: Array = []
	for i in range(n - 1, -1, -1):
		var st: Dictionary = e.chat[i]
		if st["t"] == "say":
			msgs.push_front(st)
			if msgs.size() >= 3:
				break
	# сообщения прижаты к верху экрана: снизу на нём встают варианты ответа
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_BEGIN
	v.add_theme_constant_override("separation", 10)
	v.position = Vector2(455, 92)
	v.size = Vector2(660, 432)
	v.clip_contents = true
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	for st in msgs:
		var mine: bool = st["who"] == "Алекс"
		var p := PanelContainer.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.size_flags_horizontal = Control.SIZE_SHRINK_END if mine else Control.SIZE_SHRINK_BEGIN
		p.add_theme_stylebox_override("panel", _sb(Color("#7fd6e0") if mine else Color("#2c3a8c"), Color(0, 0, 0, 0), 0, 16, 18))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		p.add_child(col)
		if not mine:
			var nm := _lbl(st["who"], 16, SPEAKERS.get(st["who"], Color("#d9c6ff")))
			nm.add_theme_font_override("font", Fonts.bold())
			col.add_child(nm)
		var t := _lbl(st["text"], 20, Color("#10202a") if mine else Color.WHITE, true)
		var w: float = Fonts.body().get_string_size(st["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 8.0
		t.custom_minimum_size = Vector2(min(w, 470.0), 0)
		col.add_child(t)
		v.add_child(p)


## Одежда Алекса: в будни в офисе и в кафе после работы — офисная; в баре (он живёт этажом выше
## и успевает переодеться) и в выходные — своя.
func _alex_look(place: String) -> String:
	var casual: bool = place in ["бар", "бар_пустой"] or State.day() in ["sat", "sun"]
	if casual and Art.character("Алекс·дом") != null:
		return "Алекс·дом"
	return "Алекс"


func _draw_place(c: Control, place: String) -> void:
	var pic: Texture2D = null
	if BACKDROPS.has(place):
		for id in BACKDROPS[place][0]:
			pic = Art.tex(id)
			if pic != null:
				break
	if pic != null:
		var src := Rect2(Vector2.ZERO, pic.get_size())
		if src.size.x / src.size.y > 2.0:
			# панорама: середина в кадр 16:9
			var w := src.size.y * W / H
			src = Rect2((src.size.x - w) / 2.0, 0, w, src.size.y)
		c.draw_texture_rect_region(pic, Rect2(0, 0, W, H), src, BACKDROPS[place][1])
		if place == "телефон":
			var ph := Art.tex("ui/phone")
			if ph != null:
				var w := 900.0
				var h := w * ph.get_height() / ph.get_width()
				c.draw_texture_rect(ph, Rect2((W - w) / 2.0, 40, w, h), false)
		return
	var p: Array = PLACES[place]
	var top: Color = p[0]
	var bot: Color = p[1]
	c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(W, 0), Vector2(W, H), Vector2(0, H)]),
		PackedColorArray([top, top, bot, bot]))
	if place in ["улица", "город", "ночь", "улица_утро"]:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(place)
		var x := 0.0
		while x < W:
			var w := rng.randf_range(90, 220)
			var h := rng.randf_range(180, 460)
			c.draw_rect(Rect2(x, H * 0.62 - h, w - 6, h + 400), bot.darkened(0.35))
			for i in int(h / 34):
				for j in int(w / 30):
					if rng.randf() < 0.32:
						c.draw_rect(Rect2(x + 10 + j * 28, H * 0.62 - h + 14 + i * 34, 12, 16), Color(p[2], 0.75))
			x += w


func _hud(place: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(Color(0.06, 0.07, 0.12, 0.62), Color(1, 1, 1, 0.15), 1, 12, 16))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	p.add_child(h)
	h.add_child(_lbl("%s · %s" % [State.day_name(), State.hm(State.time)], 19, C_LIGHT))
	h.add_child(_lbl("силы %d · %s" % [State.energy, State.state_name()], 19, Color("#ffd27a") if State.energy >= 30 else Color("#ff8a7e")))
	h.add_child(_lbl("деньги %d" % State.money, 19, Color("#9fe3a8")))
	p.position = Vector2(24, 20)
	add_child(p)
	var pl := _lbl(PLACES[place][3], 18, Color(1, 1, 1, 0.9))
	pl.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.1, 0.8))
	pl.add_theme_constant_override("outline_size", 6)
	pl.position = Vector2(W - 400, 26)
	pl.size = Vector2(376, 30)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(pl)


func _box(place: String, cur: Dictionary, n: int) -> void:
	var kind: String = BOX_KIND.get(place, "neutral")
	var frame := Art.tex("ui/textbox_" + kind)
	box = Control.new()
	box.position = BOX.position
	box.size = BOX.size
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	var k := BOX.size.x / 1280.0
	if frame != null:
		var tr := TextureRect.new()
		tr.texture = frame
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(tr)
	else:
		var pnl := Panel.new()
		pnl.add_theme_stylebox_override("panel", _sb(Color(0.95, 0.95, 0.98, 0.94), Color("#7a86a8"), 3, 18, 0))
		pnl.position = Vector2(0, 58 * k)
		pnl.size = Vector2(BOX.size.x, BOX.size.y - 58 * k)
		pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(pnl)
	if cur.is_empty():
		return
	var t: String = cur["t"]
	var text: String = cur["text"]
	var col := C_INK
	match t:
		"say":
			var nm := _lbl(cur["who"], 28, Color("#14202c"))
			nm.add_theme_font_override("font", Fonts.bold())
			nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			nm.position = Vector2(72 * k, 10 * k)
			nm.size = Vector2(262 * k, 46 * k)
			nm.clip_text = true
			box.add_child(nm)
		"thought":
			col = Color("#4a3f6b")
			text = "(" + text + ")"
		"action":
			col = Color("#3f4f7a")
			text = "▸ " + text
		"tell":
			col = Color("#3f4f7a")
		"narr":
			col = Color("#2a3142")
	var size := 30
	if text.length() > 380:
		size = 23
	elif text.length() > 300:
		size = 26
	text_label = _lbl(text, size, col, true)
	text_label.position = Vector2(78 * k, 86 * k)
	text_label.size = Vector2(1140 * k, 210 * k)
	text_label.clip_text = true
	text_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	if t == "thought":
		text_label.add_theme_font_override("font", Fonts.semibold())
	box.add_child(text_label)
	# стрелка «дальше», когда строка дочитана
	if n > shown_upto:
		typing = true
		type_start = State.now_ms()
		text_label.visible_characters = 0
	elif e.state != "choice":
		var arrow := _lbl("▼", 22, Color(C_INK, 0.55))
		arrow.position = Vector2(1200 * k, 272 * k)
		box.add_child(arrow)


## Кнопки новеллы над окном справа.
func _controls() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.position = Vector2(BOX.position.x + 480, BOX.position.y + 10)
	row.size = Vector2(BOX.size.x - 520, 40)
	add_child(row)
	for b in [["История", _open_history, false], ["Авто", _toggle_auto, auto_on], ["Пропуск", _toggle_skip, skip_on],
			["Скрыть", _toggle_hide, false], ["Меню", func(): menu_requested.emit(), false]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 17)
		var on: bool = b[2]
		btn.add_theme_stylebox_override("normal", _sb(Color("#7fd6e0") if on else Color(0.08, 0.1, 0.16, 0.7), Color(1, 1, 1, 0.25), 1, 14, 14))
		btn.add_theme_stylebox_override("hover", _sb(Color(0.2, 0.24, 0.36, 0.9), Color("#d9c6ff"), 1, 14, 14))
		btn.add_theme_stylebox_override("pressed", _sb(Color(0.2, 0.24, 0.36, 0.9), Color("#d9c6ff"), 1, 14, 14))
		btn.add_theme_color_override("font_color", Color("#10202a") if on else C_LIGHT)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.pressed.connect(b[1])
		row.add_child(btn)


## Варианты выбора — посередине экрана, над окном с последней строкой.
func _choices() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.alignment = BoxContainer.ALIGNMENT_END
	v.position = Vector2(230, 90)
	v.size = Vector2(1140, BOX.position.y - 96)
	add_child(v)
	for i in e.options.size():
		var o: Dictionary = e.options[i]
		var ok: Array = e.option_ok(o)
		var t: String = o["text"]
		if t.begins_with("* "):
			t = "▸ " + t.substr(2)
		if not ok[0] and ok[1] != "":
			t += "   — " + ok[1]
		var b := Button.new()
		b.text = "%d   %s" % [i + 1, t]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.disabled = not ok[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 64)
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_font_override("font", Fonts.semibold())
		b.add_theme_stylebox_override("normal", _sb(Color(0.97, 0.96, 1.0, 0.93), Color("#8f86c8"), 2, 14, 22))
		b.add_theme_stylebox_override("hover", _sb(Color("#e9e2ff"), Color("#6a5cc8"), 3, 14, 22))
		b.add_theme_stylebox_override("pressed", _sb(Color("#ddd2ff"), Color("#6a5cc8"), 3, 14, 22))
		b.add_theme_stylebox_override("disabled", _sb(Color(0.85, 0.85, 0.9, 0.7), Color(0, 0, 0, 0.1), 1, 14, 22))
		b.add_theme_color_override("font_color", C_INK)
		b.add_theme_color_override("font_hover_color", Color("#14102a"))
		b.add_theme_color_override("font_pressed_color", Color("#14102a"))
		b.add_theme_color_override("font_disabled_color", Color(C_INK, 0.45))
		b.pressed.connect(_choose.bind(i))
		v.add_child(b)


# ---------------------------------------------------------------- режимы

func _toggle_auto() -> void:
	auto_on = not auto_on
	skip_on = false
	next_at = State.now_ms() + 600
	_build()


func _toggle_skip() -> void:
	skip_on = not skip_on
	auto_on = false
	_build()


func _toggle_hide() -> void:
	ui_hidden = not ui_hidden
	_build()


func _close_overlay() -> void:
	overlay = ""
	_build()


func _hist_at_end() -> bool:
	if not is_instance_valid(hist_scroll):
		return true
	var bar := hist_scroll.get_v_scroll_bar()
	return bar.value >= bar.max_value - bar.page - 2


func _open_history() -> void:
	if ui_hidden or e == null:
		return
	_log_history()
	overlay = "history"
	var dark := ColorRect.new()
	dark.color = Color(0.03, 0.04, 0.08, 0.9)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	var title := _lbl("История", 34, C_LIGHT)
	title.add_theme_font_override("font", Fonts.bold())
	title.position = Vector2(160, 40)
	add_child(title)
	var close := Button.new()
	close.text = "Закрыть"
	close.focus_mode = Control.FOCUS_NONE
	close.position = Vector2(W - 300, 42)
	close.custom_minimum_size = Vector2(140, 44)
	close.pressed.connect(_close_overlay)
	add_child(close)
	hist_scroll = ScrollContainer.new()
	hist_scroll.position = Vector2(160, 110)
	hist_scroll.size = Vector2(W - 320, H - 150)
	hist_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(hist_scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 14)
	hist_scroll.add_child(v)
	for st in history.slice(max(0, history.size() - 150)):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var who: String = st["who"] if st["t"] == "say" else ""
		var nm := _lbl(who, 22, SPEAKERS.get(who, Color("#d9c6ff")))
		nm.add_theme_font_override("font", Fonts.bold())
		nm.custom_minimum_size = Vector2(200, 0)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(nm)
		var text: String = st["text"]
		if st["t"] == "thought":
			text = "(" + text + ")"
		elif st["t"] == "action":
			text = "▸ " + text
		row.add_child(_lbl(text, 22, C_LIGHT if who != "" else Color("#c9c3d8"), true))
		v.add_child(row)
	await get_tree().process_frame
	if is_instance_valid(hist_scroll):
		hist_scroll.scroll_vertical = int(hist_scroll.get_v_scroll_bar().max_value)


func _coach() -> void:
	if not State.coach_on:
		return
	var id := ""
	var text := ""
	if e.state == "choice" and not State.coach_done.has("story_choose") and not typing:
		id = "story_choose"
		text = "Здесь выбираешь ты. Нажми на вариант. Правильного ответа нет: от выбора зависит, как пойдёт неделя."
	elif e.state == "line" and not typing and int(State.coach_done.get("story_read_n", 0)) < 1:
		id = "story_read"
		text = "Это рассказ. Нажми левой кнопкой мыши или пробел, чтобы читать дальше. Колесо вверх — история, правая кнопка — спрятать окно, Esc — меню."
	if id == "":
		return
	var c := Coach.new()
	add_child(c)
	c.setup(box, text, _coach_ok.bind(id), _coach_off, Color("#d9c6ff"), C_LIGHT, Color("#1b1428"))


## Подсказка показывается один раз и ждёт «Понятно»; текст под ней в это время стоит.
func _coach_ok(id: String) -> void:
	if id == "story_read":
		State.coach_done["story_read_n"] = max(1, int(State.coach_done.get("story_read_n", 0)))
	else:
		State.coach_done[id] = true
	_build()


func _coach_off() -> void:
	State.coach_on = false
	_build()


func _show_errors() -> void:
	_clear()
	var v := VBoxContainer.new()
	v.position = Vector2(40, 40)
	v.size = Vector2(W - 80, H - 80)
	add_child(v)
	v.add_child(_lbl("В сценарии ошибки — исправьте " + path.replace("res://", ""), 26, Color("#ff7fa4")))
	for er in e.errors:
		v.add_child(_lbl("• " + er, 19, C_LIGHT, true))
