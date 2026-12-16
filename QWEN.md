# QWEN.md — Between Shifts

## 1. Проект
2D-игра на Godot 4.7.2 (GDScript 2.0). Одна неделя Алекса: днём офис «Сверка», вечером бар и сюжетные сцены.
Два слоя:
- собственные Godot-сцены/скрипты менеджера (офис, бар, сцены недели, `State`, `main.gd`);
- Dialogic 2.0-Alpha-20 для главного меню, стиля и части UI (`template/`), а также как владелец слотов сохранений.

## 2. Структура (важно)
- `scripts/state.gd` — autoload `State`, единственный источник правды (`get_save_data()`/`load_save_data()`, `save_stage`, `test_jump`, `office_entry_*`, `bar_entry_*`, `office`).
- `scripts/save_manager.gd` — autoload `SaveManager`: мост `State` ↔ `Dialogic.Save`, JSON `user://saves/<slot>_state.json`.
- `scripts/main.gd` — цикл недели, титул, утро/вечер/сон/финал, `_resume_stage`, масштабирование 1600×900 под viewport.
- `scripts/story_engine.gd`, `scripts/story_view.gd` — движок и экран текстовых сцен.
- `scripts/office/` — «Сверка» (`game.gd`, `data.gd`, `office_view.gd`, мини-задачи).
- `scripts/bar/` — бар (`bar_data.gd`, `bar_view.gd`, `dialogue/*.txt`, пузыри).
- `data/story/*.txt` — сцены недели.
- `data/test_entry.dtl` — тестовый Dialogic-таймлайн выбора «Офис»/«Бар» из главного меню.
- `scenes/main.tscn` — сцена недели.
- `ui/` — `art.gd`, `coach.gd`, `fonts.gd`, `save_panel.gd` (панель сохранений по Esc/кнопке).
- `art/` — `office/`, `backgrounds/`, `placeholders/` (`.gdignore` — не удалять).
- `template/` — Dialogic Fantasy Template (`DialogicFantasyMenu/`, `DialogicFantasyStyle/`, `TestStuff/`, `Assets/`). Read-only донор.
- `addons/dialogic/` — плагин. Версию не менять.
- `tests/` — `art_check.gd/.tscn`, `lint_story.gd`, `week_test.gd`, `load_all.gd`, `shot_game.gd`. Не игнорировать и не удалять.
- `tools/`, `Играть.bat`, `Проверить арт.bat`. `Godot*.exe` лежит вне проекта (уровнем выше).

## 3. Критичные правила по autoload-ам и проверке парсинга
1. **`State`, `SaveManager`, `Dialogic` — autoload-синглтоны.** Вызывать напрямую: `State.day()`, `SaveManager.save_to_slot("slot_0")`, `Dialogic.Save.load(slot)`.
2. **НЕЛЬЗЯ:**
   - писать `class_name SaveManager` / `class_name State` в их скриптах;
   - объявлять `const SaveManager = preload(...)`, `const State = preload(...)`;
   - использовать `var SaveManager: Node = get_node("/root/SaveManager")` (ломает типизацию/вызовы методов);
   - менять имена их методов для «обхода конфликтов».
3. **ЗАПРЕЩЕНО проверять парсинг через `--headless --check-only --script ...`**. В этом режиме autoload-ы не регистрируются — Godot выдаёт ложные `Identifier not found: State` / `SaveManager`.
   Проверка только:
   - открыть проект в редакторе Godot (панель «Отладчик»);
   - или запустить сцену-тест с загрузкой проекта: `godot --headless --path . res://tests/load_all.tscn` (и аналогичные `tests/*.tscn`).

## 4. Вход в игру, Dialogic и CanvasLayer
1. `run/main_scene` = `res://template/DialogicFantasyMenu/main_menu.tscn`.
2. `Start New` в меню → `Dialogic.start("test_entry")` (варианты «Офис»/«Бар») → сигнал `TEST_OFFICE` / `TEST_BAR`:
   - `Dialogic.end_timeline()` (если есть) + `Dialogic.clear()`;
   - скрыть CanvasLayer-слои Dialogic (`visible = false`), иначе нижняя панель `History Skip...` и полноэкранный перехватчик мыши блокируют клики в баре/офисе;
   - `State.test_jump = "office"/"bar"`;
   - `get_tree().change_scene_to_file("res://scenes/main.tscn")`.
3. В `scripts/main.gd._ready()`:
   - сразу скрыть слои Dialogic (`_hide_dialogic_layers()`);
   - если `State.test_jump != ""` — забрать значение, обнулить, вызвать `_jump_tuesday(where)` и `return`;
   - иначе — `_resume_stage(State.save_stage)` при наличии слота, либо `_title()`.
