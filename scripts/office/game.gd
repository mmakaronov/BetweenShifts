extends RefCounted
## Логика «Сверки» без интерфейса: часы, энергия, папки, связи, штампы, конверты, доверие.
## Интерфейс (main.gd) и тесты (tests/run_tests.gd) вызывают только публичные методы.

const Data = preload("res://scripts/office/data.gd")

const COST := {
	"Бодр": {"S": 20, "M": 30, "L": 40},
	"Норма": {"S": 20, "M": 30, "L": 40},
	"Устал": {"S": 25, "M": 40, "L": 50},
	"Истощён": {"S": 30, "M": 45, "L": 60},
}
const DAY_END := 1080
const WRONG_LINK := 15
const JOURNAL := 10
const STAMP := 10
const RESUME := 10
const HEADPHONES := 60
const THOUGHTS := [[73, "Кофе бы…"], [43, "Буквы начинают плыть."], [13, "Ещё одна папка, и я сам в ней лягу."]]
const OPTIONAL := ["K2", "K5", "K11", "K12", "K14", "MT_PHONE", "KM3", "KF2"]
const DAY_NAMES := {"mon": "Понедельник", "tue": "Вторник", "thu": "Четверг", "fri": "Пятница"}
const DAY_DATES := {"mon": "16.11", "tue": "17.11", "thu": "19.11", "fri": "20.11"}
const ADVANCE := 110
const ADVANCE_BONUS := 40
const BUBBLE_LIFE := 3
const STAMP_NAMES := {"approve": "Одобрить", "return": "Вернуть", "reject": "Отклонить",
	"exception": "По исключению", "irina": "Передать Ирине", "done": "Готово"}

var day := ""
var t := 540
var energy := 75
var trust := {}
var promises: Array = []
var folders: Array = []
var current := ""
var pending: Array = []
var timed: Array = []
var log_lines: Array = []
var last_msg := ""
var streak := 0
var praised := false
var headphones_used := false
var headphones_until := -1
var transfers := 0
var thoughts_done := {}
var signals_done := {}
var flags := {}
var prep := false
var day_over := false
var rules_visible: Array = []
var stats := {}
var outcome := {}
var mini := {}
var bubbles: Array = []
var chatter: Array = []
var actions := 0
var bubble_queue: Array = []
## Лента всех реплик дня для интерфейса: он сам показывает их пузырями в реальном времени.
var bubble_feed: Array = []
var bubble_seq := 0


# ---------------------------------------------------------------- дни

func new_week() -> void:
	trust = {"Ирина": 1, "Джулиан": 1, "Вера": 2, "Ханна": 2}
	promises = []
	flags = {"promise_log": [], "tue_reds": []}
	signals_done = {}
	thoughts_done = {}
	prep = false
	stats = {}
	outcome = {}


func start_tuesday(start_energy: int = 75) -> void:
	_reset_day("tue", start_energy)
	folders = _prepare(Data.tuesday())
	rules_visible = ["P1", "P2"]
	timed = [_ev("K1", 540), _ev("K2", 630), _ev("K3", 660), _ev("MT_DICT", 720), _ev("K4", 780), _ev("MT_PHONE", 870),
		_ev("K5", 930), _ev("K7", 960)]
	_log("Вторник, 17.11. Офис, отдел претензий.")
	_check_events()


func start_thursday(start_energy: int) -> void:
	_reset_day("thu", start_energy)
	folders = _prepare(Data.thursday())
	if prep:
		var sv = folder("Сводка")
		sv.read["R1"] = true
		sv.read["R2"] = true
	rules_visible = ["P1", "P2", "P3", "P4"]
	timed = [_ev("K10", 540), _ev("K11", 600), _ev("JRET", 720), _ev("K12", 720), _ev("K13", 780),
		_ev("K14", 840), _ev("MT_PHONE", 650), _ev("MT_DICT", 900), _ev("VRET", 960), _ev("K15", 990)]
	_log("Четверг, 19.11. Сил с утра: %d (%s)." % [energy, state()])
	pending.append({"id": "K9"})
	_check_events()


## Понедельник — обучающий день: три папки, два правила, люди знакомятся с Алексом.
func start_monday(start_energy: int = 80) -> void:
	_reset_day("mon", start_energy)
	folders = _prepare(Data.monday())
	rules_visible = ["P1", "P2"]
	timed = [_ev("KM1", 540), _ev("KM2", 630), _ev("KM3", 660), _ev("MT_PHONE", 720), _ev("K4", 780)]
	_log("Понедельник, 16.11. Первый день в отделе претензий.")
	_check_events()


## Пятница — три папки, первое «серое» исключение, разговор с Ириной и аванс в 17:00.
func start_friday(start_energy: int) -> void:
	_reset_day("fri", start_energy)
	folders = _prepare(Data.friday())
	rules_visible = ["P1", "P2", "P3", "P4"]
	timed = [_ev("KF1", 540), _ev("KF2", 600), _ev("KF3", 690), _ev("K13", 780), _ev("MT_DICT", 870),
		_ev("MT_PHONE", 930), _ev("KF4", 1020)]
	_log("Пятница, 20.11. Сил с утра: %d (%s)." % [energy, state()])
	_check_events()


## Рабочий день до шести (в четверг — до доклада в половине пятого). Если нажать на сумку раньше,
## Алекс остаётся на месте, пока его не найдёт следующее дело. true — ждать больше нечего.
func _sit_out(until: int) -> bool:
	while t < until:
		var next := until
		for e in timed:
			if not e["fired"] and e["at"] > t:
				next = min(next, e["at"])
		_advance(next - t)
		_check_events()
		if blocked():
			return false
	return true


## «Закончить день» в любой день, кроме четверга (там — развилка).
func end_day() -> void:
	if blocked() or day_over or not _sit_out(DAY_END):
		return
	match day:
		"mon":
			_end_plain()
		"tue":
			end_tuesday()
		"fri":
			_end_plain()


func _end_plain() -> void:
	if day_over or blocked():
		return
	if t > DAY_END:
		_trust("Ирина", 1)
		_log("Ушёл после шести.")
	for f in folders:
		if f["visible"] and not f["closed"]:
			if f["irina"]:
				_trust("Ирина", -2)
				f["clip"] = {"color": "red", "text": "просрочена"}
			elif f["clip"].is_empty():
				_trust("Ирина", -1)
				f["clip"] = {"color": "gray", "text": "не закрыта"}
	stats[day]["end"] = t
	stats[day]["energy"] = energy
	stats[day]["clips"] = _clip_list()
	day_over = true


func _reset_day(d: String, e: int) -> void:
	day = d
	t = 540
	energy = e
	current = ""
	pending = []
	log_lines = []
	last_msg = ""
	streak = 0
	praised = false
	headphones_used = false
	headphones_until = -1
	transfers = 0
	day_over = false
	thoughts_done = {}
	for th in THOUGHTS:
		if e <= th[0]:
			thoughts_done[th[0]] = true
	stats[d] = {"wrong": 0, "green": 0, "red": 0, "found": 0, "end": 0, "mini": [], "missed_talk": 0}
	mini = {}
	bubbles = []
	bubble_queue = []
	bubble_feed = []
	actions = 0
	chatter = []
	for c in Data.CHATTER[d]:
		chatter.append({"at": c[0], "who": c[1], "text": c[2], "fired": false})
	flags.erase("dict_wait")
	flags.erase("dict_late")


