extends Control
## «Сверка» v2 — эскиз финального экрана офиса: наверху живой офис (260 px), внизу стол сверху, как в Papers, Please.
## На столе один лист в фокусе крупным текстом и узкий второй рядом; регламент — папка на кольцах, раскрывается сама,
## когда выбран факт; журнал дня и обещания — предметы, открываются по клику. Мысль Алекса — подпись у края стола.
## Экран собирается кодом и пересобирается после каждого действия; пузыри коллег живут в реальном времени.
## F2 — разметка ассетов (имя, назначение, размер), описание — в ART_SPEC.md. Esc — закрыть открытый предмет.

const Game = preload("res://scripts/office/game.gd")
const Fonts = preload("res://ui/fonts.gd")
const Data = preload("res://scripts/office/data.gd")
const MiniDict = preload("res://scripts/office/mini_dictation.gd")
const MiniPhone = preload("res://scripts/office/mini_phone.gd")
const Bubble = preload("res://scripts/office/speech_bubble.gd")
const Coach = preload("res://ui/coach.gd")
const Art = preload("res://ui/art.gd")

## Подсказки для новичка: по одной, в момент, когда они нужны. Показанные не повторяются за запуск.
signal finished(result: Dictionary)
## true — день внутри недели: без титула, итогов прототипа и среды-выбора.
var embedded := false
var coach_on := true
var coach_done := {}
var coach_now := ""
var show_rules := false
var nodes := {}
var picks_count := 0
var link_tries := 0
## Сколько раз игрок нажимал на поля листов: подсказка про штамп ждёт, пока он сам что-то сравнит.
var fact_clicks := 0

# Палитра: офис во Frutiger Aero — мята, аква, белое стекло, бумага.
const C_DESK := Color("#d3e4e8")
const C_PAD := Color("#c1d6dc")
const C_BAND := Color("#bfe4ea")
const C_GLASS := Color(1, 1, 1, 0.72)
const C_PAPER := Color("#ffffff")
const C_CARD := Color("#f2e5c6")
const C_CARD_EDGE := Color("#d6c398")
const C_FOLDER := Color("#ead9ae")
const C_EDGE := Color("#b9cdd3")
const C_INK := Color("#1f2d33")
const C_MUTED := Color("#5f7179")
const C_AQUA := Color("#1aa6b7")
const C_SEL := Color("#ffe27a")
const C_RED := Color("#c9443b")
const C_RED_BG := Color("#fbe1dd")
const C_GREEN := Color("#2e9e5b")
const C_GREEN_BG := Color("#dcf2e3")
const C_GRAY_BG := Color("#e4e9eb")
const C_NEW := Color("#f08a24")
const C_ART := Color("#ff2fb0")
const PEOPLE := {"Ирина": Color("#e05a4f"), "Джулиан": Color("#3f7fd1"), "Вера": Color("#3fae7a")}
const PEOPLE_ART := {"Ирина": "irina", "Джулиан": "julian", "Вера": "vera"}
const STAMP_INK := {"approve": Color("#2e9e5b"), "return": Color("#e09a2b"), "reject": Color("#d64545"),
	"exception": Color("#8a5cc7"), "irina": Color("#3f7fd1"), "done": Color("#2e9e5b")}
const RULE_TINT := {"P1": Color("#fff3a8"), "P2": Color("#cdf3e4"), "P3": Color("#cfeefa"), "P4": Color("#fbd9e6")}
const LETTER := {"A": "А", "B": "Б", "V": "В", "J": "Ж", "D": "1", "R1": "2", "R2": "3", "R3": "4", "L": "5"}

## Раскладка (холст 1600×900).
const W := 1600.0
const H := 900.0
const BAND_H := 260.0
const CLOCK := Rect2(22, 20, 172, 172)
const STATIONS := {"Ирина": Rect2(214, 12, 380, 240), "Джулиан": Rect2(604, 12, 330, 240), "Вера": Rect2(938, 12, 330, 240)}
const BOARD := Rect2(1332, 16, 252, 228)
const TRAY := Rect2(16, 276, 220, 422)
const PHONE := Rect2(16, 712, 220, 172)
const FOLDER := Rect2(250, 278, 962, 556)
const SHEET := Rect2(264, 386, 624, 404)
const SIDE := Rect2(900, 386, 300, 404)
const CAPTION := Rect2(250, 844, 962, 48)
const MUG := Rect2(1228, 278, 164, 152)
const HEADPHONES := Rect2(1228, 442, 164, 104)
const LOGPAD := Rect2(1228, 558, 164, 140)
const BAG := Rect2(1228, 712, 164, 172)
const RACK := Rect2(1404, 276, 180, 424)
const BINDER := Rect2(1404, 712, 180, 172)
const BINDER_OPEN := Rect2(1224, 276, 362, 608)

var g
var screen := "title"
var sel := ""
var panes: Array = []
var ui_msg := ""
var confirm := ""
var overlay := ""
var wed_done := false
var art_mode := false
var art_regions: Array = []
var bub := {}
var feed_seen := 0
var bubble_slots := {}


func _ready() -> void:
	theme = Fonts.theme(20)
	if not embedded:
		_show_title()


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	if e.physical_keycode == KEY_F2:
		art_mode = not art_mode
		if screen == "work":
			_refresh()
	elif screen == "work" and e.physical_keycode == KEY_ESCAPE:
		if overlay != "":
			_set_overlay("")
		elif sel != "":
			sel = ""
			ui_msg = "Выбор снят."
			_refresh()
	elif screen == "work" and e.physical_keycode == KEY_J:
		_toggle_overlay("log")
	elif screen == "work" and e.physical_keycode == KEY_R:
		_toggle_overlay("binder")


# ---------------------------------------------------------------- помощники

func _clear(bg_color: Color = C_DESK) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	art_regions = []
	bubble_slots = {}
	var bg := ColorRect.new()
	bg.color = bg_color
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)


func _sb(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, r: int = 8, pad: int = 10, shadow: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(r)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	if shadow > 0:
		s.shadow_color = Color(0, 0, 0, 0.16)
		s.shadow_size = shadow
		s.shadow_offset = Vector2(0, shadow * 0.5)
	return s


func _lbl(text: String, size: int = 20, color: Color = C_INK, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size >= 26:
		l.add_theme_font_override("font", Fonts.bold())
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Надпись от руки: стикеры и доска дня.
func _hand(text: String, size: int = 22, color: Color = C_INK) -> Label:
	var l := _lbl(text, size, color, true)
	l.add_theme_font_override("font", Fonts.hand())
	l.add_theme_constant_override("line_spacing", -4)
	return l


## Размер шрифта, при котором строка влезает в ширину.
func _fit(s: String, size: int, width: float, font: Font = null) -> int:
	var f: Font = font if font != null else get_theme_default_font()
	while size > 11 and f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		size -= 1
	return size


func _btn(text: String, cb: Callable, enabled: bool = true, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _style_btn(b: Button, bg: Color, border: Color, bw: int = 1, font: Color = C_INK, r: int = 8, shadow: int = 0, size: int = 20) -> void:
	b.add_theme_stylebox_override("normal", _sb(bg, border, bw, r, 12, shadow))
	b.add_theme_stylebox_override("hover", _sb(bg.lerp(Color.WHITE, 0.3), C_AQUA, max(bw, 2), r, 12, shadow + 2))
	b.add_theme_stylebox_override("pressed", _sb(bg.darkened(0.06), C_AQUA, max(bw, 2), r, 12, 0))
	b.add_theme_stylebox_override("disabled", _sb(bg.lerp(C_GRAY_BG, 0.6), border.lerp(C_GRAY_BG, 0.5), bw, r, 12, 0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, font)
	b.add_theme_color_override("font_disabled_color", font.lerp(C_GRAY_BG, 0.55))
	b.add_theme_font_size_override("font_size", size)


func _panel(bg: Color, border: Color = C_EDGE, pad: int = 12, r: int = 10, shadow: int = 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(bg, border, 1, r, pad, shadow))
	return p


func _wrap_btn(b: Button) -> Button:
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _margin(m: int) -> MarginContainer:
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, m)
	return mc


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


func _chip(text: String, col: Color, filled: bool = true) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _sb(col if filled else Color(0, 0, 0, 0), col, 1, 10, 8))
	p.add_child(_lbl(text, 16, Color.WHITE if filled else col))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p


func _place(c: Control, r: Rect2) -> Control:
	c.position = r.position
	c.size = r.size
	add_child(c)
	return c


## Отметить область как ассет для художника (видно по F2).
func _art(ctrl: Control, id: String, desc: String) -> Control:
	art_regions.append([ctrl, id, desc])
	return ctrl


func _region(r: Rect2, id: String, desc: String) -> void:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(c, r)
	_art(c, id, desc)


## Предмет на столе: подсвечивается аквой при наведении, рисуется функцией drawer(c, hover).
func _prop(r: Rect2, drawer: Callable, left: Callable, tip: String = "", enabled: bool = true) -> Control:
	var c := Control.new()
	c.tooltip_text = tip
	c.set_meta("hover", false)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	if enabled and left.is_valid():
		c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.mouse_entered.connect(_set_hover.bind(c, true))
	c.mouse_exited.connect(_set_hover.bind(c, false))
	c.gui_input.connect(_prop_input.bind(left if enabled else Callable()))
	c.draw.connect(func(): drawer.call(c, bool(c.get_meta("hover")) and enabled and left.is_valid()))
	_place(c, r)
	return c


func _set_hover(c: Control, v: bool) -> void:
	if is_instance_valid(c):
		c.set_meta("hover", v)
		c.queue_redraw()


func _prop_input(ev: InputEvent, left: Callable) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and left.is_valid():
		accept_event()
		left.call()


func _text(c: Control, pos: Vector2, s: String, size: int, col: Color, width: float = -1, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	c.draw_string(get_theme_default_font(), pos, s, align, width, size, col)


func _grad(c: Control, r: Rect2, top: Color, bot: Color) -> void:
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bot, bot]))


func _hover_frame(c: Control, r: Rect2) -> void:
	c.draw_rect(r.grow(6), Color(0.1, 0.65, 0.72, 0.12))
	c.draw_rect(r.grow(3), C_AQUA, false, 2.5)


# ---------------------------------------------------------------- арт художницы (art/office/*.png, нарисован под 1920×1080)

func _tex(id: String) -> Texture2D:
	return Art.tex("office/" + id)


## Нарисовать текстуру в прямоугольник, сохранив пропорции; align_bottom — прижать к низу; flip — вверх дном.
func _draw_fit(c: Control, t: Texture2D, r: Rect2, align_bottom: bool = false, mod: Color = Color.WHITE, flip: bool = false) -> void:
	if t == null:
		return
	var ts := t.get_size()
	var k: float = min(r.size.x / ts.x, r.size.y / ts.y)
	var sz := ts * k
	var pos := r.position + Vector2((r.size.x - sz.x) / 2.0, (r.size.y - sz.y) if align_bottom else (r.size.y - sz.y) / 2.0)
	if flip:
		c.draw_set_transform(pos + Vector2(0, sz.y), 0.0, Vector2(1, -1))
		c.draw_texture_rect(t, Rect2(Vector2.ZERO, sz), false, mod)
		c.draw_set_transform(Vector2.ZERO)
	else:
		c.draw_texture_rect(t, Rect2(pos, sz), false, mod)


func _sb_tex(id: String, margin: int = 12, mod: Color = Color.WHITE) -> StyleBoxTexture:
	var t := _tex(id)
	if t == null:
		return null
	var s := StyleBoxTexture.new()
	s.texture = t
	s.modulate_color = mod
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		s.set_texture_margin(side, margin)
	return s


