extends Node
## Состояние недели Алекса (autoload «State»). Один источник правды для офиса, бара и сцен:
## день и время, силы, деньги, доверие, обещания, три скрытых умения, смены в баре, флаги сюжета.
## Числа — из командного документа (раздел 13); шкала доверия — как в прототипе «Сверки» (−10…10).
## Сцены (*.txt) меняют состояние командами @энергия, @деньги, @доверие… — см. ext_cmd / ext_check.

const Game = preload("res://scripts/office/game.gd")

const DAYS := ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
const DAY_NAMES := {"mon": "Понедельник", "tue": "Вторник", "wed": "Среда", "thu": "Четверг",
	"fri": "Пятница", "sat": "Суббота", "sun": "Воскресенье"}
const DAY_DATES := {"mon": "16 ноября", "tue": "17 ноября", "wed": "18 ноября", "thu": "19 ноября",
	"fri": "20 ноября", "sat": "21 ноября", "sun": "22 ноября"}
## Смены, которые Ханна предлагает в понедельник.
const SHIFT_DAYS := ["tue", "thu", "fri", "sat"]

## Числа недели (ID — как в командном документе, раздел 13).
const CFG := {
	"E_START": 80, "E_MAX": 100, "E_MIN": -30, "M_START": 200,
	"E_OFFICE_DAY": 25, "E_BAR_SHIFT": 30, "E_BAR_BIG": 40, "E_OFFICE_OT": 15, "E_BAR_CLOSE": 5,
	"E_REST": 10, "E_MEAL_HOME": 5, "E_MEAL_WITH": 6, "E_WALK": 4, "E_CALL_EASY": 5, "E_CALL_HARD": 10,
	"E_SOC_COFFEE": 5, "E_SOC_HELP": 15,
	"E_SLEEP_A": 40, "E_SLEEP_B": 30, "E_SLEEP_C": 15,
	"M_INTRO": 20, "M_BILL_1": 45, "M_BILL_2": 60, "M_RENT": 300, "M_OFFICE_OT": 35, "M_BAR_CLOSE": 15,
	"M_MEAL_HOME": 4, "M_MEAL_WITH": 12, "M_COFFEE": 5, "M_PARENTS": 150,
	"PROMISES_MAX": 3, "BURN_THRESHOLD": -20, "OT_PER_WEEK": 3, "OT_ENERGY_MIN": 10,
	"END_OFFICE_IRINA": 7, "END_BAR_HANNAH": 6, "END_BAR_SHIFTS": 2,
	"END_BAL_IRINA": 3, "END_BAL_HANNAH": 3, "END_BAL_SKILLS": 2, "END_BAL_ENERGY": 45,
	"SWAP_HANNAH_MIN": 3,
}
## Уровни сложности меняют только траты сил, запас бара и подсказки (раздел 11).
const DIFF := {
	"calm": {"name": "Спокойная неделя", "mult": 0.8, "slack": 80, "slack_sat": 110, "hint": true,
		"about": "Тесно, но прощает ошибки. Для тех, кто пришёл за историей."},
	"normal": {"name": "Обычная неделя", "mult": 1.0, "slack": 60, "slack_sat": 90, "hint": false,
		"about": "Неделя, как она задумана. На всё сразу не хватит."},
	"hard": {"name": "Тяжёлая неделя", "mult": 1.2, "slack": 45, "slack_sat": 70, "hint": false,
		"about": "Силы уходят быстрее, ошибки стоят дороже. Для второй недели."},
}
const SKILL_NAMES := {"перенёс": "Перенёс заранее", "отказал": "Отказал заранее", "помощь": "Попросил помощи"}

