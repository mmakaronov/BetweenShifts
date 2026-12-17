extends RefCounted
## Движок сцен: читает сценарий (*.txt) и проигрывает его как разговор. Один и тот же для бара
## (смена: гости, стойка, запас вечера) и для сцен недели (утро, вечера, воскресенье).
## Время в баре идёт только от выборов, которые стоят минут запаса; база — 50 мин на гостя.
## Состояния: line (ждёт «дальше»), choice (варианты), mix (стойка), left (гость ушёл), end.
## host — состояние недели (State): команды вроде @деньги и условия вроде [доверие:Ирина>=4]
## передаются ему. Без host (автотесты бара) такие команды пропускаются, а условия ложны.

const Data = preload("res://scripts/bar/bar_data.gd")
## Команды, которые выполняет неделя, а не сам движок.
const HOST_CMDS := ["@энергия", "@деньги", "@доверие", "@навык", "@минуты", "@фон", "@событие",
	"@снять_обещание", "@ставка", "@глава", "@звук"]
## Условия, которые проверяет неделя.
const HOST_CONDS := ["доверие:", "деньги>=", "деньги<", "энергия>=", "энергия<", "навык:", "обещание:",
	"день:", "сложность:", "умений>=", "смен>=", "время<", "время>=", "долг>="]

var host: Object = null
## Множитель запаса вечера от уровня сложности (Спокойная 80/60, Тяжёлая 45/60).
var slack_mult := 1.0

var knots := {}
var errors: Array = []
var label := ""
var pos := 0
var state := "line"
var options: Array = []
var chat: Array = []
var guest := ""
var guest_index := -1
var guest_state := ""
## Гость ушёл (@уходит), а следующий ещё не сел: табурет пустой, хотя id прежнего ещё нужен для итогов.
var guest_gone := false
var flags := {}
var tells: Array = []
var hidden_tells := 0
var tips := {}
var notes: Array = []
var promises: Array = []
var bubble_feed: Array = []
var bubble_seq := 0
var order := {}
var chatter: Array = []
var drink := {}
var slack := Data.SLACK
var slack_max := Data.SLACK
var spent := 0
var energy := 55
var visits: Array = []
## Начало смены в минутах от полуночи (@начало), база за смену (@оплата), строки итога (@итог).
var start_min := 19 * 60
## Последняя отметка времени из сценария (@часы): время, предел и сколько запаса было потрачено к ней.
var clock_at := -1
var clock_cap := -1
var clock_spent := 0
var base_pay := Data.BAR_BASE
var summary: Array = []


# ---------------------------------------------------------------- разбор сценария


## За стойкой сейчас сидит гость.
func guest_here() -> bool:
	return guest != "" and not guest_gone


