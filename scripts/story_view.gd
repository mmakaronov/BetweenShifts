extends Control
## Экран сцены в духе визуальной новеллы: фон места на весь экран, окно текста внизу.
## Рассказчик (строки «* ») идёт без имени, реплики — с именем цветом говорящего.
## Сценарий — тот же формат, что у бара (story/*.txt), движок — story_engine.gd с host = State.

signal finished

const Fonts = preload("res://ui/fonts.gd")
const StoryEngine = preload("res://scripts/story_engine.gd")
const Coach = preload("res://ui/coach.gd")
const Art = preload("res://ui/art.gd")
const W := 1600.0
const H := 900.0
const TYPE_CPS := 55.0
const C_INK := Color("#f3eefa")
const C_MUTED := Color("#b8acd0")
const SPEAKERS := {
	"Ирина": Color("#ff8a7e"), "Джулиан": Color("#7fb1ff"), "Вера": Color("#6fd6a0"), "Ханна": Color("#ff7fa4"),
	"Миса": Color("#c9a0ff"), "Мама": Color("#f2c27a"), "Папа": Color("#b9c8d6"), "Алекс": Color("#d9c6ff"),
	"Марк": Color("#ff9a5f"), "Лев": Color("#ffd27a"), "Соня": Color("#7fe0ff"), "Нина": Color("#ff8fc8"),
	"Хозяйка": Color("#d6c2a0"), "Голос": Color("#c8c8c8"),
}
## Места: [верх неба, низ, цвет окон/огней, подпись].
const PLACES := {
	"квартира": [Color("#2b3346"), Color("#1a1f2c"), Color("#f1c27a"), "Квартира. Коробки"],
	"квартира_утро": [Color("#cfd9e6"), Color("#8e9cb4"), Color("#ffffff"), "Квартира. Утро"],
	"улица": [Color("#2a2340"), Color("#5a3a3a"), Color("#ffb45a"), "Улица"],
	"улица_утро": [Color("#a9c1d9"), Color("#d8d2c8"), Color("#ffffff"), "Улица. Утро"],
	"офис": [Color("#d9f3f6"), Color("#b4dde5"), Color("#ffffff"), "Отдел претензий"],
	"кабинет": [Color("#e6f4f6"), Color("#bcd6dc"), Color("#ffffff"), "Кабинет Ирины"],
	"кафе": [Color("#3a2a24"), Color("#20160f"), Color("#ffcf7a"), "Кафе «Лампа»"],
	"бар": [Color("#241a3a"), Color("#140f1c"), Color("#ff5fa2"), "Бар"],
	"бар_пустой": [Color("#1c1628"), Color("#0e0b14"), Color("#b26bff"), "Бар. После закрытия"],
	"город": [Color("#141a30"), Color("#2c2238"), Color("#ffd27a"), "Город"],
	"телефон": [Color("#10161c"), Color("#05080a"), Color("#5ff3ff"), "Телефон"],
	"ночь": [Color("#0c0f18"), Color("#05060a"), Color("#6a7aa0"), "Ночь"],
	"поезд": [Color("#cfe4ee"), Color("#b98a72"), Color("#ffffff"), "Поезд"],
}

## Место → [картинка в art/backgrounds/, оттенок]: один рисунок служит и утром, и вечером.
const BACKDROPS := {
	"квартира": ["apartment", Color(0.5, 0.54, 0.78)], "квартира_утро": ["apartment", Color.WHITE],
	"ночь": ["apartment", Color(0.24, 0.27, 0.46)],
	"улица": ["street", Color(0.45, 0.45, 0.72)], "улица_утро": ["street", Color.WHITE],
	"город": ["river", Color.WHITE], "кафе": ["cafe", Color.WHITE], "поезд": ["train", Color.WHITE],
	"офис": ["office", Color.WHITE], "кабинет": ["office", Color.WHITE],
	"бар": ["bar", Color.WHITE], "бар_пустой": ["bar", Color(0.5, 0.46, 0.66)],
}
## Где собеседник стоит рядом. В остальных местах он пишет или звонит — персонажа не видно.
const FACE_TO_FACE := ["офис", "кабинет", "кафе", "бар", "бар_пустой"]

var last_place := ""
var cast_from := 0
var e
var beat_start := 0
var shown_upto := 0
var anim_labels: Array = []
var anim_start := 0
var box: PanelContainer
var path := ""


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


func _unhandled_input(ev: InputEvent) -> void:
	if e == null or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		_next()
	elif ev.physical_keycode >= KEY_1 and ev.physical_keycode <= KEY_5 and e.state == "choice":
		_choose(ev.physical_keycode - KEY_1)


func _process(_d: float) -> void:
	if anim_start == 0:
		return
	var n := int((State.now_ms() - anim_start) / 1000.0 * TYPE_CPS)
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


