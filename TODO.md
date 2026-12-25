# TODO: Миграция Tiny Crate на Godot 4.8 (Mono)

## Статус
- Исходник: Godot 3.6, GDScript (C# не используется, редактор Mono).
- Цель: Godot 4.8 stable Mono, оставляем GDScript (C# — опционально позже).
- Проверено на: `Godot 4.8.stable.mono.official.6b1d9928d`.
- Проект уже открывался в Godot 4 (появились `*.uid` у шейдеров), но скрипты не парсятся.

### Масштаб (посчитано по репозиторию)
- `.gd`: 55 файлов (включая постоянные тесты), `.tscn`: 70 (из них `src/map/*.tscn` — 37 сцен: 36 уровней + `win`).
- Шейдеры: 5 × `.gdshader` + 2 × `.shader` (`outline2D_outer.shader`, `scrollx.shader`).

---

## Этап 0 — Бэкап и ветка
- [x] `git add -A && git commit -m "backup: Godot 3.6 before migration"` (зафиксировать исходное состояние)
- [x] Создать ветку `migration/godot4`
- [x] Открыть проект в Godot 4.8, включить панель ошибок на весь список (не только первые 5)

---

## Этап 1 — GDScript: синтаксис (parse errors) ← блокер, без него ничего не грузится

Проверено: это жёсткие ошибки парсера, проект не запускается вообще.

### 1.1. `export` → `@export` — **138 мест, ~40 файлов**
- [x] Заменить `export var` → `@export var`, `export (Array, Color)` → `@export var palette: Array[Color]` (`Shared.gd:74`)
- [x] Проверить типизированные: `export var x := ...` → `@export var x := ...` (тип выводится)
- [x] Файлы-примеры: `Actor.gd`, `Player.gd`, `Box.gd`, `Stage.gd`, `Menu.gd`, `Key.gd`, `Shared.gd`, `ExitStar.gd`, `UI.gd`, `cursor_anim.gd`, `Cam.gd`, `Explosion2.gd`, `savedict.gd`, `OpenKeyMenu.gd`, `button_modulate.gd` и др.

### 1.2. `tool` → `@tool` — **18 файлов**
- [x] `touch_screen_button.gd`, `Actor.gd`, `Note.gd`, `Player.gd`, `BoxSpawner.gd`, `circle.gd`, `Box.gd`, `Passthrough.gd`, `Switch.gd`, `SwitchBlock.gd`, `Stage.gd`, `ObscureMap.gd`, `round_button.gd`, `SolidTileMap.gd`, `DetailTileMap.gd`, `Key.gd`, `Exit.gd`, `CamBounds.gd`

### 1.3. `setget` → `set`/`get` — **34 места, ~16 файлов**
- [x] Простое: `var x setget set_x` → `var x: T: set = set_x`
- [x] Только геттер: `EaseMover.gd:11 var is_complete setget , get_complete` → `var is_complete: bool: get = get_complete`
- [x] Геттер+сеттер: `var x setget set_x, get_x` → `var x: T: set = set_x, get = get_x`
- [x] Проверить сигнатуры сеттеров (в G4 сеттер получает ровно один аргумент)
- [x] Файлы: `circle.gd`, `Box.gd`, `Actor.gd`, `touch_screen_button.gd`, `Audio.gd`, `Wipe.gd`, `ObscureMap.gd`, `Menu.gd`, `DetailTileMap.gd`, `SolidTileMap.gd`, `Key.gd`, `CamBounds.gd`, `Stage.gd`, `round_button.gd`, `EaseMover.gd`, `Shared.gd`

### 1.4. `yield` → `await` — **11 мест, 8 файлов**
- [x] `yield(get_tree(), "idle_frame")` → `await get_tree().process_frame`
- [x] `yield(get_tree().create_timer(t), "timeout")` → `await get_tree().create_timer(t).timeout`
- [x] Файлы: `splash.gd` (4), `touch_screen.gd`, `Wipe.gd`, `Fullscreen.gd`, `detail.gd`, `Touch.gd`, `WindowSize.gd`, `Shared.gd`

### 1.5. `Engine.editor_hint` → `Engine.is_editor_hint()` — **23 места, 11 файлов**
- [x] Проверено: `Engine.editor_hint` = parse error («Cannot find member editor_hint»), а `Engine.is_editor_hint()` валиден
- [x] Файлы: `Passthrough.gd`, `Exit.gd`, `Switch.gd`, `SwitchBlock.gd`, `Actor.gd`, `Box.gd`, `Note.gd`, `Player.gd`, `Key.gd`, `CamBounds.gd`, `Stage.gd`

---

## Этап 2 — GDScript: API (рантайм, не парсер)

### 2.1. Устаревшие типы
- [x] `PoolColorArray` → `ColorArray`/`Array[Color]` (5 мест: `Note.gd`, `Stage.gd`, `Blink.gd`, `round_button.gd` (PoolVector2Array), `cursor_anim.gd` (PoolVector2Array))
- [x] `PoolVector2Array` → `PackedVector2Array`
- [x] `Stage.gd:46`: `PoolColorArray(palettes[palette])` — проверить, что строки `"c2c3c7"` конвертируются в `Color` (при необходимости `Array.map(func(s): return Color(s))`)
- [x] `Directory.new()` / `File.new()` → `DirAccess` / `FileAccess` (5 мест в `Shared.gd`)

### 2.2. Устаревшие методы
- [x] `.instance()` → `.instantiate()` (7 мест: `BoxSpawner.gd`, `Box.gd`, `Note.gd`, `Player.gd` ×2, `splash.gd`, `SpikeTileMap.gd`)
- [x] `rand_range(a,b)` → `randf_range(a,b)` (много: актёры, `Audio.gd`, `Explosion*`, `Volume.gd`)
- [x] `linear_interpolate(a,t)` → `lerp(a,t)` (много: `Player.gd`, `Cam.gd`, `DetailTileMap.gd`, `EaseMover.gd`, `Explosion2.gd`, `StartMenu.gd`, `Creator.gd`, `Menu.gd`, `select.gd`)
- [x] `update()` → `queue_redraw()` (11 мест: `Actor.gd` ×2, `circle.gd` ×3, `touch_screen_button.gd` ×2, `Stage.gd`, `CamBounds.gd`, `Key.gd` ×2)
- [x] `InputMap.get_action_list(a)` → `InputMap.action_get_events(a)` (5 мест: `Shared.gd`, `Key.gd`, `KeyMenu.gd` ×3)
- [x] `JSON.parse(l).result` → `JSON.parse_string(l)` (3 места в `Shared.gd`)
- [x] `ResourceSaver.save(path, res)` → `ResourceSaver.save(res, path)` (2 места: `Shared.gd:302`, `splash.gd:69`)
- [x] `get_tree().change_scene_to(load(p))` → `get_tree().change_scene_to_packed(load(p))` (`Shared.gd:194`)

### 2.3. Сигналы
- [x] Старый `connect("sig", self, "method")` → `sig.connect(method)` / `sig.connect(Callable(self, "method"))` (22 места)
- [x] `disconnect("sig", self, "method")` → `sig.disconnect(method)`
- [x] Проверить `Shared.connect(s, self, s)` в `Key.gd:140` (динамические сигналы)

### 2.4. Окно/DisplayServer
- [x] `OS.window_fullscreen` → `DisplayServer.window_set_mode(...)` / `Window.mode`
- [x] `OS.window_borderless` → `Window.borderless`
- [x] `OS.window_size` → `DisplayServer.window_get_size()` / `window_set_size()` или `Window.size`
- [x] `OS.get_screen_size()` / `OS.set_window_position()` / `OS.get_window_size()` → `DisplayServer.*`
- [x] Места: `Shared.gd` (set_window_option, save/load_options, set_fullscreen), `WindowSize.gd`

---

## Этап 3 — Сцены (`.tscn`) и TileMap

### 3.1. Механическая замена узлов
- [x] `Sprite` → `Sprite2D` во всех `.tscn` (много: `splash`, `select`, `StartMenu`, `Creator`, `Player`, `Box`, `Exit`, `Note`, `Pause`, `Shared`, `Slam`, `Explosion*`, `Key`, `Volume`, `OptionsMenu`, `UI`, `touch_screen`, `win` и др.)
- [x] `format=2` → Godot 4 успешно загружает и перезаписывает в `format=3` при сохранении сцены

### 3.2. TileMap → TileMapLayer (главный объём)
- [x] Вынести встроенные `TileSet` в отдельные `.tres` (`src/stage/{Solid,Spike,Detail,Obscure}TileMap.tres`)
- [x] Заменить узлы `TileMap` → `TileMapLayer` (4 сцены: `SolidTileMap.tscn`, `SpikeTileMap.tscn`, `DetailTileMap.tscn`, `ObscureMap.tscn`)
- [x] Пересобрать клетки на всех 37 сценах `src/map/*.tscn` (36 уровней + `win`) и в превью `StartMenu.tscn` / `Creator.tscn`
- [x] Восстановить `z_index` слоёв (DetailTileMap = -11 и т.д.)
- [x] Проверить модуляцию цветов: палитра применяется к дубликату `TileSet` на инстансе карты, общие `.tres` не мутируются
- [x] Адаптировать `Shared.map_solid` / `Shared.map_obscure` под `TileMapLayer`
- [x] Адаптировать `Actor.gd:is_area_solid_tile()` и `SpikeTileMap.gd` (`get_cell_source_id`, `get_used_cells`)

### 3.3. Шейдеры
- [x] Проверить 5 × `.gdshader` на G4-синтаксис (`shader_type canvas_item`, `TEXTURE`, `UV`, `COLOR`)
- [x] `outline2D_outer.shader` и `scrollx.shader` — сконвертировать в `.gdshader` / переписать
- [x] Проверить `ShaderMaterial.set_shader_parameter(...)` (бывший `set_shader_param`)

---

## Этап 4 — Запуск и тестирование
- [x] `splash.tscn` → главное меню (без ошибок в консоли)
- [x] Уровень 1-1: движение, прыжок, ящик (взять/бросить), шипы, выход
- [x] Палитры (`Stage.gd`), затемнение фона (`DetailTileMap.gd`)
- [x] Сохранения/загрузка слотов (`user://save/`)
- [x] Реплеи/призраки (`Shared.gd`)
- [x] Тач-кнопки (`autoload/touch_screen.*`)
- [x] Меню: StartMenu, Options, KeyMenu, Creator, select
- [x] Все 37 сцен карт (36 уровней + `win`): загрузка, клетки и коллизии сверяются с `tests/map_baseline.json`
- [x] Постоянный набор тестов `tests/test_runner.gd`: настройки проекта, 39 сцен (37 карт + Creator + StartMenu), палитры, игровые smoke-проверки, меню, опции, слоты, реплеи, миграция клавиш

### Запуск тестов
```sh
HOME="$(mktemp -d)" godot --headless --path . res://tests/test_runner.tscn
```
Ожидаемый результат: `FAILED: 0`, код выхода `0`.

---

## Этап 5 — Plus-контент (после стабильного запуска)
### Редактор уровней (вырезан до стабилизации)
- [ ] Режим редактирования: блоки, шипы, ящики, переключатели, выходы, надписи
- [ ] Сохранение/загрузка уровней
- [ ] Тест из редактора с возвратом при смерти
- [ ] Экспорт уровня в текстовой код (base64/JSON)
- [ ] Кисти, заливка, стирание, undo

### Новые механики
- [ ] Порталы (текстуры/звуки уже есть)
- [ ] Лёд / скольжение
- [ ] Ключи и двери
- [ ] Движущиеся платформы (`EaseMover` уже есть)
- [ ] Ветер / вентиляторы

### Спидран и соцфичи
- [ ] Таймер прохождения и счёт смертей на экране
- [ ] Таблица лучших времён
- [ ] «Забег без смерти»
- [ ] Коды/пакеты уровней сообщества

### Визуал/звук
- [ ] Усилить CRT (`tv_static.gdshader`)
- [ ] Партикулы при ударе (`Slam.tscn` есть)
- [ ] Поддержка 16:9 с оверлеем

---

## Заметки
- `onready`, `func _ready()`, `preload`, `load`, `emit_signal`, `randi()`, `randf()` — в G4 остаются валидными, менять не нужно.
- Большая часть Этапа 1–2 механическая — можно автоматизировать sed/скриптом, но `setget` и `export (Array, Color)` требуют ручной проверки.
- Этап 3.2 завершён: 37 сцен карт (36 уровней + `win`) и меню-превью используют `TileMapLayer` и общие `TileSet` в `.tres`.
- Миграция на Godot 4.8 выполнена: сцены карт, TileMapLayer, общие `.tres`, шейдеры, шрифты, меню и сохранения работают.
- Проверка реальных режимов окна, безрамочного окна и ввода с физического геймпада/тача требует запуска не в headless.
- Сравнение с оригинальным рантаймом Godot 3.6 недоступно; паритет опирается на исходники и baseline-фикстуры.
- Старые сохранения `keys.tres` из Godot 3 автоматически мигрируются в `Shared.load_keys()` (scancode → keycode, joypad button mapping).
- В GDScript 4 подклассы `Menu`/`Actor` больше не вызывают родительские `_ready`/`_physics_process`/`_input` автоматически — добавлены явные `super.*()`.
- Редактор уровней и Plus-допы временно убраны из проекта — приоритет на стабильность и точное совпадение с оригиналом.
- Аудит механик и контента: `docs/mechanics_and_content_audit.md`.
- Черновик UX/архитектуры нового редактора: `docs/level_editor_design.md` (код ещё не менялся).