var difficulty := "normal"
var day_i := 0
## Время текущего дня в минутах от полуночи; после полуночи — больше 1440.
var time := 480
var energy := 80
var money := 200
var debt := 0
var flags := {}
var skills := {}
var office: Game
## Смены у Ханны: offered — предложена, taken — взята, refused — отказался, done — отработал, missed — не пришёл.
var shifts := {}
var bar_done := 0
var meals_today := 0
var meal_with := {}
var ot_today := false
var ot_week := 0
var walked := false
var big_done := ""
var small_done := ""
var diary: Array = []
var money_log: Array = []
var energy_sunday := 0
var burned := false
var overslept := false
var promise_seq := 0
var lies: Array = []
var plan := {}
var ending := ""
## Для слотовых сохранений: текущая стадия (card, morning, office, bar_monday, bar_tuesday...)
var save_stage := ""
## Точка входа: энергия/время до офиса/бара
var office_entry_energy := 0
var office_entry_time := 0
var bar_entry_energy := 0
var bar_entry_time := 0
## Для тестового входа из меню через Dialogic
var test_jump := ""
## Контрольная точка: состояние на начало текущего этапа (утро, офис, смена, вечер…).
## В слот пишется именно она, а не состояние посреди офиса или сцены, — иначе после загрузки
## день переигрывается, а доверие и флаги за его первую половину остаются и начисляются второй раз.
var checkpoint_data := {}
## Подсказки для новичка — общие для всех экранов: показанная однажды не повторяется.
var coach_on := true
var coach_done := {}
## Фон текущей сцены (@фон) — читает экран сцены.
var scene_bg := ""


## Часы для всего, что идёт в реальном времени (пузыри коллег, печать текста).
## Пока открыта подсказка, они стоят: подсказка прибавляет своё время к paused_ms.
var paused_ms := 0


func now_ms() -> int:
	return Time.get_ticks_msec() - paused_ms


func _ready() -> void:
	new_game("normal")
	if has_node("/root/Dialogic"):
		Dialogic.signal_event.connect(_on_dialogic_signal_event)

func new_game(diff: String) -> void:
	difficulty = diff
	day_i = 0
	time = 480
	energy = CFG["E_START"]
	money = CFG["M_START"]
	debt = 0
	flags = {}
	skills = {}
	office = Game.new()
	office.new_week()
	office.trust["Ханна"] = 1
	shifts = {}
	for d in SHIFT_DAYS:
		shifts[d] = "none"
	bar_done = 0
	meal_with = {}
	ot_week = 0
	walked = false
	diary = []
	money_log = []
	energy_sunday = 0
	burned = false
	overslept = false
	promise_seq = 0
	lies = []
	plan = {}
	ending = ""
	save_stage = ""
	office_entry_energy = 0
	office_entry_time = 0
	bar_entry_energy = 0
	bar_entry_time = 0
	test_jump = ""
	checkpoint_data = {}
	_new_day_counters()


func _new_day_counters() -> void:
	meals_today = 0
	ot_today = false
	big_done = ""
	small_done = ""


# ---------------------------------------------------------------- день и время

func day() -> String:
	return DAYS[day_i]


func day_name() -> String:
	return DAY_NAMES[day()]


static func hm(m: int) -> String:
	return "%02d:%02d" % [(m / 60) % 24, m % 60]


func is_office_day() -> bool:
	return day() in ["mon", "tue", "wed", "thu", "fri"]


func add_time(minutes: int) -> void:
	time += minutes


# ---------------------------------------------------------------- силы, деньги, доверие

func diff() -> Dictionary:
	return DIFF[difficulty]


## Траты сил умножаются на уровень сложности, прибавки — нет.
func add_energy(d: int, why: String = "") -> void:
	if d < 0:
		d = -int(round(-d * float(diff()["mult"])))
	energy = clamp(energy + d, CFG["E_MIN"], CFG["E_MAX"])
	if why != "":
		note("%s: силы %+d" % [why, d])

func has_flag(flag_name: String) -> bool:
	return bool(flags.get(flag_name, false))

var trust_irina: int:
	get: return trust("Ирина")
var trust_hannah: int:
	get: return trust("Ханна")
var trust_julian: int:
	get: return trust("Джулиан")
var trust_vera: int:
	get: return trust("Вера")
var trust_mama: int:
	get: return trust("Мама")

func state_name() -> String:
	if energy >= 60:
		return "Бодр"
	if energy >= 30:
		return "Норма"
	if energy >= 10:
		return "Устал"
	return "Истощён"