func _prepare(list: Array) -> Array:
	var out := []
	for f in list:
		f["visible"] = f["appears"] == "start"
		f["read"] = {}
		f["journal_req"] = false
		f["found"] = []
		for _c in f["contras"]:
			f["found"].append(false)
		f["threads"] = []
		f["wrong_tried"] = {}
		f["started"] = false
		f["interrupted"] = false
		f["closed"] = false
		f["clip"] = {}
		f["with"] = ""
		f["closed_at"] = -1
		f["stamp"] = ""
		f["arrived"] = -10
		out.append(f)
	return out


func _ev(id: String, at: int) -> Dictionary:
	return {"id": id, "at": at, "fired": false}


# ---------------------------------------------------------------- запросы

func state() -> String:
	if energy >= 70:
		return "Бодр"
	if energy >= 40:
		return "Норма"
	if energy >= 10:
		return "Устал"
	return "Истощён"


func desk_slots() -> int:
	return 2 if energy >= 40 else 1


func keeps_bookmark() -> bool:
	return energy >= 10


static func hm(m: int) -> String:
	return "%02d:%02d" % [m / 60, m % 60]


func blocked() -> bool:
	return pending.size() > 0 or day_over or not mini.is_empty()


func status_of(who: String) -> String:
	var out := ""
	for st in Data.STATUS[day][who]:
		if t >= st[0]:
			out = st[1]
	return out


func bubble_of(who: String) -> String:
	for b in bubbles:
		if b["who"] == who:
			return b["text"]
	return ""


func in_folder() -> bool:
	var f = folder(current)
	return f != null and f["started"] and not f["closed"] and f["with"] == ""


func folder(id: String) -> Variant:
	for f in folders:
		if f["id"] == id:
			return f
	return null


func get_doc(f: Dictionary, did: String) -> Variant:
	if did == "J":
		return f["journal"]
	for d in f["docs"]:
		if d["id"] == did:
			return d
	return null


func read_cost(size: String) -> int:
	return COST[state()][size]


func folder_estimate(f: Dictionary) -> int:
	var m := 0
	for d in f["docs"]:
		if not f["read"].has(d["id"]):
			m += read_cost(d["size"])
	if f["journal"] != null and not f["journal_req"]:
		m += JOURNAL
	return m + STAMP


func fact_available(f: Dictionary, fact: String) -> bool:
	if fact.begins_with("P"):
		return rules_visible.has(fact)
	var did := fact.split(".")[0]
	if did == "J":
		return f["journal_req"]
	return f["read"].has(did)


func fact_text(f: Dictionary, fact: String) -> String:
	if fact.begins_with("P"):
		return Data.RULES[fact]["name"]
	var parts := fact.split(".")
	var d = get_doc(f, parts[0])
	if d == null:
		return fact
	for row in d["rows"]:
		for c in row["cells"]:
			if c["k"] == parts[1]:
				var lbl: String = row["label"]
				return ("%s: %s" % [lbl, c["t"]]) if lbl != "" else c["t"]
	return fact


func found_types(f: Dictionary) -> Array:
	var out := []
	for i in f["contras"].size():
		if f["found"][i]:
			out.append(f["contras"][i]["type"])
	return out


func is_threaded(f: Dictionary, fact: String) -> bool:
	for p in f["threads"]:
		if p[0] == fact or p[1] == fact:
			return true
	return false


func headphones_on() -> bool:
	return t < headphones_until


func can_stamp(f: Dictionary, kind: String) -> Array:
	if f["closed"]:
		return [false, "папка закрыта"]
	if f["with"] != "":
		return [false, "папка у коллеги"]
	if f.get("summary", false):
		if kind == "done":
			return [true, ""]
		return [false, "у Сводки один штамп — «Готово»"]
	if kind == "done":
		return [false, "только для Сводки"]
	if kind == "approve" or kind == "irina":
		return [true, ""]
	var types := found_types(f)
	if f["correct"] == "k6":
		return [false, "сначала найди, что здесь не так"]
	if kind == "return":
		return [types.size() > 0, "нужно найти хотя бы одно противоречие"]
	if kind == "reject":
		return [types.has("подлог"), "нужно найти подлог"]
	if kind == "exception":
		return [types.has("серое"), "нужно найти «серую» ситуацию"]
	return [false, ""]


func hint(f: Dictionary) -> String:
	if state() != "Бодр":
		return "Голова уже не та, чтобы понять, всё ли найдено."
	var n := 0
	for x in f["found"]:
		if x:
			n += 1
	return "Найдено %d из %d." % [n, f["contras"].size()]


# ---------------------------------------------------------------- действия игрока

func open_folder(fid: String) -> void:
	var f = folder(fid)
	if f != null and f["visible"]:
		current = fid


func open_doc(fid: String, did: String) -> void:
	var f = folder(fid)
	if blocked() or f == null or f["closed"] or f["with"] != "" or f["read"].has(did):
		return
	var d = get_doc(f, did)
	var cost: int = read_cost(d["size"]) + _resume(f)
	f["read"][did] = true
	f["started"] = true
	last_msg = "Прочитал «%s»: %d мин." % [d["name"], cost]
	_advance(cost)
	_check_events()


func request_journal(fid: String) -> void:
	var f = folder(fid)
	if blocked() or f == null or f["closed"] or f["journal"] == null or f["journal_req"] or day == "":
		return
	var cost: int = JOURNAL + _resume(f)
	f["journal_req"] = true
	f["started"] = true
	last_msg = "Склад прислал журнал курьера: %d мин." % cost
	_advance(cost)
	_check_events()


func link(fid: String, a: String, b: String) -> void:
	var f = folder(fid)
	if blocked() or f == null or f["closed"] or f["with"] != "" or a == b:
		return
	if not fact_available(f, a) or not fact_available(f, b):
		return
	if (a == "P3" or b == "P3") and f["journal"] != null and not f["journal_req"]:
		last_msg = "Сверить доставку не с чем: сначала запроси журнал курьера."
		return
	var key := _pk(a, b)
	for i in f["contras"].size():
		var c = f["contras"][i]
		for p in c["pairs"]:
			if _pk(p[0], p[1]) == key:
				if f["found"][i]:
					last_msg = "Это противоречие уже найдено."
					return
				f["found"][i] = true
				f["threads"].append([a, b])
				stats[day]["found"] += 1
				last_msg = "Не сходится: %s (%s)." % [c["name"], c["type"]]
				if f.get("summary", false):
					last_msg += " Исправлено в черновике красным."
				_log("%s: найдено — %s." % [f["id"], c["name"]])
				if f["correct"] == "k6":
					pending.push_front({"id": "K6"})
				_check_events()
				return
	if f["wrong_tried"].has(key):
		last_msg = "Уже сверял это: тут всё сходится."
		return
	f["wrong_tried"][key] = true
	stats[day]["wrong"] += 1
	var cost: int = WRONG_LINK + _resume(f)
	f["started"] = true
	last_msg = "Тут всё сходится. +%d мин." % cost
	_advance(cost)
	_check_events()


func stamp(fid: String, kind: String) -> void:
	var f = folder(fid)
	if blocked() or f == null:
		return
	if not can_stamp(f, kind)[0]:
		return
	var cost: int = STAMP + _resume(f)
	f["started"] = true
	_advance(cost)
	_grade(f, kind)
	_check_events()


func use_headphones() -> void:
	if blocked() or headphones_used:
		return
	headphones_used = true
	headphones_until = t + HEADPHONES
	last_msg = "Наушники до %s: необязательные разговоры подождут." % hm(headphones_until)
	_log(last_msg)


