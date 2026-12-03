extends HBoxContainer
## Комикс-пузырь коллеги: выскакивает, печатает текст по букве, держится и тает.
## Время берётся от start_ms, поэтому пузырь продолжает с того же места, если экран пересобрали.

signal finished

const POP := 0.18          # сек на «выскакивание»
const CPS := 38.0          # букв в секунду
const HOLD_BASE := 1.8     # сек показа после печати
const HOLD_PER_CHAR := 0.03
const FADE := 0.5
const MAX_W := 320.0
const FONT := 19

var text := ""
var start_ms := 0
var accent := Color("#1aa6b7")
var label: Label
var ended := false


static func duration(t: String) -> float:
	return POP + t.length() / CPS + HOLD_BASE + t.length() * HOLD_PER_CHAR + FADE


func setup(t: String, s_ms: int, acc: Color) -> void:
	text = t
	start_ms = s_ms
	accent = acc


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(16, 0)
	tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tail.draw.connect(func():
		var pts := PackedVector2Array([Vector2(17, 10), Vector2(0, 24), Vector2(17, 26)])
		tail.draw_colored_polygon(pts, Color.WHITE)
		tail.draw_line(Vector2(17, 10), Vector2(0, 24), Color("#1f2d33"), 2.0, true)
		tail.draw_line(Vector2(0, 24), Vector2(17, 26), Color("#1f2d33"), 2.0, true))
	add_child(tail)
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.border_color = Color("#1f2d33")
	sb.set_border_width_all(2)
	sb.border_width_left = 4
	sb.border_color = Color("#1f2d33")
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0, 0, 0, 0.15)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(2, 3)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	label.visible_characters = 0
	label.add_theme_font_size_override("font_size", FONT)
	label.add_theme_color_override("font_color", Color("#1f2d33"))
	p.add_child(label)
	# пузырь по размеру фразы, но не шире MAX_W — длинные реплики переносятся
	var font := label.get_theme_font("font")
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x + 6.0
	label.custom_minimum_size = Vector2(min(w, MAX_W), 0)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_update()


func _process(_d: float) -> void:
	_update()


func _update() -> void:
	if ended:
		return
	var e := (Time.get_ticks_msec() - start_ms) / 1000.0
	var total := duration(text)
	pivot_offset = Vector2(0, size.y * 0.5)
	var s: float = clamp(e / POP, 0.0, 1.0)
	scale = Vector2.ONE * (0.6 + 0.4 * s + 0.06 * sin(s * PI))
	label.visible_characters = int(max(0.0, e - POP) * CPS)
	modulate.a = clamp((total - e) / FADE, 0.0, 1.0) if e > total - FADE else 1.0
	if e >= total:
		ended = true
		visible = false
		set_process(false)
		finished.emit()