func load_file(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		errors = ["не открыть сценарий: " + path]
		return
	parse(f.get_as_text())


func parse(text: String) -> void:
	knots = {}
	errors = []
	var cur := ""
	var lines := text.split("\n")
	for n in lines.size():
		var raw: String = lines[n].strip_edges()
		if raw == "" or raw.begins_with("#"):
			continue
		if raw.begins_with("=="):
			cur = raw.substr(2).strip_edges()
			if knots.has(cur):
				errors.append("строка %d: сцена «%s» уже есть" % [n + 1, cur])
			knots[cur] = []
			continue
		if cur == "":
			errors.append("строка %d: текст до первой сцены" % (n + 1))
			continue
		var st := _parse_line(raw)
		if st.is_empty():
			errors.append("строка %d: не понял «%s»" % [n + 1, raw])
		else:
			st["line"] = n + 1
			knots[cur].append(st)
	_validate()


func _parse_line(raw: String) -> Dictionary:
	if raw.begins_with("* "):
		return {"t": "narr", "text": raw.substr(2)}
	if raw.begins_with("~ "):
		return {"t": "thought", "text": raw.substr(2)}
	if raw.begins_with("->"):
		return {"t": "jump", "to": raw.substr(2).strip_edges()}
	if raw.begins_with("?"):
		var rest := raw.substr(1).strip_edges()
		var conds := []
		while rest.begins_with("["):
			var close := rest.find("]")
			if close < 0:
				return {}
			conds.append(rest.substr(1, close - 1).strip_edges())
			rest = rest.substr(close + 1).strip_edges()
		var arrow := rest.rfind("->")
		if arrow < 0:
			return {}
		return {"t": "choice", "conds": conds, "text": rest.substr(0, arrow).strip_edges(), "to": rest.substr(arrow + 2).strip_edges()}
	if raw.begins_with("@"):
		var sp := raw.find(" ")
		var cmd := raw if sp < 0 else raw.substr(0, sp)
		var arg := "" if sp < 0 else raw.substr(sp + 1).strip_edges()
		match cmd:
			"@признак", "@признак~":
				var bar := arg.find("|")
				if bar < 0:
					return {}
				return {"t": "tell", "id": arg.substr(0, bar).strip_edges(), "text": arg.substr(bar + 1).strip_edges(), "subtle": cmd == "@признак~"}
			"@стойка":
				var o := {"t": "mix", "recipes": [], "min": 0, "max": 4}
				for tok in arg.split(" ", false):
					var kv := tok.split("=")
					if kv.size() != 2:
						return {}
					if kv[0] == "рецепты":
						o["recipes"] = Array(kv[1].split(","))
					elif kv[0] == "крепость":
						var mm := kv[1].split("-")
						o["min"] = int(mm[0])
						o["max"] = int(mm[mm.size() - 1])
				return o
			"@подано":
				return {"t": "served"}
			"@если":
				var a := arg.rfind("->")
				if a < 0:
					return {}
				return {"t": "if", "cond": arg.substr(0, a).strip_edges(), "to": arg.substr(a + 2).strip_edges()}
			"@флаг":
				return {"t": "flag", "id": arg}
			"@заметка":
				return {"t": "note", "text": arg}
			"@чаевые":
				return {"t": "tip", "n": int(arg)}
			"@состояние":
				return {"t": "gstate", "text": arg}
			"@обещание":
				return {"t": "promise", "text": arg}
			"@реплика":
				var c := arg.find(":")
				if c < 0:
					return {}
				return {"t": "ambient", "who": arg.substr(0, c).strip_edges(), "text": arg.substr(c + 1).strip_edges()}
			"@время":
				return {"t": "spend", "n": int(arg)}
			"@гость":
				return {"t": "guest", "id": arg}
			"@часы":
				# @часы 20:30-21:40 — сейчас 20:30, и до следующей отметки не позже 21:40. После полуночи: 24:00, 25:30…
				var span := []
				for part in arg.split("-"):
					var hm_parts := part.strip_edges().split(":")
					if hm_parts.size() != 2:
						return {}
					span.append(int(hm_parts[0]) * 60 + int(hm_parts[1]))
				return {"t": "clock", "n": span[0], "cap": span[span.size() - 1]}
			"@начало":
				var hhmm := arg.split(":")
				if hhmm.size() != 2:
					return {}
				return {"t": "start_at", "n": int(hhmm[0]) * 60 + int(hhmm[1])}
			"@запас":
				return {"t": "slack_set", "n": int(arg)}
			"@оплата":
				return {"t": "pay", "n": int(arg)}
			"@итог":
				return {"t": "summary", "text": arg}
			"@уходит":
				return {"t": "leave"}
			"@конец":
				return {"t": "end"}
		if HOST_CMDS.has(cmd):
			return {"t": "ext", "cmd": cmd.substr(1), "arg": arg}
		return {}
	var colon := raw.find(":")
	if colon > 0 and colon < 24:
		return {"t": "say", "who": raw.substr(0, colon).strip_edges(), "text": raw.substr(colon + 1).strip_edges()}
	return {}


func _validate() -> void:
	for k in knots:
		var arr: Array = knots[k]
		if arr.is_empty():
			errors.append("сцена «%s» пустая" % k)
			continue
		var last: Dictionary = arr[arr.size() - 1]
		if not (last["t"] in ["jump", "end", "choice"]):
			errors.append("сцена «%s» (строка %d) не заканчивается переходом -> или @конец" % [k, last["line"]])
		var in_mix := false
		for st in arr:
			if st.has("to") and not knots.has(st["to"]):
				errors.append("строка %d: нет сцены «%s»" % [st["line"], st["to"]])
			if st["t"] == "guest" and not Data.GUESTS.has(st["id"]):
				errors.append("строка %d: неизвестный гость «%s»" % [st["line"], st["id"]])
			if st["t"] == "mix":
				in_mix = true
				for r in st["recipes"]:
					if recipe(r).is_empty():
						errors.append("строка %d: нет рецепта «%s»" % [st["line"], r])
			if st["t"] == "served":
				in_mix = false
			var conds: Array = st.get("conds", [])
			if st["t"] == "if":
				conds = [st["cond"]]
			for c in conds:
				if not _cond_valid(c):
					errors.append("строка %d: непонятное условие [%s]" % [st["line"], c])
		if in_mix:
			errors.append("сцена «%s»: после @стойка нет @подано" % k)


func _cond_valid(c: String) -> bool:
	for p in ["признак:", "флаг:", "нет:", "напиток:", "рецепт:", "мин:", "крепость>=", "крепость<="] + HOST_CONDS:
		if c.begins_with(p):
			return true
	return false


# ---------------------------------------------------------------- проигрывание

## carry — флаги прошлых смен этой недели: гости помнят, как с ними обошлись.
func start(e: int, start_label: String = "shift.start", carry: Dictionary = {}) -> void:
	energy = e
	slack = int(round(Data.SLACK * slack_mult))
	slack_max = slack
	start_min = 19 * 60
	clock_at = -1
	base_pay = Data.BAR_BASE
	summary = []
	spent = 0
	flags = carry.duplicate()
	tips = {}
	notes = []
	promises = []
	bubble_feed = []
	visits = []
	chat = []
	guest = ""
	guest_gone = false
	guest_index = -1
	label = start_label
	pos = 0
	_run()


func clock() -> int:
	if clock_at >= 0:
		return min(clock_at + spent - clock_spent, clock_cap)
	return start_min + Data.GUEST_MIN * max(guest_index, 0) + spent


static func hm(m: int) -> String:
	return "%02d:%02d" % [(m / 60) % 24, m % 60]


func tired() -> bool:
	return energy < Data.TIRED_BELOW


func state_name() -> String:
	if energy >= 60:
		return "Бодр"
	if energy >= 30:
		return "Норма"
	if energy >= 10:
		return "Устал"
	return "Истощён"


func advance() -> void:
	if state == "line" or state == "left":
		_run()


func choose(i: int) -> void:
	if state != "choice" or i < 0 or i >= options.size():
		return
	var o: Dictionary = options[i]
	if not option_ok(o)[0]:
		return
	for c in o["conds"]:
		if c.begins_with("мин:"):
			_spend(int(c.substr(4)))
	var t: String = o["text"]
	if t.begins_with("* "):
		_push({"t": "action", "text": t.substr(2)})
	else:
		_push({"t": "say", "who": "Алекс", "text": t})
	options = []
	_goto(o["to"])
	_run()


func option_ok(o: Dictionary) -> Array:
	for c in o["conds"]:
		if not check(c):
			if c.begins_with("признак:"):
				return [false, "ты этого не заметил"]
			if c.begins_with("мин:"):
				return [false, "не хватит запаса"]
			return [false, ""]
	return [true, ""]


func option_cost(o: Dictionary) -> int:
	for c in o["conds"]:
		if c.begins_with("мин:"):
			return int(c.substr(4))
	return 0


## Каждое действие на стойке — следующая реплика гостя «пока ты мешаешь».
func mix_tick() -> void:
	if state == "mix" and chatter.size() > 0:
		chat.append(chatter.pop_front())


func serve(d: Dictionary) -> void:
	if state != "mix":
		return
	var r := match_recipe(d)
	var cat := "своё"
	if not r.is_empty():
		cat = "мимо"
		if order["recipes"].has(r["id"]):
			cat = "точно"
			if d["alc"] < order["min"]:
				cat = "слабее"
			elif d["alc"] > order["max"]:
				cat = "крепче"
	drink = {"cat": cat, "recipe": r.get("id", ""), "name": r.get("name", ""), "alc": d["alc"]}
	chatter = []
	if r.is_empty():
		_push({"t": "action", "text": "Ты ставишь перед гостем что-то своё — такого в книге нет. Крепость: %s." % Data.ALC_WORDS[d["alc"]]})
	else:
		_push({"t": "action", "text": "Ты ставишь «%s». Крепость: %s." % [r["name"], Data.ALC_WORDS[d["alc"]]]})
	_run()


func check(c: String) -> bool:
	if c.begins_with("признак:"):
		var id := c.substr(8)
		for t in tells:
			if t["id"] == id:
				return true
		return false
	if c.begins_with("флаг:"):
		return flags.has(c.substr(5))
	if c.begins_with("нет:"):
		return not flags.has(c.substr(4))
	if c.begins_with("напиток:"):
		return drink.get("cat", "") == c.substr(8)
	if c.begins_with("рецепт:"):
		return drink.get("recipe", "") == c.substr(7)
	if c.begins_with("мин:"):
		return slack >= int(c.substr(4))
	if c.begins_with("крепость>="):
		return int(drink.get("alc", -1)) >= int(c.substr(10))
	if c.begins_with("крепость<="):
		return drink.has("alc") and int(drink["alc"]) <= int(c.substr(10))
	if host != null and host.has_method("ext_check"):
		return host.ext_check(c, self)
	return false


func _run() -> void:
	var guard := 0
	while guard < 500:
		guard += 1
		if not knots.has(label):
			errors.append("нет сцены «%s»" % label)
			state = "end"
			return
		var arr: Array = knots[label]
		if pos >= arr.size():
			errors.append("сцена «%s» закончилась без перехода" % label)
			state = "end"
			return
		var st: Dictionary = arr[pos]
		pos += 1
		match st["t"]:
			"say", "narr", "thought":
				_push(st)
				state = "line"
				return
			"tell":
				if st["subtle"] and tired():
					hidden_tells += 1
					continue
				tells.append({"id": st["id"], "text": st["text"]})
				_push({"t": "tell", "text": st["text"]})
				state = "line"
				return
			"choice":
				options = [st]
				while pos < arr.size() and arr[pos]["t"] == "choice":
					options.append(arr[pos])
					pos += 1
				state = "choice"
				return
			"jump":
				_goto(st["to"])
			"if":
				if check(st["cond"]):
					_goto(st["to"])
			"mix":
				order = {"recipes": st["recipes"], "min": st["min"], "max": st["max"]}
				chatter = []
				while pos < arr.size() and arr[pos]["t"] != "served":
					chatter.append(arr[pos])
					pos += 1
				pos += 1
				state = "mix"
				return
			"served":
				pass
			"flag":
				flags[st["id"]] = true
			"note":
				notes.append({"guest": guest_name(), "text": st["text"]})
			"tip":
				tips[guest] = int(tips.get(guest, 0)) + int(st["n"])
			"gstate":
				guest_state = st["text"]
			"promise":
				if host != null and host.has_method("ext_cmd"):
					if host.add_promise(st["text"]):
						promises.append(st["text"])
					else:
						_push({"t": "narr", "text": "В телефоне уже три обещания, четвёртое я записать не смог."})
				elif promises.size() < Data.PROMISES_MAX:
					promises.append(st["text"])
			"ext":
				if host != null and host.has_method("ext_cmd"):
					host.ext_cmd(st["cmd"], st["arg"], self)
			"ambient":
				bubble_seq += 1
				bubble_feed.append({"id": bubble_seq, "who": st["who"], "text": st["text"]})
			"spend":
				_spend(int(st["n"]))
			"start_at":
				start_min = int(st["n"])
			"clock":
				clock_at = int(st["n"])
				clock_cap = int(st["cap"])
				clock_spent = spent
			"slack_set":
				var n := int(round(int(st["n"]) * slack_mult))
				slack = n - spent
				slack_max = n
			"pay":
				base_pay = int(st["n"])
			"summary":
				summary.append(st["text"])
			"guest":
				guest = st["id"]
				guest_index += 1
				guest_gone = false
				guest_state = ""
				tells = []
				hidden_tells = 0
				drink = {}
				order = {}
				chat = []
				tips[guest] = 0
			"leave":
				visits.append({"guest": guest, "name": guest_name(), "tips": int(tips.get(guest, 0)),
					"drink": drink.duplicate(), "state": guest_state, "hidden_tells": hidden_tells})
				state = "left"
				guest_gone = true
				return
			"end":
				state = "end"
				return
	errors.append("слишком много шагов без остановки — похоже на петлю")
	state = "end"


func _goto(l: String) -> void:
	label = l
	pos = 0


func _push(st: Dictionary) -> void:
	chat.append(st)


func _spend(n: int) -> void:
	slack -= n
	spent += n


func guest_name() -> String:
	return Data.GUESTS[guest]["name"] if Data.GUESTS.has(guest) else ""


func total_tips() -> int:
	var t := 0
	for k in tips:
		t += int(tips[k])
	return t


static func recipe(id: String) -> Dictionary:
	for r in Data.RECIPES:
		if r["id"] == id:
			return r
	return {}


static func match_recipe(d: Dictionary) -> Dictionary:
	for r in Data.RECIPES:
		var t: Array = r["taste"]
		if d["honey"] == t[0] and d["zest"] == t[1] and d["worm"] == t[2] and d["ice"] == r["ice"] and d["soda"] == r["soda"]:
			return r
	return {}