func add_money(d: int, why: String) -> void:
	money += d
	money_log.append({"day": day(), "d": d, "why": why})


func trust(who: String) -> int:
	return int(office.trust.get(who, 0))


func add_trust(who: String, d: int) -> void:
	office.trust[who] = clamp(trust(who) + d, -10, 10)


func add_skill(id: String) -> void:
	if not skills.has(id):
		skills[id] = day()


func note(s: String) -> void:
	diary.append({"day": day(), "text": s})


# ---------------------------------------------------------------- обещания (общий список с офисом)

func promises() -> Array:
	return office.promises


func has_promise(id: String) -> bool:
	for p in office.promises:
		if p["id"] == id or String(p["text"]).begins_with(id):
			return true
	return false


func add_promise(text: String, id: String = "") -> bool:
	if has_promise(id if id != "" else text):
		return true
	if not Game.is_schedule(id) and office.personal_promises().size() >= CFG["PROMISES_MAX"]:
		return false
	if id == "":
		promise_seq += 1
		id = "p%d" % promise_seq
	office.promises.append({"id": id, "text": text})
	return true


func remove_promise(id: String) -> void:
	for i in range(office.promises.size() - 1, -1, -1):
		var p: Dictionary = office.promises[i]
		if p["id"] == id or String(p["text"]).begins_with(id):
			office.promises.remove_at(i)


# ---------------------------------------------------------------- смены в баре

func shift_today() -> String:
	return shifts.get(day(), "none")


func shift_start(d: String = "") -> int:
	if d == "":
		d = day()
	return 20 * 60 if d == "sat" else 19 * 60


func bar_slack() -> int:
	return diff()["slack_sat"] if day() == "sat" else diff()["slack"]


## Отказ от смены: заранее (до 16:00 того же дня или раньше) — умение, поздно — обида.
func refuse_shift(d: String) -> void:
	if shifts.get(d, "") != "taken":
		return
	shifts[d] = "refused"
	remove_promise("shift_" + d)
	var early: bool = DAYS.find(d) > day_i or time < 16 * 60
	if early:
		add_skill("отказал")
		note("Заранее отказался от смены (%s)." % DAY_NAMES[d].to_lower())
	else:
		add_trust("Ханна", -1)
		note("Отказался от смены в последний момент.")


# ---------------------------------------------------------------- сон и утро

## Ложится спать в текущее время. Возвращает прибавку сил.
func sleep() -> int:
	var gain: int = CFG["E_SLEEP_C"]
	if time <= 23 * 60:
		gain = CFG["E_SLEEP_A"]
	elif time <= 25 * 60:
		gain = CFG["E_SLEEP_B"]
	var low: bool = energy <= CFG["BURN_THRESHOLD"]
	if day() == "sat" and low:
		burned = true
		flags["burned"] = true
	energy = clamp(energy + gain, CFG["E_MIN"], CFG["E_MAX"])
	overslept = low and day() != "sat" and day() != "sun"
	return gain


func next_day() -> void:
	day_i = min(day_i + 1, DAYS.size() - 1)
	time = 7 * 60
	_new_day_counters()
	# живой вечер прошёл, а Эмиля так и не позвали
	if day() == "fri":
		remove_promise("Эмилю")
	if overslept:
		add_trust("Ирина", -1)
		note("Проспал: в офисе в 09:40.")


# ---------------------------------------------------------------- команды и условия сцен

