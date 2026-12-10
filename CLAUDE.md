# CLAUDE.md — Kyiv Will of the Prince (Princes' Rooster Rumble)

Проект: Godot 4.7 (GDScript, gl_compatibility), код игры в папке
`Kyiv Will of the Prince/`. Над репозиторием параллельно работают
несколько ИИ-агентов (Claude Code и GitHub Copilot): правки делать
точечными вставками, не переписывая чужой код, и не трогать файлы,
не относящиеся к задаче.

## Логирование: стандарт GameLogger (обязателен)

Единый логгер — автозагрузка `GameLogger` (`res://scripts/logger.gd`),
зарегистрирована ПЕРВОЙ в `[autoload]` файла `project.godot`. Логи
пишутся в `user://logs/latest.log` и зеркалируются в
`Kyiv Will of the Prince/logs/latest.log` (для чтения из IDE).
Ротация: прошлогодняя сессия → `session_<дата>.log`, хранится 4 архива,
лимит файла 5 МБ. Формат строки:

```
[ЧЧ:ММ:СС.ммм] [LEVEL] [система] Сообщение | ключ=значение, ключ=значение
```

### Как вызывать

```gdscript
GameLogger.info("Сообщение о событии", "система/скрипт", {"ключ": значение})
GameLogger.warn("Нештатная ситуация", "система", {"деталь": значение})
GameLogger.error("Критический сбой", "система", {"деталь": значение})
GameLogger.perf("Замер производительности", "система", {"ms": 123})
GameLogger.trace("Отладочный спам", "система")   # по умолчанию выключен
GameLogger.set_trace_enabled(true)               # включить TRACE на сессию
```

Правила:

- `система` — короткий путь: `"worldgen"`, `"worldgen/castle"`,
  `"ai/waves"`, `"settings"`, `"game/boot"`.
- Ключи контекста — латиница (`seed`, `ms`, `wave`), чтобы логи grep-ались.
- Повторы одинаковых сообщений (в т.ч. из `_process`/`_physics_process`)
  группируются счётчиком автоматически (не чаще 1 строки/с на вид
  сообщения) — отдельная защита не нужна.
- `print()`/`push_error()` для игровых событий запрещены — только
  GameLogger. `push_error` допустим ДОПОЛНИТЕЛЬНО к `GameLogger.error`
  в местах, где важна подсветка в отладчике Godot.
- Оверлей логов в игре — клавиша F3.

### Где читать логи

- Файл: `%APPDATA%\Godot\app_userdata\Princes' Rooster Rumble\logs\latest.log`
- Зеркало в проекте: `Kyiv Will of the Prince/logs/latest.log`
- В начале лога — шапка сессии (версия игры/движка, ОС, разрешение,
  локаль). Генерация карты логирует seed/размер и время каждого этапа
  (`PERF`), волны — старт/спавн/зачистку, настройки — применение и изменения.

## Проверка компиляции из CLI

Godot: `C:\Users\vladi\OneDrive\Документы\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe`

```powershell
# обновить кэш классов после добавления/переименования autoload и class_name
Godot...console.exe --headless --path "<папка игры>" --import
# быстрая проверка старта (120 кадров)
Godot...console.exe --headless --path "<папка игры>" --quit-after 120
```

Ошибки смотреть в stderr; после изменений в скриптах обязательно
прогонять `--import` + проверку старта.