func _owner_color(owner: String) -> Color:
	for who in PEOPLE:
		if owner.find(who) >= 0:
			return PEOPLE[who]
	return Color("#9aa7ad")


func _away(status: String) -> bool:
	return status.find("ушл") >= 0 or status.find("ушёл") >= 0 or status.find("обед") >= 0 or status.find("кафе") >= 0 or status.find("нет на месте") >= 0


# ---------------------------------------------------------------- титул

func _show_title() -> void:
	screen = "title"
	_clear(C_BAND)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var p := _panel(C_GLASS, Color.WHITE, 34, 18, 12)
	p.custom_minimum_size = Vector2(1100, 0)
	cc.add_child(p)
	var v := _vbox(12)
	p.add_child(v)
	v.add_child(_lbl("Between Shifts — «Сверка»", 38, C_INK))
	v.add_child(_lbl("Ты — Алекс, у тебя первая неделя в отделе претензий службы доставки. Клиенты пишут жалобы и просят вернуть деньги. Твоя работа — проверить документы и решить, прав ли клиент.", 23, C_INK, true))
	v.add_child(_lbl("Играть нужно только мышью. Когда что-то понадобится в первый раз, игра подсветит нужное место и подскажет, что делать.", 21, C_INK, true))
	var hr := _hbox(10)
	v.add_child(hr)
	var rb := _btn("Скрыть правила" if show_rules else "Все правила коротко", _toggle_rules)
	_style_btn(rb, Color.WHITE, C_EDGE, 1, C_INK, 10, 0, 18)
	hr.add_child(rb)
	var cb := _btn("Подсказки: включены" if coach_on else "Подсказки: выключены", _toggle_coach, true, "Подсказки показываются по одной, когда нужны")
	_style_btn(cb, Color.WHITE, C_EDGE, 1, C_INK, 10, 0, 18)
	hr.add_child(cb)
	if show_rules:
		for r in [
			"Время в офисе идёт только тогда, когда ты что-то делаешь. Думать можно сколько угодно.",
			"Папки лежат в лотке слева. Открыть документ стоит 20, 30 или 40 минут — смотря какой он толстый. Уставшему дольше.",
			"Нашёл, что не сходится, — нажми на это поле, потом на второе поле или на правило в регламенте. Верная связь бесплатна, неверная стоит 15 минут.",
			"Решение — штамп справа. Ирина проверяет сразу: зелёная скрепка — всё верно, красная — что-то упущено. Переделать нельзя.",
			"Коллеги подходят сами. Наушники на час избавляют от необязательных разговоров, но и подсказок коллег не будет слышно.",
			"Иногда приходит мини-задача: письмо на мониторе или звонок. Её можно сделать сразу, отложить или отдать другому.",
			"Блокнот — журнал дня (J). Синяя папка на кольцах — регламент (R). Esc закрывает открытое.",
		]:
			v.add_child(_lbl("•  " + r, 19, C_INK, true))
	v.add_child(_lbl("Новичкам лучше начать с понедельника — это обучающий день.", 18, C_MUTED, true))
	var h := _hbox(12)
	v.add_child(h)
	var b0 := _btn("Начать с понедельника", _start_monday)
	_style_btn(b0, C_AQUA, C_AQUA, 1, Color.WHITE, 12, 4, 22)
	b0.custom_minimum_size = Vector2(300, 54)
	h.add_child(b0)
	var b1 := _btn("Со вторника", _start_week)
	_style_btn(b1, Color.WHITE, C_EDGE, 1, C_INK, 12, 0, 20)
	b1.custom_minimum_size = Vector2(0, 54)
	h.add_child(b1)
	var b2 := _btn("Сразу четверг (вторник пропустить)", _skip_to_thursday)
	_style_btn(b2, Color.WHITE, C_EDGE, 1, C_INK, 12, 0, 20)
	b2.custom_minimum_size = Vector2(0, 54)
	h.add_child(b2)


func _toggle_rules() -> void:
	show_rules = not show_rules
	_show_title()


func _toggle_coach() -> void:
	coach_on = not coach_on
	_show_title()


## День офиса внутри недели. Силы — из недели; проспал — пришёл в 09:40.
func begin(day: String) -> void:
	embedded = true
	coach_done = State.coach_done
	coach_on = State.coach_on
	g = State.office
	match day:
		"mon":
			g.start_monday(State.energy)
			if State.flags.has("mon_early"):
				# вышел из дома раньше и не позавтракал: двадцать минут до планёрки
				g.t = 520
				g._log("Пришёл к 08:40, до планёрки двадцать минут.")
		"tue":
			g.start_tuesday(State.energy)
		"thu":
			g.flags["thu_no_bar"] = State.shifts.get("thu", "") != "taken"
			g.start_thursday(State.energy)
			# ответил Ханне ещё в среду вечером — звонка в полдень не будет
			if g.flags["thu_no_bar"] or State.has_promise("hanna17") or State.has_promise("hanna1830"):
				for ev in g.timed:
					if ev["id"] == "K12":
						ev["fired"] = true
		"fri":
			g.start_friday(State.energy)
	if State.overslept:
		g.t = 580
		g._log("Проспал. В офисе в 09:40.")
	_enter_work()


func _start_monday() -> void:
	g = Game.new()
	g.new_week()
	g.start_monday()
	_enter_work()


func _start_week() -> void:
	g = Game.new()
	g.new_week()
	g.start_tuesday()
	_enter_work()


func _tuesday_after_monday() -> void:
	g.start_tuesday()
	_enter_work()


func _friday(e: int) -> void:
	g.start_friday(e)
	_enter_work()


## Итог дня между днями: понедельник → вторник, четверг (развилка) → пятница.
func _show_day_end() -> void:
	screen = "day_end"
	_clear(C_BAND)
	var mc := _margin(40)
	add_child(mc)
	var p := _panel(C_GLASS, Color.WHITE, 30, 18, 10)
	mc.add_child(p)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := _vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var s: Dictionary = g.stats[g.day]
	v.add_child(_lbl("%s закончен в %s · силы %d" % [Game.DAY_NAMES[g.day], g.hm(s["end"]), s["energy"]], 30, C_INK))
	v.add_child(_lbl("Неверных связей: %d · чистых папок: %d · красных: %d" % [s["wrong"], s["green"], s["red"]], 20, C_MUTED))
	for c in s["clips"]:
		var col: Color = {"green": C_GREEN, "red": C_RED, "gray": C_MUTED}[c["color"]]
		v.add_child(_lbl("%s «%s» — %s" % [c["id"], c["title"], "чисто" if c["color"] == "green" and c["text"] == "чисто" else c["text"]], 20, col, true))
	if g.day == "mon":
		v.add_child(_lbl("Вечером Алекс заходит в бар у дома, и Ханна просит его сорок минут постоять за стойкой (понедельник в прототипе бара).", 19, C_MUTED, true))
		var b := _btn("Вторник", _tuesday_after_monday)
		_style_btn(b, C_AQUA, C_AQUA, 1, Color.WHITE, 10, 0, 21)
		b.custom_minimum_size = Vector2(240, 50)
		v.add_child(b)
	else:
		v.add_child(HSeparator.new())
		v.add_child(_lbl("Развилка: вариант %s" % g.outcome.get("choice", "?"), 26, C_INK))
		for line in g.outcome.get("office", []):
			v.add_child(_lbl("•  Офис: " + line, 20, C_INK, true))
		for line in g.outcome.get("bar", []):
			v.add_child(_lbl("•  Бар: " + line, 20, C_INK, true))
		v.add_child(_lbl("Вечер четверга в баре — в прототипе бара. Силы на пятницу выбираются вручную.", 19, C_MUTED, true))
		var h := _hbox(10)
		v.add_child(h)
		var a := _btn("Пятница с силами 50 · Норма", _friday.bind(50))
		_style_btn(a, C_AQUA, C_AQUA, 1, Color.WHITE, 10, 0, 21)
		a.custom_minimum_size = Vector2(0, 50)
		h.add_child(a)
		var b2 := _btn("Пятница с силами 30 · Устал", _friday.bind(30))
		_style_btn(b2, Color.WHITE, C_EDGE, 1, C_INK, 10, 0, 21)
		b2.custom_minimum_size = Vector2(0, 50)
		h.add_child(b2)
		var b3 := _btn("Сразу итог недели", _show_summary)
		_style_btn(b3, Color.WHITE, C_EDGE, 1, C_INK, 10, 0, 21)
		b3.custom_minimum_size = Vector2(0, 50)
		h.add_child(b3)


func _skip_to_thursday() -> void:
	g = Game.new()
	g.new_week()
	g.flags["v4_closed"] = true
	g.flags["skipped_tue"] = true
	wed_done = false
	_show_wednesday()


func _enter_work() -> void:
	Sfx.set_bed("office")
	screen = "work"
	sel = ""
	panes = []
	ui_msg = ""
	confirm = ""
	overlay = ""
	bub = {}
	for who in PEOPLE:
		bub[who] = {"active": {}, "queue": []}
	feed_seen = 0
	_refresh()


func _refresh() -> void:
	if screen != "work":
		return
	if g.day_over and g.pending.is_empty() and embedded:
		screen = "done"
		finished.emit({"end_t": g.t, "energy": g.energy, "outcome": g.outcome, "day": g.day})
		return
	if g.day_over and g.pending.is_empty():
		match g.day:
			"tue":
				wed_done = false
				_show_wednesday()
			"mon", "thu":
				_show_day_end()
			_:
				_show_summary()
		return
	_build_work()


func _set_overlay(id: String) -> void:
	overlay = id
	_refresh()


func _toggle_overlay(id: String) -> void:
	_set_overlay("" if overlay == id else id)


# ---------------------------------------------------------------- пузыри коллег в реальном времени

func _process(_d: float) -> void:
	if screen != "work" or g == null:
		return
	for item in g.bubble_feed:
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
			elif not a.is_empty():
				st["active"] = {}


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
	b.setup(a["text"], int(a["start"]), PEOPLE[who])
	slot.add_child(b)


# ---------------------------------------------------------------- рабочий экран

func _build_work() -> void:
	_clear()
	nodes = {}
	var f = g.folder(g.current)
	_fit_panes(f)
	var band := Control.new()
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.draw.connect(func(): _draw_band(band))
	_place(band, Rect2(0, 0, W, BAND_H))
	_band_layer()
	var desk := Control.new()
	desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk.draw.connect(func(): _draw_desk(desk))
	_place(desk, Rect2(0, BAND_H, W, H - BAND_H))
	_region(Rect2(0, BAND_H, W, H - BAND_H), "desk_bg", "стол сверху: светлый пластик/дерево, бювар под папкой")
	_tray()
	_phone_prop()
	_folder_area(f)
	_caption(f)
	_right_props(f)
	if g.state() in ["Устал", "Истощён"]:
		_vignette()
	for who in bub:
		if not bub[who]["active"].is_empty():
			_spawn_bubble(who)
	if overlay == "log":
		_ov_log()
	elif overlay == "phone":
		_ov_phone()
	if not g.mini.is_empty():
		_open_mini()
	elif g.pending.size() > 0:
		_dialog_event()
	elif confirm != "":
		_dialog_confirm()
	if art_mode:
		_art_overlay()
	else:
		_coach_layer(f)


# ---------------------------------------------------------------- верхняя полоса: офис