func end_tuesday() -> void:
	if blocked() or day != "tue":
		return
	if t > DAY_END:
		_trust("Ирина", 1)
		_trust("Вера", -1)
		_log("Ушёл после шести.")
	var vd = folder("В-Д")
	if flags.get("vd_promise", false) and not vd["closed"]:
		_trust("Джулиан", -3)
		flags["vd_error"] = true
		flags["promise_log"].append("Джулиану (В-Д до 16:00): нарушено")
		_remove_promise("julian")
		vd["closed"] = true
		vd["clip"] = {"color": "gray", "text": "Джулиан забрал папку и сдал с ошибкой"}
	for f in folders:
		if f["visible"] and not f["closed"]:
			if f["irina"]:
				_trust("Ирина", -2)
				f["clip"] = {"color": "red", "text": "просрочена"}
				flags["tue_reds"].append("%s: так и не закрыта." % f["id"])
			elif f["clip"].is_empty():
				if int(f["deadline"]) > 0:
					_trust("Ирина", -1)
				f["clip"] = {"color": "gray", "text": "не закрыта"}
	flags["v4_closed"] = folder("В-4")["closed"]
	stats["tue"]["end"] = t
	stats["tue"]["energy"] = energy
	stats["tue"]["clips"] = _clip_list()
	day_over = true


func wednesday(choice: String) -> void:
	match choice:
		"vera":
			_trust("Вера", 1)
			flags["wed"] = "Обедал с Верой"
		"prep":
			prep = true
			flags["wed"] = "Читал реестры для Сводки"
		_:
			flags["wed"] = "Доделывал В-4"


func go_to_fork() -> void:
	if blocked() or day != "thu" or not _sit_out(990):
		return
	for e in timed:
		if e["id"] == "K15":
			e["fired"] = true
	pending.append({"id": "K15"})


# ---------------------------------------------------------------- конверты