func ext_cmd(cmd: String, arg: String, _eng = null) -> void:
	var a := arg.strip_edges()
	match cmd:
		"энергия", "energy":
			add_energy(int(a))
		"stat":
			# stat:energy:-5, stat:money:150 Родители
			var p := a.split(":", false, 2)
			if p.size() >= 2:
				match p[0]:
					"energy":
						add_energy(int(p[1]))
					"money":
						add_money(int(p[1]), p[2] if p.size() > 2 else "")
					"time":
						add_time(int(p[1]))
		"деньги", "money":
			var norm := a.replace(":", " ")
			var sp := norm.find(" ")
			add_money(int(norm if sp < 0 else norm.substr(0, sp)),
				"" if sp < 0 else norm.substr(sp + 1))
		"доверие", "trust":
			var norm := a.replace(":", " ")
			var parts := norm.split(" ", false)
			if parts.size() >= 2:
				add_trust(parts[0], int(parts[1]))
		"навык", "skill":
			add_skill(a)
		"минуты", "minutes", "time":
			add_time(int(a))
		"обещание", "promise":
			var bar := a.find("|")
			if bar > 0:
				add_promise(a.substr(bar + 1).strip_edges(), a.substr(0, bar).strip_edges())
			else:
				add_promise(a)
		"снять_обещание", "unpromise":
			remove_promise(a)
		"событие", "event":
			event(a)
		"фон", "bg":
			scene_bg = a
		"звук", "sound":
			Sfx.play(a)
		"флаг", "flag":
			var norm := a.replace(":", " ")
			var parts := norm.split(" ", false)
			if parts.size() >= 1:
				var fname := parts[0]
				if parts.size() >= 2 and parts[1] in ["false", "0", "нет"]:
					flags.erase(fname)
				elif parts.size() >= 2 and parts[1] in ["true", "1", "да"]:
					flags[fname] = true
				elif parts.size() >= 2:
					flags[fname] = parts[1]
				else:
					flags[fname] = true
		"снять_флаг", "unflag":
			flags.erase(a)
		_:
			pass


func ext_check(c: String, _eng = null) -> bool:
	if c.begins_with("доверие:"):
		return _cmp_expr(c.substr(8))
	if c.begins_with("деньги>="):
		return money >= int(c.substr(8))
	if c.begins_with("деньги<"):
		return money < int(c.substr(7))
	if c.begins_with("энергия>="):
		return energy >= int(c.substr(9))
	if c.begins_with("энергия<"):
		return energy < int(c.substr(8))
	if c.begins_with("навык:"):
		return skills.has(c.substr(6))
	if c.begins_with("умений>="):
		return skills.size() >= int(c.substr(8))
	if c.begins_with("смен>="):
		return bar_done >= int(c.substr(6))
	if c.begins_with("обещание:"):
		return has_promise(c.substr(9))
	if c.begins_with("день:"):
		return day() == c.substr(5)
	if c.begins_with("сложность:"):
		return difficulty == c.substr(10)
	if c.begins_with("долг>="):
		return debt >= int(c.substr(5))
	if c.begins_with("время<"):
		return time < _parse_hm(c.substr(6))
	if c.begins_with("время>="):
		return time >= _parse_hm(c.substr(7))
	if c.begins_with("флаг:") or c.begins_with("flag:"):
		var fname := c.substr(c.find(":") + 1)
		return flags.has(fname) and flags[fname] != false
	return false


func _parse_hm(s: String) -> int:
	var p := s.split(":")
	return int(p[0]) * 60 + (int(p[1]) if p.size() > 1 else 0)


## «Ирина>=4», «Ханна<3»
func _cmp_expr(s: String) -> bool:
	for op in [">=", "<=", ">", "<", "="]:
		var i := s.find(op)
		if i > 0:
			var v := trust(s.substr(0, i))
			var n := int(s.substr(i + op.length()))
			match op:
				">=":
					return v >= n
				"<=":
					return v <= n
				">":
					return v > n
				"<":
					return v < n
				"=":
					return v == n
	return false