4. При возврате в `main_menu.tscn` слои Dialogic снова сделать видимыми перед `Dialogic.start(...)`.
5. В `main_menu.gd` в `_on_button_pressed` звук кнопки играть только если узел ещё в дереве (`is_inside_tree()`), иначе предупреждение `Playback can only happen when a node is inside the scene tree`.

## 5. Сохранения (вариант A — чекпоинт)
1. **Владелец слотов — `Dialogic.Save`.** `SaveManager` дописывает рядом JSON `State`.
   - `save_to_slot(slot)`: `Dialogic.Save.save(slot, false, ThumbnailMode.TAKE_AND_STORE, slot_info)` + запись `State.get_save_data()`.
   - `load_from_slot(slot)`: `Dialogic.Save.load(slot)` + чтение JSON в `State.load_save_data()`.
   - Методы: `save_to_slot`, `load_from_slot`, `has_slot`, `delete_slot`, `has_any_slot`, `get_latest_slot`.
2. **Режим сохранения:** только на стадиях `card`, `morning`, `office`, `bar_<day>`, `close`, `evening`, `schedule`. Не сохранять в `story_*`, `sleep`, `ending`, `final`.
3. **Чекпоинт офиса/бара:** при загрузке `office` / `bar_<day>` откатывать `State.energy`/`State.time` к `office_entry_*` / `bar_entry_*`, затем собирать `steps` и запускать `_next_step()`. Не вызывать экраны напрямую в обход `steps`.
4. **Автосейв:** в `_start_day()` ставить `State.save_stage = "card"`, сбрасывать `*_entry_*`, сохранять в `"autosave"`.
5. **Ручное сохранение:** F5 → `SaveManager.save_to_slot("slot_0")`.
6. **`ui/save_panel.gd`** (Esc/кнопка поверх `main.gd`): не удалять `save_panel` в `_clear()`. Esc сначала закрывает внутренние оверлеи бара/офиса (`overlay`, `sel`), затем панель/меню.
7. Старый `user://week.json` (`State.save_game`/`load_game`) можно оставлять как fallback, но новые пути вести через `SaveManager`.

## 6. Разрешение и масштаб
- В `project.godot` холст `1920×1080`, `canvas_items`, `expand` — под меню темплейта.
- `main.gd`, `story_view.gd`, `office_view.gd`, `bar_view.gd` верстались под `1600×900`.
- **Не менять внутренние координаты этих view-скриптов.** Масштабирование делается в `main.gd`: корневой размер `Vector2(W, H)` и `scale = viewport / (W, H)`, а дочерние view получают `PRESET_FULL_RECT`.
- Не менять `project.godot` без явной задачи.

## 7. Что нельзя трогать без явного запроса
- `scripts/office/office_view.gd`, `scripts/bar/bar_view.gd`, `scripts/story_view.gd` — их текстовые окна/логика менеджера остаются.
- `scripts/state.gd` (кроме согласованных полей сохранения), `scripts/office/game.gd`, `scripts/bar/bar_data.gd`.
- `project.godot`, `addons/`, `template/` (кроме `template/DialogicFantasyMenu/` при задачах по меню), `.godot/`, `art/placeholders/.gdignore`.
- Формат сценариев `data/story/*.txt` и `scripts/bar/dialogue/*.txt` — не переписывать на Dialogic без отдельного решения.
- Не ссылаться из кода на `template/Assets/...` (копировать нужное в `art/`).

## 8. GDScript 2.0 — грабли, на которых уже спотыкались
- Не объявлять одну переменную дважды в одной функции/блоке (`day`, `idx`).
- Не использовать `:=` для значений, где справа `Variant` (`JSON.parse_string`, `Dictionary.get`, `get_node().prop`): писать явный тип или `=`.
- `as Dictionary` не спасает от Variant-вывода — лучше обычное присваивание с проверкой `typeof(...) == TYPE_DICTIONARY`.
- Жёлтые warnings (`SHADOWED_VARIABLE_BASE_CLASS`, `STATIC_CALLED_ON_INSTANCE`, `CONFUSABLE_LOCAL_DECLARATION`) — не ошибки; исправлять только по запросу.

## 9. Порядок работы с задачей
1. Прочитать только нужные файлы (не индексировать `.godot/`, `addons/`, `art/`, `template/Assets/`).
2. Сформулировать план (2–5 пунктов) и список изменяемых файлов.
3. Если задача затрагивает `State`, `main.gd`, `SaveManager`, вход/меню, разрешение, `template/` или `tests/art_check.gd` — дождаться подтверждения.
4. Вносить минимальные изменения, не рефакторить «заодно», не запускать CLI-проверки парсинга.
5. В конце указать, как проверить в редакторе Godot: F5 / F6 по сцене, `Проверить арт.bat`, ожидаемый результат. Вывести `git diff --stat`.
