# ОТЧЕТ: Полный аудит архитектуры и оптимизации Godot проекта

**Проект:** `D:\Товер_Дефенс\Kyiv Will of the Prince`  
**Движок:** Godot 4.7 (GL Compatibility), GDScript  
**Разрешение:** 1280×720, stretch mode canvas_items, aspect expand  
**Статус:** Только аудит и план, код не изменён  
**Дата:** 12/1/2026

---
## 1. КАРТА АРХИТЕКТУРЫ ПРОЕКТА

### Ядро игры (контроллеры)

| Скрипт | class_name | Ответственность | Связи |
|--------|-----------|-----------------|-------|
| `scripts/game.gd` | — | Главный контроллер. Фазы (build/siege/victory/defeat), ресурсы (золото/еда/население), волны, улучшения (`UPGRADE_CATALOG`), спавн юнитов, save/load, DEV-команды (F1–F12). | Владеет `world_map`, `director`, `council`, `hud`, `unit_commands`, `course_manager`. |
| `scripts/world_map.gd` | `WorldMap` | Процедурная генерация карты (через подсистемы worldgen), навигационная сетка 16×16, A* поиск пути, геометрия замка (стены, ворота, башни, courtyard),公開 API для боя. | Используется `unit.gd`, `ai_director.gd`, `map_renderer.gd`, `unit_command_controller.gd`. |
| `scripts/unit.gd` | `BattleUnit` | Юнит боя: ближний/дальний бой, осадное оружие, строй (черепаха/клин/круг/крылья/колонна), подъём по стенам, гарнизон, поиск целей, разделение юнитов, спрайты v2 (атлас), смерть с анимацией. | Зависит от `game.gd` (`game_ref`), `world_map.gd`, `audio_bank.gd`. Баланс из `data/unit_balance.json`. |
| `scripts/ai/ai_director.gd` | `AIDirector` | Верховное командование врага. Бюджет волны (чётные очки, перенос, выжившие), 7 тактик без повторов, генералы, обозы с едой, рейтинг флангов. | Спавнит `AIGeneral`, `SupplyWagon`. Читает `data/ai_generals.json`. |
| `scripts/ai/ai_general.gd` | `AIGeneral` | Генерал врага. Стадии: сбор → продвижение → штурм → отступление. Покупка войск на очки, formación, рейдеры на обозы, ложное отступление, вылазки. | Управляет `BattleUnit` своей армией. |
| `scripts/political_course_manager.gd` | `PoliticalCourseManager` | Кампания (980–1015 гг.): политические курсы, события, воля, топоры (д/з/ц), модификаторы боя и экономики, хронология. | Читает `data/political_course.json`. Даёт модификаторы в `game.gd` (`apply_supply_buffs`). |

### UI и управление

| Скрипт | class_name | Ответственность |
|--------|-----------|-----------------|
| `scripts/game_hud.gd` | `GameHUD` | HUD: ресурсы, фаза, лента событий, сообщения, ростер юнитов, скорость времени, пауза, центр сообщений. |
| `scripts/unit_command_controller.gd` | `UnitCommandController` | ВыделениеUnits, рамка, приказы (hold/search/stand_range/garrison и т.д.),形成 offsets, развёртывание резерва. |
| `scripts/reinforcement_council.gd` | `ReinforcementCouncil` | Военный совет (вкладки: улучшения/отряды/припасы/курс), наём колонн, припасы, saving. |
| `scripts/supply_routes_menu.gd` + `supply_route_map.gd` + `supply_route_world.gd` | `SupplyRoutesMenu`, `SupplyRouteMapView`, `SupplyRouteWorldGenerator` | Карта поставок между городами, торговые маршруты, подкрепления, туман войны. |
| `scripts/menu.gd` | — | Главное меню, настройки (сложность/размер/слоты/волны), загрузка сцены через `ResourceLoader.load_threaded_request`. |
| `scripts/save_manager.gd` | `SaveManager` | JSON-сохранение в `user://defense_saves/slot_N.json`. |
| `scripts/audio_bank.gd` | — (autoload `Sfx`) | Звуковой банк: автобусы, музыка, фон, frame events, события курса, позиции Player2D. |
| `scripts/pixel_art_theme.gd` | `PixelArtTheme` | Тема пиксель-арта, кэш атласов (`_frame_cache`, `_atlas_cache`), StyleBox из JSON-метаданных. |
| `scripts/arrow_projectile.gd` | `ArrowProjectile` | Снаряды луков/арбалетов с пулом (`acquire_ranged_projectile` / `recycle_ranged_projectile` в `game.gd`). |
| `scripts/town_resident.gd` | `TownResident` | Мирные жители замка: ходьба, дома, простая анимация. |
| `scripts/dev_menu_gallery.gd` | `DevMenuGallery` | DEV-режим просмотра всех меню (U/I/P). |
| `scripts/initial_deployment_menu.gd` | `InitialDeploymentMenu` | Начальное развёртывание войск перед игрой. |