func _draw_band(c: Control) -> void:
	var bg := _tex("office_bg")
	if bg != null:
		c.draw_texture_rect_region(bg, Rect2(0, 0, W, BAND_H), Rect2(0, 0, bg.get_width(), BAND_H * bg.get_width() / W))
		_draw_people(c)
		var board := _tex("day_board")
		if board != null:
			c.draw_texture_rect(board, BOARD, false)
		return
	_grad(c, Rect2(0, 0, W, BAND_H), Color("#d9f3f6"), Color("#b4dde5"))
	# длинное окно с жалюзи за столами Джулиана и Веры
	var win := Rect2(604, 18, 720, 126)
	c.draw_rect(win, Color("#eafbff"))
	for i in 12:
		c.draw_line(Vector2(win.position.x, win.position.y + 6 + i * 10), Vector2(win.end.x, win.position.y + 6 + i * 10), Color(0.55, 0.75, 0.8, 0.45), 2.0)
	c.draw_rect(win, Color("#9cc9d3"), false, 4.0)
	c.draw_line(Vector2(0, 196), Vector2(W, 196), Color(0.4, 0.6, 0.65, 0.35), 2.0)
	# растения
	for px in [596.0, 1300.0]:
		c.draw_rect(Rect2(px - 12, 168, 24, 28), Color("#8fb6be"))
		for k in 5:
			c.draw_circle(Vector2(px - 14 + k * 7, 150 + (k % 2) * 10), 11, Color("#5fbf8a"))
	# стеклянный кабинет Ирины
	var gl: Rect2 = STATIONS["Ирина"]
	c.draw_rect(gl, Color(1, 1, 1, 0.38))
	c.draw_rect(gl, Color("#8cc3cd"), false, 4.0)
	c.draw_line(gl.position + Vector2(gl.size.x * 0.68, 0), gl.position + Vector2(gl.size.x * 0.68, gl.size.y), Color("#8cc3cd"), 3.0)
	for k in 3:
		var x0: float = gl.position.x + 30 + k * 110
		c.draw_line(Vector2(x0, gl.position.y + 8), Vector2(x0 + 60, gl.position.y + 70), Color(1, 1, 1, 0.7), 3.0)
	_text(c, Vector2(gl.position.x + gl.size.x * 0.68 + 8, gl.position.y + 26), "РУК. ОТДЕЛА", 13, C_MUTED)
	# коллеги за столами
	for who in STATIONS:
		var r: Rect2 = STATIONS[who]
		var col: Color = PEOPLE[who]
		var away := _away(g.status_of(who))
		var hx := r.position.x + 72
		# стол и монитор
		c.draw_rect(Rect2(r.position.x + 10, 196, 200, 44), Color("#f4fbfc"))
		c.draw_rect(Rect2(r.position.x + 10, 196, 200, 44), Color("#a9c8cf"), false, 2.0)
		c.draw_rect(Rect2(r.position.x + 128, 150, 70, 46), Color("#2b3a40"))
		c.draw_rect(Rect2(r.position.x + 132, 154, 62, 36), Color("#8fe0ea") if not away else Color("#3f5157"))
		if away:
			c.draw_rect(Rect2(hx - 28, 150, 56, 46), Color("#9fb3b9"))
			_text(c, Vector2(hx - 60, 186), "нет на месте", 14, C_MUTED, 120, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			c.draw_colored_polygon(PackedVector2Array([Vector2(hx - 40, 196), Vector2(hx - 32, 154), Vector2(hx + 32, 154), Vector2(hx + 40, 196)]), col.lerp(Color.WHITE, 0.25))
			c.draw_circle(Vector2(hx, 126), 30, col.lerp(Color.WHITE, 0.55))
			c.draw_arc(Vector2(hx, 126), 30, 0, TAU, 40, col, 3.0, true)
			c.draw_line(Vector2(hx - 32, 154), Vector2(hx + 32, 154), col, 3.0)
	# доска дня
	c.draw_rect(BOARD, Color("#fdfefe"))
	c.draw_rect(BOARD, Color("#9cc9d3"), false, 4.0)


## Стол художницы — одна картинка: спинка стула за столешницей. Доля высоты, где начинается столешница,
## и центр стула по ширине — чтобы посадить человека между спинкой и столом.
const DESK_TOP := {"irina": 0.415, "julian": 0.472, "vera": 0.465}
const CHAIR_X := {"irina": 0.25, "julian": 0.235, "vera": 0.26}


## Коллеги с артом: стол со стулом, на стуле человек, поверх него ещё раз столешница; кабинет Ирины — стеклянная стена.
func _draw_people(c: Control) -> void:
	for who in STATIONS:
		var r: Rect2 = STATIONS[who]
		var col: Color = PEOPLE[who]
		var away := _away(g.status_of(who))
		var desk_r := Rect2(r.position.x + (120 if who == "Ирина" else 6), 112, 216, 130)
		var desk := _tex("colleague_" + PEOPLE_ART[who])
		if desk == null:
			var hx0 := desk_r.position.x + desk_r.size.x * 0.28
			if not away and not Art.draw_bust(c, who, hx0, 86, 330, 0.36):
				c.draw_colored_polygon(PackedVector2Array([Vector2(hx0 - 40, 214), Vector2(hx0 - 32, 150), Vector2(hx0 + 32, 150), Vector2(hx0 + 40, 214)]), col.lerp(Color.WHITE, 0.25))
				c.draw_circle(Vector2(hx0, 122), 28, col.lerp(Color.WHITE, 0.55))
				c.draw_arc(Vector2(hx0, 122), 28, 0, TAU, 40, col, 3.0, true)
		else:
			var ts := desk.get_size()
			var k: float = min(desk_r.size.x / ts.x, desk_r.size.y / ts.y)
			var sz := ts * k
			var pos := desk_r.position + Vector2((desk_r.size.x - sz.x) / 2.0, desk_r.size.y - sz.y)
			var f: float = DESK_TOP[PEOPLE_ART[who]]
			var top_y := pos.y + sz.y * f
			c.draw_texture_rect(desk, Rect2(pos, sz), false)
			if not away:
				var hx: float = pos.x + sz.x * float(CHAIR_X[PEOPLE_ART[who]])
				# сидит на стуле: голова над спинкой, ниже столешницы фигуру закрывает стол
				Art.draw_bust(c, who, hx, 86, 330, (top_y + 12 - 86) / 330.0)
				c.draw_texture_rect_region(desk, Rect2(pos.x, top_y, sz.x, sz.y * (1.0 - f)), Rect2(0, ts.y * f, ts.x, ts.y * (1.0 - f)))
		if away:
			_text(c, Vector2(desk_r.position.x, 108), "нет на месте", 14, C_MUTED, desk_r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if who == "Ирина" and _tex("irina_wall") != null:
			# стена с часами слева и стеклянный кабинет справа — арт нарисован под левый край полосы
			var iw := _tex("irina_wall")
			c.draw_texture_rect(iw, Rect2(0, BAND_H - iw.get_height() * W / 1920.0 + 6, iw.get_width() * W / 1920.0, iw.get_height() * W / 1920.0), false)


func _band_layer() -> void:
	_region(Rect2(0, 0, W, BAND_H), "office_bg", "офис с места Алекса: стена, окно с жалюзи, растения, столы коллег; день / вечер после 18:00")
	# часы
	var has_clock := _tex("wall_clock") != null
	if has_clock:
		var face := TextureRect.new()
		face.texture = _tex("wall_clock")
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(face, Rect2(CLOCK.position.x, CLOCK.position.y - 4, CLOCK.size.x, CLOCK.size.x * 328.0 / 252.0))
	var clock := PanelContainer.new()
	clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cs := _sb(Color(0, 0, 0, 0) if has_clock else C_GLASS, Color(0, 0, 0, 0) if has_clock else Color.WHITE, 3, 86, 10, 6)
	clock.add_theme_stylebox_override("panel", cs)
	var cv := _vbox(0)
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	clock.add_child(cv)
	var tl := _lbl(g.hm(g.t), 38, C_INK if g.t <= Game.DAY_END else C_RED)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_override("font", Fonts.bold())
	tl.add_theme_constant_override("line_spacing", -6)
	cv.add_child(tl)
	var dl := _lbl(Game.DAY_NAMES[g.day].to_lower(), 15, C_MUTED)
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(dl)
	# циферблат на рисунке меньше и выше рамки часов: текст ставим в его круг
	_place(clock, Rect2(CLOCK.position.x + 18, CLOCK.position.y + 4, CLOCK.size.x - 36, 150) if has_clock else CLOCK)
	_art(clock, "wall_clock", "настенные часы; цифры рисует движок; после 18:00 — красные")
	# коллеги: табличка с именем и занятием, место пузыря
	for who in STATIONS:
		var r: Rect2 = STATIONS[who]
		var col: Color = PEOPLE[who]
		_region(Rect2(r.position.x + 10, 90, 200, 150), "colleague_" + PEOPLE_ART[who], who + " за столом: поза по занятию (печатает / на телефоне / нет на месте)")
		# табличка: имя и занятие на светлой плашке; длинное занятие обрезается многоточием
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.clip_contents = true
		chip.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.85), Color(0, 0, 0, 0), 0, 8, 8))
		var plate := _hbox(6)
		chip.add_child(plate)
		var nm := _lbl(who, 17, col.darkened(0.2))
		nm.add_theme_font_override("font", Fonts.bold())
		plate.add_child(nm)
		var stl := _lbl(g.status_of(who), 15, C_MUTED)
		stl.clip_text = true
		stl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		stl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		plate.add_child(stl)
		var px: float = r.position.x + (126 if who == "Ирина" else 10)
		var want: float = Fonts.bold().get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + Fonts.body().get_string_size(stl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 36
		_place(chip, Rect2(px, 224, min(r.end.x - px - 8, want), 28))
		var slot := _vbox(0)
		slot.alignment = BoxContainer.ALIGNMENT_END
		_place(slot, Rect2(r.position.x + 108, 6, r.size.x - 112, 130))
		bubble_slots[who] = slot
		_art(slot, "bubble_" + PEOPLE_ART[who], "пузырь реплики: хвост к голове, текст печатается по букве")
	# доска дня
	var bv := _vbox(4)
	var date := _lbl("%s, %s" % [Game.DAY_NAMES[g.day], Game.DAY_DATES[g.day]], 26, C_INK)
	date.add_theme_font_override("font", Fonts.hand())
	bv.add_child(date)
	var dues := []
	for ff in g.folders:
		if ff["visible"] and not ff["closed"] and ff["with"] == "" and ff["irina"]:
			dues.append(ff)
	for ff in dues.slice(0, 2):
		var st := PanelContainer.new()
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st.add_theme_stylebox_override("panel", _sb(Color("#fff3a8"), Color("#e8d77a"), 1, 2, 8))
		st.add_child(_hand("%s — до %s" % [ff["id"], ff["deadline_label"]], 22))
		bv.add_child(st)
	if dues.is_empty():
		bv.add_child(_hand("Срочных от Ирины нет.", 22, C_MUTED))
	if not g.rules_visible.is_empty():
		var rid: String = g.rules_visible[g.rules_visible.size() - 1]
		var rs := PanelContainer.new()
		rs.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rs.add_theme_stylebox_override("panel", _sb(RULE_TINT.get(rid, C_SEL), Color(0, 0, 0, 0.15), 1, 2, 8))
		rs.add_child(_hand("новое: " + Data.RULES[rid]["name"], 22))
		bv.add_child(rs)
	_place(bv, Rect2(BOARD.position.x + 22, BOARD.position.y + 16, BOARD.size.x - 40, BOARD.size.y - 28))
	_art(bv, "day_board", "доска дня на стене: дата, сроки Ирины и новое правило — стикерами")
	if g.headphones_on():
		var hp := ColorRect.new()
		hp.color = Color(0.86, 0.95, 0.98, 0.6)
		hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(hp, Rect2(0, 0, W, BAND_H))
		var hl := _lbl("🎧  в наушниках до %s — офис приглушён" % g.hm(g.headphones_until), 22, C_AQUA)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(hl, Rect2(400, 110, 800, 40))
		_art(hp, "fx_headphones", "наушники надеты: верхняя полоса приглушена")


# ---------------------------------------------------------------- стол

func _draw_desk(c: Control) -> void:
	var o := Vector2(0, -BAND_H)
	c.draw_set_transform(o)
	if _tex("desk_bg") != null:
		c.draw_texture_rect(_tex("desk_bg"), Rect2(0, BAND_H, W, H - BAND_H), false)
		c.draw_set_transform(Vector2.ZERO)
		return
	_grad(c, Rect2(0, BAND_H, W, H - BAND_H), Color("#dcebee"), Color("#c9dde2"))
	c.draw_line(Vector2(0, BAND_H), Vector2(W, BAND_H), Color("#8cc3cd"), 4.0)
	var pad := Rect2(242, 270, 978, 572)
	c.draw_rect(pad, C_PAD)
	c.draw_rect(pad, Color(0.45, 0.6, 0.65, 0.4), false, 2.0)
	c.draw_set_transform(Vector2.ZERO)


## Лоток «Входящие»: папки корешками, цвет ярлыка — владелец. Наведение показывает обложку.
func _tray() -> void:
	var p := _panel(Color(0.93, 0.97, 0.98, 0.9), C_EDGE, 10, 12, 4)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tray_sb := _sb_tex("in_tray", 24)
	if tray_sb != null:
		tray_sb.content_margin_left = 14
		tray_sb.content_margin_right = 14
		tray_sb.content_margin_top = 14
		tray_sb.content_margin_bottom = 14
		p.add_theme_stylebox_override("panel", tray_sb)
	var v := _vbox(8)
	p.add_child(v)
	var open_n := 0
	for ff in g.folders:
		if ff["visible"] and not ff["closed"] and ff["with"] == "":
			open_n += 1
	v.add_child(_lbl("Входящие · %d" % open_n, 20, Color.WHITE if tray_sb != null else C_INK))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var list := _vbox(6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	var first := true
	for f in g.folders:
		if not f["visible"]:
			continue
		var b := _spine(f)
		if first:
			_art(b, "folder_spine", "корешок папки: картон, цветной ярлык владельца, «НОВАЯ», скрепка-результат; наведение — обложка")
			first = false
		list.add_child(b)
	_place(p, TRAY)
	nodes["tray"] = p
	_art(p, "in_tray", "лоток «Входящие»: пластиковый лоток, папки лежат стопкой корешками")


func _spine(f: Dictionary) -> Button:
	var is_new: bool = (not f["closed"]) and g.actions - int(f["arrived"]) <= 3
	var cur: bool = f["id"] == g.current
	var line2: String = String(f["deadline_label"]).split(",")[0]
	var bg := C_CARD
	if f["with"] != "":
		line2 = "у коллеги"
		bg = C_GRAY_BG
	elif f["closed"]:
		var c: Dictionary = f["clip"]
		line2 = "📎 " + ("чисто" if c["color"] == "green" else "красная скрепка")
		bg = {"green": C_GREEN_BG, "red": C_RED_BG, "gray": C_GRAY_BG}[c["color"]]
	else:
		var dl := int(f["deadline"])
		line2 = ("до %s · " % g.hm(dl) if dl > 0 and dl < Game.DAY_END else "") + "≈%d мин" % g.folder_estimate(f)
	var b := _btn("%s%s · %s\n%s" % ["● " if is_new else "", f["id"], line2, f["title"]], _act.bind("folder", f["id"]), true, _cover(f))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.clip_text = true
	b.custom_minimum_size = Vector2(0, 62)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border := C_INK if cur else (C_NEW if is_new else C_CARD_EDGE)
	var s := _sb(bg, border, 2 if (cur or is_new) else 1, 4, 10, 2 if cur else 0)
	s.border_width_left = 10
	s.border_color = border
	var tab := s.duplicate()
	b.add_theme_stylebox_override("normal", s)
	var hs := tab.duplicate()
	hs.border_color = C_AQUA
	hs.bg_color = bg.lerp(Color.WHITE, 0.35)
	b.add_theme_stylebox_override("hover", hs)
	b.add_theme_stylebox_override("pressed", hs)
	var spine_id: String = {"Ирина": "folder_spine_1", "Вера": "folder_spine_2"}.get(f["owner"], "folder_spine_3")
	var dim := Color(0.78, 0.78, 0.78) if (f["closed"] or f["with"] != "") else Color(0.95, 0.95, 0.95)
	var ts := _sb_tex(spine_id, 10, dim)
	if ts != null:
		ts.content_margin_left = 14
		ts.content_margin_right = 44
		ts.content_margin_top = 4
		ts.content_margin_bottom = 4
		b.add_theme_stylebox_override("normal", ts)
		var th: StyleBoxTexture = ts.duplicate()
		th.modulate_color = Color.WHITE
		b.add_theme_stylebox_override("hover", th)
		b.add_theme_stylebox_override("pressed", th)
		if cur or is_new or f["closed"]:
			var ring := Panel.new()
			ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var rs := StyleBoxFlat.new()
			rs.draw_center = false
			rs.border_color = C_INK if cur else (C_NEW if is_new else ({"green": C_GREEN, "red": C_RED}.get(f["clip"].get("color", ""), C_MUTED)))
			rs.set_border_width_all(3)
			rs.set_corner_radius_all(6)
			ring.add_theme_stylebox_override("panel", rs)
			ring.set_anchors_preset(Control.PRESET_FULL_RECT)
			b.add_child(ring)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, C_INK)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_constant_override("line_spacing", -2)
	# ярлык владельца — левая кромка корешка
	var own := ColorRect.new()
	own.color = _owner_color(f["owner"])
	own.mouse_filter = Control.MOUSE_FILTER_IGNORE
	own.position = Vector2(0, 0)
	own.size = Vector2(10, 62)
	own.visible = ts == null
	b.add_child(own)
	return b


func _cover(f: Dictionary) -> String:
	var docs := []
	for d in f["docs"]:
		docs.append("%s %s %s%s" % [LETTER.get(d["id"], d["id"]), d["name"], d["size"], " ✓" if f["read"].has(d["id"]) else ""])
	if f["journal"] != null:
		docs.append("журнал курьера" + (" ✓" if f["journal_req"] else ""))
	var t := "%s «%s»\n%s · срок %s\n%s" % [f["id"], f["title"], f["owner"], f["deadline_label"], "\n".join(docs)]
	if f.has("theme"):
		t += "\nтема: " + f["theme"]
	if f["closed"]:
		t += "\nскрепка: " + ("чисто" if f["clip"]["color"] == "green" else f["clip"]["text"])
	return t


func _phone_prop() -> void:
	_art(_prop(PHONE, _draw_phone, _toggle_overlay.bind("phone"), "Телефон: обещания (до трёх)"),
		"phone", "телефон Алекса на столе экраном вверх; на экране число обещаний; при звонке — вибрирует")


func _draw_phone(c: Control, hover: bool) -> void:
	var r := Rect2(54, 6, 112, 136)
	if hover:
		_hover_frame(c, r)
	if _tex("phone") != null:
		_draw_fit(c, _tex("phone"), r)
	else:
		c.draw_rect(r, Color("#1f2d33"))
		c.draw_rect(r.grow(-7), Color("#143038"))
	_text(c, Vector2(r.position.x, r.position.y + 62), "%d/3" % g.personal_promises().size(), 30, Color("#9fe3ec"), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(c, Vector2(r.position.x, r.position.y + 90), "обещания", 15, Color("#6fb9c4"), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(c, Vector2(0, 166), "Телефон", 18, C_INK if hover else C_MUTED, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


## Раскрытая папка: корешок с номером, вкладки листов, лист в фокусе и узкий второй, найденные нити.
func _folder_area(f) -> void:
	if f == null:
		var cc := CenterContainer.new()
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var v := _vbox(10)
		v.custom_minimum_size = Vector2(640, 0)
		cc.add_child(v)
		v.add_child(_lbl("Стол пуст", 30, C_MUTED))
		v.add_child(_lbl("Возьми папку из лотка слева. По корешку видно владельца (цвет ярлыка) и срок, а наведение показывает обложку: сколько документов и какой они толщины (S, M, L). По ней можно прикинуть цену папки, пока она закрыта.", 21, C_MUTED, true))
		_place(cc, FOLDER)
		return
	var folder := Panel.new()
	folder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	folder.add_theme_stylebox_override("panel", _sb(C_FOLDER, Color("#cdb57e"), 2, 10, 0, 6))
	var folder_sb := _sb_tex("folder_open", 40)
	if folder_sb != null:
		folder.add_theme_stylebox_override("panel", folder_sb)
	_place(folder, FOLDER)
	_art(folder, "folder_open", "раскрытая картонная папка на бюваре; листы лежат на ней")
	var head := _hbox(10)
	head.add_child(_lbl("%s «%s»" % [f["id"], f["title"]], 24, C_INK))
	head.add_child(_chip(f["owner"], _owner_color(f["owner"])))
	head.add_child(_chip("срок " + f["deadline_label"], C_MUTED, false))
	if f.has("theme"):
		head.add_child(_chip("тема: " + f["theme"], C_MUTED, false))
	_place(head, Rect2(FOLDER.position.x + 16, FOLDER.position.y + 10, FOLDER.size.x - 32, 40))
	_art(head, "folder_label", "надпись на папке: номер, тема; чипы владельца и срока")
	if f["with"] != "":
		var l := _lbl("Папка у коллеги (%s). Вернётся сама." % f["with"], 22, C_MUTED, true)
		_place(l, Rect2(SHEET.position.x, SHEET.position.y, 800, 60))
		return
	# вкладки листов — веер краёв над листами
	var tabs := HFlowContainer.new()
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 4)
	for d in f["docs"]:
		var read: bool = f["read"].has(d["id"])
		var t := "%s · %s" % [LETTER.get(d["id"], d["id"]), d["name"]]
		t += "  ✓" if read else "  · %s · %d мин" % [d["size"], g.read_cost(d["size"])]
		tabs.add_child(_doc_tab(t, _act.bind("doc", d["id"]), read or not f["closed"], panes.find(d["id"]), read))
	if f["journal"] != null:
		var jt := "Ж · Журнал курьера  ✓" if f["journal_req"] else "Ж · Журнал курьера · %d мин" % Game.JOURNAL
		tabs.add_child(_doc_tab(jt, _act.bind("journal"), f["journal_req"] or not f["closed"], panes.find("J"), f["journal_req"]))
	_place(tabs, Rect2(FOLDER.position.x + 14, FOLDER.position.y + 56, FOLDER.size.x - 28, 44))
	nodes["tabs"] = tabs
	_art(tabs, "sheet_tabs", "края листов веером: не открыт (серый, с ценой) / прочитан (✓) / в фокусе (аква-кант)")
	# листы
	if panes.is_empty():
		var hint := PanelContainer.new()
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.9), 2, 4, 24))
		hint.add_child(_lbl("Открой лист — вкладки выше. Цена: S 20 · M 30 · L 40 мин, уставшим дороже. Открытый раньше — бесплатно.", 22, C_MUTED, true))
		_place(hint, SHEET)
	else:
		var main_sheet := _sheet(f, panes[0], false)
		_place(main_sheet, SHEET)
		_art(main_sheet, "paper_sheet", "лист в фокусе: белая бумага, тень, шапка бланка; факты — кликабельные поля, текст 23 px")
	if g.desk_slots() == 1:
		var tl := PanelContainer.new()
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tl.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.6), 2, 4, 18))
		tl.add_child(_lbl("Устал: на столе помещается один лист.%s" % (" Выбранный факт держится закладкой." if g.keeps_bookmark() else " Закладка не держится."), 19, C_MUTED, true))
		_place(tl, SIDE)
	elif panes.size() > 1:
		var side := _sheet(f, panes[1], true)
		_place(side, SIDE)
		_art(side, "paper_sheet_side", "второй лист, сдвинут вбок: узкий, текст мельче; клик по шапке — в фокус")
	else:
		var sl := PanelContainer.new()
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sl.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.6), 2, 4, 18))
		sl.add_child(_lbl("Сюда ляжет второй лист — для сравнения.", 19, C_MUTED, true))
		_place(sl, SIDE)
	_found_strip(f)


