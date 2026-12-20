**Отчет по онбордингу проекта «Товер‑дефенс» (Godot 4.x)**  

---  

### 1. Архитектура  
- **Главный контроллер:** `game.gd` (Node2D) — владеет миром, UI, фазами игры, экономикой и сохранениями.  
- **Точка входа:** `menu.tscn` → `menu.gd`. Нажатие **«Начать игру»** вызывает `confirm_new_game()` и загружает `main.tscn`.  
- **Фазовый автомат:** `build → siege → victory/defeat`, определяется переменной `current_phase` в `game.gd`.  
- **Сигналы:** малочисловые; большинство коммуникаций через `get_node()`. Есть сигналы от `AIDirector` (`warning`, `wave_started`, `wave_cleared`), подключенные к HUD.  
- **Группы:** юниты в группе `"battle_units"`; код итерирует `get_tree().get_nodes_in_group("battle_units")`.  
- **Data‑driven:** upgrade catalogs, AI‑general config (`ai_generals.json`), карта мира (`WorldMap`), курс (`PoliticalCourseManager`) хранятся в словарях и JSON.  

### 2. Игровой цикл  
1. **Запуск:** `project.godot` загружает автозагрузки (`Sfx`, `MCPRuntimeServer`), затем сцена `menu.tscn`.  
2. **Меню:** игрок выбирает настройки, нажимает **«Начать игру»** → `menu.gd::confirm_new_game()` → смена сцены на `main.tscn`.  
3. **Main scene:** корневой узел `Main (Node2D)` с инстансами: `Camera2D`, `MapRenderer`, `UnitCommandController`, `AIDirector`, `PoliticalCourseManager`, `UI` (Container) с дочерними сценами HUD, Совет, Меню поставок и т.д.  
4. **`_ready()` в `game.gd`:** создает `WorldMap`, `SaveManager`, генерирует карту, настраивает камеру, UI, подписывается на сигналы директора, создает жителей, переходит в фазу `build`.  
5. **`_process(delta)`:**  
   - **Фаза `build`:** отсчет `build_time`, затем `start_siege()`.  
   - **Фаза `siege`:** спавн волн (`director.launch_wave`), выгорание еды, урон замку, проверка конца осады.  
   - **Фаза `victory/defeat`:** переход фазы, смена музыки, обновление UI, показ результата.  
6. **Сохранение/загрузка:** `save_slot(slot)` → `save_manager.save_game()` JSON в `user://defense_saves/slot_N.json`. `load_slot(slot)` восстанавливает состояние.  

### 3. Ключевые папки и файлы  

| Папка | Описание | Основные файлы |
|---|---|---|
| `scripts/` | Логика (Node/Control). | `game.gd`, `menu.gd`, `audio_bank.gd`, `save_manager.gd`, `pixel_art_theme.gd`, `world_map.gd`, `ai_director.gd`, `political_course_manager.gd`, `unit.gd`, `town_resident.gd` |
| `scenes/menu.tscn` | Главное меню. | `menu.gd` |
| `scenes/main.tscn` | Главная сцена игры. | `game.gd` |
| `scenes/ui/` | UI‑сценарии: HUD, Совет, Меню поставок, поп‑уп, Deploy. | `game_hud.gd`, `reinforcement_council.gd`, `supply_routes_menu.gd`, `political_event_popup.gd`, `deployment_menu.gd` |
| `scenes/units/` | Сцены юнитов: `battle_unit`, `town_resident`, `arrow_projectile`, `supply_wagon`. | `arrow_projectile.gd`, `town_resident.gd`, `supply_wagon.gd` |
| `scenes/world/` | Рендерер карты и контроллер команд. | `map_renderer.gd`, `unit_command_controller.gd` |
| `scenes/systems/` | Директора AI и менеджер политического курса. | `ai_director.gd`, `political_course_manager.gd` |
| `data/` | JSON‑конфиги: `ai_generals.json` (саппинг). | — |
| `addons/godot_mcp_toolkit/` | Внешние инструменты. | — |
| `tests/` | Unit‑тесты. | — |
| `assets_improved/pixel_kit/` | Спрайты и атласы для звуков кадров анимации. | — |

- **`class_name`:** `save_manager.gd` строка 1: `class_name SaveManager`.  
- **Ресурсы:** `res://scripts/pixel_art_theme.gd` (тема UI), `res://audio/sound_manifest.json` (манифест звуков), `res://data/ai_generals.json`.  

### 4. Autoload (Синглетопы)  
Из `project.godot` секция `[autoload]`:  

- **`MCPRuntimeServer`** — мост для внешнего инструмента (не влияет на геймплей).  
- **`Sfx`** (`*res://scripts/audio_bank.gd`) — менеджер звука. Методы: `play(name, pos, vol_db, pitch_var)`, `play_music(state, fade)`, `set_ambience(names)`, `unit_frame`, `fx_frame`, `projectile`, `siege_engine`, `wave_start`, `wave_end`. Использует аудиобусы (`UI`, `Combat`, `Siege`, `World`, `Ambience`, `Course`, `Stinger`, `Music`) и лимиты голосов.  
- **`SaveManager`** (`*res://scripts/save_manager.gd`, `class_name SaveManager`) — сохранение/загрузка JSON в `user://defense_saves/`. Функции: `save_game`, `load_game`, `delete_game`.  