## Особые события сцен — то, что нельзя выразить простыми командами.
func event(id: String) -> void:
	match id:
		"смены_все":
			for d in SHIFT_DAYS:
				_take_shift(d)
		"смена_вт":
			_take_shift("tue")
		"смена_чт":
			_take_shift("thu")
		"смена_пт":
			_take_shift("fri")
		"смена_сб":
			_take_shift("sat")
		"отказ_вт", "отказ_чт", "отказ_пт", "отказ_сб":
			var d: String = {"отказ_вт": "tue", "отказ_чт": "thu", "отказ_пт": "fri", "отказ_сб": "sat"}[id]
			if shifts[d] == "taken":
				refuse_shift(d)
			else:
				shifts[d] = "refused"
		"родители_деньги":
			if not flags.has("parents_money"):
				flags["parents_money"] = true
				add_money(CFG["M_PARENTS"], "Родители")
		"среда_вера":
			office.wednesday("vera")
		"среда_задел":
			office.wednesday("prep")
		"среда_в4":
			office.wednesday("v4")
		"еда":
			meals_today += 1
		"прогулка":
			walked = true
		"соврал_ханне":
			lies.append("Ханна")
			flags["lie_hannah"] = true
		"соврал_ирине":
			lies.append("Ирина")
			flags["lie_irina"] = true
		"аренда_закрыта":
			debt = 0
		"погасить_долг":
			var pay: int = min(debt, max(money, 0))
			if pay > 0:
				add_money(-pay, "Аренда (остаток)")
				debt -= pay


func _take_shift(d: String) -> void:
	if shifts.get(d, "none") in ["none", "offered"]:
		shifts[d] = "taken"
		var t := "Ханне: смена, %s, %s" % [DAY_NAMES[d].to_lower(), hm(shift_start(d))]
		office.promises.append({"id": "shift_" + d, "text": t})

func _on_dialogic_signal_event(arg: Variant) -> void:
	if typeof(arg) != TYPE_STRING:
		return
	var s := String(arg).strip_edges()
	if s.begins_with("goto:"):
		var path := s.substr(5).strip_edges()
		if Dialogic.has_method("end_timeline"):
			Dialogic.end_timeline()
		if Dialogic.has_method("clear"):
			Dialogic.clear()
		save_stage = "card"
		checkpoint()
		SaveManager.save_to_slot("autosave")
		get_tree().change_scene_to_file(path)
		return
	var sep := s.find(":")
	if sep > 0:
		ext_cmd(s.substr(0, sep), s.substr(sep + 1))

# ---------------------------------------------------------------- аренда и финал

## Суббота, полночь: списывается аренда. Остаток — долг до воскресенья, 18:00.
func pay_rent() -> void:
	var rent: int = CFG["M_RENT"]
	if money >= rent:
		add_money(-rent, "Аренда")
		debt = 0
	else:
		debt = rent - money
		add_money(-money, "Аренда (не хватило %d)" % debt)


## Есть ли у Алекса предложение Ирины (письмо в воскресенье и финал «Офис»).
func office_offer() -> bool:
	return flags.has("office_eve_2") or flags.has("irina_offer") \
		or (flags.has("office_eve_1") and trust("Ирина") >= CFG["END_OFFICE_IRINA"])


## Какие варианты расписания открыты и почему закрыты остальные. Возвращает {id: [ok, причина]}.
func ending_options() -> Dictionary:
	var out := {}
	# офис открывают вечера с Ириной: два из трёх, или один при очень высоком доверии за дневную работу.
	# Одной дневной работы мало — днём в офисе все, выбор делается вечером.
	out["office"] = [office_offer(),
		"Мы с Ириной так и не договорили." if flags.has("office_eve_1") else "Её предложения у меня нет."]
	out["bar"] = [(trust("Ханна") >= CFG["END_BAR_HANNAH"] or flags.has("hanna_offer")) and bar_done >= CFG["END_BAR_SHIFTS"],
		"Ханна не звала меня насовсем." if bar_done >= CFG["END_BAR_SHIFTS"] else "Я почти не стоял за стойкой."]
	var bal_ok: bool = trust("Ирина") >= CFG["END_BAL_IRINA"] and trust("Ханна") >= CFG["END_BAL_HANNAH"] \
		and skills.size() >= CFG["END_BAL_SKILLS"] and energy_sunday >= CFG["END_BAL_ENERGY"] and not burned
	var why := "Не вытяну."
	if trust("Ирина") < CFG["END_BAL_IRINA"] or trust("Ханна") < CFG["END_BAL_HANNAH"]:
		why = "Одна из них мне так не поверит."
	elif skills.size() < CFG["END_BAL_SKILLS"]:
		why = "Я пока не умею так делить себя."
	out["balance"] = [bal_ok, why]
	if debt > 0:
		for k in ["office", "bar", "balance"]:
			out[k] = [false, "Сначала надо где-то жить."]
	return out