func _finish_typing() -> void:
	for lab in anim_labels:
		if is_instance_valid(lab):
			lab.visible_characters = -1
	anim_labels = []
	anim_start = 0
	shown_upto = e.chat.size()
	_build()


func _next() -> void:
	if anim_start > 0:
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
	if anim_start > 0:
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
	for k in e.flags:
		if not State.flags.has(k):
			State.flags[k] = true
	e = null
	finished.emit()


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
	s.content_margin_top = pad * 0.7
	s.content_margin_bottom = pad * 0.7
	return s


func _build() -> void:
	if e == null:
		return
	_clear()
	var place: String = State.scene_bg if PLACES.has(State.scene_bg) else "квартира"
	var bg := Control.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.draw.connect(_draw_place.bind(bg, place))
	add_child(bg)
	_cast(place)
	_hud(place)
	_box()
	_coach()


## Персонаж в кадре — тот, кто говорил последним в этом месте.
func _cast(place: String) -> void:
	if place != last_place:
		last_place = place
		cast_from = beat_start
	if not FACE_TO_FACE.has(place):
		return
	var who := ""
	for i in range(cast_from, e.chat.size()):
		if e.chat[i]["t"] == "say" and Art.CHARS.has(e.chat[i]["who"]):
			who = e.chat[i]["who"]
	if who == "" or Art.character(who) == null:
		return
	var p := Control.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.draw.connect(func(): Art.draw_character(p, who, W / 2.0, 800, 700))
	add_child(p)


func _draw_place(c: Control, place: String) -> void:
	var pic: Texture2D = Art.tex("backgrounds/" + BACKDROPS[place][0]) if BACKDROPS.has(place) else null
	if pic != null:
		c.draw_texture_rect(pic, Rect2(0, 0, W, H), false, BACKDROPS[place][1])
		return
	var p: Array = PLACES[place]
	var top: Color = p[0]
	var bot: Color = p[1]
	c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(W, 0), Vector2(W, H), Vector2(0, H)]),
		PackedColorArray([top, top, bot, bot]))
	var light: Color = p[2]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(place)
	match place:
		"улица", "город", "ночь", "улица_утро":
			# силуэты домов и окна
			var x := 0.0
			while x < W:
				var w := rng.randf_range(90, 220)
				var h := rng.randf_range(180, 460)
				var col := bot.darkened(0.35)
				c.draw_rect(Rect2(x, H * 0.62 - h, w - 6, h + 400), col)
				for i in int(h / 34):
					for j in int(w / 30):
						if rng.randf() < 0.32:
							c.draw_rect(Rect2(x + 10 + j * 28, H * 0.62 - h + 14 + i * 34, 12, 16), Color(light, 0.75))
				x += w
		"квартира", "квартира_утро":
			c.draw_rect(Rect2(980, 120, 380, 300), Color(light, 0.18))
			c.draw_rect(Rect2(980, 120, 380, 300), Color(light, 0.35), false, 4.0)
			for i in 5:
				var bx := 140 + i * 150
				var by := H * 0.58 - (i % 2) * 70
				c.draw_rect(Rect2(bx, by, 130, 110), Color("#8a6a4a").darkened(0.35 if place == "квартира" else 0.0))
				c.draw_line(Vector2(bx, by + 30), Vector2(bx + 130, by + 30), Color(0, 0, 0, 0.25), 3.0)
		"офис", "кабинет":
			c.draw_rect(Rect2(0, 60, W, 230), Color(1, 1, 1, 0.35))
			for i in 14:
				c.draw_line(Vector2(0, 70 + i * 16), Vector2(W, 70 + i * 16), Color(0.6, 0.78, 0.82, 0.5), 3.0)
			if place == "кабинет":
				c.draw_rect(Rect2(1180, 330, 90, 120), Color("#3fae7a"))
				c.draw_rect(Rect2(1200, 450, 50, 40), Color("#b07a4a"))
		"кафе":
			for i in 6:
				var lx := 180 + i * 250
				c.draw_line(Vector2(lx, 0), Vector2(lx, 120), Color(light, 0.4), 2.0)
				c.draw_circle(Vector2(lx, 140), 26, Color(light, 0.85))
				c.draw_circle(Vector2(lx, 140), 70, Color(light, 0.08))
		"бар", "бар_пустой":
			c.draw_rect(Rect2(560, 40, 480, 90), Color(light, 0.12))
			c.draw_rect(Rect2(560, 40, 480, 90), Color(light, 0.7 if place == "бар" else 0.25), false, 3.0)
			c.draw_rect(Rect2(0, H * 0.6, W, 40), Color("#3a2418"))
			for i in 9:
				c.draw_rect(Rect2(200 + i * 130, H * 0.6 - 120, 34, 110), Color(light, 0.25).lerp(Color("#406050"), 0.4))
		"телефон":
			c.draw_rect(Rect2(620, 40, 360, 640), Color("#1c2630"))
			c.draw_rect(Rect2(620, 40, 360, 640), Color(light, 0.4), false, 3.0)