func _doc_tab(text: String, cb: Callable, enabled: bool, pos: int, read: bool) -> Button:
	var b := _btn(text, cb, enabled, "В фокусе" if pos == 0 else ("Сбоку — клик кладёт в фокус" if pos == 1 else ""))
	var shown := pos >= 0
	var bg := Color.WHITE if pos == 0 else (Color("#f7fbfc") if shown or read else Color("#e3ecee"))
	var s := _sb(bg, C_INK if pos == 0 else C_EDGE, 1, 6, 12)
	s.corner_radius_bottom_left = 0
	s.corner_radius_bottom_right = 0
	if pos == 0:
		s.border_width_top = 4
		s.border_color = C_AQUA
	b.add_theme_stylebox_override("normal", s)
	var hs := s.duplicate()
	hs.border_color = C_AQUA
	b.add_theme_stylebox_override("hover", hs)
	b.add_theme_stylebox_override("pressed", hs)
	b.add_theme_stylebox_override("disabled", s)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, C_INK)
	b.add_theme_font_size_override("font_size", 18)
	return b


func _sheet(f, did: String, narrow: bool) -> Control:
	var d = g.get_doc(f, did)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(C_PAPER, Color("#dde5e8"), 1, 3, 12 if narrow else 18, 8))
	var outer := _vbox(6)
	p.add_child(outer)
	var head := _hbox(8)
	head.add_child(_lbl("%s. %s" % [LETTER.get(did, did), d["name"]], 19 if narrow else 23, C_INK))
	if narrow:
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(sp)
		var fb := _btn("⇆ в фокус", _focus_side)
		_style_btn(fb, Color("#eef7f9"), C_EDGE, 1, C_AQUA, 6, 0, 15)
		head.add_child(fb)
	outer.add_child(head)
	var rule := ColorRect.new()
	rule.color = C_AQUA
	rule.custom_minimum_size = Vector2(0, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(rule)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(sc)
	var v := _vbox(4 if narrow else 6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	for row in d["rows"]:
		var box: BoxContainer
		if narrow:
			box = _vbox(0)
		else:
			box = _hbox(8)
		var lab := _lbl(row["label"], 14 if narrow else 18, C_MUTED, not narrow)
		if not narrow:
			lab.custom_minimum_size = Vector2(150, 0)
			lab.size_flags_horizontal = Control.SIZE_FILL
		box.add_child(lab)
		for c in row["cells"]:
			var key: String = did + "." + c["k"]
			var b := _wrap_btn(_btn(c["t"], _act.bind("fact", key), not f["closed"]))
			var fs := 18 if narrow else 23
			if key == sel:
				_style_btn(b, C_SEL, C_INK, 2, C_INK, 4, 0, fs)
			elif g.is_threaded(f, key):
				_style_btn(b, C_RED_BG, C_RED, 2, C_RED, 4, 0, fs)
			else:
				_style_btn(b, Color("#f7fafb"), Color("#e3eaec"), 1, C_INK, 4, 0, fs)
			box.add_child(b)
		v.add_child(box)
	return p


func _found_strip(f) -> void:
	var h := HFlowContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("h_separation", 8)
	h.add_theme_constant_override("v_separation", 4)
	if f["closed"]:
		var c: Dictionary = f["clip"]
		var bg: Color = {"green": C_GREEN_BG, "red": C_RED_BG, "gray": C_GRAY_BG}[c.get("color", "gray")]
		var fc: Color = {"green": C_GREEN, "red": C_RED, "gray": C_MUTED}[c.get("color", "gray")]
		var word: String = {"green": "📎 Зелёная скрепка", "red": "📎 Красная скрепка", "gray": "Без скрепки"}[c.get("color", "gray")]
		var p := _panel(bg, fc, 12, 6)
		p.add_child(_lbl("%s · %s%s" % [word, c.get("text", ""), (" · штамп: " + f["stamp"]) if f["stamp"] != "" else ""], 19, fc))
		h.add_child(p)
		_art(p, "clip_result", "скрепка Ирины на папке: зелёная / красная с запиской; оттиск штампа на листе")
	else:
		var any := false
		for i in f["contras"].size():
			if f["found"][i]:
				any = true
				var s := _panel(C_RED_BG, C_RED, 8, 4, 2)
				s.add_child(_lbl("✂ %s — %s" % [f["contras"][i]["type"], f["contras"][i]["name"]], 18, C_RED))
				h.add_child(s)
		if not any:
			h.add_child(_lbl("Найденные противоречия лягут сюда красными нитками.", 17, Color(0.4, 0.33, 0.2)))
		_art(h, "found_threads", "найденные противоречия: красная нить между полями + карточка у края папки")
	_place(h, Rect2(FOLDER.position.x + 14, FOLDER.end.y - 42, FOLDER.size.x - 28, 36))


## Мысль Алекса или итог действия — подпись у нижнего края стола (вместо жёлтого стикера).
func _caption(f) -> void:
	var l := Label.new()
	l.text = _status_text(f)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = 2
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", C_INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(l, Rect2(CAPTION.position.x + 8, CAPTION.position.y, CAPTION.size.x - 190, CAPTION.size.y))
	_art(l, "caption", "мысль Алекса / итог действия: курсивная подпись у края стола, 1–2 строки")
	if f != null and not f["closed"] and (State.diff()["hint"] if embedded else g.state() == "Бодр"):
		var hb := LinkButton.new()
		hb.text = "💡 Я всё нашёл?"
		hb.focus_mode = Control.FOCUS_NONE
		hb.tooltip_text = "Только пока Алекс бодр (на лёгкой сложности)"
		hb.add_theme_font_size_override("font_size", 18)
		hb.add_theme_color_override("font_color", C_AQUA)
		hb.pressed.connect(_on_hint)
		_place(hb, Rect2(CAPTION.end.x - 170, CAPTION.position.y + 12, 170, 26))


func _status_text(f) -> String:
	if ui_msg != "":
		return ui_msg
	if g.last_msg != "":
		return g.last_msg
	if f == null:
		return "Выбери папку во входящих слева."
	if sel != "":
		return "Выбран «%s». Теперь — второй факт или правило в регламенте справа." % g.fact_text(f, sel)
	return "Нажми на поле листа, которое не сходится, — регламент раскроется сам."


# ---------------------------------------------------------------- правый край стола: предметы, штампы, регламент

func _right_props(f) -> void:
	_art(_prop(MUG, _draw_mug, Callable(), "Силы Алекса: %d · %s" % [g.energy, g.state()]), "mug_energy", "кружка = силы: уровень кофе, пар у бодрого, пустая у истощённого")
	var hp_tip := "Необязательные люди подождут 60 минут, но и разговоры коллег пройдут мимо. Раз в день."
	_art(_prop(HEADPHONES, _draw_headphones, _act.bind("headphones"), hp_tip, not g.headphones_used), "headphones", "наушники на столе: лежат / надеты (подсветка) / уже были")
	_art(_prop(LOGPAD, _draw_logpad, _toggle_overlay.bind("log"), "Журнал дня (J)"), "notepad_log", "блокнот на пружине: журнал дня; клик раскрывает")
	var leave := "Закончить" if g.day != "thu" else "К Ирине"
	_art(_prop(BAG, _draw_bag.bind(leave), _on_end, "Закончить день" if g.day != "thu" else "Развилка: доклад директору или бар"), "btn_leave", "сумка на краю стола = «уйти домой» / «к Ирине»")
	var binder_open: bool = overlay == "binder" or (f != null and sel != "" and not f["closed"])
	if binder_open:
		_binder_open(f)
	else:
		_stamps(f)
		_art(_prop(BINDER, _draw_binder, _toggle_overlay.bind("binder"), "Регламент (R): открывается сам, когда выбран факт"), "binder_closed", "папка-регламент на кольцах, закрыта; на корешке — число правил")


func _draw_mug(c: Control, _hover: bool) -> void:
	var st: String = g.state()
	var col: Color = {"Бодр": Color("#7a4a2a"), "Норма": Color("#8a5a36"), "Устал": Color("#a07a5a"), "Истощён": Color("#c9b8a8")}[st]
	var cen := Vector2(70, 66)
	if _tex("mug_energy") != null:
		var fade: float = clamp(0.45 + float(g.energy) / 140.0, 0.45, 1.0)
		_draw_fit(c, _tex("mug_energy"), Rect2(14, 2, 128, 128), false, Color(1, 1, 1).lerp(Color(1, 0.92, 0.85, 0.85), 1.0 - fade))
		if st == "Бодр":
			for k in 3:
				c.draw_arc(Vector2(cen.x - 20 + k * 20, cen.y - 14), 10, PI, TAU, 10, Color(1, 1, 1, 0.85), 3.0)
		_text(c, Vector2(0, 144), "%d · %s" % [g.energy, st], 18, C_RED if st in ["Устал", "Истощён"] else C_INK, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	c.draw_circle(cen + Vector2(4, 6), 52, Color(0, 0, 0, 0.12))
	c.draw_circle(cen, 52, Color.WHITE)
	c.draw_arc(cen, 52, 0, TAU, 48, Color("#9cb7be"), 3.0, true)
	var lvl: float = clamp(float(g.energy) / 100.0, 0.0, 1.0)
	if lvl > 0.02:
		c.draw_circle(cen, 44 * (0.35 + 0.65 * lvl), col)
	c.draw_rect(Rect2(cen.x + 50, cen.y - 12, 28, 24), Color.WHITE)
	c.draw_rect(Rect2(cen.x + 50, cen.y - 12, 28, 24), Color("#9cb7be"), false, 3.0)
	if st == "Бодр":
		for k in 3:
			c.draw_arc(Vector2(cen.x - 20 + k * 20, cen.y - 6), 10, PI, TAU, 10, Color(1, 1, 1, 0.8), 3.0)
	_text(c, Vector2(0, 144), "%d · %s" % [g.energy, st], 18, C_RED if st in ["Устал", "Истощён"] else C_INK, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_headphones(c: Control, hover: bool) -> void:
	var on: bool = g.headphones_on()
	var r := Rect2(30, 6, 104, 64)
	if hover:
		_hover_frame(c, r)
	var col := C_AQUA if on else (Color("#9fb3b9") if g.headphones_used else Color("#2b3a40"))
	if _tex("headphones") != null:
		_draw_fit(c, _tex("headphones"), Rect2(40, 0, 84, 76), false, Color(0.6, 1, 1) if on else (Color(1, 1, 1, 0.45) if g.headphones_used else Color.WHITE))
	else:
		c.draw_arc(Vector2(82, 52), 40, PI, TAU, 24, col, 7.0, true)
		c.draw_rect(Rect2(34, 44, 22, 30), col)
		c.draw_rect(Rect2(108, 44, 22, 30), col)
	var t := "надеты" if on else ("уже были" if g.headphones_used else "Наушники · 60 мин")
	_text(c, Vector2(0, 98), t, 17, C_AQUA if on else (C_INK if hover else C_MUTED), c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_logpad(c: Control, hover: bool) -> void:
	var r := Rect2(30, 6, 104, 100)
	if hover:
		_hover_frame(c, r)
	if _tex("notepad_log") != null:
		_draw_fit(c, _tex("notepad_log"), Rect2(40, 2, 84, 108))
		_text(c, Vector2(0, 132), "Журнал дня", 18, C_INK if hover else C_MUTED, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	c.draw_rect(r, Color("#fffef4"))
	c.draw_rect(r, Color("#d9d1a6"), false, 2.0)
	for i in 6:
		c.draw_line(Vector2(r.position.x + 8, r.position.y + 24 + i * 13), Vector2(r.end.x - 8, r.position.y + 24 + i * 13), Color(0.4, 0.6, 0.8, 0.35), 1.5)
	for i in 6:
		c.draw_circle(Vector2(r.position.x + 12 + i * 16, r.position.y), 4, Color("#7f8f95"))
	_text(c, Vector2(0, 132), "Журнал дня", 18, C_INK if hover else C_MUTED, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_bag(c: Control, hover: bool, label: String) -> void:
	var r := Rect2(24, 26, 116, 96)
	if hover:
		_hover_frame(c, r)
	if _tex("btn_leave") != null:
		_draw_fit(c, _tex("btn_leave"), Rect2(16, 8, 132, 120))
		_text(c, Vector2(0, 156), label, 19, C_AQUA if hover else C_INK, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	c.draw_rect(r, Color("#3f5f68"))
	c.draw_arc(Vector2(r.get_center().x, r.position.y), 32, PI, TAU, 20, Color("#2b3a40"), 6.0, true)
	c.draw_rect(Rect2(r.position.x, r.position.y + 30, r.size.x, 6), Color("#2b3a40"))
	_text(c, Vector2(0, 156), label, 19, C_AQUA if hover else C_INK, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_binder(c: Control, hover: bool) -> void:
	var r := Rect2(26, 10, 128, 112)
	if hover:
		_hover_frame(c, r)
	if _tex("binder_closed") != null:
		_draw_fit(c, _tex("binder_closed"), Rect2(40, 0, 100, 128))
		_text(c, Vector2(40, 72), "П1–П%d" % g.rules_visible.size(), 18, Color.WHITE, 100, HORIZONTAL_ALIGNMENT_CENTER)
		_text(c, Vector2(0, 156), "Регламент", 19, C_INK if hover else C_MUTED, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	c.draw_rect(r, Color("#3f7fd1"))
	c.draw_rect(Rect2(r.position.x, r.position.y, 18, r.size.y), Color("#2f62a8"))
	for i in 3:
		c.draw_circle(Vector2(r.position.x + 9, r.position.y + 22 + i * 34), 6, Color("#d9e6f5"))
	_text(c, Vector2(r.position.x + 18, r.position.y + 62), "П1–П%d" % g.rules_visible.size(), 20, Color.WHITE, r.size.x - 18, HORIZONTAL_ALIGNMENT_CENTER)
	_text(c, Vector2(0, 156), "Регламент", 19, C_INK if hover else C_MUTED, c.size.x, HORIZONTAL_ALIGNMENT_CENTER)


## Подставка со штампами. Недоступный штамп лежит вверх дном и в подсказке объясняет почему.
func _stamps(f) -> void:
	var rack := Panel.new()
	rack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rack.add_theme_stylebox_override("panel", _sb(Color("#c4dadf"), Color("#a9c4cb"), 1, 12, 0, 3))
	var rack_sb := _sb_tex("stamp_rack", 30)
	if rack_sb != null:
		rack.add_theme_stylebox_override("panel", rack_sb)
	_place(rack, RACK)
	_art(rack, "stamp_rack", "подставка со штампами: у каждого свой цвет чернил и оттиск")
	if f == null or f["closed"] or f["with"] != "":
		var l := _lbl("Штампы", 19, C_MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(l, Rect2(RACK.position.x, RACK.position.y + 8, RACK.size.x, 30))
	var kinds := ["done"] if f != null and f.get("summary", false) else ["approve", "return", "reject", "exception", "irina"]
	for i in kinds.size():
		var k: String = kinds[i]
		var ok: Array = [false, "Сначала возьми папку из лотка"] if f == null else g.can_stamp(f, k)
		if f != null and (f["closed"] or f["with"] != ""):
			ok = [false, "Папка закрыта"]
		var r := Rect2(RACK.position.x + 6, RACK.position.y + 40 + i * 76, RACK.size.x - 12, 72)
		var tip: String = ("Поставить штамп «%s» · %d мин" % [Game.STAMP_NAMES[k], Game.STAMP]) if ok[0] else String(ok[1])
		var p := _prop(r, _draw_stamp.bind(k, ok[0]), _act.bind("stamp", k), tip, ok[0])
		if i == 0:
			_art(p, "stamp", "штамп: ручка + основание цвета чернил; недоступный — вверх дном, бледный")


func _draw_stamp(c: Control, hover: bool, k: String, ok: bool) -> void:
	var ink: Color = STAMP_INK[k] if ok else Color("#a9b9be")
	var base := Rect2(8, 40, 34, 24) if ok else Rect2(8, 8, 34, 24)
	var knob := Vector2(25, 16) if ok else Vector2(25, 56)
	if hover:
		_hover_frame(c, Rect2(4, 4, c.size.x - 8, c.size.y - 8))
	var stex := _tex({"approve": "stamp_green", "return": "stamp_yellow", "reject": "stamp_red", "irina": "stamp_blue",
		"exception": "stamp_blue", "done": "stamp_green"}.get(k, "stamp_green"))
	if k == "exception" and _tex("stamp_purple") != null:
		_draw_fit(c, _tex("stamp_purple"), Rect2(4, 6, 46, 60), false, Color.WHITE if ok else Color(1, 1, 1, 0.4), not ok)
	elif stex != null:
		var m := Color.WHITE if ok else Color(1, 1, 1, 0.4)
		if k == "exception":
			m = Color(0.85, 0.6, 1.0, 1.0 if ok else 0.4)
		_draw_fit(c, stex, Rect2(4, 6, 46, 60), false, m, not ok)
	else:
		c.draw_line(knob, base.get_center(), Color("#6b5a4a") if ok else Color("#b9c3c6"), 6.0)
		c.draw_circle(knob, 11, Color("#8a6a4a") if ok else Color("#c9d3d6"))
		c.draw_rect(base, ink)
	var sname: String = Game.STAMP_NAMES[k]
	var tc: Color = ink.darkened(0.25) if ok else Color("#8a9aa0")
	if _tex("stamp_rack") != null:
		tc = ink.lightened(0.55) if ok else Color("#b8c6cc")
	var tw: float = c.size.x - 56
	var bf := Fonts.body()
	var fs := 17
	for nm2 in Game.STAMP_NAMES.values():
		fs = min(fs, _fit(nm2, 17, tw, bf))
	c.draw_string(bf, Vector2(53, 33), sname, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, tc)
	_text(c, Vector2(53, 55), "%d мин" % Game.STAMP if ok else "вверх дном", 14, C_MUTED if _tex("stamp_rack") == null else Color("#c9d6db"), tw)


## Регламент раскрыт поверх штампов: правило — связь с выбранным фактом.
func _binder_open(f) -> void:
	var p := PanelContainer.new()
	var s := _sb(Color("#f8fbfd"), Color("#3f7fd1"), 2, 8, 20, 8)
	s.border_width_left = 18
	p.add_theme_stylebox_override("panel", s)
	var v := _vbox(10)
	p.add_child(v)
	var hh := _hbox(8)
	hh.add_child(_lbl("Регламент", 24, C_INK))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hh.add_child(sp)
	var close := _btn("× закрыть", _close_binder)
	_style_btn(close, Color.WHITE, C_EDGE, 1, C_MUTED, 6, 0, 16)
	hh.add_child(close)
	v.add_child(hh)
	var can_link: bool = f != null and sel != "" and not f["closed"]
	if can_link:
		v.add_child(_lbl("Связать «%s» с правилом:" % g.fact_text(f, sel), 18, C_AQUA, true))
	else:
		v.add_child(_lbl("Выбери факт на листе, чтобы связать его с правилом.", 18, C_MUTED, true))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var list := _vbox(10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	for rid in g.rules_visible:
		var r: Dictionary = Data.RULES[rid]
		var b := _wrap_btn(_btn("%s\n%s" % [r["name"], r["text"]], _act.bind("rule", rid), true,
			"Связать выбранный факт с правилом" if can_link else "Сначала выбери факт на листе"))
		var tint: Color = RULE_TINT.get(rid, C_SEL)
		_style_btn(b, tint, C_AQUA if can_link else tint.darkened(0.15), 3 if can_link else 1, C_INK, 4, 2, 19)
		list.add_child(b)
	if sel != "":
		v.add_child(_lbl("Esc — снять выбор факта", 16, C_MUTED))
	_place(p, BINDER_OPEN)
	_art(p, "binder_open", "регламент раскрыт: страницы на кольцах, правила-разделители цвета П1–П4")


func _close_binder() -> void:
	if sel != "":
		sel = ""
		ui_msg = "Выбор снят."
	overlay = ""
	_refresh()


func _vignette() -> void:
	var v := Control.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var a := 0.32 if g.state() == "Устал" else 0.5
	v.draw.connect(func():
		var st := 12.0
		for i in 12:
			var col := Color(0.1, 0.16, 0.2, a * (1.0 - i / 12.0))
			var x0 := i * st
			var y0 := BAND_H + i * st
			var ww := W - 2 * x0
			var hh := H - BAND_H - 2 * i * st
			v.draw_rect(Rect2(x0, y0, ww, st), col)
			v.draw_rect(Rect2(x0, y0 + hh - st, ww, st), col)
			v.draw_rect(Rect2(x0, y0 + st, st, hh - 2 * st), col)
			v.draw_rect(Rect2(x0 + ww - st, y0 + st, st, hh - 2 * st), col))
	_place(v, Rect2(0, 0, W, H))
	_art(v, "fx_tired", "усталость: затемнение краёв стола (в финале — плюс лёгкий расфокус мелочей)")


# ---------------------------------------------------------------- предметы, раскрытые крупно

func _dim(on_click_close: bool) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.12, 0.15, 0.35)
	if on_click_close:
		dim.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed:
				_set_overlay(""))
	_place(dim, Rect2(0, BAND_H, W, H - BAND_H))


func _ov_log() -> void:
	_dim(true)
	var p := _panel(Color("#fffef4"), Color("#d9d1a6"), 28, 6, 10)
	var v := _vbox(8)
	p.add_child(v)
	v.add_child(_lbl("Журнал дня", 26, C_INK))
	var rt := RichTextLabel.new()
	rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rt.scroll_following = true
	rt.add_theme_color_override("default_color", C_INK)
	rt.add_theme_font_size_override("normal_font_size", 19)
	var start: int = max(0, g.log_lines.size() - 120)
	rt.text = "\n".join(g.log_lines.slice(start))
	v.add_child(rt)
	v.add_child(_lbl("Esc, J или клик мимо — закрыть", 16, C_MUTED))
	_place(p, Rect2(300, 290, 860, 560))
	_art(p, "notepad_log_open", "блокнот раскрыт: линованная бумага, записи дня")


func _ov_phone() -> void:
	_dim(true)
	var p := _panel(Color("#1f2d33"), Color("#0e171b"), 26, 30, 10)
	var v := _vbox(12)
	p.add_child(v)
	var mine: Array = g.personal_promises()
	var sched: Array = g.promises.filter(func(p): return Game.is_schedule(p["id"]))
	if not sched.is_empty():
		v.add_child(_lbl("Смены", 24, Color("#9fe3ec")))
		for p2 in sched:
			v.add_child(_lbl("●  " + p2["text"], 20, Color.WHITE, true))
	v.add_child(_lbl("Обещания  %d/3" % mine.size(), 24, Color("#9fe3ec")))
	for i in 3:
		var has: bool = i < mine.size()
		v.add_child(_lbl(("●  " + mine[i]["text"]) if has else "○  — свободно —", 20, Color.WHITE if has else Color("#6b8790"), true))
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	v.add_child(_lbl("Esc или клик мимо — закрыть", 16, Color("#6b8790")))
	_place(p, Rect2(16, 400, 440, 484))
	_art(p, "phone_open", "экран телефона крупно: заметки-обещания")


# ---------------------------------------------------------------- разговоры: коллега подходит к краю стола

func _dialog_frame(accent: Color, who_name: String) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.12, 0.15, 0.3)
	_place(dim, Rect2(0, BAND_H, W, H - BAND_H))
	var region := _vbox(0)
	region.alignment = BoxContainer.ALIGNMENT_END
	var p := PanelContainer.new()
	var s := _sb(Color("#fbfeff"), accent, 2, 16, 26, 10)
	s.border_width_top = 7
	p.add_theme_stylebox_override("panel", s)
	region.add_child(p)
	nodes["dialog"] = p
	var h := _hbox(18)
	p.add_child(h)
	var face := Control.new()
	face.custom_minimum_size = Vector2(96, 110)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.draw.connect(func():
		for who in PEOPLE:
			if who_name.begins_with(who) and Art.draw_face(face, who, Rect2(0, 0, 96, 110)):
				return
		face.draw_colored_polygon(PackedVector2Array([Vector2(8, 110), Vector2(18, 70), Vector2(78, 70), Vector2(88, 110)]), accent.lerp(Color.WHITE, 0.3))
		face.draw_circle(Vector2(48, 40), 30, accent.lerp(Color.WHITE, 0.6))
		face.draw_arc(Vector2(48, 40), 30, 0, TAU, 40, accent, 3.0, true))
	h.add_child(face)
	_art(face, "dialog_portrait", "портрет того, кто подошёл к столу (по пояс, 3–4 выражения)")
	var v := _vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	if who_name != "":
		var wl := _lbl(who_name, 22, accent, true)
		wl.add_theme_font_override("font", Fonts.bold())
		v.add_child(wl)
	_place(region, Rect2(250, 290, 962, 600))
	_art(p, "dialog_box", "разговор у края стола: белое стекло, кромка цвета говорящего; растёт вверх")
	return v


func _dialog_event() -> void:
	var ev: Dictionary = g.pending[0]
	var e: Dictionary = g.build_event(ev)
	var accent := C_AQUA
	for who in PEOPLE:
		if String(e["who"]).begins_with(who):
			accent = PEOPLE[who]
	var v := _dialog_frame(accent, e["who"])
	v.add_child(_lbl(e["text"], 23, C_INK, true))
	for i in e["options"].size():
		var o: Dictionary = e["options"][i]
		var t: String = o["text"]
		if not o["ok"]:
			t += "  —  " + o["why"]
		var b := _wrap_btn(_btn("%d   %s" % [i + 1, t], _pick.bind(i), o["ok"]))
		b.custom_minimum_size = Vector2(0, 46)
		_style_btn(b, Color.WHITE if o["ok"] else C_GRAY_BG, C_EDGE, 1, C_INK, 10, 0, 21)
		v.add_child(b)


# ---------------------------------------------------------------- подсказки для новичка

## Шаги обучения по порядку: [id, когда показать, когда выполнен (null — показать один раз), цель, (не используется), текст].
## Пока подсказка открыта, игра стоит; закрывается она всегда кнопкой «Понятно».
func _coach_steps(f) -> Array:
	var talk: bool = g.pending.size() > 0
	var free: bool = not talk and g.mini.is_empty() and confirm == "" and overlay == ""
	var open: bool = f != null and not f["closed"] and f["with"] == ""
	var found := false
	var all_read := false
	if open:
		found = f["found"].has(true)
		all_read = f["read"].size() >= f["docs"].size()
	var closed_any := false
	var all_done := true
	# до шести ещё кто-то может подойти с новой папкой
	var more_coming: bool = g.timed.any(func(ev): return not ev["fired"] and ev["at"] < Game.DAY_END)
	for ff in g.folders:
		if ff["visible"] and ff["closed"]:
			closed_any = true
		if ff["visible"] and not ff["closed"] and ff["with"] == "":
			all_done = false
	return [
		["talk", talk and g.mini.is_empty(), picks_count >= 1, "dialog", false,
			"К твоему столу подошли. Прочитай, что говорят, и нажми на один из ответов внизу окна. Разговор тоже отнимает рабочее время — сколько, написано на кнопке."],
		["tray", free and f == null and not all_done, f != null, "tray", false,
			"Слева лоток «Входящие». Каждая папка — жалоба клиента, который просит вернуть деньги. Твоя работа — проверить, прав ли он. Нажми на верхнюю папку, чтобы открыть её."],
		["tab", free and open and panes.is_empty(), not panes.is_empty(), "tabs", false,
			"Это документы из папки. Нажми на «А · Претензия» — лист ляжет на стол. Чтение отнимает рабочее время: сколько минут, написано на вкладке."],
		["second", free and open and panes.size() == 1 and f["docs"].size() > 1 and g.desk_slots() > 1, panes.size() >= 2, "tabs", false,
			"Открой и второй документ. Он ляжет справа, и два листа можно будет сравнить."],
		["compare", free and open and panes.size() >= 2, sel != "", Rect2(SHEET.position, SIDE.end - SHEET.position), true,
			"Сравни листы строчку за строчкой: номер заказа, имя, даты, суммы. Если что-то не сходится, нажми на это поле — оно подсветится жёлтым. Бывает, что всё сходится и ошибки в папке нет."],
		["link", not talk and open and sel != "", link_tries >= 1, Rect2(SIDE.position.x, RACK.position.y, BINDER_OPEN.end.x - SIDE.position.x, BINDER_OPEN.end.y - RACK.position.y), false,
			"Поле выделено. Теперь нажми на то, что ему противоречит: на поле второго листа или на правило в регламенте справа. Верная связь станет красной нитью внизу папки, неверная отнимет 15 минут."],
		# не раньше, чем игрок нашёл нить или сам сверил поля; закрывается кнопкой «Понятно»
		["stamp", free and open and sel == "" and (found or (all_read and fact_clicks >= 2)), closed_any, RACK, true,
			"Когда разберёшься с папкой, поставь штамп справа. Наведи мышь на штамп, и появится подсказка, что он значит. Штамп, лежащий вверх дном, сейчас поставить нельзя. Штамп ставится один раз."],
		["clip", free and f != null and f["closed"], null, Rect2(FOLDER.position.x + 14, FOLDER.end.y - 42, FOLDER.size.x - 28, 36), true,
			"Ирина сразу проверила папку и прикрепила скрепку. Зелёная — всё верно. Красная — что-то упущено, на ней написано что. Переделать нельзя, просто бери следующую папку из лотка."],
		["clock", free and closed_any, false, CLOCK, true,
			"Часы показывают рабочее время. Оно идёт только тогда, когда ты что-то делаешь, так что думать можно сколько угодно. Рабочий день заканчивается в 18:00."],
		["mug", free and closed_any, false, MUG, true,
			"Кружка — силы Алекса. Когда сил мало, читать и разбираться приходится дольше. За день силы тратятся, а восстанавливаются сном."],
		["phone", free and g.personal_promises().size() > 0, false, PHONE, true,
			"Ты что-то пообещал, и это сохранилось в телефоне слева внизу. Обещаний может быть не больше трёх. Нажми на телефон, чтобы их посмотреть."],
		["leave", free and all_done and closed_any, false, BAG, false,
			("Входящие пусты. Нажми на сумку справа внизу: Алекс подождёт до шести. Если кто-то подойдёт с новым делом, время остановится на нём."
			if more_coming else "Все папки на сегодня разобраны. Нажми на сумку справа внизу, чтобы закончить рабочий день.")],
	]


func _coach_layer(f) -> void:
	coach_now = ""
	if not coach_on or g == null:
		return
	for st in _coach_steps(f):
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
		c.setup(tgt, st[5], _coach_ok.bind(id), _coach_off, C_AQUA, C_INK, Color("#fbfeff"))
		return


func _coach_ok(id: String) -> void:
	coach_done[id] = true
	_refresh()


func _coach_off() -> void:
	coach_on = false
	State.coach_on = false
	_refresh()


func _on_hint() -> void:
	var f = g.folder(g.current)
	if f != null:
		ui_msg = g.hint(f)
	_build_work()


func _on_end() -> void:
	if g.blocked():
		return
	confirm = "end"
	ui_msg = ""
	_build_work()


func _on_confirm_no() -> void:
	confirm = ""
	_build_work()


func _pick(i: int) -> void:
	picks_count += 1
	g.resolve(i)
	_refresh()


func _dialog_confirm() -> void:
	var v := _dialog_frame(C_AQUA, "")
	var open := []
	for f in g.folders:
		if f["visible"] and not f["closed"]:
			open.append(f["id"])
	if g.day != "thu":
		var early: bool = g.t < Game.DAY_END
		v.add_child(_lbl("Сейчас %s. " % g.hm(g.t) + ("Больше ничего не делать до шести?" if early else "Уйти домой?"), 24, C_AQUA))
		var tail := " Ирина будет недовольна. В-4 можно оставить на среду." if g.day == "tue" else " Ирина будет недовольна."
		var note := "Все папки закрыты." if open.is_empty() else "Не закрыто: %s.%s" % [", ".join(open), tail]
		if early:
			note += "\nЕсли до шести появится новое дело, время остановится на нём."
		if g.t > Game.DAY_END:
			note += "\nТы задержался после шести."
		v.add_child(_lbl(note, 21, C_INK, true))
	else:
		v.add_child(_lbl("Сейчас %s. Ждать половины пятого?" % g.hm(g.t), 24, C_AQUA))
		v.add_child(_lbl("Тогда придётся выбирать: доклад директору или бар. " + ("Все папки закрыты." if open.is_empty() else "Не закрыто: %s." % ", ".join(open)), 21, C_INK, true))
	var h := _hbox(10)
	v.add_child(h)
	var yes := _btn("Да", _confirm_yes)
	_style_btn(yes, C_AQUA, C_AQUA, 1, Color.WHITE, 10, 0, 21)
	yes.custom_minimum_size = Vector2(150, 46)
	h.add_child(yes)
	var no := _btn("Ещё поработаю", _on_confirm_no)
	_style_btn(no, Color.WHITE, C_EDGE, 1, C_INK, 10, 0, 21)
	h.add_child(no)


func _confirm_yes() -> void:
	confirm = ""
	if g.day == "thu":
		g.go_to_fork()
	else:
		g.end_day()
	_refresh()


# ---------------------------------------------------------------- мини-задачи: монитор выдвигается, телефон звонит

func _open_mini() -> void:
	var id: String = g.mini["id"]
	var spec: Dictionary = Data.MINI[g.day][id]
	if id == "dict":
		var n = MiniDict.new()
		n.setup(spec["text"], Data.MINI_TIME[g.state()], g.state())
		n.finished.connect(_on_dict_done)
		add_child(n)
		n.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art(n.frame, "mini_monitor", "монитор выдвигается поверх стола: рамка, окно Aero с диктовкой")
	else:
		var n2 = MiniPhone.new()
		n2.setup(spec["caller"], spec["answer"], Data.PHONE_TIME[g.state()], Data.PHONEBOOK)
		n2.finished.connect(_on_phone_done)
		add_child(n2)
		n2.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art(n2.frame, "mini_phone", "звонок: телефон на столе раскрывается крупно, справочник добавочных")


func _on_dict_done(score: float) -> void:
	g.mini_result(score)
	call_deferred("_refresh")


func _on_phone_done(info: Dictionary) -> void:
	g.mini_result(0.0, info)
	call_deferred("_refresh")


# ---------------------------------------------------------------- листы на столе

func _fit_panes(f) -> void:
	if f == null:
		panes = []
		return
	var keep := []
	for did in panes:
		if g.get_doc(f, did) != null and (f["read"].has(did) or (did == "J" and f["journal_req"])):
			keep.append(did)
	panes = keep
	while panes.size() > g.desk_slots():
		panes.remove_at(panes.size() - 1)


## Новый лист ложится в фокус, прежний сдвигается вбок. Лист с выбранным фактом стараемся не убирать.
func _show_doc(f, did: String) -> void:
	if panes.has(did):
		panes.erase(did)
		panes.insert(0, did)
		return
	panes.insert(0, did)
	var sd := sel.split(".")[0] if sel != "" else ""
	while panes.size() > g.desk_slots():
		var drop := panes.size() - 1
		if panes[drop] == sd and drop > 1:
			drop -= 1
		panes.remove_at(drop)
	if sel != "" and not g.keeps_bookmark() and not panes.has(sd):
		sel = ""
		ui_msg = "Истощён: закладка не держится, выбранный факт сброшен."


func _focus_side() -> void:
	if panes.size() > 1:
		var s: String = panes[1]
		panes.remove_at(1)
		panes.insert(0, s)
		_refresh()


# ---------------------------------------------------------------- действия

func _act(kind: String, a = null) -> void:
	if g.blocked():
		return
	ui_msg = ""
	var f = g.folder(g.current)
	match kind:
		"folder":
			if g.current != a:
				Sfx.play("paper", 0.1)
				g.open_folder(a)
				sel = ""
				panes = []
				overlay = ""
				var nf = g.folder(a)
				for d in nf["docs"]:
					if nf["read"].has(d["id"]) and panes.size() < g.desk_slots():
						panes.append(d["id"])
		"doc":
			if f["read"].has(a):
				_show_doc(f, a)
			else:
				g.last_msg = ""
				g.open_doc(g.current, a)
				if f["read"].has(a):
					_show_doc(f, a)
		"journal":
			if not f["journal_req"]:
				g.request_journal(g.current)
			if f["journal_req"]:
				_show_doc(f, "J")
		"fact":
			fact_clicks += 1
			if sel == "":
				sel = a
				ui_msg = "Выбран «%s». Теперь — второй факт или правило в регламенте справа." % g.fact_text(f, a)
			elif sel == a:
				sel = ""
				ui_msg = "Выбор снят."
			else:
				var first := sel
				sel = ""
				link_tries += 1
				g.link(g.current, first, a)
		"rule":
			if f == null or sel == "":
				ui_msg = "Сначала нажми на факт на листе, потом на правило."
			else:
				link_tries += 1
				var first := sel
				sel = ""
				overlay = ""
				g.link(g.current, first, a)
		"stamp":
			Sfx.play("stamp", 0.06)
			sel = ""
			g.stamp(g.current, a)
		"headphones":
			g.use_headphones()
	_refresh()


# ---------------------------------------------------------------- разметка для художника

func _art_overlay() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not art_mode or screen != "work":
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


# ---------------------------------------------------------------- среда

func _show_wednesday() -> void:
	screen = "wed"
	_clear(C_BAND)
	var mc := _margin(40)
	add_child(mc)
	var p := _panel(C_GLASS, Color.WHITE, 30, 18, 10)
	mc.add_child(p)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := _vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	if g.flags.get("skipped_tue", false):
		v.add_child(_lbl("Вторник пропущен", 30, C_INK))
		v.add_child(_lbl("Доверие у всех стартовое, обещаний нет, В-4 считается закрытой.", 20, C_MUTED, true))
	else:
		var s: Dictionary = g.stats["tue"]
		v.add_child(_lbl("Вторник закончен в %s · силы %d" % [g.hm(s["end"]), s["energy"]], 30, C_INK))
		v.add_child(_lbl("Неверных связей: %d · чистых папок: %d · красных: %d" % [s["wrong"], s["green"], s["red"]], 20, C_MUTED))
		v.add_child(_lbl("Мини-задачи: %s · разговоров мимо ушей (наушники): %d" % [", ".join(s["mini"]) if s["mini"].size() > 0 else "не делал сам", s["missed_talk"]], 20, C_MUTED, true))
		for c in s["clips"]:
			var col: Color = {"green": C_GREEN, "red": C_RED, "gray": C_MUTED}[c["color"]]
			v.add_child(_lbl("%s «%s» — %s" % [c["id"], c["title"], "чисто" if c["color"] == "green" else c["text"]], 20, col, true))
		v.add_child(_lbl("Вечером — смена в баре (в прототипе не играется).", 19, C_MUTED, true))
	v.add_child(HSeparator.new())
	if not wed_done:
		v.add_child(_lbl("Среда", 28, C_INK))
		if g.flags.get("v4_closed", true):
			v.add_child(_lbl("Что Алекс делал в среду?", 22, C_INK))
			var b1 := _wrap_btn(_btn("Обедал с Верой", _wed.bind("vera")))
			_style_btn(b1, Color.WHITE, C_EDGE, 1, C_INK, 10, 0, 21)
			v.add_child(b1)
			var b2 := _wrap_btn(_btn("Читал реестры для Сводки (в четверг два реестра уже прочитаны, задел 60 мин)", _wed.bind("prep")))
			_style_btn(b2, Color.WHITE, C_EDGE, 1, C_INK, 10, 0, 21)
			v.add_child(b2)
		else:
			v.add_child(_lbl("В-4 не закрыта во вторник — вся среда ушла на неё. Почитать Сводку заранее не вышло.", 22, C_INK, true))
			var b3 := _btn("Дальше", _wed.bind("v4"))
			_style_btn(b3, Color.WHITE, C_EDGE, 1, C_INK, 10, 0, 21)
			v.add_child(b3)
	else:
		v.add_child(_lbl("Среда: %s." % g.flags.get("wed", ""), 23, C_INK))
		v.add_child(_lbl("Настройка теста. Вечер вторника в баре здесь не считается, поэтому силы на четверг выбираются вручную — как группы A и B в бумажном тесте.", 19, C_MUTED, true))
		var h := _hbox(10)
		v.add_child(h)
		var a := _btn("Четверг с силами 50 · Норма", _thursday.bind(50))
		_style_btn(a, C_AQUA, C_AQUA, 1, Color.WHITE, 10, 0, 21)
		a.custom_minimum_size = Vector2(0, 50)
		h.add_child(a)
		var b := _btn("Четверг с силами 35 · Устал", _thursday.bind(35))
		_style_btn(b, Color.WHITE, C_EDGE, 1, C_INK, 10, 0, 21)
		b.custom_minimum_size = Vector2(0, 50)
		h.add_child(b)


func _wed(choice: String) -> void:
	g.wednesday(choice)
	wed_done = true
	_show_wednesday()


func _thursday(e: int) -> void:
	g.start_thursday(e)
	_enter_work()


# ---------------------------------------------------------------- итог

func _show_summary() -> void:
	screen = "summary"
	_clear(C_BAND)
	var mc := _margin(40)
	add_child(mc)
	var v := _vbox(10)
	mc.add_child(v)
	v.add_child(_lbl("Итог недели · вариант %s" % g.outcome.get("choice", "?"), 30, C_INK))
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rt.add_theme_color_override("default_color", C_INK)
	rt.add_theme_font_size_override("normal_font_size", 19)
	rt.add_theme_font_size_override("bold_font_size", 20)
	rt.add_theme_stylebox_override("normal", _sb(C_GLASS, Color.WHITE, 1, 14, 18, 6))
	var t := ""
	t += "[b]Офис[/b]\n"
	for s in g.outcome.get("office", []):
		t += "• %s\n" % s
	t += "\n[b]Бар[/b]\n"
	for s in g.outcome.get("bar", []):
		t += "• %s\n" % s
	t += "\n[b]Доверие (в игре скрыто)[/b]\n"
	for who in ["Ирина", "Джулиан", "Вера", "Ханна"]:
		var val: int = g.trust[who]
		var tag := "союзник" if val >= 4 else ("холодно" if val <= -3 else "ровно")
		t += "• %s: %d — %s\n" % [who, val, tag]
	var fl := []
	for k in [["growth", "рост"], ["credit_taken", "Джулиан забрал заслугу"], ["missed_deadline", "сорвал срок"], ["turned_in", "сдал Джулиана Ирине"],
			["julian_confess", "Джулиан обещал признаться Ирине"], ["julian_forgiven", "простил Джулиана"], ["vera_mug", "кружка от Веры"],
			["vera_six", "спросил Веру про шесть часов"], ["exception_used", "ставил «По исключению»"], ["told_irina", "сказал Ирине про бар"],
			["irina_cafe", "Ирина рассказала про ночное кафе"], ["irina_offer", "Ирина обещала письмо в воскресенье"], ["julian_knows_bar", "Джулиан знает про бар"]]:
		if g.flags.get(k[0], false):
			fl.append(k[1])
	t += "\n[b]Флаги:[/b] %s\n" % (", ".join(fl) if fl.size() > 0 else "нет")
	var pl: Array = g.flags.get("promise_log", [])
	t += "[b]Обещания:[/b] %s\n" % ("; ".join(pl) if pl.size() > 0 else "не было")
	if g.stats.has("fri") and g.stats["fri"].has("advance"):
		t += "[b]Аванс:[/b] %d · разговор с Ириной: %s\n" % [g.stats["fri"]["advance"], g.flags.get("fri_talk", "—")]
	for d in [["mon", "Понедельник"], ["tue", "Вторник"], ["thu", "Четверг"], ["fri", "Пятница"]]:
		if not g.stats.has(d[0]) or not g.stats[d[0]].has("clips"):
			continue
		var s: Dictionary = g.stats[d[0]]
		t += "\n[b]%s[/b] · конец %s · силы %d · неверных связей %d\n" % [d[1], g.hm(s["end"]), s["energy"], s["wrong"]]
		t += "Мини-задачи: %s\n" % (", ".join(s["mini"]) if s["mini"].size() > 0 else "не делал сам")
		for c in s["clips"]:
			var col := {"green": "#2e9e5b", "red": "#c9443b", "gray": "#5f7179"}[c["color"]] as String
			t += "[color=%s]• %s «%s» — %s[/color]\n" % [col, c["id"], c["title"], c["text"]]
	if g.flags.has("wed"):
		t += "\n[b]Среда:[/b] %s\n" % g.flags["wed"]
	t += "\n[b]Вопросы себе (из бумажного теста)[/b]\n"
	for q in ["Хотелось сыграть ещё один день? Что именно тянуло — поиск, люди, время?",
			"Люди за столом ощущались людьми или помехой?",
			"Чем четверг обязан вторнику? Что бы сделал во вторник иначе?",
			"Ловил себя на том, что ставишь штамп, не дочитав, ради скрепки?",
			"Четверг ощущался новым или «тем же самым»?",
			"Где было скучно или непонятно, что от тебя хотят?",
			"Мини-задачи и реплики коллег оживляли офис или отвлекали?",
			"Новый стол: один лист в фокусе и регламент в папке — удобнее, чем колонки?"]:
		t += "• %s\n" % q
	rt.text = t
	v.add_child(rt)
	var b := _btn("Сыграть заново", _show_title)
	_style_btn(b, C_AQUA, C_AQUA, 1, Color.WHITE, 12, 0, 21)
	b.custom_minimum_size = Vector2(240, 50)
	v.add_child(b)
