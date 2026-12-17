extends Node
## Звук игры. Фон места (музыка или шум) меняется плавно, эффекты — короткие.
## Громкость — ползунки «Музыка / Звуки / Интерфейс» в настройках главного меню (шины Music, SFX, UI_SFX).
## Звуки синтезированы скриптом tools/make_sounds.py; щелчки кнопок — Kenney UI Audio (CC0).

const DIR := "res://assets/sounds/"
## фон: [файл, громкость дБ]
const BEDS := {
	"bar": ["music_bar.wav", -9.0],
	"calm": ["music_calm.wav", -11.0],
	"office": ["amb_office.wav", -12.0],
	"street": ["amb_street.wav", -11.0],
	"morning": ["amb_morning.wav", -12.0],
	"room": ["amb_room.wav", -16.0],
	"train": ["train.wav", -10.0],
}
## место в сценах -> фон; места, которых нет, фон не меняют (телефон, крупные планы)
const PLACE_BED := {
	"квартира": "calm", "квартира_утро": "morning", "улица": "street", "улица_утро": "morning",
	"офис": "office", "офис_холл": "office", "кабинет": "office", "кафе": "calm",
	"бар": "bar", "бар_пустой": "calm", "город": "street", "ночь": "calm",
	"поезд": "train", "поезд_вечер": "train", "поезд_окно": "train", "поезд_вещи": "train",
	"темнота": "",
}
## эффект: [файл, громкость дБ, шина]
const FX := {
	"click": ["ui_click.ogg", -8.0, "UI_SFX"],
	"choice": ["ui_choice.ogg", -6.0, "UI_SFX"],
	"hint": ["hint.wav", -6.0, "UI_SFX"],
	"вибрация": ["buzz.wav", -4.0, "SFX"],
	"ice": ["ice.wav", -6.0, "SFX"],
	"pour": ["pour.wav", -8.0, "SFX"],
	"drop": ["drop.wav", -8.0, "SFX"],
	"serve": ["serve.wav", -5.0, "SFX"],
	"coins": ["coins.wav", -7.0, "SFX"],
	"колокольчик": ["bell.wav", -8.0, "SFX"],
	"paper": ["paper.wav", -6.0, "SFX"],
	"stamp": ["stamp.wav", -4.0, "SFX"],
	"whoosh": ["whoosh.wav", -9.0, "SFX"],
}
const FADE := 1.2

var bed := ""
var players: Array[AudioStreamPlayer] = []
var front := 0
var fx_pool: Array[AudioStreamPlayer] = []
var cache := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = _bus("Music")
		p.volume_db = -80
		add_child(p)
		players.append(p)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		fx_pool.append(p)
	get_tree().node_added.connect(_on_node)


func _bus(name: String) -> StringName:
	return StringName(name) if AudioServer.get_bus_index(name) >= 0 else &"Master"


func _load(file: String) -> AudioStream:
	if cache.has(file):
		return cache[file]
	var s: AudioStream = null
	if ResourceLoader.exists(DIR + file):
		s = load(DIR + file)
	cache[file] = s
	return s


## Фон по имени из BEDS; "" — тишина. Тот же фон не перезапускается.
func set_bed(id: String) -> void:
	if id == bed:
		return
	bed = id
	var old := players[front]
	_fade(old, -80.0, true)
	if id == "" or not BEDS.has(id):
		return
	var s := _load(BEDS[id][0])
	if s == null:
		return
	s = _looped(s)
	front = 1 - front
	var p := players[front]
	p.stream = s
	p.volume_db = -40.0
	p.play()
	_fade(p, float(BEDS[id][1]), false)


func bed_for_place(place: String) -> void:
	if PLACE_BED.has(place):
		set_bed(PLACE_BED[place])


func _fade(p: AudioStreamPlayer, to_db: float, stop_after: bool) -> void:
	if p.has_meta("tw"):
		var old: Tween = p.get_meta("tw")
		if old.is_valid():
			old.kill()
	if not p.playing:
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", to_db, FADE)
	if stop_after:
		tw.tween_callback(p.stop)
	p.set_meta("tw", tw)


func _looped(s: AudioStream) -> AudioStream:
	if s is AudioStreamWAV and s.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		var w: AudioStreamWAV = s.duplicate()
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(round(w.get_length() * w.mix_rate))
		return w
	if s is AudioStreamOggVorbis or s is AudioStreamMP3:
		s.loop = true
	return s


func play(id: String, pitch_jitter: float = 0.0) -> void:
	if not FX.has(id):
		return
	var s := _load(FX[id][0])
	if s == null:
		return
	var p: AudioStreamPlayer = null
	for q in fx_pool:
		if not q.playing:
			p = q
			break
	if p == null:
		p = fx_pool[0]
	p.stream = s
	p.bus = _bus(FX[id][2])
	p.volume_db = float(FX[id][1])
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


## Каждая кнопка игры щёлкает. Своё звучание — meta "sfx" (пустая строка — тихо).
## Кнопки меню Dialogic звучат сами, их не трогаем.
func _on_node(n: Node) -> void:
	if not (n is BaseButton):
		return
	if n.owner != null and String(n.owner.scene_file_path).begins_with("res://template/"):
		return
	n.pressed.connect(_on_button.bind(n))


func _on_button(b: BaseButton) -> void:
	if not is_instance_valid(b):
		return
	var id: String = b.get_meta("sfx", "click")
	if id != "":
		play(id, 0.04)
