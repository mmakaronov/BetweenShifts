extends Control
## Переход между местами: панорама города днём или ночью, по дороге едут машины и автобус,
## по тротуару бежит Алекс. Сверху — карточка: день, время, куда идём.
## Два режима: с кнопкой (начало дня) и сам по себе на пару секунд (дорога в офис или в бар, клик — пропустить).

signal finished

const Art = preload("res://ui/art.gd")
const Fonts = preload("res://ui/fonts.gd")
const W := 1600.0
const H := 900.0
const ROAD := 884.0
## Машины: размер кузова, центры колёс в пикселях кузова, диаметр колеса, куда смотрит перед (1 — вправо).
const VEH := {
	"taxi": {"size": Vector2(580, 192), "wheels": [Vector2(117, 158), Vector2(445, 158)], "d": 79.0, "dir": 1},
	"irina_car": {"size": Vector2(546, 160), "wheels": [Vector2(94, 145), Vector2(437, 145)], "d": 85.0, "dir": -1},
	"bus": {"size": Vector2(481, 184), "wheels": [Vector2(80, 176), Vector2(329, 175)], "d": 68.0, "dir": 1},
}
const RUN_FRAMES := 6

var night := false
var title := ""
var sub := ""
var button_text := ""
var auto_ms := 0
var t0 := 0
var done := false
var cars: Array = []
var run: Array = []
var city: Texture2D
var btn: Button


## mode: "" — ждать кнопку button_text; иначе переход сам закончится через auto_ms.
func setup(p_title: String, p_sub: String, p_button: String = "", p_auto_ms: int = 0) -> void:
	title = p_title
	sub = p_sub
	button_text = p_button
	auto_ms = p_auto_ms
	night = State.time >= 18 * 60 + 30 or State.time < 6 * 60


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	t0 = Time.get_ticks_msec()
	Sfx.set_bed("street")
	Sfx.play("whoosh")
	city = Art.tex("city/city_night" if night else "city/city_day")
	for i in RUN_FRAMES:
		var f := Art.tex("animations/run/run_%d" % (i + 1))
		if f != null:
			run.append(f)
	# три машины на двух полосах: дальняя едет влево, ближняя вправо
	cars = [
		{"id": "irina_car", "x": W + 200.0, "v": -260.0, "lane": ROAD - 22.0, "k": 0.52, "wait": 0.2},
		{"id": "bus", "x": -420.0, "v": 150.0, "lane": ROAD, "k": 0.78, "wait": 0.0},
		{"id": "taxi", "x": -900.0, "v": 330.0, "lane": ROAD + 6.0, "k": 0.6, "wait": 1.4},
	]
	_card()


func _card() -> void:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.12, 0.72) if night else Color(1, 1, 1, 0.78)
	sb.border_color = Color(1, 1, 1, 0.35) if night else Color("#7fb1d6")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 48
	sb.content_margin_right = 48
	sb.content_margin_top = 26
	sb.content_margin_bottom = 26
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	var ink := Color("#f3eefa") if night else Color("#1d2433")
	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", Fonts.bold())
	t.add_theme_font_size_override("font_size", 56)
	t.add_theme_color_override("font_color", ink)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if sub != "":
		var s := Label.new()
		s.text = sub
		s.add_theme_font_size_override("font_size", 24)
		s.add_theme_color_override("font_color", Color(ink, 0.8))
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		s.custom_minimum_size = Vector2(620, 0)
		v.add_child(s)
	if button_text != "":
		btn = Button.new()
		btn.text = button_text
		btn.custom_minimum_size = Vector2(280, 58)
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn.add_theme_font_size_override("font_size", 24)
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color("#7fd6e0")
		bs.set_corner_radius_all(14)
		var bh := bs.duplicate()
		bh.bg_color = Color("#a6e8ee")
		btn.add_theme_stylebox_override("normal", bs)
		btn.add_theme_stylebox_override("hover", bh)
		btn.add_theme_stylebox_override("pressed", bh)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.add_theme_color_override("font_color", Color("#10202a"))
		btn.add_theme_color_override("font_hover_color", Color("#10202a"))
		btn.pressed.connect(_finish)
		v.add_child(btn)
	add_child(p)
	p.reset_size()
	p.position = Vector2((W - p.size.x) / 2.0, 150)
	# после reset_size контейнер ещё не знает высоту строк — выравниваем кадром позже
	(func(): if is_instance_valid(p): p.position = Vector2((W - p.size.x) / 2.0, 150)).call_deferred()


func _process(_d: float) -> void:
	var t := (Time.get_ticks_msec() - t0) / 1000.0
	for c in cars:
		if t < c["wait"]:
			continue
		c["x"] += c["v"] * _d
		var w: float = VEH[c["id"]]["size"].x * c["k"]
		if c["v"] > 0 and c["x"] > W + 60:
			c["x"] = -w - randf_range(200, 700)
		elif c["v"] < 0 and c["x"] < -w - 60:
			c["x"] = W + randf_range(200, 700)
	queue_redraw()
	if auto_ms > 0 and not done and Time.get_ticks_msec() - t0 >= auto_ms:
		_finish()


func _gui_input(ev: InputEvent) -> void:
	if auto_ms > 0 and ev is InputEventMouseButton and ev.pressed:
		_finish()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if done:
		return
	done = true
	finished.emit()


func _draw() -> void:
	var t := (Time.get_ticks_msec() - t0) / 1000.0
	if city != null:
		var cw := H * city.get_width() / city.get_height()
		var x := -fmod(t * 14.0, cw - W) if cw > W else 0.0
		draw_texture_rect(city, Rect2(x, 0, cw, H), false)
	else:
		draw_rect(Rect2(0, 0, W, H), Color("#1a2140") if night else Color("#8ec5ee"))
	# дальняя полоса, Алекс на тротуаре, ближняя полоса
	_car(cars[0])
	if not run.is_empty():
		var f: Texture2D = run[int(t * 9.0) % run.size()]
		var h := 250.0
		var w := h * f.get_width() / f.get_height()
		var ax := fmod(160.0 + t * 120.0, W + 300.0) - 150.0
		draw_texture_rect(f, Rect2(ax, ROAD - 40 - h, w, h), false)
	_car(cars[1])
	_car(cars[2])
	if night:
		draw_rect(Rect2(0, 0, W, H), Color(0.05, 0.03, 0.15, 0.12))


func _car(c: Dictionary) -> void:
	var d: Dictionary = VEH[c["id"]]
	var body := Art.tex("city/" + c["id"])
	if body == null:
		return
	var k: float = c["k"]
	var size: Vector2 = d["size"] * k
	var wr: float = d["d"] * k / 2.0
	var bottom: float = max(size.y, d["wheels"][0].y * k + wr)
	var pos := Vector2(c["x"], c["lane"] - bottom)
	draw_texture_rect(body, Rect2(pos, size), false, Color(0.75, 0.78, 0.95) if night else Color.WHITE)
	var wheel := Art.tex("city/" + c["id"] + "_wheel")
	if wheel == null:
		return
	var ang: float = c["x"] / max(wr, 1.0)
	for wc in d["wheels"]:
		var center: Vector2 = pos + wc * k
		draw_set_transform(center, ang, Vector2.ONE)
		draw_texture_rect(wheel, Rect2(-wr, -wr, wr * 2, wr * 2), false)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