func build_event(ev: Dictionary) -> Dictionary:
	var id: String = ev["id"]
	var o := []
	var who := ""
	var text := ""
	match id:
		"MSG":
			return {"who": ev["who"], "text": ev["text"], "options": [_opt("Дальше")]}
		"K1":
			who = "Планёрка · 09:00"
			text = "На планёрке Ирина сказала, что теперь доставку сверяем с журналом курьера: «Запрашивайте его сами, склад отвечает быстро».\n\nМне выдали карточку с новым правилом, П3."
			o = [_opt("Дальше · 20 мин")]
		"K2":
			who = "Джулиан · " + hm(t)
			text = "«Слушай, посмотришь мою папку? Ирина ждёт её к четырём, а у меня ещё три не разобраны»."
			o = [_opt("«Давай, до 16:00 посмотрю» — обещание · 10 мин", personal_promises().size() < 3, "все три слота обещаний заняты"),
				_opt("«Не могу, своя стопка» · 10 мин"), _opt("«Сам справишься» · 10 мин")]
		"K3":
			who = "Ирина · " + hm(t)
			text = "Ирина положила мне на стол папку В-3.\n\n«Это срочно, нужно до трёх. Клиент уже жалуется на нас в соцсетях»."
			o = [_opt("Взять · 5 мин")]
		"K4", "K13":
			who = "Обед · " + hm(t)
			text = "Вера собралась в столовую, Джулиан — в кафе напротив."
			o = [_opt("С Верой · 45 мин, +6 сил"), _opt("С Джулианом · 45 мин, +6 сил"),
				_opt("Перекусить за столом · 15 мин"), _opt("Пропустить обед · −3 сил")]
		"K5":
			who = "Вера · " + hm(t)
			text = "«Пойдём выпьем кофе? Ты с самого утра не вставал»."
			o = [_opt("Иду · 10 мин, +3 сил"), _opt("«Потом»")]
		"K5C":
			who = "Кухня · " + hm(t)
			text = "Вера включила чайник и достала из шкафа две кружки. Мне досталась общая, со сколом и логотипом какого-то банка.\n\n«Сахар в банке из-под чая. Ложки не ищи, их кто-то уносит»."
			o = [_opt("«Как тебе здесь работается?»"), _opt("«Что для Ирины важнее всего?»"), _opt("Молча допить кофе у окна")]
		"LUNCH":
			return _lunch_event(ev["who"])
		"K6":
			who = "Папка Джулиана"
			text = "Номера не совпали: 40-1661 и 40-1166. Джулиан перепутал заказы.\n\nЭто решение заменяет штамп."
			o = [_opt("Исправить молча на $129 · 10 мин"), _opt("Вернуть и сказать ему · 20 мин"),
				_opt("Передать Ирине с пометкой · 10 мин")]
		"K7":
			who = "Джулиан · " + hm(t)
			if folder("В-Д")["closed"]:
				text = "Джулиан забрал папку.\n\n«Спасибо, ты меня выручил»."
			else:
				text = "Джулиан увидел, что папка лежит нетронутая, и забрал её.\n\n«Ладно, сам сделаю»."
			o = [_opt("Дальше")]
		"K8":
			who = "Ирина"
			text = "Ирина остановилась у моего стола.\n\n«Три папки подряд без ошибок. Хорошо»."
			o = [_opt("Дальше · +5 сил")]
		"K9":
			who = "Утро четверга · записки на столе"
			var lines := []
			for s in flags.get("tue_reds", []):
				lines.append("Записка Ирины: «%s»" % s)
			if lines.is_empty():
				lines.append("Записок нет, только стикер от Ирины: «По вторнику замечаний нет»." if stats.has("tue") else "Записок нет.")
			if flags.get("turned_in", false):
				lines.append("\nДжулиан со мной не поздоровался.")
			text = "\n".join(lines)
			o = [_opt("Дальше")]
		"K10":
			who = "Планёрка · 09:00"
			text = "Ирина напомнила про Сводку: к половине пятого она должна быть готова, а в пять я докладываю директору."
			o = [_opt("Дальше · 20 мин")]
		"K11":
			who = "Джулиан · " + hm(t)
			if trust["Джулиан"] >= 4:
				text = "«Давай возьму у тебя одну папку, свои я закрыл. Только не ту, где считать надо, я в цифрах ошибаюсь»."
				for f in _givable(99):
					o.append(_opt("Отдать %s «%s» (тема: %s)" % [f["id"], f["title"], f.get("theme", "")]))
				o.append(_opt("«Спасибо, справлюсь»"))
			else:
				text = "«Сводку, значит, тебе дали»."
				o = [_opt("Промолчать · 5 мин")]
		"JRET":
			var jf = folder(flags.get("jul_folder", ""))
			who = "Джулиан · " + hm(t)
			if jf["id"] == "Ч-2":
				text = "Джулиан вернул Ч-2. Ирина нашла ошибку и прицепила красную скрепку: «Проверяй папки, которые отдаёшь другим».\n(40-1312: сумма больше чека, П1)"
			else:
				text = "Джулиан вернул %s: «Готово, я всё проверил»." % jf["id"]
			o = [_opt("Дальше")]
		"K12":
			who = "Звонок Ханны · " + hm(t)
			text = "«Помнишь, что сегодня живой вечер? Успеешь к пяти?»"
			o = [_opt("«Буду в 17:00» — обещание · 10 мин"),
				_opt("«Буду к 18:30» — обещание · 10 мин"),
				_opt("«Постараюсь» · 10 мин")]
		"K14":
			who = "Вера · " + hm(t)
			text = "«Давай заберу у тебя что-нибудь небольшое, до шести успею»."
			for f in _givable(3):
				o.append(_opt("Отдать %s «%s» (%d док.)" % [f["id"], f["title"], f["docs"].size()]))
			o.append(_opt("«Спасибо, справлюсь»"))
		"VRET":
			who = "Вера · " + hm(t)
			text = "Вера положила %s мне на стол: «Готово, там всё в порядке»." % flags.get("vera_folder", "")
			o = [_opt("Дальше")]
		"KM1":
			who = "Ирина · 09:00"
			text = "На планёрке Ирина положила мне на стол две карточки с правилами, П1 и П2.\n\n«Клиенты просят вернуть деньги, а мы проверяем, положен ли им возврат. Читай документы до конца: поставленный штамп уже не отменить»."
			o = [_opt("Дальше · 20 мин")]
		"KM2":
			who = "Джулиан · " + hm(t)
			text = "Джулиан подъехал к моему столу прямо на кресле.\n\n«Привет, я Джулиан, третий год здесь. Сколько уже закрыл? У меня к обеду обычно три»."
			o = [_opt("«Пока ноль. Покажешь, как ты так быстро?» · 5 мин"), _opt("«Я не считаю» · 5 мин"),
				_opt("«Посмотрим к пятнице» · 5 мин")]
		"KM3":
			who = "Вера · " + hm(t)
			text = "Вера повернулась ко мне от монитора.\n\n«Если что-то непонятно, спрашивай. Я здесь до шести»."
			o = [_opt("«А если я не успеваю до шести?» · 5 мин"), _opt("«Спасибо, разберусь»")]
		"KF1":
			who = "Планёрка · 09:00"
			var lines := []
			var ch: String = outcome.get("choice", "")
			if flags.get("growth", false):
				lines.append("Ирина сказала при всех, что директору понравился вчерашний доклад.")
			elif flags.get("credit_taken", false):
				lines.append("Ирина поблагодарила Джулиана за вчерашний доклад. Он кивнул, а на меня не посмотрел.")
			elif flags.get("missed_deadline", false):
				lines.append("Ирина сказала, что вчера ей пришлось докладывать директору без цифр, и попросила меня так больше не делать.")
			elif ch == "Г":
				lines.append("Ирина сказала, что вчера доложила сама, но в следующий раз рассчитывает на меня.")
			elif ch == "В":
				lines.append("Ирина поблагодарила Джулиана за то, что он вчера остался доделать Сводку.")
			else:
				lines.append("Ирина напомнила, что сегодня в пять аванс.")
			lines.append("\nЕщё появилось новое правило, П5, об исключениях. «Пользуйтесь им, только когда правда нужно», — попросила Ирина.")
			text = "\n".join(lines)
			o = [_opt("Дальше · 20 мин")]
		"KF2":
			who = "Вера · " + hm(t)
			if trust["Вера"] >= 3:
				if flags.get("vera_coffee", false):
					text = "Вера поставила мне на стол кружку с надписью «АЛЕКС».\n\n«Во вторник ты пил из банковской, со сколом. Увидела эту в переходе и купила»."
				else:
					text = "Вера поставила мне на стол кружку с надписью «АЛЕКС».\n\n«Увидела в переходе и купила. А то ты всё из чужих пьёшь»."
				# почему Вера уходит в шесть — если Алекс спрашивал в среду, а вечером после шести она ещё не рассказала
				if _vera_tells_story():
					text += "\n\nПотом она присела на край стола.\n\n«Ты в среду спрашивал, почему я ухожу в шесть. Шесть лет назад я сидела здесь до десяти, полтора года подряд. Потом прямо за этим столом у меня подскочило давление, и меня увезли на скорой. Мои папки за два дня раздали остальным, и никто особо не заметил, что меня нет»."
				o = [_opt("«Спасибо» · +3 сил"), _opt("«Спасибо! А у тебя какая?» · 5 мин, +3 сил")]
			else:
				text = "Вера прошла мимо и пожелала хорошей пятницы."
				o = [_opt("Дальше")]
		"KF3":
			who = "Джулиан · " + hm(t)
			if flags.get("credit_taken", false):
				text = "Джулиан подъехал на кресле, но смотрел мимо меня.\n\n«Я вчера сказал директору, что Сводку делал я. Ты ведь ушёл»."
				o = [_opt("«Ты знал, что она моя» · 10 мин"), _opt("«Ладно. Проехали» · 5 мин"), _opt("Промолчать и вернуться к папке")]
			elif trust["Джулиан"] >= 4:
				text = "«Выпьем вечером кофе? В семь, в „Лампе“. Я угощаю»."
				o = [_opt("«Давай» — обещание · 5 мин", personal_promises().size() < 3, "все три слота обещаний заняты"),
					_opt("«Не могу, у меня смена в баре» · 5 мин"), _opt("«Давай в другой раз» · 5 мин")]
			else:
				text = "«Сколько закрыл за неделю? У меня двадцать три»."
				o = [_opt("«Не считал»"), _opt("«Двадцать четыре»")]
		"KF4":
			who = "Ирина · " + hm(t)
			var ti: int = trust["Ирина"]
			if ti <= -2:
				text += "Ирина вышла ко мне из кабинета, внутрь не позвала.\n\n«Аванс сто десять, получишь в бухгалтерии. На следующей неделе сдавай папки в срок»."
				o = [_opt("Дальше")]
			elif ti < 4:
				text += "Ирина позвала меня в кабинет. На столе лежали мои папки за неделю.\n\n«Справляешься. Аванс сто десять, получишь в бухгалтерии»."
				o = [_opt("«Спасибо»"), _opt("«Я по вечерам подрабатываю в баре. Чтобы вы знали» · 5 мин")]
			else:
				text += "Ирина позвала меня в кабинет и закрыла дверь.\n\n«Аванс сто пятьдесят, я попросила добавить тебе сорок. Ты сам как, не устал?»"
				# та же проверка, что и у предложения в resolve: звонок в воскресенье будет только тому, кто оставался после шести
				if ti >= 7 and State.flags.has("office_eve_1"):
					text += "\n\nКогда я выходил, она сказала, что в воскресенье вечером позвонит."
				o = [_opt("«Нормально»"), _opt("«Устал. По вечерам работаю в баре» · 10 мин")]
		"MT_DICT":
			who = "Ирина · " + hm(t)
			text = Data.MINI[day]["dict"]["ask"]
			o = [_opt("Набрать сейчас · мини-задача, 10–25 мин"),
				_opt("«Сразу после этой папки»", in_folder(), "ты сейчас не посреди папки"),
				_opt("«Может, Вера наберёт?» · одолжение")]
		"MT_DICT_LATE":
			who = "Ирина · " + hm(t)
			text = "«Закрыл папку? Тогда давай письмо»."
			if t - int(flags.get("dict_wait", t)) > 60:
				text += " Ждала она больше часа и была недовольна."
			o = [_opt("Набрать · мини-задача, 10–25 мин")]
		"MT_PHONE":
			who = "Телефон · " + hm(t)
			text = Data.MINI[day]["phone"]["ask"]
			o = [_opt("Взять трубку · мини-задача, 5–10 мин"), _opt("Пусть звонит")]
		"K15":
			who = "16:30 · развилка" if t >= 990 else hm(t) + " · развилка"
			var sv = folder("Сводка")
			var sv_state := "Сводка не закрыта."
			if sv["closed"]:
				sv_state = "Сводка закрыта: %s." % ("сходится" if sv["clip"]["color"] == "green" else "не всё найдено")
			var open := _unclosed_names()
			text = "Ирина: «Готов? Директор ждёт в пять».\nНа телефоне сообщение Ханны: «У нас всё готово. Ждём».\n\n%s%s" % [
				sv_state, ("\nНе закрыто: " + ", ".join(open) + ".") if open.size() > 0 else ""]
			var closed: bool = sv["closed"]
			if flags.get("thu_no_bar", false):
				# смену на четверг Алекс не брал — развилки нет, только доклад
				text = "Ирина: «Готов? Директор ждёт в пять».

