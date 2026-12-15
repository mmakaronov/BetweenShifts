extends Control
## Мини-задача «Диктовка»: Ирина диктует по слову, игрок набирает вслепую за отведённое время.
## Усталость не меняет текст, но часть букв мигает бледно — читать труднее. Всё детерминировано.

signal finished(score: float)

const REVEAL := 0.75  # секунд на слово диктовки

var target := ""
var time_s := 36.0
var state := "Норма"
var who := "Ирина"
var elapsed := 0.0
var done := false
var words: PackedStringArray
var shown: RichTextLabel
var input: LineEdit
var bar: ProgressBar
var info: Label


func setup(text: String, seconds: float, energy_state: String) -> void:
	target = text
	time_s = seconds
	state = energy_state
	words = text.split(" ")


var frame: Control


## Монитор выдвигается снизу поверх стола: тёмная рамка, внутри окно в стиле Aero. Верхняя полоса офиса остаётся видна.
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.12, 0.15, 0.45)
	dim.position = Vector2(0, 260)
	dim.size = Vector2(1600, 640)
	add_child(dim)
	frame = PanelContainer.new()
	var bez := StyleBoxFlat.new()
	bez.bg_color = Color("#2b3a40")
	bez.border_color = Color("#5d7880")
	bez.set_border_width_all(2)
	bez.set_corner_radius_all(18)
	bez.content_margin_left = 18
	bez.content_margin_right = 18
	bez.content_margin_top = 18
	bez.content_margin_bottom = 30
	bez.shadow_color = Color(0, 0, 0, 0.3)
	bez.shadow_size = 18
	frame.add_theme_stylebox_override("panel", bez)
	frame.position = Vector2(260, 290)
	frame.size = Vector2(1080, 0)
	add_child(frame)
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#f4fbfd")
	sb.border_color = Color("#9cc9d3")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	p.add_theme_stylebox_override("panel", sb)
	frame.add_child(p)
	var win := VBoxContainer.new()
	win.add_theme_constant_override("separation", 0)
	p.add_child(win)
	var bar_p := PanelContainer.new()
	var tbs := StyleBoxFlat.new()
	tbs.bg_color = Color("#9fd6e0")
	tbs.corner_radius_top_left = 8
	tbs.corner_radius_top_right = 8
	tbs.content_margin_left = 16
	tbs.content_margin_top = 6
	tbs.content_margin_bottom = 6
	bar_p.add_theme_stylebox_override("panel", tbs)
	win.add_child(bar_p)
	var title := Label.new()
	title.text = "Письмо клиенту.doc — Ирина диктует, набирай"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color("#1f2d33"))
	bar_p.add_child(title)
	var mc := MarginContainer.new()
	for side in ["left", "right"]:
		mc.add_theme_constant_override("margin_" + side, 26)
	mc.add_theme_constant_override("margin_top", 14)
	mc.add_theme_constant_override("margin_bottom", 20)
	win.add_child(mc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	mc.add_child(v)
	var how := Label.new()
	how.text = "Ирина диктует письмо клиенту. Перепечатай текст на клавиатуре в белое поле ниже. Полоска показывает, сколько осталось времени."
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size = Vector2(980, 0)
	how.add_theme_font_size_override("font_size", 19)
	how.add_theme_color_override("font_color", Color("#4a5a60"))
	v.add_child(how)
	shown = RichTextLabel.new()
	shown.bbcode_enabled = true
	shown.fit_content = true
	shown.scroll_active = false
	shown.custom_minimum_size = Vector2(980, 96)
	shown.add_theme_font_size_override("normal_font_size", 28)
	shown.add_theme_color_override("default_color", Color("#2b2a28"))
	v.add_child(shown)
	input = LineEdit.new()
	input.add_theme_font_size_override("font_size", 26)
	input.placeholder_text = "печатай здесь…"
	input.max_length = target.length() + 10
	input.custom_minimum_size = Vector2(980, 54)
	var ls := StyleBoxFlat.new()
	ls.bg_color = Color("#ffffff")
	ls.border_color = Color("#1aa6b7")
	ls.set_border_width_all(2)
	ls.set_corner_radius_all(6)
	ls.content_margin_left = 12
	input.add_theme_stylebox_override("normal", ls)
	input.add_theme_stylebox_override("focus", ls)
	input.add_theme_color_override("font_color", Color("#2b2a28"))
	input.add_theme_color_override("caret_color", Color("#2b2a28"))
	input.text_changed.connect(_on_text)
	input.text_submitted.connect(func(_t): _finish())
	v.add_child(input)
	bar = ProgressBar.new()
	bar.min_value = 0
	bar.max_value = time_s
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(980, 12)
	v.add_child(bar)
	info = Label.new()
	info.add_theme_font_size_override("font_size", 18)
	info.add_theme_color_override("font_color", Color("#77716a"))
	info.text = "Закончил раньше — нажми Enter. Большие буквы и «ё» не важны. Чем точнее, тем меньше рабочего времени уйдёт." + \
		("  Ты устал: буквы плывут." if state in ["Устал", "Истощён"] else "")
	v.add_child(info)
	var bf := StyleBoxFlat.new()
	bf.bg_color = Color("#1aa6b7")
	bf.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("fill", bf)
	var bb := StyleBoxFlat.new()
	bb.bg_color = Color("#d7e6ea")
	bb.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bb)
	_redraw()
	input.call_deferred("grab_focus")
	# монитор выезжает снизу
	var end_y := frame.position.y
	frame.position.y = 900
	create_tween().tween_property(frame, "position:y", end_y, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


static func norm(c: String) -> String:
	return c.to_lower().replace("ё", "е")


func revealed_chars() -> int:
	var n: int = min(words.size(), int(elapsed / REVEAL) + 1)
	var chars := 0
	for i in n:
		chars += words[i].length() + (1 if i < words.size() - 1 else 0)
	return min(chars, target.length())


## Точность по расстоянию Левенштейна: пропущенная буква стоит одну ошибку, а не весь хвост фразы.
func score() -> float:
	return similarity(input.text, target)


static func similarity(typed: String, goal: String) -> float:
	var a := norm(typed)
	var b := norm(goal)
	var prev := []
	for j in b.length() + 1:
		prev.append(j)
	for i in range(1, a.length() + 1):
		var cur := [i]
		for j in range(1, b.length() + 1):
			var cost := 0 if a[i - 1] == b[j - 1] else 1
			cur.append(min(min(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + cost))
		prev = cur
	var dist: int = prev[b.length()]
	return clamp(1.0 - float(dist) / float(max(b.length(), 1)), 0.0, 1.0)


func _process(delta: float) -> void:
	if done:
		return
	elapsed += delta
	bar.value = time_s - elapsed
	_redraw()
	if elapsed >= time_s:
		_finish()


func _on_text(_t: String) -> void:
	_redraw()
	if input.text.length() >= target.length():
		_finish()


func _redraw() -> void:
	var typed := input.text if input else ""
	var rev := revealed_chars()
	var phase := int(elapsed * 1.5) % 5
	var fade_every := 0
	if state == "Устал":
		fade_every = 6
	elif state == "Истощён":
		fade_every = 4
	var out := ""
	for i in rev:
		var ch: String = target[i]
		if i < typed.length():
			var col := "#2f7d45" if norm(typed[i]) == norm(ch) else "#b83a2b"
			var disp := ch
			if ch == " " and norm(typed[i]) != " ":
				disp = "·"
			out += "[color=%s]%s[/color]" % [col, disp]
		elif fade_every > 0 and (i + phase) % fade_every == 0 and ch != " ":
			out += "[color=#2b2a2833]%s[/color]" % ch
		else:
			out += ch
	if rev < target.length():
		out += " [color=#77716a]…[/color]"
	shown.text = out


func _finish() -> void:
	if done:
		return
	done = true
	set_process(false)
	finished.emit(score())