func _hud(place: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(Color(0, 0, 0, 0.45), Color(1, 1, 1, 0.15), 1, 12, 16))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	p.add_child(h)
	h.add_child(_lbl("%s · %s" % [State.day_name(), State.hm(State.time)], 20, C_INK))
	h.add_child(_lbl("силы %d · %s" % [State.energy, State.state_name()], 20, Color("#ffd27a") if State.energy >= 30 else Color("#ff8a7e")))
	h.add_child(_lbl("деньги %d" % State.money, 20, Color("#9fe3a8")))
	p.position = Vector2(24, 20)
	add_child(p)
	var pl := _lbl(PLACES[place][3], 18, Color(1, 1, 1, 0.85))
	pl.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.1, 0.75))
	pl.add_theme_constant_override("outline_size", 6)
	pl.position = Vector2(W - 400, 26)
	pl.size = Vector2(376, 30)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(pl)


func _box() -> void:
	var region := VBoxContainer.new()
	region.alignment = BoxContainer.ALIGNMENT_END
	region.mouse_filter = Control.MOUSE_FILTER_IGNORE
	region.position = Vector2(110, 360)
	region.size = Vector2(1380, 520)
	add_child(region)
	box = PanelContainer.new()
	box.add_theme_stylebox_override("panel", _sb(Color(0.05, 0.04, 0.08, 0.88), Color(1, 1, 1, 0.22), 2, 16, 30))
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and e != null and e.state != "choice":
			accept_event()
			_next())
	box.custom_minimum_size = Vector2(1380, 200)
	region.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(v)
	var n: int = e.chat.size()
	var idx := []
	for i in range(beat_start, n):
		idx.append(i)
	if idx.is_empty() and n > 0:
		idx.append(n - 1)
	while idx.size() > 3:
		idx.pop_front()
	for i in idx:
		v.add_child(_entry(e.chat[i], i))
	var pending: bool = shown_upto < n
	if e.state == "choice" and not pending:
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
			b.custom_minimum_size = Vector2(0, 50)
			b.add_theme_font_size_override("font_size", 22)
			b.add_theme_font_override("font", Fonts.body())
			b.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.18), 1, 10, 16))
			b.add_theme_stylebox_override("hover", _sb(Color(1, 1, 1, 0.16), Color("#d9c6ff"), 2, 10, 16))
			b.add_theme_stylebox_override("pressed", _sb(Color(1, 1, 1, 0.2), Color("#d9c6ff"), 2, 10, 16))
			b.add_theme_stylebox_override("disabled", _sb(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.08), 1, 10, 16))
			b.add_theme_color_override("font_color", C_INK)
			b.add_theme_color_override("font_hover_color", Color.WHITE)
			b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
			b.pressed.connect(_choose.bind(i))
			v.add_child(b)
	var hint := "▶  нажми на окно или пробел" if e.state in ["line", "end"] else ""
	if pending:
		hint = "▶  нажми, чтобы показать сразу"
	if hint != "":
		var hl := _lbl(hint, 17, C_MUTED)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(hl)
	if anim_labels.is_empty():
		anim_start = 0
		shown_upto = n
	elif anim_start == 0:
		anim_start = State.now_ms()


func _entry(st: Dictionary, i: int) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: String = st["t"]
	var text: String = st["text"]
	var name := ""
	var tcol := C_INK
	match t:
		"say":
			name = st["who"]
		"thought":
			tcol = Color("#d6c8f0")
			text = "(" + text + ")"
		"action":
			text = "▸ " + text
			tcol = Color("#cdb8ff")
		"narr":
			tcol = Color("#ece6f4")
	if name != "":
		var nl := _lbl(name, 21, SPEAKERS.get(name, Color("#e0d0ff")))
		nl.add_theme_font_override("font", Fonts.bold())
		v.add_child(nl)
	var lab := _lbl(text, 24, tcol, true)
	lab.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	v.add_child(lab)
	if i >= shown_upto:
		lab.visible_characters = 0
		anim_labels.append(lab)
	return v


func _coach() -> void:
	if not State.coach_on:
		return
	var id := ""
	var text := ""
	if e.state == "choice" and not State.coach_done.has("story_choose") and shown_upto >= e.chat.size():
		id = "story_choose"
		text = "Здесь выбираешь ты. Нажми на вариант. Правильного ответа нет: от выбора зависит, как пойдёт неделя."
	elif e.state == "line" and int(State.coach_done.get("story_read_n", 0)) < 1:
		id = "story_read"
		text = "Это рассказ. Прочитай и нажми левой кнопкой мыши в любом месте окна, чтобы читать дальше. Можно и пробелом."
	if id == "":
		return
	var c := Coach.new()
	add_child(c)
	c.setup(box, text, _coach_ok.bind(id), _coach_off, Color("#d9c6ff"), C_INK, Color("#1b1428"))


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
		v.add_child(_lbl("• " + er, 19, C_INK, true))