# ---------------------------------------------------------------- сохранение

const SAVE := "user://week.json"


## Выдаёт Dictionary для сохранения в слот (доп. поля для office: trust, promises, flags, prep, signals_done, stats, outcome).
func get_save_data() -> Dictionary:
	return {
		"difficulty": difficulty, "day_i": day_i, "time": time, "energy": energy, "money": money, "debt": debt,
		"flags": flags, "skills": skills, "shifts": shifts, "bar_done": bar_done, "meal_with": meal_with,
		"ot_week": ot_week, "walked": walked, "diary": diary, "money_log": money_log, "burned": burned,
		"overslept": overslept, "promise_seq": promise_seq, "lies": lies, "plan": plan, "ending": ending,
		"save_stage": save_stage,
		"office_entry_energy": office_entry_energy, "office_entry_time": office_entry_time,
		"bar_entry_energy": bar_entry_energy, "bar_entry_time": bar_entry_time,
		"energy_sunday": energy_sunday,
		"meals_today": meals_today, "ot_today": ot_today, "big_done": big_done, "small_done": small_done,
		"coach_on": coach_on, "coach_done": coach_done,
		"office": {"trust": office.trust, "promises": office.promises, "flags": office.flags, "prep": office.prep,
			"signals_done": office.signals_done, "stats": office.stats, "outcome": office.outcome},
	}


## Загружает данные из Dictionary (обратная get_save_data).
func load_save_data(data: Dictionary) -> void:
	## Сначала новая игра
	new_game(data.get("difficulty", "normal"))
	## Потом восстанавливаем поля
	for k in ["day_i", "time", "energy", "money", "debt", "bar_done", "ot_week", "promise_seq", "energy_sunday", "meals_today"]:
		set(k, int(data.get(k, get(k))))
	for k in ["skills", "shifts", "meal_with", "diary", "money_log"]:
		set(k, data.get(k, get(k)))
	var f = data.get("flags", null)
	if typeof(f) == TYPE_DICTIONARY:
		flags = f
	var p = data.get("plan", null)
	if typeof(p) == TYPE_DICTIONARY:
		plan = p
	var l = data.get("lies", null)
	if typeof(l) == TYPE_ARRAY:
		lies = l
	walked = data.get("walked", false)
	ot_today = data.get("ot_today", false)
	big_done = data.get("big_done", "")
	small_done = data.get("small_done", "")
	coach_on = data.get("coach_on", true)
	coach_done = data.get("coach_done", {})
	burned = data.get("burned", false)
	overslept = data.get("overslept", false)
	ending = data.get("ending", ending)
	save_stage = data.get("save_stage", "")
	office_entry_energy = int(data.get("office_entry_energy", office_entry_energy))
	office_entry_time = int(data.get("office_entry_time", office_entry_time))
	bar_entry_energy = int(data.get("bar_entry_energy", bar_entry_energy))
	bar_entry_time = int(data.get("bar_entry_time", bar_entry_time))
	## office
	var o: Dictionary = data.get("office", {})
	for k in o.get("trust", {}):
		office.trust[k] = int(o["trust"][k])
	office.promises = o.get("promises", [])
	office.flags = o.get("flags", office.flags)
	office.prep = o.get("prep", false)
	office.signals_done = o.get("signals_done", {})
	office.stats = o.get("stats", {})
	office.outcome = o.get("outcome", {})


## Запомнить текущее состояние как начало этапа. Вызывается main.gd на входе в этап.
func checkpoint() -> void:
	checkpoint_data = get_save_data().duplicate(true)


func save_game() -> void:
	var d := get_save_data()
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))


func has_save() -> bool:
	return FileAccess.file_exists(SAVE)


func load_game() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open(SAVE, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return false
	load_save_data(d)
	return true