### Мировая генерация (worldgen, подсистемы `WorldMap.generate()`)

| Скрипт | class_name | Подсистема |
|--------|-----------|------------|
| `worldgen/terrain_generator.gd` | `TerrainGenerator` | 1. Рельеф, влага, базовые тайлы, озёра, берега, возвышенности. |
| `worldgen/river_generator.gd` | `RiverGenerator` | 2. Реки (исток → течение → устье, притоки, берега). |
| `worldgen/castle_generator.gd` | `CastleGenerator` | 3. Замок игрока, ворота, дома, дороги замка. |
| `worldgen/city_generator.gd` | `CityGenerator` | 4. Города и поселения (village/hamlet/town, палисад, улицы, поля). |
| `worldgen/decoration_generator.gd` | `DecorationGenerator` | 7. Пропсы (деревья, кусты, камни, стога). |
| `worldgen/forest_generator.gd` | `ForestGenerator` | 5. Лесные массивы (случайное блуждание, рощи, береговой лес). |
| `worldgen/road_generator.gd` | `RoadGenerator` | 6. Дороги, тропинки, мосты. |
| `worldgen/map_validator.gd` | `MapValidator` | 8. Валидация и исправление (путь к воротам, мосты, кольцо стен). |

---
## 2. УЗКИЕ МЕСТА ПРОИЗВОДИТЕЛЬНОСТИ (для слабых ПК)

### Критические (бой, кадр)

**2.1. Полный перебор группы `battle_units` при поиске целей — `unit.gd`**
- `find_target()` и `_acquire_target()` вызывают `get_tree().get_nodes_in_group("battle_units")` каждые 0.5 сек для каждого юнита.
- При 100+ юнитах на поле это O(N²) операций в секунду.
- `get_units_near()` в `game.gd` перестраивает `unit_spatial_hash` каждые 0.12 сек — тоже полный перебор группы.

**2.2. Поиск пути A* на большой сетке — `world_map.gd`, `unit.gd`**
- `navigation_size()` = `columns * 2 × rows * 2`. Для большой карты 192×132 это 384×264 ≈ 101 000 узлов.
- `find_path_world()` создаёт `AStarGrid2D` и вызывает `get_id_path()` для каждого запроса. Лимит 8 запросов/кадр (`MAX_UNIT_PATH_REQUESTS_PER_FRAME`) помогает, но при массовом движении очередь растёт.
- `TownResident` вызывает `find_path_world()` при каждом выборе назначения (до 12 жителей).

**2.3. HUD уведомления — `game_hud.gd`**
- `add_warning()` создаёт новый `Button` + `WarningLineScene.instantiate()` для каждого сообщения.
- `_refresh_message_list()` и `_refresh_saved_messages()` делают `child.queue_free()` для всех детей и пересоздают кнопки. История ограничена 100 записями, но при открытии панели — резкий скачок.

**2.4. Подсчёт юнитов по типам — `game_hud.gd` → `game.gd._count_kind()`**
- `update_unit_counts()` вызывается каждые 0.2 сек (`UI_REFRESH_INTERVAL`). Для каждого из 10 типов юнитов вызывается `_count_kind()`, который перебирает всю группу `battle_units`. Это 10 × N_units каждые 0.2 сек.