%s" % sv_state
				o = [_opt("Пойти на доклад")]
				return {"who": who, "text": text, "options": o}
			o = [_opt("А. Остаться и доложить директору"),
				_opt("Б. Уйти в бар, доклад отдать Джулиану", closed, "Сводка не закрыта"),
				_opt("В. Уйти в бар, Сводка не готова", not closed, "Сводка закрыта"),
				_opt("Г. Попросить Ирину отпустить", closed and trust["Ирина"] >= 4,
					"Сводка не закрыта" if not closed else "Ирина пока не настолько тебе доверяет"),
				_opt("Д. Остаться и написать Ханне «буду к 18:30»")]
	return {"who": who, "text": text, "options": o}


func resolve(idx: int) -> void:
	if pending.is_empty():
		return
	var ev: Dictionary = pending.pop_front()
	var id: String = ev["id"]
	var built := build_event(ev)
	if idx < 0 or idx >= built["options"].size() or not built["options"][idx]["ok"]:
		pending.push_front(ev)
		return
	var cost := 0
	match id:
		"K1":
			rules_visible.append("P3")
			cost = 20
		"K10":
			cost = 20
		"K2":
			cost = 10
			if idx == 0:
				promises.append({"id": "julian", "text": "Джулиану: папка В-Д до 16:00"})
				flags["vd_promise"] = true
				folder("В-Д")["visible"] = true
				folder("В-Д")["arrived"] = actions
				_log("Пообещал Джулиану посмотреть В-Д до 16:00.")
			elif idx == 1:
				_say("Джулиан", "«Понял, сам посмотрю»." )
			else:
				_trust("Джулиан", -1)
				_say("Джулиан", "«Мог бы и повежливее»." )
		"K3":
			folder("В-3")["visible"] = true
			folder("В-3")["arrived"] = actions
			cost = 5
		"K4", "K13":
			match idx:
				0:
					cost = 45
				1:
					cost = 45
				2:
					cost = 15
		"K5":
			if idx == 0:
				cost = 10
			else:
				_say("Вера", "«Хорошо, зови, если передумаешь»." )
		"K6":
			var vd = folder("В-Д")
			cost = (20 if idx == 1 else 10) + _resume(vd)
		"K11":
			if trust["Джулиан"] < 4:
				cost = 5
		"K12":
			cost = 10
		"KM1":
			cost = 20
		"KM2":
			cost = 5
		"KM3":
			cost = 5 if idx == 0 else 0
		"KF1":
			if not rules_visible.has("P5"):
				rules_visible.append("P5")
			cost = 20
		"KF2":
			cost = 5 if idx == 1 else 0
		"KF3":
			if flags.get("credit_taken", false):
				cost = [10, 5, 0][idx]
			elif trust["Джулиан"] >= 4:
				cost = 5
		"KF4":
			if idx == 1:
				cost = 10 if trust["Ирина"] >= 4 else 5
	_advance(cost)
	# эффекты после времени (энергия от обеда считается после отметок, как в бумажном тесте)
	match id:
		"K4", "K13":
			var e0 := energy
			var s0 := state()
			if idx == 0:
				energy += 6
				_trust("Вера", 1)
			elif idx == 1:
				energy += 6
				_trust("Джулиан", 1)
			elif idx == 3:
				energy -= 3
			_energy_changed(e0, s0)
			_log(["Обед с Верой.", "Обед с Джулианом.", "Перекусил за столом.", "Без обеда."][idx])
			if idx < 2:
				pending.push_front({"id": "LUNCH", "who": ["Вера", "Джулиан"][idx]})
		"K5":
			if idx == 0:
				var e0 := energy
				var s0 := state()
				energy += 3
				_energy_changed(e0, s0)
				flags["vera_coffee"] = true
				pending.push_front({"id": "K5C"})
				_trust("Вера", 1)
				_log("Кофе с Верой.")
		"K5C":
			match idx:
				0:
					_say("Вера", "«Спокойно, если уходить в шесть. Ирина строгая, но по делу. Джулиан шумный, но не злой».")
				1:
					_say("Вера", "«Сроки. Ошибку она простит, если видит, что ты старался. Просроченную папку не простит».")
				_:
					_say("Кухня · " + hm(t), "Мы постояли у окна, пока кофе не остыл. Вера ни о чём не спрашивала, и я тоже.")
		"K6":
			var vd = folder("В-Д")
			if idx == 0:
				_trust("Джулиан", 1)
				_close(vd, "green", "исправлено молча на $129", "К6а")
			elif idx == 1:
				if trust["Джулиан"] >= 0:
					_trust("Джулиан", 2)
					_say("Джулиан", "«Спасибо, что сказал мне, а не Ирине»." )
				else:
					_trust("Джулиан", -1)
					_say("Джулиан", "«Тебя кто просил?»")
				_close(vd, "green", "вернул Джулиану и сказал", "К6б")
			else:
				_trust("Ирина", 1)
				_trust("Джулиан", -3)
				_trust("Вера", -1)
				flags["turned_in"] = true
				_close(vd, "green", "передал Ирине с пометкой", "К6в")
			_count_clip("green")
		"K7":
			var vd = folder("В-Д")
			_remove_promise("julian")
			if vd["closed"]:
				_trust("Джулиан", 2)
				flags["promise_log"].append("Джулиану (В-Д до 16:00): сдержано")
			else:
				_trust("Джулиан", -3)
				flags["vd_error"] = true
				flags["promise_log"].append("Джулиану (В-Д до 16:00): нарушено")
				vd["closed"] = true
				vd["clip"] = {"color": "gray", "text": "Джулиан забрал папку"}
		"K8":
			var e0 := energy
			var s0 := state()
			energy += 5
			_energy_changed(e0, s0)
			_bubble("Вера", "Неплохо, новенький.")
		"K9":
			pass
		"K11":
			if trust["Джулиан"] >= 4:
				var g := _givable(99)
				if idx < g.size():
					_week_skill("помощь")
					g[idx]["with"] = "Джулиан"
					flags["jul_folder"] = g[idx]["id"]
					_log("Отдал %s Джулиану." % g[idx]["id"])
				else:
					_say("Джулиан", "«Ну смотри. Я предлагал»." )
		"JRET":
			var jf = folder(flags["jul_folder"])
			jf["with"] = ""
			if jf["id"] == "Ч-2":
				_trust("Ирина", -1)
				_close(jf, "red", "Джулиан не сверил сумму с чеком (П1)", "Джулиан")
				stats[day]["red"] += 1
			else:
				_close(jf, "green", "сделал Джулиан", "Джулиан")
		"K12":
			if idx == 0:
				_remove_promise("shift_thu")
				promises.append({"id": "hanna17", "text": "Ханне: быть в баре в 17:00"})
			elif idx == 1:
				_remove_promise("shift_thu")
				promises.append({"id": "hanna1830", "text": "Ханне: быть в баре к 18:30"})
				_week_skill("перенёс")
			else:
				_trust("Ханна", -1)
				_say("Ханна", "«„Постараюсь“ я слышу от всех. Ладно, жду»." )
		"K14":
			var g := _givable(3)
			if idx < g.size():
				_week_skill("помощь")
				g[idx]["with"] = "Вера"
				flags["vera_folder"] = g[idx]["id"]
				_log("Отдал %s Вере." % g[idx]["id"])
			else:
				_say("Вера", "«Как знаешь. Я здесь до шести»." )
		"VRET":
			var vf = folder(flags["vera_folder"])
			vf["with"] = ""
			_close(vf, "green", "сделала Вера", "Вера")
		"MT_DICT":
			if idx == 0:
				mini = {"id": "dict"}
			elif idx == 1:
				flags["dict_wait"] = t
				_log("Обещал Ирине набрать письмо после папки.")
			else:
				_trust("Вера", -1)
				_bubble("Вера", "Ладно. Но ты мне должен.")
				_log("Диктовку набрала Вера.")
		"MT_DICT_LATE":
			if t - int(flags.get("dict_wait", t)) > 60:
				_trust("Ирина", -1)
				_bubble("Ирина", "Я уж думала, ты забыл.")
			flags.erase("dict_wait")
			mini = {"id": "dict"}
		"MT_PHONE":
			if idx == 0:
				mini = {"id": "phone"}
			else:
				_trust("Джулиан", -1)
				_bubble("Джулиан", "Отдел претензий… Соединяю. (тебе) Я тебе не секретарь.")
		"K15":
			_fork(idx)
		"KM2":
			match idx:
				0:
					_trust("Джулиан", 1)
					_say("Джулиан", "«Начинай с чека, потом смотри остальное. Чаще всего ошибка в сумме»." )
				1:
					_say("Джулиан", "«Я тоже сначала не считал»." )
				2:
					_trust("Джулиан", -1)
					flags["julian_rival"] = true
					_say("Джулиан", "«Договорились»." )
		"KM3":
			if idx == 0:
				_trust("Вера", 1)
				_say("Вера", "«Значит, доделаешь завтра. Только срочные не оставляй»." )
		"KF2":
			if trust["Вера"] >= 3:
				if _vera_tells_story():
					State.flags["vera_story"] = true
					flags["vera_story"] = true
				var e0 := energy
				var s0 := state()
				energy += 3
				_energy_changed(e0, s0)
				flags["vera_mug"] = true
				_log("Вера подарила кружку с именем.")
				if idx == 1:
					flags["vera_six"] = true
					_say("Вера", "«С котом. Сестра подарила, я с ней уже девять лет хожу».")
		"KF3":
			if flags.get("credit_taken", false):
				# Вера объясняет Джулиана: реплика встаёт в очередь первой, поэтому показывается после его ответа
				if trust["Вера"] >= 1:
					_say("Вера", "Вера дождалась, пока Джулиан отъедет к своему столу.\n\n«Не злись на него сильно. Ему мама по два раза на дню звонит и спрашивает, похвалили ли его. Третий год так»." )
				match idx:
					0:
						if trust["Джулиан"] >= 0:
							_trust("Джулиан", 1)
							flags["julian_confess"] = true
							_say("Джулиан", "«Знал. Мне неловко, правда. Я скажу Ирине, дай мне только выходные»." )
						else:
							_trust("Джулиан", -1)
							_say("Джулиан", "«Ты сам ушёл, я тебя не выгонял»." )
					1:
						_trust("Джулиан", 2)
						flags["julian_forgiven"] = true
						_say("Джулиан", "«Спасибо. Я этого не забуду»." )
					2:
						_trust("Джулиан", -1)
						_say("Джулиан · " + hm(t), "Джулиан подождал ещё немного, потом откатился к своему столу и надел наушники.")
			elif trust["Джулиан"] >= 4:
				match idx:
					0:
						promises.append({"id": "julian_coffee", "text": "Джулиану: кофе в 19:00, «Лампа»"})
						_say("Джулиан", "«Тогда в семь, не опаздывай»." )
					1:
						flags["julian_knows_bar"] = true
						_say("Джулиан", "«Ты работаешь в баре? Потом расскажешь»." )
					2:
						_say("Джулиан", "«Хорошо, в другой раз»." )
			else:
				if idx == 1:
					_trust("Джулиан", -1)
					_say("Джулиан", "«Быть не может».\n\nОн отвернулся к монитору и начал печатать быстрее." )
				else:
					_say("Джулиан", "«Да ладно, все считают»." )
		"KF4":
			var ti: int = trust["Ирина"]
			var adv := ADVANCE + (ADVANCE_BONUS if ti >= 4 else 0)
			stats["fri"]["advance"] = adv
			flags["fri_talk"] = "холодно" if ti <= -2 else ("ровно" if ti < 4 else "тепло")
			# предложение — только тому, кто хоть раз оставался с ней после шести
			if ti >= 7 and State.flags.has("office_eve_1"):
				flags["irina_offer"] = true
			if idx == 1:
				flags["told_irina"] = true
				if ti >= 4:
					flags["irina_cafe"] = true
					_say("Ирина", "«Я в твоём возрасте три года работала официанткой в ночном кафе, так что понимаю. Только не доводи до того, чтобы засыпать за столом»." )
				else:
					_say("Ирина", "«Я догадывалась, ты по утрам совсем сонный. Если это не мешает работе, я не против»." )
			_log("Разговор с Ириной: %s. Аванс %d." % [flags["fri_talk"], adv])
	_check_events()