**Использование:**  
- `menu.gd` → `Sfx.music_for("menu")`, `Sfx.play("ui_open_panel")`.  
- `game.gd` → `Sfx.play("wall_crumble", …)`, `Sfx.music_for("build")`, `Sfx.wave_start(...)`, `Sfx.wave_end(...)`.  

### 5. Хрупкие места и зависимости  
- `game.gd → world_map` — переменная `world_map` используется везде; замена скрипта сломает вызов.  
- `game.gd → MapRenderer` — жесткое имя узла в `main.tscn`.  
- `game.gd → AIDirector` — подписка на `director.warning`; удаление сигнала уберет предупреждения.  
- `game.gd → PoliticalCourseManager` — ключи модификаторов (`ranged_damage_mult` и др.) — любые изменения повлияют на баланс.  
- `game.gd → ReinforcementCouncil` / `SupplyRoutesMenu` — имя узлов и иерархия важны.  
- `menu.gd` — пути к узлам (`MAIN_MENU_BUTTON_PATH`) — перемещение кнопки вызовет `null‑reference`.  
- **Магические числа** (`DAY_CYCLE_SECONDS=180`, `BASE_CASTLE_HP=1000`, `MIN_GAP_MS=35` и др.) — при балансировке нужно обновлять все вхождения.  
- **Сигналы UI в `audio_bank.gd`** — `_bind_ui_buttons` подписывается на все `BaseButton` при `_ready`. Новые кнопки нужно ручно биндить или дать мета `sfx_bound`.  
- **Путь сохранений** `user://defense_saves` — зависит от платформы; ошибка записи приведет к потере сохранения.  
- **`ai_generals.json`** — отсутствие файла → используются жесткие значения (sap_damage_per_digger = 55.0).  

**Советы при добавлении нового контента:**  
1. Всегда проверяйте `null` после `get_node`.  
2. Держите константы в одном месте (добавьте в `const`‑блок `game.gd` или вынесите в отдельный конфиг).  
3. При новом виде юнита — зарегистрируйте `kind` в `spawn_unit()` и обновите логику AI‑директора.  
4. При новом улучшении — добавьте запись в `UPGRADE_CATALOG` и проверьте `upgrade_requirements_met`.  
5. При новой кнопке в меню — либо дайте мета `sfx_bound`, либо подпишите `pressed.connect` в `_ready`.  
6. При изменении формата сохранения — обновите и `save_slot`, и `load_slot` в `game.gd`.  

### 6. Быстрый гайд по добавлению контента  

#### А) Новый враг/юнит  
1. Сцена `res://scenes/units/enemy_archer.tscn`, корень — `BattleUnit`, в `_ready` вызовите `add_to_group("battle_units")`.  
2. В скрипте юнита задайте `const KIND := &"enemy_archer"`.  
3. В `game.gd::spawn_unit()` добавьте `case &"enemy_archer":` для настроек скорости/урона.  
4. В `ai_director.gd` добавьте kind в конфиг спавна волн.  
5. При смерти вызовите `Sfx.play("enemy_death", global_position)`.  
6. Тестируйте: волна `F4` или ручной вызов `spawn_unit(&"enemy_archer", &"enemy", position)`.  
7. (Опционально) Обновите HUD, если нужно отображать количество.  

#### Б) Новая механика / UI‑элемент  
1. Определите место логики: глобальная — `game.gd`, UI‑только — новая сцена under `scenes/ui/`.  
2. Если нужно глобальное состояние — добавьте переменную в `PoliticalCourseManager` или создайте новый автозагрузки‑скрипт, добавьте его в `project.godot` автозагрузки.  
3. Добавьте узел в соответствующий `.tscn` (меню, HUD), задайте имя.  
4. В скрипте сцены подпишите сигналы: `$Button.pressed.connect(_on_button)`.  
5. Реализуйте обработчик `_on_button`, вызывая нужные функции (например, `apply_upgrade("walls")`).  
6. Если данные нужно сохранять — добавьте их в словарь в `game.gd::save_slot()` (линии 951‑986) и восстановите в `load_slot()`.  
7. Сохраните игру, загрузите, проверьте сохранность нового элемента.  
8. Документируйте изменения в комментариях скрипта и в этом отчете.  

---  

*Отчет составлен на основе анализа проекта «Товер‑дефенс» (Godot 4.x).*

---  

**Как сохранить отчет:**  
Скопируйте текст выше и сохраните его в файл `ONBOARDING_REPORT.md` в корневой папке проекта, например:  

```
/home/kabir/game_vector/GameVector/товер-дефенс/ONBOARDING_REPORT.md
```  

Это даст вам полный онбординг‑гайд в удобном markdown‑формате.