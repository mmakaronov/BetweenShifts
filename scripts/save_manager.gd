extends Node
## Мост State ↔ Dialogic.Save. Слот — владелец Dialogic; JSON состояния недели кладём рядом.

const STATE_DIR := "user://saves/"

func _ready() -> void:
	if not DirAccess.dir_exists_absolute(STATE_DIR):
		DirAccess.make_dir_recursive_absolute(STATE_DIR)

func _state_path(slot_name: String) -> String:
	return STATE_DIR.path_join(slot_name + "_state.json")

## Пишет в слот контрольную точку — состояние на начало текущего этапа (State.checkpoint_data).
## Поэтому сохранять можно в любой момент: загрузка вернёт к началу этапа без двойных начислений.
func save_to_slot(slot_name: String) -> Error:
	var data: Dictionary = State.checkpoint_data
	if data.is_empty():
		return ERR_UNAVAILABLE
	var info := {
		"name": slot_name.capitalize(),
		"date": Time.get_datetime_dict_from_system(),
		"day": State.DAYS[int(data.get("day_i", 0))],
		"time": data.get("time", 0),
		"energy": data.get("energy", 0),
		"money": data.get("money", 0),
		"stage": data.get("save_stage", "")
	}
	var err := Dialogic.Save.save(slot_name, false, Dialogic.Save.ThumbnailMode.TAKE_AND_STORE, info)
	if err != OK:
		return err
	var path := _state_path(slot_name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data))
	file.close()
	return OK

func load_from_slot(slot_name: String) -> bool:
	if not Dialogic.Save.has_slot(slot_name):
		return false
	if Dialogic.Save.load(slot_name) != OK:
		return false
	var path := _state_path(slot_name)
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return false
	State.load_save_data(data)
	return true

func has_slot(slot_name: String) -> bool:
	return Dialogic.Save.has_slot(slot_name)

func delete_slot(slot_name: String) -> Error:
	var err := Dialogic.Save.delete_slot(slot_name)
	if err != OK:
		return err
	var path := _state_path(slot_name)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return OK

func has_any_slot() -> bool:
	return not Dialogic.Save.get_latest_slot().is_empty()

func get_latest_slot() -> String:
	return Dialogic.Save.get_latest_slot()