## Итог мини-задачи из интерфейса. score 0..1 (диктовка), info.correct / info.timeout (телефон).
func mini_result(score: float, info: Dictionary = {}) -> void:
	if mini.is_empty():
		return
	var id: String = mini["id"]
	mini = {}
	var cost := 0
	if id == "dict":
		if score >= 0.95:
			cost = 10
			_bubble("Ирина", "Всё верно, можно печатать.")
		elif score >= 0.7:
			cost = 15
			_bubble("Ирина", "Тут пара опечаток, я поправлю.")
		else:
			cost = 25
			_trust("Ирина", -1)
			_bubble("Ирина", "Много ошибок, придётся перенабрать.")
		last_msg = "Диктовка: точность %d%%, ушло %d мин." % [int(round(score * 100)), cost]
		stats[day]["mini"].append("диктовка %d%%" % int(round(score * 100)))
	else:
		if info.get("correct", false):
			cost = 5
			_bubble("Джулиан", "О, ты уже выучил номера.")
			last_msg = "Звонок переведён правильно: 5 мин."
			stats[day]["mini"].append("звонок: верно")
		elif info.get("timeout", false):
			cost = 10
			last_msg = "Звонящий не дождался и бросил трубку. " + Data.MINI[day]["phone"]["explain"]
			stats[day]["mini"].append("звонок: не успел")
		else:
			cost = 10
			_bubble("Джулиан", "Это не туда. Сейчас он перезвонит и будет ругаться.")
			last_msg = "Не туда. " + Data.MINI[day]["phone"]["explain"]
			stats[day]["mini"].append("звонок: не туда")
	_log(last_msg)
	_advance(cost)
	_check_events()


func _bubble(who: String, text: String, life: int = BUBBLE_LIFE) -> void:
	for i in range(bubbles.size() - 1, -1, -1):
		if bubbles[i]["who"] == who:
			bubbles.remove_at(i)
	bubbles.append({"who": who, "text": text, "until": actions + life})
	bubble_seq += 1
	bubble_feed.append({"id": bubble_seq, "who": who, "text": text})
	_log("%s: «%s»" % [who, text])


func _opt(text: String, ok: bool = true, why: String = "") -> Dictionary:
	return {"text": text, "ok": ok, "why": "" if ok else why}


func _givable(max_docs: int) -> Array:
	var out := []
	for f in folders:
		if f["visible"] and not f["closed"] and not f["started"] and f["with"] == "" \
				and not f.get("summary", false) and f["docs"].size() <= max_docs:
			out.append(f)
	return out


