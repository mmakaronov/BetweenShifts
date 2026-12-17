extends Control
## Подсказка для новичка: затемняет всё, кроме нужного места, обводит его пульсирующей рамкой
## и показывает рядом карточку с одной простой инструкцией. Пока подсказка открыта, игра стоит:
## клики и клавиши до игры не доходят, пузыри и печать текста ждут (State.paused_ms).
## Закрывается только кнопкой «Понятно» (или Enter / пробел).
## Цель — либо узел (его прямоугольник читается каждый кадр, раскладка может ещё не собраться),
## либо готовый прямоугольник на холсте.

var target_node: Control
var target_rect := Rect2()
var accent := Color("#1aa6b7")
var card: PanelContainer
var canvas := Vector2(1600, 900)
var ok_call := Callable()
var last_ms := 0
const CARD_W := 540.0


func setup(target, text: String, ok_cb: Callable, hide_cb: Callable, col: Color, ink: Color, bg: Color) -> void:
	accent = col
	if target is Control:
		target_node = target
	elif target is Rect2:
		target_rect = target
	ok_call = ok_cb
	last_ms = Time.get_ticks_msec()
	Sfx.play("hint")
	# перехватывает все клики под собой: пока подсказка открыта, в игре ничего не нажать
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# родитель (экран бара или офиса) бывает нулевого размера: тогда подсказка не рисует затемнение
	# и не ловит клики. Размер — весь холст игры.
	position = Vector2.ZERO
	size = canvas
	card = PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = col
	s.set_border_width_all(3)
	s.set_corner_radius_all(14)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 16
	s.content_margin_bottom = 16
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 12
	card.add_theme_stylebox_override("panel", s)
	card.custom_minimum_size = Vector2(CARD_W, 0)
	card.size = Vector2(CARD_W, 0)
	add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var head := Label.new()
	head.text = "Подсказка"
	head.add_theme_font_size_override("font_size", 18)
	head.add_theme_color_override("font_color", col)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(CARD_W - 44, 0)
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", ink)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	if ok_cb.is_valid():
		var b := Button.new()
		b.text = "Понятно"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 44)
		b.add_theme_font_size_override("font_size", 20)
		var bs := StyleBoxFlat.new()
		bs.bg_color = col
		bs.set_corner_radius_all(10)
		b.add_theme_stylebox_override("normal", bs)
		var bh := bs.duplicate()
		bh.bg_color = col.lightened(0.15)
		b.add_theme_stylebox_override("hover", bh)
		b.add_theme_stylebox_override("pressed", bh)
		var bink := Color("#10202a") if col.get_luminance() > 0.55 else Color.WHITE
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, bink)
		b.pressed.connect(ok_cb)
		h.add_child(b)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(sp)
	var off := LinkButton.new()
	off.text = "выключить подсказки"
	off.focus_mode = Control.FOCUS_NONE
	off.add_theme_font_size_override("font_size", 16)
	off.add_theme_color_override("font_color", ink.lerp(bg, 0.45))
	off.pressed.connect(hide_cb)
	off.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(off)
	_process(0.0)


func _rect() -> Rect2:
	if target_node != null and is_instance_valid(target_node):
		# в координатах самой подсказки: экран игры масштабируется под окно, глобальные пиксели не годятся
		var inv := get_global_transform().affine_inverse()
		# у контейнера обводим только то, что в нём видно (варианты выбора, а не пустое место над ними)
		if target_node is BoxContainer and target_node.get_child_count() > 0:
			var u := Rect2()
			for ch in target_node.get_children():
				if ch is Control and ch.visible:
					var rr: Rect2 = (inv * ch.get_global_transform()) * Rect2(Vector2.ZERO, ch.size)
					u = rr if u.size == Vector2.ZERO else u.merge(rr)
			if u.size != Vector2.ZERO:
				return u.grow(8)
		var xf := inv * target_node.get_global_transform()
		return (xf * Rect2(Vector2.ZERO, target_node.size)).grow(8)
	if target_rect.size != Vector2.ZERO:
		return target_rect.grow(8)
	return Rect2()


## Клавиши тоже не доходят до игры: Enter и пробел нажимают «Понятно», Escape проходит (меню).
func _input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.keycode == KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	if ev.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and not ev.echo and ok_call.is_valid():
		ok_call.call()


func _exit_tree() -> void:
	_hold_time()


## Пока подсказка на экране, реальное время игры стоит.
func _hold_time() -> void:
	var now := Time.get_ticks_msec()
	State.paused_ms += now - last_ms
	last_ms = now


func _process(_d: float) -> void:
	_hold_time()
	queue_redraw()
	var r := _rect()
	var ch: float = max(card.size.y, 120.0)
	var pos := Vector2()
	if r.size == Vector2.ZERO:
		pos = Vector2((canvas.x - CARD_W) / 2.0, 40)
	else:
		pos.x = clamp(r.get_center().x - CARD_W / 2.0, 16.0, canvas.x - CARD_W - 16.0)
		if r.position.y - ch - 18 >= 12:
			pos.y = r.position.y - ch - 18
		elif r.end.y + 18 + ch <= canvas.y - 12:
			pos.y = r.end.y + 18
		else:
			# цель на весь экран — карточку сбоку, где больше места
			pos.y = 24
			pos.x = 16.0 if r.get_center().x > canvas.x / 2.0 else canvas.x - CARD_W - 16.0
	card.position = pos


func _draw() -> void:
	var r := _rect()
	var dim := Color(0, 0, 0, 0.42)
	if r.size == Vector2.ZERO:
		return
	draw_rect(Rect2(0, 0, canvas.x, r.position.y), dim)
	draw_rect(Rect2(0, r.end.y, canvas.x, canvas.y - r.end.y), dim)
	draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), dim)
	draw_rect(Rect2(r.end.x, r.position.y, canvas.x - r.end.x, r.size.y), dim)
	var t := Time.get_ticks_msec() / 1000.0
	var pulse := 0.5 + 0.5 * sin(t * 4.0)
	for i in 3:
		var a := (0.55 - i * 0.16) * (0.6 + 0.4 * pulse)
		draw_rect(r.grow(2 + i * 4 + pulse * 3), Color(accent.r, accent.g, accent.b, a), false, 3.0)
	draw_rect(r, accent, false, 3.0)
