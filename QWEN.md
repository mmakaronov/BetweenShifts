# QWEN.md — Between Shifts

## 1. Проект
2D-игра на Godot 4.7.2, GDScript 2.0. Одна неделя Алекса: днём офис «Сверка», вечером бар и сюжетные сцены.
Два слоя интерфейса:
- собственные Godot-сцены/скрипты (офис, бар, `main.gd`, `state.gd`, `story_view.gd`);
- Dialogic 2.0-Alpha-20 для меню, диалогов и лога (стиль и часть данных пока в `template/`).

## 2. Структура (важно)
- `scripts/state.gd` — autoload `State`, единственный источник правды.
- `scripts/main.gd` — цикл недели (утро → офис → бар → вечер → сон → финал).
- `scripts/story_engine.gd`, `scripts/story_view.gd` — собственный движок текстовых сцен.
- `scripts/office/` — «Сверка» и мини-задачи.
- `scripts/bar/` — логика бара (`bar_data.gd`, `bar_view.gd`) и сценарии `data/dialogue/bar/*.txt`.
- `data/story/*.txt` — тексты сюжетных сцен.
- `scenes/main.tscn` — главная сцена игры.
- `tests/` — проверки и визуализатор арта:
  - `tests/art_check.gd`, `art_check.tscn` — листает экраны, содержит `SCREENS` и `SIZES` (список нужных файлов и их размеров для художника);
  - `tests/lint_story.gd`, `week_test.gd`, `load_all.gd`, `shot_game.gd`.
  **Не удалять и не игнорировать `tests/*.gd` и `*.tscn`**: это справочник по ассетам и валидация.
- `art/` — арт. В `art/placeholders/` стоит `.gdignore` — это нормально.
- `ui/art.gd` — загрузка арта, `ui/coach.gd`, `ui/fonts.gd`.
- `template/` — read-only донор из Dialogic Fantasy Template:
  - `template/DialogicFantasyMenu/` — меню;
  - `template/DialogicFantasyStyle/` — стиль Dialogic;
  - `template/TestStuff/` — персонажи `.dch`, `test_glossary.tres`, `bar_scene.dtl` (на них ещё ссылается `project.godot`).
  Не удалять `template/` и не переименовывать его папки без явной задачи.
- `addons/dialogic/` — плагин. Версию не менять.
- `Godot*.exe` лежит вне проекта (уровнем выше); `Играть.bat` и `Проверить арт.bat` ищут его сами.

## 3. Архитектурные правила
1. `State` — единственный источник правды (энергия, деньги, день, время, доверие, обещания, флаги, навыки, смены, `office`). Не дублировать эти данные в сценах и Dialogic.
2. Dialogic — только меню/диалоги/лог. Цикл дня, «Сверка», бар и мини-задачи — собственные сцены Godot.
3. Две системы сохранений сосуществуют:
   - `State.save_game()` → `user://week.json` (сохранение недели, вызывается в начале дня);
   - слоты Dialogic для его таймлайнов.
   Не смешивать их без явной задачи. При связке меню:
   `Start New` → `get_tree().change_scene_to_file("res://scenes/main.tscn")`;
   `Load` → `State.load_game()` и переход в `main.tscn`;
   `Save`/`History` — либо скрыть, либо явно привязать к `State`.
4. Свой текстовый движок (`story_engine.gd`, `scripts/bar/`) не переписывать без запроса. Перенос в Dialogic — отдельная задача.
5. В `main.gd`, `story_view.gd`, `office_view.gd`, `bar_view.gd` зашиты `W=1600`, `H=900` и абсолютные координаты. В `project.godot` сейчас 1920×1080 с `aspect="expand"`. Не менять разрешение и координаты без явной задачи.
6. Пути должны быть актуальными:
   - `res://scripts/office/...`, `res://scripts/bar/...`, `res://data/story/...`, `res://scripts/story_engine.gd`, `res://scripts/story_view.gd`, `res://ui/...`.
   Не возвращать старые `res://office/...`, `res://bar/...`, `res://story/...`.

## 4. Арт и работа с ассетами
- Требуемые имена и размеры смотреть в `tests/art_check.gd` (`SCREENS`, `SIZES`).
- Быстрая проверка: `Проверить арт.bat` или `tests/art_check.tscn`.
- Статусы в `art_check`: «готово», «заглушка», «размер не тот».
- При вставке нового арта класть файл в `art/...` с нужным расширением/именем; если картинка не обновилась — нажать «Обновить картинки» (вызывает `Art.clear_cache()`).
- `art/placeholders/.gdignore` не удалять без запроса; если нужен доступ к заглушке — копировать в `art/characters` / `art/backgrounds`.
- Не ссылаться из рабочего кода на `template/Assets/...`: для своих сцен копировать нужный файл в `art/`.

## 5. GDScript / Godot
- Строго Godot 4.x GDScript 2.0: `@export`, `@onready`, `signal`, `await`, `Callable`, типизация где возможно.
- Не использовать `yield`, не переименовывать узлы в `.tscn`/`.tres` без запроса.
- Не выполнять массовые git-операции (`git add .`, `reset --hard`, `clean -fd`) без запроса.
- Не менять `project.godot`, `addons/`, `template/`, `.godot/` без явного запроса.

## 6. Известные предупреждения/долги (не чинить самовольно)
- Жёлтые warnings (`mini`, `diff`, `hm`, `size`, `wrap`) — не ошибки.
- Две системы сохранений.
- `template/TestStuff/*.dch` и `test_glossary.tres` используются Dialogic; `template/` пока нельзя удалять.
- В корне нет `Godot*.exe` — так задумано.

## 7. Порядок работы с задачей
1. Прочитать только нужные файлы.
2. Сформулировать план (2–5 пунктов) и список изменяемых файлов.
3. Если задача затрагивает `State`, `main.gd`, сохранения, разрешение, `template/` или `tests/art_check.gd` — дождаться подтверждения.
4. Вносить минимальные изменения, не рефакторить «заодно».
5. В конце указать, как проверить в Godot (F5, F6 по сцене, `Проверить арт.bat`, ожидаемый результат).
