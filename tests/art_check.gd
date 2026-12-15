extends Control
## «Проверить арт»: листает экраны игры, чтобы художник видел свои рисунки на месте, не проходя неделю.
## Где рисунка ещё нет, стоит заглушка из art/placeholders/. Запуск: «Проверить арт.bat».
## Снимки всех экранов: godot --path . res://tests/art_check.tscn -- <папка>

const Art = preload("res://ui/art.gd")
const StoryView = preload("res://scripts/story_view.gd")
const BarView = preload("res://scripts/bar/bar_view.gd")
const OfficeView = preload("res://scripts/office/office_view.gd")

## [название, вид, данные, какие файлы видны на экране]
const SCREENS := [
	["Бар: разговор, Лев", "bar", ["monday", "lev.arrive", "lev"], ["characters/lev", "characters/misa", "characters/hanna", "bar/counter", "bar/notebook", "bar/menu", "bar/tipjar"]],
	["Бар: готовим напиток", "bar", ["tuesday", "nina.mix", "nina"], ["bar/counter", "bar/bottle_honey", "bar/bottle_zest", "bar/bottle_worm", "bar/bottle_alc", "bar/ice", "bar/siphon", "bar/glass"]],
	["Бар: Нина", "bar", ["tuesday", "nina.arrive", "nina"], ["characters/nina"]],
	["Бар: Аня и Лёля", "bar", ["tuesday", "girls.arrive", "girls"], ["characters/anya", "characters/lyolya"]],
	["Бар: Эмиль", "bar", ["tuesday", "emil.arrive", "emil"], ["characters/emil"]],
	["Бар: Соня", "bar", ["thursday", "sonya.arrive", "sonya"], ["characters/sonya"]],
	["Бар: Марк", "bar", ["thursday", "mark.arrive", "mark"], ["characters/mark"]],
	["Бар: Нина и Тамара", "bar", ["friday", "nina.arrive", "nina_mom"], ["characters/tamara"]],
	["Бар: Лев и Дима", "bar", ["saturday", "dima.arrive", "lev_dima"], ["characters/dima"]],
	["Бар: Галина Олеговна", "bar", ["saturday", "critic.arrive", "critic"], ["characters/galina"]],
	["Офис: стол и коллеги", "office", ["talk"], ["characters/irina", "characters/julian", "characters/vera"]],
	["Сцена: Ирина в офисе", "story", ["wed_office", "start", 4], ["characters/irina"]],
	["Сцена: Джулиан в кафе", "story", ["fri_julian", "start", 2], ["characters/julian", "backgrounds/cafe"]],
	["Сцена: Вера", "story", ["wed_office", "lunch.vera", 2], ["characters/vera"]],
	["Сцена: Ханна в баре", "story", ["wed_hanna", "start", 4], ["characters/hanna"]],
	["Квартира утром", "story", ["mon_morning", "start", 1], ["backgrounds/apartment"]],
	["Квартира вечером", "story", ["home", "rest", 0], ["backgrounds/apartment"]],
	["Улица у дома", "story", ["mon_morning", "walk", 1], ["backgrounds/street"]],
	["Набережная", "story", ["city_walk", "first", 1], ["backgrounds/river"]],
]
## Нужные размеры файлов.
const SIZES := {"characters": Vector2i(800, 1000), "backgrounds": Vector2i(1920, 1080), "bar/counter": Vector2i(1920, 588),
	"bar/bottle_honey": Vector2i(144, 280), "bar/bottle_zest": Vector2i(144, 280), "bar/bottle_worm": Vector2i(144, 280),
	"bar/bottle_alc": Vector2i(144, 280), "bar/glass": Vector2i(343, 324), "bar/ice": Vector2i(150, 150),
	"bar/siphon": Vector2i(138, 270), "bar/notebook": Vector2i(144, 144), "bar/menu": Vector2i(144, 144), "bar/tipjar": Vector2i(144, 144)}

var idx := 0
var view: Control
var note: Label
var out := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Art.preview = true
	State.coach_on = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	var bar := HBoxContainer.new()
	bar.z_index = 100
	bar.position = Vector2(300, 4)
	bar.add_theme_constant_override("separation", 8)
	add_child(bar)
	for b in [["◀", _go.bind(-1)], ["▶", _go.bind(1)], ["Обновить картинки", _reload]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 20)
		btn.pressed.connect(b[1])
		bar.add_child(btn)
	note = Label.new()
	note.add_theme_font_size_override("font_size", 18)
	note.add_theme_color_override("font_outline_color", Color.BLACK)
	note.add_theme_constant_override("outline_size", 8)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(980, 0)
	bar.add_child(note)
	_show()
	if out != "":
		await get_tree().create_timer(0.4).timeout
		get_viewport().get_texture().get_image().save_png(out.path_join("a00.png"))
		bar.hide()
		_snap_all()


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_LEFT: _go(-1)
			KEY_RIGHT: _go(1)
			KEY_F5: _reload()


func _go(d: int) -> void:
	idx = wrapi(idx + d, 0, SCREENS.size())
	_show()


func _reload() -> void:
	Art.clear_cache()
	_show()


## «готово», «заглушка» или «размер не тот».
func _status(id: String) -> String:
	if not Art.has_art(id):
		return "заглушка"
	var t := Art.tex(id)
	var want: Vector2i = SIZES.get(id, SIZES.get(id.get_slice("/", 0), Vector2i.ZERO))
	if want != Vector2i.ZERO and Vector2i(t.get_size()) != want:
		return "размер %d×%d, а нужен %d×%d" % [t.get_width(), t.get_height(), want.x, want.y]
	return "готово"


func _show() -> void:
	if view != null:
		view.queue_free()
	var s: Array = SCREENS[idx]
	var d: Array = s[2]
	State.new_game("normal")
	State.coach_on = false
	match s[1]:
		"bar":
			view = BarView.new()
			view.embedded = true
			_add(view)
			view.begin(d[0], d[1])
			view.e.guest = d[2]
			view.anim_start = 0
			view._finish_typing()
		"office":
			view = OfficeView.new()
			view.embedded = true
			_add(view)
			view.begin("mon")
		"story":
			view = StoryView.new()
			_add(view)
			view.play("res://data/story/%s.txt" % d[0], d[1])
			for i in d[2]:
				view._finish_typing()
				view._next()
			view._finish_typing()
	var parts := []
	for id in s[3]:
		parts.append("%s — %s" % [id.get_file(), _status(id)])
	note.text = "%d/%d  %s\n%s" % [idx + 1, SCREENS.size(), s[0], "   ".join(parts)]


func _add(v: Control) -> void:
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(v)
	move_child(v, 0)


func _snap_all() -> void:
	for i in SCREENS.size():
		idx = i
		_show()
		for k in 4:
			await get_tree().process_frame
		await get_tree().create_timer(0.25).timeout
		get_viewport().get_texture().get_image().save_png(out.path_join("a%02d.png" % (i + 1)))
	print("снимков: ", SCREENS.size())
	get_tree().quit()
