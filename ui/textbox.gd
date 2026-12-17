extends Control
## Окно реплики по рисунку художницы (ui/textbox_*.png, 1280×332), только нарисованное кодом:
## картинка в 1280 точек на большом экране мылилась, а фигуры кодом чёткие при любом размере окна.
## Координаты ниже сняты с её рисунка; рисуется в этих единицах и растягивается на размер узла.
## Ярлык для имени рисуется, только когда кто-то говорит (show_tab).

const DESIGN := Vector2(1280, 332)

## Цвета сняты с рисунков: рамка, середина и край заливки, тёмная линия, ярлык, тень ярлыка.
const PALETTE := {
	"office": ["#88c6e1", "#a3e2da", "#86c3e1", "#00345b", "#66e9ff", "#1c5472"],
	"bar": ["#c3a8e2", "#e6c2d8", "#c2a5e0", "#271874", "#a292f6", "#281975"],
	"neutral": ["#a3bdc7", "#bfd9bb", "#a1bcc5", "#01345b", "#c2d6aa", "#21536c"],
}

const OUTER := [Vector2(56, 60), Vector2(1241, 60), Vector2(1266, 89), Vector2(1242, 300), Vector2(1216, 321),
	Vector2(52, 321), Vector2(32, 300), Vector2(31, 82)]
const INNER := [Vector2(61, 71), Vector2(1226, 71), Vector2(1252, 98), Vector2(1230, 291), Vector2(1208, 309),
	Vector2(60, 309), Vector2(44, 296), Vector2(44, 86)]
const TAB := [Vector2(99, 12), Vector2(340, 12), Vector2(347, 22), Vector2(318, 78), Vector2(68, 78), Vector2(68, 52)]
const TAB2 := [Vector2(370, 12), Vector2(396, 12), Vector2(401, 24), Vector2(372, 78), Vector2(345, 78), Vector2(345, 54)]

var kind := "neutral"
var show_tab := true
## Цвет ярлыка под говорящего; прозрачный — цвет окна.
var tab_color := Color(0, 0, 0, 0)
static var _grain: ImageTexture


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	resized.connect(queue_redraw)


func _draw() -> void:
	var pal: Array = PALETTE.get(kind, PALETTE["neutral"])
	var frame := Color(pal[0])
	var mid := Color(pal[1])
	var edge := Color(pal[2])
	var line := Color(pal[3])
	var tab := Color(pal[4])
	var tab2 := tab
	if tab_color.a > 0.0:
		tab = tab_color
		tab2 = tab_color.darkened(0.18)
	var shadow := Color(pal[5])
	draw_set_transform(Vector2.ZERO, 0.0, size / DESIGN)
	var outer := PackedVector2Array(OUTER)
	draw_colored_polygon(outer, frame)
	# заливка: к середине светлее, к краям — цвет рамки
	var inner := PackedVector2Array(INNER)
	draw_colored_polygon(inner, edge)
	_glow(Vector2(640, 175), Vector2(560, 120), mid)
	# зерно, как на рисунке: мелкий шум поверх заливки
	var uv := PackedVector2Array()
	for p in outer:
		uv.append(p / 96.0)
	draw_polygon(outer, PackedColorArray([Color(1, 1, 1, 0.5)]), uv, _grain_tex())
	draw_polyline(_closed(outer), frame.darkened(0.08), 2.0, true)
	draw_polyline(_closed(inner), line, 3.6, true)
	if show_tab:
		for j in 2:
			var poly: Array = [TAB, TAB2][j]
			var tc: Color = [tab, tab2][j]
			var sh := PackedVector2Array()
			for p in poly:
				sh.append(p + Vector2(4, 5))
			draw_colored_polygon(sh, shadow)
			var pp := PackedVector2Array(poly)
			draw_colored_polygon(pp, tc)
			draw_polyline(_closed(pp), tc.darkened(0.06), 1.5, true)
	draw_set_transform(Vector2.ZERO)


## Мягкое светлое пятно: веер треугольников, в центре цвет середины, по краю прозрачно.
func _glow(c: Vector2, r: Vector2, col: Color) -> void:
	var n := 40
	var clear := Color(col.r, col.g, col.b, 0.0)
	for i in n:
		var a := Vector2.from_angle(TAU * i / n) * r
		var b := Vector2.from_angle(TAU * (i + 1) / n) * r
		draw_polygon(PackedVector2Array([c, c + a, c + b]), PackedColorArray([col, clear, clear]))


func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var out := p.duplicate()
	out.append(p[0])
	return out


static func _grain_tex() -> ImageTexture:
	if _grain == null:
		var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 17
		for y in 96:
			for x in 96:
				var v := rng.randf()
				img.set_pixel(x, y, Color(1, 1, 1, 0.10) if v > 0.82 else (Color(0, 0, 0.2, 0.06) if v < 0.16 else Color(1, 1, 1, 0)))
		_grain = ImageTexture.create_from_image(img)
	return _grain
