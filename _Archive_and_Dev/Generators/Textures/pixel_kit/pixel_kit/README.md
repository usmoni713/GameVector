# Pixel kit (замок, город, осада, жители, пауза, торговые пути, кампания «Поход Владимира»)

Всё нарисовано кодом (`source/pk/*.py`). PNG-атласы нужны только движку. Тайл 16 px, фильтр nearest.

## Структура
| Папка | Содержимое |
|---|---|
| `atlases/` | основной набор: земля, дороги, стены/башни/ворота, здания, склады, пропсы, осада, общий атлас юнитов (20 юнитов), LOD, UI, иконки, **укрепления (`frontier`)** |
| `units/` | по одному спрайт-листу на каждого юнита (PNG + JSON), 20 штук |
| `civilians/` | по одному листу на каждого жителя (8 типов) |
| `campaign/` | **знаки вер, знамёна, значки фокусов, портреты, иллюстрации событий** |
| `game_buttons/`, `pause_trade/` | кнопки для игры; пауза и карта торговых путей |
| `previews/` | превью основного набора |
| `source/` | код сборки |

## Исправления по замечаниям
* Анатомия: руки прижаты к телу (без «крыльев»), талия уже плеч, меньше голова; оружие и щит крепятся к кистям.
* Священник переделан: тёмное облачение со столой, тонзура и лицо, молитвенник, жест благословения в `work`.
* Ребёнок: вместо мяча деревянный меч и крышка-щит (игра в бой).

## Юниты (units/, 25 кадров: idle×4, walk×8, attack×6, hurt×2, dead×5; 4 направления; blue/red)
Прежние 9 + **новые 11 из отчёта**: `varangian` (секира, круглый щит за спиной), `horse_archer` (конный лучник Руси), `dobrynya` (золочёный шлем, красный плащ, белый конь), `pecheneg_horse_archer`, `pecheneg_raider`, `bulgar_warrior`, `khazar_lancer`, `khazar_archer`, `byzantine_skutatos`, `byzantine_toxotes`, `byzantine_kataphract`. Формат тот же, что у `units_atlas` (ключи `unit/team/dir/frame`). LOD-версии новых юнитов заимствуют мини-спрайты родственных юнитов.

## campaign/
* `emblems.png/json`: **знаки пяти вер** (`faith/<pagan|orthodox|islam|judaism|latin>/icon`, `/symbol`, `/medal/<normal|selected|locked>`), **знамёна** 8 фракций с анимацией (`banner/<rus|novgorod|pecheneg|bulgar|khazar|byzantium|varangian|perun>/<0-3>`), геральдические щиты (`heraldry/<фракция>`).
* `focus_icons.png/json`: **46 значков фокусов** (военные, политика, религия, экономика, культура) × 4 состояния (`focus/<id>/<normal|available|done|locked>`), плюс голые пиктограммы 20 px. Названия в `meta.titles`.
* `portraits.png/json`: **12 портретов** (Владимир, Ярослав, Добрыня, Свенельд, конунг варягов, Василий II, Анна, хан печенегов, послы булгар, хазар, немцев, греческий философ): `portrait/<id>` (56 px в рамке) и `portrait_mini/<id>` (28 px).
* `events/`: **6 иллюстраций событий** (224×126 и ×3): выкуп варягов, посольства четырёх вер, Корсунь, Белгородский кисель, спор с Ярославом, Берестово; `events.json`. Собраны из спрайтов набора скриптом `demo_procgen.py`.

## atlases/frontier.json (рубежи и укрепления)
`rampart/<маска>`, `rampart_stakes/<маска>` (вал с частоколом), `moat_wet|moat_dry/<маска>` (ров), `wall_std_log|wall_exp_log/<маска>` и `gate_*_log/*` (бревенчатая городня, как у каменных стен), `abatis/0-3` (засека), `watchtower/0`, `watchtower_beacon/0-3`, `beacon/0-3` (сигнальный маяк), `kurgan/0-1`, `idol/0-2`, `shrine/0` (капище), `church/0-1` (храм с пятью куполами). Маски 4-битные: N=1 E=2 S=4 W=8.

## Остальное
Мосты, брод, пашня, камыш, руины и разрушенные стены (`atlases/terrain|structures`), город, склады, жители, кнопки, пауза и торговые пути описаны в `atlases/*.json` и `index.json`.

## Пересборка и демо
```
python3 source/build_kit.py atlases      # пересобирает atlases/ и папки units/, civilians/, game_buttons/, pause_trade/, campaign/
python3 source/demo_procgen.py atlases   # превью и иллюстрации событий
```
Нужны Python 3, numpy, Pillow, scipy.