func _check_events() -> void:
	if day_over:
		return
	actions += 1
	for i in range(bubbles.size() - 1, -1, -1):
		if bubbles[i]["until"] < actions:
			bubbles.remove_at(i)
	for i in range(bubble_queue.size()):
		var q: Dictionary = bubble_queue[i]
		if bubble_of(q["who"]) == "":
			bubble_queue.remove_at(i)
			_bubble(q["who"], q["text"])
			break
	for c in chatter:
		if c["fired"] or t < c["at"]:
			continue
		c["fired"] = true
		if headphones_on():
			stats[day]["missed_talk"] += 1
			continue
		if bubble_of(c["who"]) != "":
			bubble_queue.append({"who": c["who"], "text": c["text"]})
		else:
			_bubble(c["who"], c["text"])
	var fired := []
	for e in timed:
		if e["fired"] or t < e["at"]:
			continue
		var id: String = e["id"]
		if OPTIONAL.has(id) and headphones_on():
			continue
		e["fired"] = true
		if id == "K7" and not flags.get("vd_promise", false):
			continue
		if id == "K14" and trust["Вера"] < 4:
			# помощь Вера не предлагает, но игрок слышит, что у неё было время
			_bubble("Вера", "Свои закрыла. До шести посижу с отчётом.")
			continue
		if id == "JRET" and not flags.has("jul_folder"):
			continue
		if id == "VRET" and not flags.has("vera_folder"):
			continue
		fired.append(e)
	if fired.is_empty():
		return
	fired.sort_custom(_ev_less)
	var f = folder(current)
	if f != null and f["started"] and not f["closed"] and f["with"] == "":
		f["interrupted"] = true
	for e in fired:
		pending.append({"id": e["id"]})


# ---------------------------------------------------------------- внутреннее

func _ev_less(x: Dictionary, y: Dictionary) -> bool:
	if x["at"] != y["at"]:
		return x["at"] < y["at"]
	return (not OPTIONAL.has(x["id"])) and OPTIONAL.has(y["id"])


func _advance(dt: int) -> void:
	if dt <= 0:
		return
	var old := t
	var e0 := energy
	var s0 := state()
	t += dt
	var mark := (old / 30) * 30 + 30
	while mark <= t:
		energy -= 1 if mark <= DAY_END else 2
		mark += 30
	energy = max(energy, -30)
	_energy_changed(e0, s0)


func _energy_changed(e0: int, s0: String) -> void:
	energy = clamp(energy, -30, 100)
	for th in THOUGHTS:
		if e0 > th[0] and energy <= th[0] and not thoughts_done.has(th[0]):
			thoughts_done[th[0]] = true
			pending.append({"id": "MSG", "who": "Алекс, про себя", "text": "«%s»" % th[1]})
	var s := state()
	if s != s0:
		var note: String = {
			"Бодр": "Бодр: на столе два документа, можно спросить себя «я всё нашёл?».",
			"Норма": "Норма: два документа на столе, но «всё ли нашёл» уже не понять.",
			"Устал": "Устал: на столе помещается один документ, выбранный факт держится закладкой. Чтение дороже.",
			"Истощён": "Истощён: один документ, без закладки. Чтение ещё дороже.",
		}[s]
		_log("Состояние → " + note)
		last_msg = note


func _resume(f: Dictionary) -> int:
	if f["interrupted"]:
		f["interrupted"] = false
		_log("Вернулся к %s после перерыва: +%d мин." % [f["id"], RESUME])
		return RESUME
	return 0


func _grade(f: Dictionary, kind: String) -> void:
	var color := "red"
	var text := ""
	if kind == "irina":
		transfers += 1
		color = "gray"
		text = "Ирина забрала папку себе"
		if transfers >= 2:
			_trust("Ирина", -1)
			_trust("Вера", 1)
		streak = 0
		_close(f, color, text, STAMP_NAMES[kind])
		return
	if f.get("summary", false):
		var miss := []
		for i in f["contras"].size():
			if not f["found"][i]:
				miss.append(f["contras"][i]["name"])
		if miss.is_empty():
			color = "green"
			text = "Сводка сходится"
		else:
			text = "не найдено: " + "; ".join(miss)
	elif f["correct"] == "k6":
		text = "Пропуск. " + f["clip_red"]
		_trust("Ирина", -2)
		flags["vd_error"] = true
	elif kind == "exception" and found_types(f).has("серое") and not found_types(f).has("подлог") \
			and not found_types(f).has("оформление"):
		color = "green"
		text = "по исключению: клиенту вернули деньги"
		_trust("Ирина", -1)
		_trust("Вера", 1)
		flags["exception_used"] = true
		_bubble("Вера", "Правильно, она же в больнице лежала.")
	elif kind == f["correct"]:
		color = "green"
		text = "чисто"
		if found_types(f).has("серое"):
			_bubble("Вера", "По правилам верно, но её жалко.")
	elif kind == "approve" and f["contras"].size() > 0:
		text = "Пропуск. " + f["clip_red"]
		_trust("Ирина", -1)
	elif kind == "return" and f["correct"] == "reject":
		text = "Недосмотр: это подлог, а не ошибка в бумагах. " + f["clip_red"]
		_trust("Ирина", -1)
	else:
		text = f["clip_red"]
	if f["irina"]:
		if t > f["deadline"]:
			_trust("Ирина", -2)
			text += " · просрочено"
		elif color == "green":
			_trust("Ирина", 1)
	_close(f, color, text, STAMP_NAMES[kind])
	_count_clip(color)
	if color == "red" and day == "tue":
		flags["tue_reds"].append(_note_for(f))


func _note_for(f: Dictionary) -> String:
	if f["id"] == "В-3":
		return "В-3: он расписался сам. Теперь пишет в соцсетях, как легко нас обмануть."
	if f["id"] == "В-Д":
		return "В-Д: $210 по чужому заказу. Ты это видел?"
	return f["clip_red"]


func _count_clip(color: String) -> void:
	if color == "green":
		stats[day]["green"] += 1
		streak += 1
		if streak >= 3 and not praised:
			praised = true
			pending.append({"id": "K8"})
	else:
		stats[day]["red"] += 1
		streak = 0


func _close(f: Dictionary, color: String, text: String, by: String) -> void:
	f["closed"] = true
	f["closed_at"] = t
	f["stamp"] = by
	f["clip"] = {"color": color, "text": text}
	if not (by in ["Джулиан", "Вера"]):
		if flags.has("dict_wait") and not flags.get("dict_late", false):
			flags["dict_late"] = true
			pending.append({"id": "MT_DICT_LATE"})
		if color == "red":
			if stats[day]["red"] == 0:
				_bubble("Джулиан", "Ничего, я тоже сначала ошибался.")
			else:
				_bubble("Вера", "Не спеши, читай документы до конца.")
	var word: String = {"green": "зелёная скрепка", "red": "красная скрепка", "gray": "без скрепки"}[color]
	last_msg = "%s · %s: %s — %s." % [f["id"], by, word, text]
	_log(last_msg)


func _trust(who: String, d: int) -> void:
	var old: int = trust[who]
	var v: int = clamp(old + d, -10, 10)
	trust[who] = v
	var warm := {"Джулиан": "«Спасибо за помощь».", "Вера": "«Хорошо, что тебя к нам взяли».",
		"Ирина": "«Ты быстро учишься»."}
	var cold := {"Джулиан": "«Понятно всё с тобой».", "Вера": "«Ладно, забудь».", "Ирина": "«Алекс, подводить отдел нельзя».",
		"Ханна": "(сообщение) «Поняла»."}
	if old < 3 and v >= 3 and warm.has(who) and not signals_done.has(who + "+"):
		signals_done[who + "+"] = true
		pending.append({"id": "MSG", "who": who, "text": warm[who]})
	if old > -2 and v <= -2 and not signals_done.has(who + "-"):
		signals_done[who + "-"] = true
		pending.append({"id": "MSG", "who": who, "text": cold[who]})