**2.5. Рендер статической карты — `map_renderer.gd._render_static()`**
- Вложенные циклы `for y in map_height: for x in map_width:` с множественными `get_tile()` и `blit()` вызовами. Для карты 192×132 = 25 344 клетки × несколько blit-операций — заметная пауза при генерации.

### Средние (периодические)

**2.6. Оценка флангов директора — `ai_director.gd._flank_defense_score()`**
- При каждом запуске волны перебирает `get_tree().get_nodes_in_group("battle_units")` для каждой из 4 сторон. O(N_units × 4) на волну.

**2.7. Пересборка UI совета — `reinforcement_council.gd._rebuild_content()`**
- При каждом переключении вкладки или улучшении: `child.queue_free()` для всех детей `content_box` + полное пересоздание строк. При частых переключениях — мусор GC.

**2.8. Выделение и клики — `unit_command_controller.gd`**
- `_handle_left_click()`, `_select_all_of_kind()`, `_complete_box_selection()` перебирают всю группу `battle_units` при каждом клике.

**2.9. Аудио — `audio_bank.gd._busy()`**
- Линейный поиск по массиву `_players` при каждом вызове `play()`. При множестве одновременных звуков (бой, осада) — линейное замедление.

**2.10. Спрайты v2 — `unit.gd._v2_frame()`**
- Статический кэш `_v2_frames` есть, но `_v2_rect()` вызывается каждый кадр в `_tick_visuals()` для каждого активного юнита.

---
## 3. ПОШАГОВЫЙ ПЛАН ОПТИМИЗАЦИИ (для исполнителя)

### Этап 1 — Критичное: бой и поиск целей (приоритет высокий)

1. **Ввести инкрементальный подсчёт юнитов в `game.gd`**
   - Заменить 10 вызовов `_count_kind()` в `update_unit_counts()` на один проход по `battle_units` с подсчётом по словарю `kind → count`.
   - Обновлять счётчик при спавне (`spawn_unit`) и смерти (`died` сигнал / `_start_v2_death`), а не пересчитывать каждые 0.2 сек.

2. **Оптимизировать поиск целей в `unit.gd`**
   - Добавить кэш ближайших врагов с временем жизни ~0.3–0.5 сек вместо пересканирования группы каждый кадр.
   - Для защитников с `order_mode == "hold"` уменьшить `_target_scan_radius` (620 → 400 px) или добавить порог дистанции перед полным сканированием.
   - Вместо `get_tree().get_nodes_in_group("battle_units")` использовать ссылку на массив активных юнитов, который поддерживается в `game.gd`.

3. **Оптимизировать spatial hash в `game.gd`**
   - `_refresh_unit_spatial_hash()` уже есть, но вызывается каждые 0.12 сек. Оставить, но убедиться, что `get_units_near()` не перестраивает hash повторно.

### Этап 2 — Пути и навигация (приоритет высокий)

4. **Кэширование результатов A* в `world_map.gd`**
   - Добавить простой кэш `Dictionary` для `find_path_world()`: ключ = `start_cell + goal_cell + gate_open`. Если цель не сдвинулась более чем на 1–2 тайла — возвращать кэшированный путь.
   - Инвалидировать кэш при изменении `gate_open` или `navigation_revision`.

5. **Оптимизация запросов пути в `unit.gd` / `game.gd`**
   - Увеличить `MAX_UNIT_PATH_REQUESTS_PER_FRAME` с 8 до 12–16 для слабых ПК (или сделать адаптивным по FPS).
   - Для `TownResident` — использовать упрощённое движение к ближайшей проходимой клетке без полного A* (это мирные NPC, точность не критична).

### Этап 3 — HUD и UI (приоритет средний)

6. **Объектный пул уведомлений в `game_hud.gd`**
   - Вместо `WarningLineScene.instantiate()` + `queue_free()` в `add_warning()` — поддерживать пул из 8–12 кнопок-уведомлений, переиспользуя их.
   - Аналогично для `_refresh_message_list()` и `_refresh_saved_messages()` — переиспользовать существующие кнопки вместо полной очистки `queue_free()`.

