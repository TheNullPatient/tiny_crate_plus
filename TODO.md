# TODO: Миграция Tiny Crate на Godot 4.8 (Mono)

## Статус
- Исходник: Godot 3.6, GDScript (C# не используется, редактор Mono).
- Цель: Godot 4.8 stable Mono, оставляем GDScript (C# — опционально позже).
- Проверено на: `Godot 4.8.stable.mono.official.6b1d9928d`.
- Проект уже открывался в Godot 4 (появились `*.uid` у шейдеров), но скрипты не парсятся.

### Масштаб (посчитано по репозиторию)
- `.gd`: 56 файлов, `.tscn`: 70+ (из них `src/map/*.tscn` — 42 уровня).
- Шейдеры: 5 × `.gdshader` + 2 × `.shader` (`outline2D_outer.shader`, `scrollx.shader`).

---

## Этап 0 — Бэкап и ветка
- [ ] `git add -A && git commit -m "backup: Godot 3.6 before migration"` (зафиксировать исходное состояние)
- [ ] Создать ветку `migration/godot4`
- [ ] Открыть проект в Godot 4.8, включить панель ошибок на весь список (не только первые 5)

---

## Этап 1 — GDScript: синтаксис (parse errors) ← блокер, без него ничего не грузится

Проверено: это жёсткие ошибки парсера, проект не запускается вообще.

### 1.1. `export` → `@export` — **138 мест, ~40 файлов**
- [ ] Заменить `export var` → `@export var`, `export (Array, Color)` → `@export var palette: Array[Color]` (`Shared.gd:74`)
- [ ] Проверить типизированные: `export var x := ...` → `@export var x := ...` (тип выводится)
- [ ] Файлы-примеры: `Actor.gd`, `Player.gd`, `Box.gd`, `Stage.gd`, `Menu.gd`, `Key.gd`, `Shared.gd`, `ExitStar.gd`, `UI.gd`, `cursor_anim.gd`, `Cam.gd`, `Explosion2.gd`, `savedict.gd`, `OpenKeyMenu.gd`, `button_modulate.gd` и др.

### 1.2. `tool` → `@tool` — **18 файлов**
- [ ] `touch_screen_button.gd`, `Actor.gd`, `Note.gd`, `Player.gd`, `BoxSpawner.gd`, `circle.gd`, `Box.gd`, `Passthrough.gd`, `Switch.gd`, `SwitchBlock.gd`, `Stage.gd`, `ObscureMap.gd`, `round_button.gd`, `SolidTileMap.gd`, `DetailTileMap.gd`, `Key.gd`, `Exit.gd`, `CamBounds.gd`

### 1.3. `setget` → `set`/`get` — **34 места, ~16 файлов**
- [ ] Простое: `var x setget set_x` → `var x: T: set = set_x`
- [ ] Только геттер: `EaseMover.gd:11 var is_complete setget , get_complete` → `var is_complete: bool: get = get_complete`
- [ ] Геттер+сеттер: `var x setget set_x, get_x` → `var x: T: set = set_x, get = get_x`
- [ ] Проверить сигнатуры сеттеров (в G4 сеттер получает ровно один аргумент)
- [ ] Файлы: `circle.gd`, `Box.gd`, `Actor.gd`, `touch_screen_button.gd`, `Audio.gd`, `Wipe.gd`, `ObscureMap.gd`, `Menu.gd`, `DetailTileMap.gd`, `SolidTileMap.gd`, `Key.gd`, `CamBounds.gd`, `Stage.gd`, `round_button.gd`, `EaseMover.gd`, `Shared.gd`

### 1.4. `yield` → `await` — **11 мест, 8 файлов**
- [ ] `yield(get_tree(), "idle_frame")` → `await get_tree().process_frame`
- [ ] `yield(get_tree().create_timer(t), "timeout")` → `await get_tree().create_timer(t).timeout`
- [ ] Файлы: `splash.gd` (4), `touch_screen.gd`, `Wipe.gd`, `Fullscreen.gd`, `detail.gd`, `Touch.gd`, `WindowSize.gd`, `Shared.gd`

### 1.5. `Engine.editor_hint` → `Engine.is_editor_hint()` — **23 места, 11 файлов**
- [ ] Проверено: `Engine.editor_hint` = parse error («Cannot find member editor_hint»), а `Engine.is_editor_hint()` валиден
- [ ] Файлы: `Passthrough.gd`, `Exit.gd`, `Switch.gd`, `SwitchBlock.gd`, `Actor.gd`, `Box.gd`, `Note.gd`, `Player.gd`, `Key.gd`, `CamBounds.gd`, `Stage.gd`

---

## Этап 2 — GDScript: API (рантайм, не парсер)

### 2.1. Устаревшие типы
- [ ] `PoolColorArray` → `ColorArray`/`Array[Color]` (5 мест: `Note.gd`, `Stage.gd`, `Blink.gd`, `round_button.gd` (PoolVector2Array), `cursor_anim.gd` (PoolVector2Array))
- [ ] `PoolVector2Array` → `PackedVector2Array`
- [ ] `Stage.gd:46`: `PoolColorArray(palettes[palette])` — проверить, что строки `"c2c3c7"` конвертируются в `Color` (при необходимости `Array.map(func(s): return Color(s))`)
- [ ] `Directory.new()` / `File.new()` → `DirAccess` / `FileAccess` (5 мест в `Shared.gd`)

### 2.2. Устаревшие методы
- [ ] `.instance()` → `.instantiate()` (7 мест: `BoxSpawner.gd`, `Box.gd`, `Note.gd`, `Player.gd` ×2, `splash.gd`, `SpikeTileMap.gd`)
- [ ] `rand_range(a,b)` → `randf_range(a,b)` (много: актёры, `Audio.gd`, `Explosion*`, `Volume.gd`)
- [ ] `linear_interpolate(a,t)` → `lerp(a,t)` (много: `Player.gd`, `Cam.gd`, `DetailTileMap.gd`, `EaseMover.gd`, `Explosion2.gd`, `StartMenu.gd`, `Creator.gd`, `Menu.gd`, `select.gd`)
- [ ] `update()` → `queue_redraw()` (11 мест: `Actor.gd` ×2, `circle.gd` ×3, `touch_screen_button.gd` ×2, `Stage.gd`, `CamBounds.gd`, `Key.gd` ×2)
- [ ] `InputMap.get_action_list(a)` → `InputMap.action_get_events(a)` (5 мест: `Shared.gd`, `Key.gd`, `KeyMenu.gd` ×3)
- [ ] `JSON.parse(l).result` → `JSON.parse_string(l)` (3 места в `Shared.gd`)
- [ ] `ResourceSaver.save(path, res)` → `ResourceSaver.save(res, path)` (2 места: `Shared.gd:302`, `splash.gd:69`)
- [ ] `get_tree().change_scene_to(load(p))` → `get_tree().change_scene_to_packed(load(p))` (`Shared.gd:194`)

### 2.3. Сигналы
- [ ] Старый `connect("sig", self, "method")` → `sig.connect(method)` / `sig.connect(Callable(self, "method"))` (22 места)
- [ ] `disconnect("sig", self, "method")` → `sig.disconnect(method)`
- [ ] Проверить `Shared.connect(s, self, s)` в `Key.gd:140` (динамические сигналы)

### 2.4. Окно/DisplayServer
- [ ] `OS.window_fullscreen` → `DisplayServer.window_set_mode(...)` / `Window.mode`
- [ ] `OS.window_borderless` → `Window.borderless`
- [ ] `OS.window_size` → `DisplayServer.window_get_size()` / `window_set_size()` или `Window.size`
- [ ] `OS.get_screen_size()` / `OS.set_window_position()` / `OS.get_window_size()` → `DisplayServer.*`
- [ ] Места: `Shared.gd` (set_window_option, save/load_options, set_fullscreen), `WindowSize.gd`

---

## Этап 3 — Сцены (`.tscn`) и TileMap

### 3.1. Механическая замена узлов
- [ ] `Sprite` → `Sprite2D` во всех `.tscn` (много: `splash`, `select`, `StartMenu`, `Creator`, `Player`, `Box`, `Exit`, `Note`, `Pause`, `Shared`, `Slam`, `Explosion*`, `Key`, `Volume`, `OptionsMenu`, `UI`, `touch_screen`, `win` и др.)
- [ ] `format=2` → Godot 4 перезапишет в `format=3` при сохранении сцены (открыть/сохранить каждую)

### 3.2. TileMap → TileMapLayer (главный объём)
- [ ] Вынести встроенные `TileSet` в отдельные `.tres` (тайлсеты: solid bricks, spikes, detail bricks/grass/wood, obscure)
- [ ] Заменить узлы `TileMap` → `TileMapLayer` (4 сцены: `SolidTileMap.tscn`, `SpikeTileMap.tscn`, `DetailTileMap.tscn`, `ObscureMap.tscn`)
- [ ] Пересобрать клетки на всех 42 уровнях `src/map/*.tscn` (старый `tile_data` `PoolIntArray` не переносится)
- [ ] Восстановить `z_index` слоёв (DetailTileMap = -11 и т.д.)
- [ ] Проверить модуляцию цветов: `tile_set.tile_set_modulate()` → `modulate` слоя / TintColor тайла
- [ ] Адаптировать `Shared.map_solid` / `Shared.map_obscure` (тип `TileMap` → `TileMapLayer`)
- [ ] Адаптировать `Actor.gd:is_area_solid_tile()`: `world_to_map` → `local_to_map`, `get_cellv` → `get_cell_source_id` (или эквивалент)

### 3.3. Шейдеры
- [ ] Проверить 5 × `.gdshader` на G4-синтаксис (`shader_type canvas_item`, `TEXTURE`, `UV`, `COLOR`)
- [ ] `outline2D_outer.shader` и `scrollx.shader` — сконвертировать в `.gdshader` / переписать
- [ ] Проверить `ShaderMaterial.set_shader_parameter(...)` (бывший `set_shader_param`)

---

## Этап 4 — Запуск и тестирование
- [ ] `splash.tscn` → главное меню (без ошибок в консоли)
- [ ] Уровень 1-1: движение, прыжок, ящик (взять/бросить), шипы, выход
- [ ] Палитры (`Stage.gd`), затемнение фона (`DetailTileMap.gd`)
- [ ] Сохранения/загрузка слотов (`user://save/`)
- [ ] Реплеи/призраки (`Shared.gd`)
- [ ] Тач-кнопки (`autoload/touch_screen.*`)
- [ ] Меню: StartMenu, Options, KeyMenu, Creator, select
- [ ] Пройти все 42 уровня на отображение и коллизии

---

## Этап 5 — Plus-контент (после стабильного запуска)
### Редактор уровней
- [ ] Режим редактирования: блоки, шипы, ящики, переключатели, выходы, надписи
- [ ] Сохранение/загрузка уровней (`res://src/user_maps/`)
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
- Самый рискованный участок — Этап 3.2 (TileMap + 42 уровня).
- Перед правками обязательно сделать бэкап-коммит (Этап 0).