## Обед с Верой или Джулианом: короткая сцена за столом, своя на каждый день.
func _lunch_event(who: String) -> Dictionary:
	var place := ("Обед с Верой · " if who == "Вера" else "Обед с Джулианом · ") + hm(t)
	var text := ""
	if who == "Вера":
		match day:
			"mon":
				text = "В столовой Вера взяла суп и компот, не глядя на меню.\n\n«Суп здесь нормальный. Котлеты бери только по понедельникам, потом их разогревают»."
			"tue":
				if flags.get("vera_coffee", false):
					text = "Вера заняла стол у окна и подвинула мне солонку.\n\n«Утром ты хоть кофе выпил. Новенькие обычно до обеда не встают, а потом к четырём засыпают»."
				else:
					text = "Вера заняла стол у окна и подвинула мне солонку.\n\n«Ты с утра так и не вставал. Так до пятницы не дотянешь»."
			"thu":
				text = "Вера ела быстро и поглядывала на часы.\n\n«Сводку Ирина будет проверять сама, по каждой строке. Сверь понедельник, там всегда путаница»."
			_:
				text = "В пятницу Вера никуда не спешила и взяла пирожное.\n\n«По пятницам я разрешаю себе одно. В остальные дни держусь»."
	else:
		match day:
			"mon":
				text = "В кафе напротив Джулиан заказал, не открывая меню, и положил телефон экраном вверх.\n\n«Мама звонит ровно в час, спрашивает, поел ли я». Телефон зазвонил, пока он договаривал."
			"tue":
				text = "Джулиан рассказывал, сколько папок закрыл за прошлый месяц, и сбился на втором десятке.\n\n«Ирина говорит, что я тороплюсь. А как не торопиться, если их всё приносят и приносят»."
			"thu":
				text = "Джулиан почти не ел и всё время проверял почту.\n\n«Директор сегодня злой, мне секретарь сказала. Сводку лучше сдать без единой ошибки»."
			_:
				if flags.get("credit_taken", false):
					text = "До кафе Джулиан говорил только о погоде. За столом он смотрел в тарелку и ни разу не вспомнил вчерашний доклад."
				else:
					text = "Джулиан взял два кофе и один отдал мне.\n\n«Неделя прошла. Ты держишься лучше, чем я в первую»."
	return {"who": place, "text": text, "options": [_opt("Дальше")]}


func _vera_tells_story() -> bool:
	return State.flags.has("vera_six_asked") and not State.flags.has("vera_story")


func _say(who: String, text: String) -> void:
	pending.push_front({"id": "MSG", "who": who, "text": text})


func _pk(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


func _log(s: String) -> void:
	log_lines.append("[%s] %s" % [hm(t), s])


## Смены и «во сколько буду в баре» — это расписание, места среди трёх обещаний они не занимают.
static func is_schedule(id: String) -> bool:
	return id.begins_with("shift_") or id.begins_with("hanna1")


func personal_promises() -> Array:
	return promises.filter(func(p): return not is_schedule(p["id"]))


func _has_promise(id: String) -> bool:
	for p in promises:
		if p["id"] == id:
			return true
	return false


func _remove_promise(id: String) -> void:
	for i in range(promises.size() - 1, -1, -1):
		if promises[i]["id"] == id:
			promises.remove_at(i)


func _unclosed_names() -> Array:
	var out := []
	for f in folders:
		if f["visible"] and not f["closed"]:
			out.append(f["id"])
	return out


func _clip_list() -> Array:
	var out := []
	for f in folders:
		if f["visible"]:
			out.append({"id": f["id"], "title": f["title"], "color": f["clip"].get("color", "gray"),
				"text": f["clip"].get("text", "не закрыта"), "stamp": f["stamp"]})
	return out


func _fork(idx: int) -> void:
	var sv = folder("Сводка")
	var green: bool = sv["closed"] and sv["clip"]["color"] == "green"
	var office := []
	var bar := []
	var leave := idx in [1, 2, 3]
	if leave:
		for f in folders:
			if f["visible"] and not f["closed"] and not f.get("summary", false):
				_trust("Ирина", -2)
				office.append("%s не закрыта — просрочка." % f["id"])
	match idx:
		0, 4:
			if not sv["closed"]:
				_trust("Ирина", -3)
				office.append("Доклад провален: Сводка не готова.")
			elif green:
				_trust("Ирина", 3)
				flags["growth"] = true
				office.append("Цифры сошлись с бухгалтерией. Директор кивает. Ирина после: «Хорошо». Флаг «рост».")
			else:
				_trust("Ирина", 1)
				office.append("Директор находит расхождение сам. Ирина выручает, но смотрит долго.")
			if flags.get("thu_no_bar", false):
				pass
			elif idx == 0:
				if _has_promise("hanna1830"):
					flags["thu_arrive"] = "warned"
					flags["promise_log"].append("Ханне (к 18:30): сдержано")
					bar.append("В баре в 18:30, как и предупреждал днём.")
				elif _has_promise("hanna17"):
					_trust("Ханна", -2)
					flags["thu_arrive"] = "silent"
					flags["promise_log"].append("Ханне (в 17:00): нарушено")
					bar.append("В баре в 18:30, хотя обещал к пяти. Ханна молча кивает на стойку.")
				else:
					_trust("Ханна", -1)
					flags["thu_arrive"] = "silent"
					bar.append("В баре в 18:30. Ханна молча кивает на стойку.")
			else:
				_trust("Ханна", -1)
				_remove_promise("hanna17")
				if not _has_promise("hanna1830"):
					promises.append({"id": "hanna1830", "text": "Ханне: быть в баре к 18:30"})
				flags["promise_log"].append("Ханне: написал в последний момент «буду к 18:30»")
				flags["thu_arrive"] = "warned"
				bar.append("Написал Ханне заранее. В баре в 18:30, запас смены 60 → 45 минут. «Хоть предупредил»." )
		1:
			if trust["Джулиан"] >= 4:
				_trust("Ирина", 1)
				_trust("Джулиан", 2)
				office.append("Джулиан докладывает и называет автора: «Сводку проверял Алекс»." )
			else:
				flags["credit_taken"] = true
				office.append("Джулиан докладывает. Про тебя не говорит ни слова. Флаг «забрал заслугу».")
		2:
			if trust["Джулиан"] >= 4:
				_trust("Ирина", -1)
				office.append("Джулиан остаётся и доделывает Сводку за тебя. Ирина: «В следующий раз скажи раньше».")
			else:
				_trust("Ирина", -4)
				flags["missed_deadline"] = true
				office.append("Ирина докладывает без цифр. Флаг «сорвал срок».")
		3:
			_trust("Вера", 1)
			office.append("Ирина докладывает сама. Ты в дверях думаешь: «Теперь она знает, что я не тяну».")
	if idx in [1, 3]:
		_week_skill("помощь")
	if leave:
		flags["thu_arrive"] = "ontime"
		_trust("Ханна", 2)
		bar.append("В баре в 16:50, до гостей. Ханна: «Вот это я понимаю»." )
		for id in ["hanna17", "hanna1830"]:
			if _has_promise(id):
				flags["promise_log"].append("Ханне (%s): сдержано" % ("в 17:00" if id == "hanna17" else "к 18:30"))
	outcome = {"choice": ["А", "Б", "В", "Г", "Д"][idx], "office": office, "bar": bar}
	stats["thu"]["end"] = t
	stats["thu"]["energy"] = energy
	stats["thu"]["clips"] = _clip_list()
	day_over = true


## Умение недели (State живёт как autoload; в отдельных тестах офиса его может не быть).
func _week_skill(id: String) -> void:
	var st = Engine.get_main_loop().root.get_node_or_null("State") if Engine.get_main_loop() is SceneTree else null
	if st != null:
		st.add_skill(id)