7. **Оптимизация `_rebuild_content()` в `reinforcement_council.gd`**
   - Вместо полной очистки `content_box` и пересоздания всех строк — обновлять только изменённые виджеты (цена, уровень, текст кнопки).

### Этап 4 — Аудио (приоритет средний)

8. **Оптимизация `_busy()` в `audio_bank.gd`**
   - Заменить линейный поиск по `_players` на подсчёт активных игроков по шине в `Dictionary` (バス → count).
   - Ограничить общее количество созданных `AudioStreamPlayer2D` (например, 32 максимум), переиспользуя остановленные.

### Этап 5 — Рендер карты (приоритет низкий/средний)

9. **Оптимизация `_render_static()` в `map_renderer.gd`**
   - Кэшировать `get_tile(x, y)` в локальную переменную внутри цикла, избегать повторных вызовов.
   - Для больших карт (>144×102) разбить рендер на несколько кадров через `call_deferred` или таймер, чтобы не блокировать главный поток при генерации.

### Этап 6 — Общие оптимизации GDScript (приоритет низкий)

10. **Сокращение `is_instance_valid()` в горячих циклах**
    - В `_process` ю닛ов и Генерала — проверять `is_instance_valid` реже (кешировать флаг валидности на кадр).

11. **Избегать `Dictionary.duplicate(true)` там, где не нужна глубокая копия**
    - В `reinforcement_council.gd`, `supply_routes_menu.gd`, `game.gd` — использовать мелкое копирование или ссылки, если данные не мутируют вложенно.

---

## 4. СЛЕДУЮЩИЕ ДЕЙСТВИЯ

Готов приступить к Этапу 1 (инкрементальный подсчёт + оптимизация поиска целей). Код не менялся до переключения в Act mode.
---
## 5. ВЫПОЛНЕННЫЕ ОПТИМИЗАЦИИ (Этап 1 — завершён)

### Изменения в `scripts/game.gd`

1. **Константа `TARGET_RESCAN_INTERVAL := 0.5`** — единый интервал обновления кэша целей.
2. **`unit_kind_counts: Dictionary`** — инкрементальный подсчёт защитников по типам (O(1) вместо O(N) при каждом вызове `_count_kind()`).
3. **`spawn_unit()`** — инкрементирует `unit_kind_counts` для защитников и подписывается на сигнал `died`.
4. **`_on_unit_died()`** — декрементирует `unit_kind_counts` при смерти защитника.
5. **`get_kind_count(kind)`** — быстрый геттер кэшированного количества (заменяет перебор группы в `_count_kind()`).
6. **`_target_cache` + `_target_cache_timer`** — кэш списков бойцов по фракции, обновляется раз в 0.5 с в `_process()`.
7. **`_refresh_target_cache()`** — однократный `get_nodes_in_group()` за 0.5 с вместо N вызовов от каждого юнита.
8. **`get_cached_units(faction)`** — возвращает кэшированный список для поиска целей.
9. **`_count_faction()`** — использует `_target_cache` вместо `get_tree().get_nodes_in_group()` (вызывается из `check_siege_defeat()` каждый кадр).
10. **`_update_course_auras()`** — использует `_target_cache` вместо полного перебора группы.
11. **`load_slot()`** — учитывает загруженных защитников в `unit_kind_counts`.
12. **`restart_current_game()`** — сбрасывает `unit_kind_counts`.

### Изменения в `scripts/unit.gd`

13. **`find_target()`** — использует `game_ref.get_cached_units(enemy_faction)` вместо `get_tree().get_nodes_in_group("battle_units")`, устраняя O(N) сканирование при каждом поиске цели.

### Изменения в `scripts/game_hud.gd`

14. **`update_unit_counts()`** — вызывает `game.get_kind_count(kind)` вместо `game._count_kind(kind)`.

### Ожидаемый эффект

- Поиск цели: O(N²) → O(N) за кадр (один проход по группе в кэше вместо N независимых проходов).
- Подсчёт юнитов для UI: O(10×N) каждые 0.2 с → O(1) при спавне/смерти + O(1) чтение.
- Проверка поражения осады: O(N) каждый кадр → O(1) чтение кэша.
- Ауры курса: O(N) каждые 0.25 с → O(1) чтение кэша.

---