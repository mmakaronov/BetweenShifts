extends Control
## Мини-задача «Звонок»: звонящий говорит, игрок за несколько секунд выбирает добавочный номер.

signal finished(info: Dictionary)

const TYPE_SPEED := 45.0  # букв в секунду, как звонящий «говорит»

var caller := ""
var answer := ""
var time_s := 11.0
var book: Array = []
var elapsed := 0.0
var done := false
var said: Label
var bar: ProgressBar


func setup(text: String, ans: String, seconds: float, phonebook: Array) -> void:
	caller = text
	answer = ans
	time_s = seconds
	book = phonebook


var frame: Control


## Телефон на столе звонит и раскрывается крупно из левого нижнего угла: голос звонящего и справочник добавочных.
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.12, 0.15, 0.4)
	dim.position = Vector2(0, 260)
	dim.size = Vector2(1600, 640)
	add_child(dim)
	frame = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1f2d33")
	sb.border_color = Color("#9fe3ec")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(28)
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 24
	sb.content_margin_bottom = 26
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 16
	frame.add_theme_stylebox_override("panel", sb)
	frame.position = Vector2(16, 300)
	frame.size = Vector2(860, 0)
	add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	frame.add_child(v)
	var title := Label.new()
	title.text = "📞  Звонит телефон"
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", Color("#9fe3ec"))
	v.add_child(title)
	var how := Label.new()
	how.text = "Человек объясняет, что ему нужно. Нажми на отдел, который этим занимается, и звонок переведётся туда. Полоска показывает, сколько он готов ждать."
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size = Vector2(800, 0)
	how.add_theme_font_size_override("font_size", 19)
	how.add_theme_color_override("font_color", Color("#b9dde3"))
	v.add_child(how)
	said = Label.new()
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size = Vector2(800, 96)
	said.add_theme_font_size_override("font_size", 23)
	said.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(said)
	bar = ProgressBar.new()
	bar.min_value = 0
	bar.max_value = time_s
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(800, 10)
	var bf := StyleBoxFlat.new()
	bf.bg_color = Color("#1aa6b7")
	bf.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("fill", bf)
	var bb := StyleBoxFlat.new()
	bb.bg_color = Color("#2f454d")
	bb.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", bb)
	v.add_child(bar)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(grid)
	for entry in book:
		var b := Button.new()
		b.text = "%s — %s" % [entry[0], entry[1]]
		b.custom_minimum_size = Vector2(394, 52)
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 21)
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color("#2a3e45")
		bs.border_color = Color("#4f6f78")
		bs.set_border_width_all(1)
		bs.set_corner_radius_all(10)
		bs.content_margin_left = 16
		b.add_theme_stylebox_override("normal", bs)
		var bh := bs.duplicate()
		bh.border_color = Color("#9fe3ec")
		bh.bg_color = Color("#34525b")
		bh.set_border_width_all(2)
		b.add_theme_stylebox_override("hover", bh)
		b.add_theme_stylebox_override("pressed", bh)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, Color.WHITE)
		b.pressed.connect(_pick.bind(entry[1]))
		grid.add_child(b)
	# телефон раскрывается из угла стола и коротко «вибрирует»
	frame.pivot_offset = Vector2(0, 560)
	frame.scale = Vector2(0.3, 0.3)
	var tw := create_tween()
	tw.tween_property(frame, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in 3:
		tw.tween_property(frame, "rotation", 0.012, 0.05)
		tw.tween_property(frame, "rotation", -0.012, 0.05)
	tw.tween_property(frame, "rotation", 0.0, 0.05)


func _process(delta: float) -> void:
	if done:
		return
	elapsed += delta
	var n: int = min(caller.length(), int(elapsed * TYPE_SPEED))
	said.text = caller.substr(0, n)
	bar.value = time_s - elapsed
	if elapsed >= time_s:
		done = true
		finished.emit({"timeout": true})


func _pick(num: String) -> void:
	if done:
		return
	done = true
	finished.emit({"correct": num == answer, "number": num})
