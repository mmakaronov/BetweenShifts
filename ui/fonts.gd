extends RefCounted
## Шрифты игры. Nunito — весь текст (обычный, полужирный для кнопок и имён, жирный для заголовков),
## Caveat — то, что написано от руки: стикеры, блокнот. Оба — SIL Open Font License 1.1, лицензии лежат рядом.
## Файлы читаются прямо с диска, как картинки в art.gd: редактор Godot открывать не нужно.

const DIR := "res://ui/fonts/"
const REGULAR := 500
const SEMIBOLD := 650
const BOLD := 800

static var _files := {}
static var _cache := {}


static func _file(name: String) -> Font:
	if not _files.has(name):
		var path := DIR + name
		var f: Font = null
		if FileAccess.file_exists(path):
			var ff := FontFile.new()
			if ff.load_dynamic_font(path) == OK:
				f = ff
		# собранная игра (.exe): берём импортированную копию
		if f == null and ResourceLoader.exists(path):
			f = load(path)
		if f == null:
			var sf := SystemFont.new()
			sf.font_names = PackedStringArray(["Segoe UI", "Arial", "Noto Sans"])
			f = sf
		_files[name] = f
	return _files[name]


static func _weight(name: String, w: int) -> Font:
	var key := "%s:%d" % [name, w]
	if not _cache.has(key):
		var v := FontVariation.new()
		v.base_font = _file(name)
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w}
		_cache[key] = v
	return _cache[key]


static func body() -> Font:
	return _weight("Nunito.ttf", REGULAR)


static func semibold() -> Font:
	return _weight("Nunito.ttf", SEMIBOLD)


static func bold() -> Font:
	return _weight("Nunito.ttf", BOLD)


## Рукописный. Caveat мельче на вид, поэтому размер для него стоит брать на треть больше.
static func hand() -> Font:
	return _weight("Caveat.ttf", 600)


## Тема экрана: основной шрифт, полужирные кнопки, размер подсказок.
static func theme(size: int = 20) -> Theme:
	var th := Theme.new()
	th.default_font = body()
	th.default_font_size = size
	th.set_font("font", "Button", semibold())
	th.set_font_size("font_size", "TooltipLabel", 19)
	return th
