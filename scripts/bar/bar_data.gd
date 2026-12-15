extends RefCounted
## Константы прототипа бара v3: ингредиенты, книга рецептов, говорящие и их цвета.
## Сами разговоры — в dialogue/<день>.txt (правится без кода, синтаксис — в README_СЦЕНАРИЙ.md).

const INGREDIENTS := ["honey", "zest", "worm"]
const ING_LABEL := {"honey": "Мёд", "zest": "Цедра", "worm": "Полынь"}
const ING_HINT := {"honey": "сладость", "zest": "кислота", "worm": "горечь"}
const ING_COLOR := {"honey": Color("#f0b13a"), "zest": Color("#d8e35a"), "worm": Color("#5fae6b")}
const MAX_PORTION := 4
const ALC_LABEL := "Ржаная"
const ALC_WORDS := ["без алкоголя", "чуть-чуть", "средне", "крепко", "очень крепко"]

## Рецепт = порции мёда, цедры, полыни + лёд + содовая. Крепость наливает игрок; в книге — «как обычно».
const RECIPES := [
	{"id": "fonar", "name": "Фонарь", "taste": [1, 2, 0], "ice": true, "soda": true, "alc": 1,
		"tags": ["лёгкий", "кислый", "с пузырьками"], "desc": "Светлый. Пьют, когда день закончился, а вечер ещё нет."},
	{"id": "bus", "name": "Последний автобус", "taste": [0, 3, 0], "ice": true, "soda": false, "alc": 2,
		"tags": ["кислый", "холодный", "быстрый"], "desc": "Выпивается за пять минут."},
	{"id": "quiet", "name": "Тихий час", "taste": [0, 0, 2], "ice": false, "soda": false, "alc": 3,
		"tags": ["горький", "крепкий", "на вечер"], "desc": "Его не допивают — его досиживают."},
	{"id": "honeyworm", "name": "Медовая полынь", "taste": [2, 0, 1], "ice": false, "soda": false, "alc": 2,
		"tags": ["сладко-горький", "на вечер"], "desc": "Для тех, кто хочет горького, но не признаётся."},
	{"id": "holiday", "name": "Праздник", "taste": [3, 1, 0], "ice": true, "soda": true, "alc": 1,
		"tags": ["сладкий", "праздничный", "с пузырьками"], "desc": "Заказывают, когда есть повод. Или когда его нет."},
	{"id": "monday", "name": "Утро понедельника", "taste": [0, 1, 2], "ice": true, "soda": true, "alc": 0,
		"tags": ["бодрящий", "горький", "без алкоголя"], "desc": "Будит лучше кофе. Говорят."},
	{"id": "blank", "name": "Чистый лист", "taste": [1, 1, 0], "ice": false, "soda": true, "alc": 0,
		"tags": ["мягкий", "лёгкий", "без алкоголя"], "desc": "Ничего лишнего."},
	{"id": "draft", "name": "Сквозняк", "taste": [0, 2, 1], "ice": true, "soda": false, "alc": 2,
		"tags": ["кислый", "горький", "бодрящий"], "desc": "Резкий, как открытое окно в ноябре."},
	{"id": "taxi", "name": "Таксист", "taste": [1, 0, 2], "ice": false, "soda": true, "alc": 0,
		"tags": ["горький", "бодрящий", "без алкоголя"], "desc": "Без алкоголя: для тех, кто за рулём. Один постоянный гость пьёт его пятый год."},
]

## Гости недели: ключ из @гость в сценарии → имя на табличке, цвет, кто на портрете.
## pair — двое за стойкой (два силуэта, цвета говорящих).
const GUESTS := {
	"lev": {"name": "Лев", "color": Color("#ffd27a"), "portrait": "Лев, 52, ночной таксист"},
	"lev_dima": {"name": "Лев и Дима", "color": Color("#ffd27a"), "portrait": "Лев и его сын Дима, 26", "pair": ["Лев", "Дима"]},
	"nina": {"name": "Нина", "color": Color("#ff8fc8"), "portrait": "Нина, 28, рисует вывески"},
	"nina_mom": {"name": "Нина и Тамара", "color": Color("#ff8fc8"), "portrait": "Нина и её мама Тамара, 55", "pair": ["Нина", "Тамара"]},
	"girls": {"name": "Аня и Лёля", "color": Color("#ffb86b"), "portrait": "Аня и Лёля, подруги, ~25", "pair": ["Аня", "Лёля"]},
	"anya": {"name": "Аня", "color": Color("#ffb86b"), "portrait": "Аня, ~25, одна"},
	"emil": {"name": "Эмиль", "color": Color("#9dffb0"), "portrait": "Эмиль, 32, молодой отец"},
	"sonya": {"name": "Соня", "color": Color("#7fe0ff"), "portrait": "Соня, 24, диспетчер скорой"},
	"mark": {"name": "Марк", "color": Color("#ff9a5f"), "portrait": "Марк, 34, курьер на велосипеде"},
	"critic": {"name": "Галина Олеговна", "color": Color("#e6e1ff"), "portrait": "Галина Олеговна, 63, критик"},
}

## Цвет имени говорящего в разговоре.
const SPEAKERS := {
	"Лев": Color("#ffd27a"), "Дима": Color("#c9b27a"), "Нина": Color("#ff8fc8"), "Тамара": Color("#e0a0c0"),
	"Аня": Color("#ffb86b"), "Лёля": Color("#8fd3ff"), "Эмиль": Color("#9dffb0"), "Соня": Color("#7fe0ff"),
	"Марк": Color("#ff9a5f"), "Галина Олеговна": Color("#e6e1ff"),
	"Миса": Color("#c9a0ff"), "Ханна": Color("#ff6f91"), "Алекс": Color("#d9c6ff"), "Зал": Color("#a796c2"),
}

## Персонажи в верхней полосе бара (их фоновые реплики — команда @реплика).
const STATIONS := ["Миса", "Ханна", "Зал"]
const STATION_INFO := {
	"Миса": {"color": Color("#c9a0ff"), "status": "за стойкой, протирает бокалы", "art": "portrait_misa"},
	"Ханна": {"color": Color("#ff6f91"), "status": "у кассы", "art": "portrait_hanna"},
	"Зал": {"color": Color("#a796c2"), "status": "компания у окна", "art": "patrons"},
}

const SLACK := 60
const GUEST_MIN := 50
const BAR_BASE := 35
const PROMISES_MAX := 3
const TIRED_BELOW := 30

## Дни недели: файл сценария, подпись на титуле, запас по умолчанию (в сценарии можно @запас).
const DAYS := [
	{"id": "monday", "name": "Понедельник", "file": "res://scripts/bar/dialogue/monday.txt", "about": "40 минут вместо Ханны. Один гость."},
	{"id": "tuesday", "name": "Вторник", "file": "res://scripts/bar/dialogue/tuesday.txt", "about": "Первая смена. Три гостя."},
	{"id": "thursday", "name": "Четверг", "file": "res://scripts/bar/dialogue/thursday.txt", "about": "Живой вечер, который пошёл не так."},
	{"id": "friday", "name": "Пятница", "file": "res://scripts/bar/dialogue/friday.txt", "about": "Вторничные гости возвращаются."},
	{"id": "saturday", "name": "Суббота", "file": "res://scripts/bar/dialogue/saturday.txt", "about": "Большая ночь до двух. Четыре гостя."},
]
