extends RefCounted
## Картинки художника. Файл лежит в art/<папка>/<имя>.png (или .jpg) — игра берёт его сама.
## Нет файла — экран рисует прежнюю заглушку кодом. Файлы читаются прямо с диска, поэтому
## новая картинка видна сразу, без открытия редактора Godot.

const ROOT := "res://assets/art/"
## Заглушки для художника: показываются только на экране «Проверить арт» (preview = true).
const PLACEHOLDERS := "res://assets/art/placeholders/"
## Имя говорящего в сценах → файл в art/characters/.
const CHARS := {
	"Ирина": "irina", "Джулиан": "julian", "Вера": "vera", "Ханна": "hanna", "Миса": "misa",
	"Лев": "lev", "Дима": "dima", "Нина": "nina", "Тамара": "tamara", "Аня": "anya", "Лёля": "lyolya",
	"Эмиль": "emil", "Соня": "sonya", "Марк": "mark", "Галина Олеговна": "galina", "Алекс": "alex",
	## Алекс вне офиса: бар и выходные (story_view выбирает сам).
	"Алекс·дом": "alex_casual",
}

static var preview := false
static var _cache := {}


static func clear_cache() -> void:
	_cache = {}


static func tex(id: String) -> Texture2D:
	if not _cache.has(id):
		var t := _load(ROOT + id)
		if t == null and preview:
			t = _load(PLACEHOLDERS + id)
		_cache[id] = t
	return _cache[id]


static func has_art(id: String) -> bool:
	for ext in [".png", ".jpg"]:
		if FileAccess.file_exists(ROOT + id + ext):
			return true
	return false


static func character(who: String) -> Texture2D:
	return tex("characters/" + CHARS[who]) if CHARS.has(who) else null


static func _load(base: String) -> Texture2D:
	for ext in [".png", ".jpg"]:
		var path: String = base + ext
		if FileAccess.file_exists(path):
			var img := Image.load_from_file(ProjectSettings.globalize_path(path))
			if img != null and not img.is_empty():
				img.generate_mipmaps()
				return ImageTexture.create_from_image(img)
		# собранная игра (.exe): исходных файлов рядом нет, берём импортированную копию
		if ResourceLoader.exists(path):
			return load(path)
	return null


## Персонаж: стоит на линии bottom, центр по x, высота height. false — рисунка нет.
static func draw_character(c: Control, who: String, x: float, bottom: float, height: float, mod: Color = Color.WHITE) -> bool:
	var t := character(who)
	if t == null:
		return false
	var w := height * t.get_width() / t.get_height()
	c.draw_texture_rect(t, Rect2(x - w / 2.0, bottom - height, w, height), false, mod)
	return true


## Гости бара без своего рисунка — силуэт из архива художницы (белая маска), окрашенный в цвет гостя.
const SILHOUETTE_MEN := ["Лев", "Дима", "Эмиль", "Марк"]


## Силуэт гостя: верх рисунка встаёт на top, ниже стойка его закрывает. Тёмная заливка цвета гостя
## и светлый контур того же цвета — разные гости отличаются цветом. flip — зеркально (второй в паре).
static func draw_silhouette(c: Control, who: String, x: float, top: float, height: float, col: Color, flip: bool = false) -> bool:
	var t := tex("characters/silhouette_" + ("m" if who in SILHOUETTE_MEN else "f"))
	if t == null:
		return false
	var w := height * t.get_width() / t.get_height()
	c.draw_set_transform(Vector2(x, top), 0.0, Vector2(-1 if flip else 1, 1))
	var r := Rect2(-w / 2.0, 0, w, height)
	var rim := col.lightened(0.15)
	for i in 12:
		c.draw_texture_rect(t, Rect2(r.position + Vector2.from_angle(TAU * i / 12.0) * 3.5, r.size), false, rim)
	c.draw_texture_rect(t, r, false, col.darkened(0.62))
	c.draw_set_transform(Vector2.ZERO)
	return true


## Верх фигуры (голова и плечи), как будто человек сидит за столом: full_h — высота всей фигуры,
## frac — какая доля сверху видна. Верх рисунка встаёт на top.
static func draw_bust(c: Control, who: String, x: float, top: float, full_h: float, frac: float = 0.4) -> bool:
	var t := character(who)
	if t == null:
		return false
	var w := full_h * t.get_width() / t.get_height()
	c.draw_texture_rect_region(t, Rect2(x - w / 2.0, top, w, full_h * frac), Rect2(0, 0, t.get_width(), t.get_height() * frac))
	return true


## Лицо из того же рисунка — для портрета в разговоре. Рамка лица размечена на заглушке.
static func draw_face(c: Control, who: String, r: Rect2) -> bool:
	var t := character(who)
	if t == null:
		return false
	var k := t.get_width() / 800.0
	var h := 400.0 * r.size.y / r.size.x
	c.draw_texture_rect_region(t, r, Rect2(200 * k, 40 * k, 400 * k, h * k))
	return true
