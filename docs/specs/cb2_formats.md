# Спецификация бинарных и текстовых форматов SCP: Containment Breach 2 (v2.1.5)

> Документ составлен по результатам полного read-only анализа реальных бинарных и текстовых файлов **SCP: Containment Breach 2 v2.1.5** (клиент Steam `uerm.exe` / `GFX/` / `Data/` и выделенный сервер `main_server.exe` / `Server/GFX/` / `Server/Data/` / `Server/Tools/`), а также HLSL-шейдеров движка (`GFX\Shaders\Deferred\*.fx`) и скриптов гейммода (`Breach\include\uerm.as`).
>
> Верификация парсером (`decode_all_cb2.py`):
> - **Server `GFX\Map`**: `155/155` верхнеуровневых (`171/171` рекурсивно с `dimension1499`) — **100% без ошибок**, `0` лишних байтов, `0` неизвестных entity, `0` ненулевых байтов в резервном padding.
> - **Steam `GFX\Map`**: `155/155` верхнеуровневых (`171/171` рекурсивно) — **100% без ошибок**, все `171` `.rmesh` файла **побайтово идентичны** серверной копии.
> - **Бонус (аддоны)**: Server `addons` `1/1` (`RoomMesh2`, содержит `door`), Steam `addons` `13/13` (`RoomMesh2.1`, содержит `door`) — **100% без ошибок**.

---

## 1. Базовые примитивы и система координат

### 1.1. Бинарные примитивы (Little-Endian, Blitz3D / x86)

| Тип | Размер (байт) | Описание |
|---|---|---|
| `uint8` (`byte`) | 1 | Беззнаковый байт (`0..255`), часто булев флаг `0`/`1` |
| `int32` | 4 | Знаковое 32-битное целое (`<i`) |
| `float32` | 4 | IEEE 754 single precision (`<f`) |
| `vec3f` | 12 | Тройка `float32` `(x, y, z)` |
| `vec2f` | 8 | Пара `float32` `(u, v)` |
| `b3d_str` | `4 + N` | `int32 length` (`N`), затем `N` байтов строки в однобайтовой кодировке (`latin1`/ASCII), **без** нуль-терминатора |

### 1.2. Система координат и масштаб (`ROOM_SCALE`)

- **Левосторонняя (Blitz3D / Direct3D LHS)**: `+X` — вправо, `+Y` — вверх, `+Z` — вперёд.
- **Масштаб комнат (движок CB2)**:
  - `const float ROOM_SCALE = 8.0 / 2048.0;` (= `0.00390625`, подтверждено `Breach\include\uerm.as:881` и `524` вхождениями константы в `uerm.exe`).
  - Одна стандартная ячейка сетки карты `2048 × 2048` ед. комнаты (`X, Z ∈ [-1024, +1024]`) соответствует **`8.0 × 8.0` мировым единицам Blitz3D** (примерно `12.8 × 12.8` м в Blender-масштабе `0.00625`, где `1.0` world unit ≈ `1.6` м).
- **Системные лимиты движка (`uerm.as`)**: `MAX_ROOMS = 256`, `MAX_DOORS = 1000`, `MAX_ROOM_DOORS = 8` (индексы `0..8`), `MAX_PLAYERS = 240`, `mapsize` в `server.cfg`: `6..28` (по умолчанию `21`).

---

## 2. Бинарный формат комнат `.rmesh` (`RoomMesh2` и `RoomMesh2.1`)

В `uerm.exe` (`LoadRMesh()`) поддерживаются 3 сигнатуры заголовка: `"RoomMesh"` (legacy SCP:CB 1.x), `"RoomMesh2"` и `"RoomMesh2.1"`. Все 171 стоковых файла CB2 v2.1.5 используют исключительно **`RoomMesh2`** и **`RoomMesh2.1`**.

### 2.1. Верхнеуровневая структура файла

> **Важно:** в отличие от ванильного SCP:CB (`RoomMesh`), файлы `RoomMesh2` и `RoomMesh2.1` **НЕ имеют** завершающей строки `"EOF"` и **НЕ содержат** секции `trigger_boxes`. Сразу после последнего entity наступает конец файла (`EOF`).

| Порядок | Секция | Тип / Описание |
|---|---|---|
| 1 | `header` | `b3d_str`: `"RoomMesh2"` или `"RoomMesh2.1"` |
| 2 | `visible_meshes` | `int32 mesh_count`, затем `mesh_count` записей `VisibleMesh` |
| 3 | `collision_meshes` | `int32 coll_count`, затем `coll_count` записей `CollisionMesh` |
| 4 | `entities` | `int32 entity_count`, затем `entity_count` записей `Entity` |

### 2.2. Секция `VisibleMesh`

Каждая запись `VisibleMesh` представляет одну поверхность с единым материалом (текстурой):

| Поле | Тип | Размер | Описание |
|---|---|---|---|
| `slot0_flag` | `uint8` | 1 | Флаг слота 0 (исторически lightmap): `1` или `0` |
| `slot0_name` | `b3d_str` | `0` или `4+N` | Присутствует **только если `slot0_flag != 0`**. Фиктивное имя вида `<room>_lm.png` |
| `slot1_flag` | `uint8` | 1 | Флаг слота 1 (diffuse-текстура): `1` (непрозрачный) или `3` (альфа/прозрачный/маскированный) |
| `slot1_name` | `b3d_str` | `0` или `4+N` | Присутствует **только если `slot1_flag != 0`**. Имя текстуры относительно `GFX\Map\Textures\` (или относительный путь к аддону `..\..\..\addons\<dir>\...`) |
| `vertex_count` | `int32` | 4 | Число вершин `V` |
| `vertices` | `Vertex[V]` | `43 * V` | Массив вершин (см. табл. ниже) |
| `triangle_count` | `int32` | 4 | Число треугольников `T` |
| `triangles` | `Tri[T]` | `12 * T` | Массив индексов `(int32 a, int32 b, int32 c)` |

**Наблюдаемые комбинации `(slot0_flag, slot1_flag)` по всему корпусу (171 файл, 1 913 мешей):**
- `(1, 1)` — **1 826 мешей** (`260` в `RoomMesh2`, `1 566` в `RoomMesh2.1`): стандартная непрозрачная геометрия с фиктивным `*_lm.png` в `slot0`.
- `(0, 3)` — **87 мешей** (`8` в `RoomMesh2`, `79` в `RoomMesh2.1`): прозрачные/решётчатые/маскированные поверхности (стекло `glass.png`, `mat_glass.png`, решётки, декали-плашки). `slot0` опущен.

#### Формат вершины `Vertex` (ровно **43 байта** в обоих форматах `RoomMesh2` и `RoomMesh2.1`)

| Смещение | Размер | Тип | Поле | Описание и проверенные значения |
|---:|---:|---|---|---|
| `+0` | 12 | `vec3f` | `pos (x, y, z)` | Позиция в пространстве комнаты (LHS: X вправо, Y вверх, Z вперёд) |
| `+12` | 8 | `vec2f` | `uv1 (u, v)` | Текстурные координаты диффузной/PBR-карты (`TEXCOORD0`) |
| `+20` | 8 | `vec2f` | `uv2 (lu, lv)` | **Неиспользуемый legacy UV2 (lightmap)** — всегда sentinel-константа (см. §2.3) |
| `+28` | 3 | `uint8[3]` | `color (r, g, b)` | Vertex color; во всех `692 283` вершинах корпуса строго `(255, 255, 255)` (`0xFFFFFF`) |
| `+31` | 12 | `vec3f` | `normal (nx, nz, ny)` | **Единичная нормаль с переставленными осями `Y ↔ Z`** (см. §2.4) |

> **Итого**: `12 + 8 + 8 + 3 + 12 = 43` байта на вершину (в старом `RoomMesh` было 31 байт — отсутствовала нормаль).

### 2.3. Истина о лайтмапах (`UV2` и `*_lm.png`) в `RoomMesh2` vs `RoomMesh2.1`

Полная проверка **всех 692 283 вершин в 171 файле** и полного дерева файлов Steam и Server показала:

1. **На диске не существует НИ ОДНОГО файла лайтмапа** (`0` файлов `*_lm*` / `*lightmap*` в обоих каталогах Server и Steam).
2. **В шейдере `GFX\Shaders\Deferred\Input.fx` отсутствует `TEXCOORD1`** — движок CB2 использует исключительно динамический Deferred PBR + тени + Reflection Probes и полностью игнорирует `slot0` и `uv2`.
3. **100.00% вершин содержат только sentinel-значения в `uv2`** (ни одной реальной UV-развёртки лайтмапа нет ни в `RoomMesh2`, ни в `RoomMesh2.1`):

| Формат | `(slot0_flag, slot1_flag)` | Значение `uv2 (lu, lv)` | Число вершин | Где встречается |
|---|---|---|---:|---|
| `RoomMesh2` | `(0, 3)` | `(0.0, 0.0)` | 484 | Все альфа/решётчатые меши без `slot0` |
| `RoomMesh2` | `(1, 1)` | `(-500.0, -500.0)` | 150 809 | 48 из 50 файлов `RoomMesh2` |
| `RoomMesh2` | `(1, 1)` | `(-1000.0, -1000.0)` | 13 814 | 2 крупных файла: `dimension_106_3.rmesh`, `dimension1499\dimension_1499_object(0).rmesh` |
| `RoomMesh2.1` | `(0, 3)` | `(0.0, 0.0)` | 3 184 | Все альфа/решётчатые меши без `slot0` |
| `RoomMesh2.1` | `(1, 1)` | `(-500.0, -500.0)` | 390 115 | 115 из 121 файла `RoomMesh2.1` |
| `RoomMesh2.1` | `(1, 1)` | `(-1000.0, -1000.0)` | 133 877 | 6 крупных файлов: `cont1_173.rmesh`, `cont1_173_intro.rmesh`, `gate_a.rmesh`, `gate_b.rmesh`, `room2_mt.rmesh`, `room3_storage.rmesh` |

> **Правило генерации для экспортёра (CBRE-EX):** для непрозрачных мешей писать `slot0_flag = 1`, `slot0_name = "<room>_lm.png"`, `slot1_flag = 1`, `uv2 = (-500.0, -500.0)`; для прозрачных/маскированных мешей писать `slot0_flag = 0` (без имени), `slot1_flag = 3`, `uv2 = (0.0, 0.0)`.

### 2.4. Перестановка осей нормали `(nx, nz, ny)` — математическая верификация

Сравнение геометрической нормали треугольников `(B - A) × (C - A)` (в Blitz3D LHS, где пол имеет нормаль `+Y`, а потолок `-Y`) с нормалью, записанной в байтах `+31..+42` вершины, по **163 000+ осевых треугольников** из всех 171 файлов:

| Геометрическая нормаль грани `(B-A)×(C-A)` | Записанная в `.rmesh` нормаль `(f0, f1, f2)` | Подтверждённых треугольников |
|---|---|---:|
| `-X` | `(-1, 0, 0)` (`-X`) | 28 843 |
| `+X` | `(+1, 0, 0)` (`+X`) | 28 682 |
| `-Y` (потолок) | `(0, 0, -1)` (**`-Z`**) | 25 898 |
| `+Y` (пол) | `(0, 0, +1)` (**`+Z`**) | 23 399 |
| `-Z` | `(0, -1, 0)` (**`-Y`**) | 27 553 |
| `+Z` | `(0, +1, 0)` (**`+Y`**) | 28 556 |

**Вывод:** в обоих форматах (`RoomMesh2` и `RoomMesh2.1`) нормаль хранится строго как **`(nx, nz, ny)`** — чистый обмен `Y ↔ Z` **без инверсии знаков** (следствие Z-up экспортёра). Нормаль пола `(0, +1, 0)` записывается как `(0.0, 0.0, 1.0)`; при загрузке движок меняет Y и Z обратно.

### 2.5. Секция `CollisionMesh`

| Поле | Тип | Размер | Описание |
|---|---|---|---|
| `vertex_count` | `int32` | 4 | Число вершин коллизии `CV` |
| `vertices` | `vec3f[CV]` | `12 * CV` | Только позиции `(x, y, z)` без UV/цвета/нормалей |
| `triangle_count` | `int32` | 4 | Число треугольников коллизии `CT` |
| `triangles` | `Tri[CT]` | `12 * CT` | Индексы `(int32 a, int32 b, int32 c)` |

**Распределение `coll_count` в стоковых 171 файлах:**
- `RoomMesh2` (50 файлов): `coll_count = 0` у 38 файлов, `coll_count = 1` у 12 файлов.
- `RoomMesh2.1` (121 файл): `coll_count = 1` у 110 файлов, `coll_count = 0` у 11 файлов.
- Когда `coll_count == 0`, коллизия строится движком по видимой геометрии; стандартная практика для `RoomMesh2.1` — `coll_count = 1` (объединённый меш видимых стен + невидимых клип-брашей).

---

## 3. Секция Entities (полная таблица всех 11 типов `LoadRMesh()`)

Анализ строковой таблицы `uerm.exe` (`@0xf8cf25`) подтвердил **исчерпывающий список ровно 11 классов entity**, распознаваемых `LoadRMesh()`:
`light`, `light_fix`, `spotlight`, `mesh`, `save_screen`, `waypoint`, `soundemitter`, `reflectionprobe`, `door`, а также устаревшие `screen` (выдаёт ошибку `runerr/screen.support`) и `model` (выдаёт ошибку `runerr/model.support`).

Каждая запись начинается с `b3d_str class_name`. Ниже приведены смещения **после** `class_name` (либо после переменной строки в теле).

### 3.1. Главные отличия `RoomMesh2` vs `RoomMesh2.1`

| Критерий | `RoomMesh2` | `RoomMesh2.1` |
|---|---|---|
| Заголовок | `"RoomMesh2"` | `"RoomMesh2.1"` |
| Вершина `VisibleMesh` | 43 байта (`pos, uv1, uv2, rgb, normal`) | 43 байта (идентично) |
| Entity `mesh` | Заканчивается на `b3d_str texture_name` (**без RGB**) | После `texture_name` добавлены **`vec3f color_rgb`** (`+12` байт: `r, g, b` в диапазоне `0.0..255.0`) |
| Entity `light` (`ff_array[0..2]`) | Все 31 dword (`124` B) равны `0` | Используются первые 3 `float32` для PBR Tube Light: `tube_length`, `tube_pitch`, `tube_yaw` |
| Entity `reflectionprobe` | Не встречается (`0` в стоке) | Встречается (`122` шт. в 23 файлах) |

### 3.2. `light` и `light_fix` (точечный / трубчатый PBR-свет)

> Примечание: в `uerm.exe` `light_fix` обрабатывается по той же схеме, что и `light` (`RoomMesh2`/`RoomMesh2.1`); в стоковых 171 файлах встречаются 129 `light` (`44` в `RoomMesh2`, `85` в `RoomMesh2.1`) и `0` `light_fix`.

**Часть 1 (до переменной строки `color`):**

| Смещение | Размер | Тип | Поле | Описание и значения |
|---:|---:|---|---|---|
| `+0` | 12 | `vec3f` | `pos (x, y, z)` | Позиция источника в координатах комнаты |
| `+12` | 4 | `float32` | `range` | Радиус затухания (наблюд.: `300.0 .. 20000.0`) |
| `+16` | `4+N` | `b3d_str` | `color` | Строка `"R G B"` (`"255 255 255"`, `"255 200 200"`, `"255 50 50"`, ...) |

**Часть 2 (после `color`: `intensity` + фиксированный хвост **134 байта** = 138 байт):**

| Отн. смещ. от хвоста | Размер | Тип | Поле | Наблюдаемые значения и смысл |
|---:|---:|---|---|---|
| `-4` | 4 | `float32` | `intensity` | Интенсивность (`0.25 .. 8.00`) |
| `+0` | 1 | `uint8` | `has_sprite` | Флаг спрайта/гало (`0`: 111, `1`: 18) |
| `+1` | 4 | `float32` | `sprite_scale` | Масштаб спрайта (`1.0`: 127, `0.0`: 2) |
| `+5` | 1 | `uint8` | `casts_shadows` | Отбрасывание теней (`0`: 98, `1`: 31) |
| `+6` | 4 | `float32` | `scattering` | Коэффициент волюметрического рассеяния (`LightScattering` в `Shade.fx`: `0.0`: 72, `1.0`: 57) |
| `+10` | 4 | `float32` | `tube_length` (`ff[0]`) | Длина трубчатого света (`LightLength` в `PBR.fx`/`Shade.fx`): `0.0` (точечный, 87), `0.5` (39), `0.25` (3). Только в `RoomMesh2.1` |
| `+14` | 4 | `float32` | `tube_pitch` (`ff[1]`) | Угол наклона трубки в градусах (`0.0`: 124, `360.0`: 5; в аддонах также `90.0`, `365.0`, `450.0`) |
| `+18` | 4 | `float32` | `tube_yaw` (`ff[2]`) | Угол поворота трубки в градусах (`0.0`: 109, `90.0`: 20; в аддонах также `-90.0`, `-180.0`) |
| `+22` | 112 | `int32[28]` | `reserved` (`ff[3..30]`) | **Строго нули** во всех 211 проверенных `light` (129 стоковых + 82 аддоновых) |

> Общая длина массива `ff_array[0..30]` после `scattering` составляет `31 × 4 = 124` байта (`1 + 4 + 1 + 4 + 124 = 134` байта хвоста).

### 3.3. `spotlight` (направленный прожектор)

В стоковых 171 файлах: **1 407** шт. (`201` в `RoomMesh2`, `1 206` в `RoomMesh2.1`).

**Часть 1 (до `color`):** идентична `light` — `pos (vec3f)`, `range (float32, 150..10000)`, `color (b3d_str)`.

**Часть 2 (после `color`: `intensity` + фиксированный хвост **146 байт** = 150 байт):**

| Отн. смещ. от хвоста | Размер | Тип | Поле | Наблюдаемые значения и смысл |
|---:|---:|---|---|---|
| `-4` | 4 | `float32` | `intensity` | Интенсивность (`0.20 .. 4.00`) |
| `+0` | 1 | `uint8` | `has_sprite` | Флаг спрайта (`1`: 1 209, `0`: 198) |
| `+1` | 4 | `float32` | `sprite_scale` | Масштаб спрайта (`1.0`: 1 362, `0.1`: 44, `0.0`: 1) |
| `+5` | 1 | `uint8` | `casts_shadows` | Тени (`1`: 1 107, `0`: 300) |
| `+6` | 4 | `float32` | `pitch` | Угол pitch в градусах (`450.0` [= 90° вниз]: 1 096, `360.0` [= 0°]: 169, `390.0`: 51, `90.0`: 27, ...) |
| `+10` | 4 | `float32` | `yaw` | Угол yaw в градусах (`90.0`: 1 068, `0.0`: 123, `-90.0`: 104, `180.0`: 58, `-180.0`: 24, ...) |
| `+14` | 4 | `float32` | `outer_cone_angle` | Внешний угол конуса в градусах (`140.0`: 1 034, `110.0`: 95, `90.0`: 71, `150.0`: 59, `70.0`: 55, диапазон `45..180`) |
| `+18` | 4 | `float32` | `scattering` | Рассеяние (`1.0`: 1 039, `0.0`: 209, `1.5`: 49, `0.8`: 44, `1.8`: 36, до `24.0`) |
| `+22` | 124 | `int32[31]` | `reserved` (`ff[0..30]`) | **Строго нули** во всех 1 676 проверенных `spotlight` (1 407 стоковых + 269 аддоновых) |

> **Внимание на размер хвоста!** Хвост `spotlight` равен **ровно 146 байтам** (`1 + 4 + 1 + 4 + 4 + 4 + 4 + 124`), а не 145.

### 3.4. `mesh` (статический проп / светильник из `GFX\Map\Props\`)

В стоковых 171 файлах: **6 955** шт. (`601` в `RoomMesh2`, `6 354` в `RoomMesh2.1`), 172 уникальных имени моделей (топ: `lamp_g` 1069, `lamp_c` 734, `boxfile` 219, `keyboard` 205, `officeseat_b` 199, `lamp_i` 196, `mouse` 194, `table_a` 187, `monitor` 176).

| Порядок | Размер | Тип | Поле | Описание и значения |
|---:|---:|---|---|---|
| 1 | 12 | `vec3f` | `pos (x, y, z)` | Позиция пропа в комнате |
| 2 | `4+N` | `b3d_str` | `model_name` | Имя файла без расширения (ищется в `GFX\Map\Props\<model_name>.b3d`; расширение `.b3d` добавляется движком, если отсутствует) |
| 3 | 12 | `vec3f` | `rot (rx, ry, rz)` | Углы Эйлера (pitch, yaw, roll) в градусах |
| 4 | 12 | `vec3f` | `scale (sx, sy, sz)` | Масштаб по осям |
| 5 | 1 | `uint8` | `has_collision` | Включить коллизию пропа (`0`: 6 384, `1`: 571 — мебель, шкафы, столы, полки) |
| 6 | 4 | `int32` | `fx` | Флаги Blitz3D `EntityFX` (`0`: 6 952; `1` [fullbright]: 3 шт., все `lamp_d` в `cont1_173_intro.rmesh`) |
| 7 | `4+M` | `b3d_str` | `texture_name` | Переопределение текстуры (пусто `""` в 6 432 случаях; непусто в **523** случаях — путь от корня игры, напр. `GFX\Map\Textures\label005.png`, `GFX\Map\Textures\Book6.png`) |
| 8 | **12** | `vec3f` | `color_rgb (r, g, b)` | **ТОЛЬКО в `RoomMesh2.1`!** В `RoomMesh2` поле **отсутствует**. Диапазон `0.0..255.0` (топ: `255,255,255` [4845], `0,0,0` [779 — выключенные лампы], `255,200,200` [344], `200,200,255` [251], `70,0,0` [91]). При `emissivecolor = 1` в `materials.ini` задаёт цвет свечения лампы (`EntityColor` в `Input.fx`) |

### 3.5. `save_screen` (монитор / терминал с текстурой из `GFX\Map\Screens\`)

В стоковых 171 файлах: **65** шт. (`3` в `RoomMesh2`, `62` в `RoomMesh2.1`).

| Порядок | Размер | Тип | Поле | Описание и значения |
|---:|---:|---|---|---|
| 1 | 12 | `vec3f` | `pos (x, y, z)` | Позиция |
| 2 | `4+N` | `b3d_str` | `model_name` | `"save_screen.b3d"` (62 в `RoomMesh2.1`) или `"save_screen"` (3 в `RoomMesh2`) |
| 3 | 12 | `vec3f` | `rot (rx, ry, rz)` | Поворот в градусах |
| 4 | 12 | `vec3f` | `scale (sx, sy, sz)` | Масштаб |
| 5 | `4+M` | `b3d_str` | `texture_name` | Имя файла из `GFX\Map\Screens\` (напр. `screen_attention.png`, `screen_logo.png`, `screen_error.png`, `chatscreen_hooper.png`) |

### 3.6. `waypoint` (точка навигации NPC)

В стоковых 171 файлах: **1 045** шт. (`146` в `RoomMesh2`, `899` в `RoomMesh2.1`).

| Смещение | Размер | Тип | Поле | Описание |
|---:|---:|---|---|---|
| `+0` | 12 | `vec3f` | `pos (x, y, z)` | Позиция точки графа (стандартно `y = 32.0` над полом `y = 0`, на выходах `±640` или `±512`) |

### 3.7. `soundemitter` (источник эмбиент-звука комнаты)

В стоковых 171 файлах: **273** шт. (`13` в `RoomMesh2`, `260` в `RoomMesh2.1`).

| Смещение | Размер | Тип | Поле | Описание и значения |
|---:|---:|---|---|---|
| `+0` | 12 | `vec3f` | `pos (x, y, z)` | Позиция источника |
| `+12` | 4 | `int32` | `sound_id` | Индекс звука (наблюд.: `1..13`; доминирует `4` — 232 шт., затем `5` [9], `10` [7], `6` [6], `1`/`2` [по 5], `8`/`11`/`13` [по 2], `3`/`7`/`12` [по 1]; привязан к `Ambience<id>` / таблице звуков движка) |
| `+16` | 4 | `float32` | `range` | Радиус слышимости в мировых единицах (`1.0 .. 10.0`; топ: `1.2` [93], `2.5` [65], `3.0` [51], `4.0` [27], `2.0` [17]) |

### 3.8. `reflectionprobe` (объём IBL-отражений — только `RoomMesh2.1`)

В стоковых 171 файлах: **122** шт. в 23 файлах `RoomMesh2.1` (`0` в `RoomMesh2`). Используется в `GFX\Shaders\Deferred\ReflectionProbe.fx` для box-projected IBL (`BoxProject` + `fadeDistance = (0.12, 0.1, 0.12)`).

| Порядок | Размер | Тип | Поле | Описание и проверенные значения |
|---:|---:|---|---|---|
| 1 | 4 | `int32` | `vertex_count` | Число вершин ограничивающего объёма — во всех 122 случаях ровно **`24`** (6 граней × 4 вершины) |
| 2 | `12 * V` | `vec3f[V]` | `vertices` | Координаты вершин бокса в пространстве комнаты (без UV/цвета/нормалей) |
| 3 | 4 | `int32` | `triangle_count` | Число треугольников — во всех 122 случаях ровно **`12`** (6 граней × 2 треугольника) |
| 4 | `12 * T` | `Tri[T]` | `triangles` | Индексы `(int32 a, int32 b, int32 c)` |

> Фиксированный размер стандартного бокса `reflectionprobe` (после `class_name`): `4 + 24*12 + 4 + 12*12 = 440` байт.

### 3.9. `door` (встроенная дверь — поддерживается `LoadRMesh()`, встречается в аддонах)

В стоковых 171 файлах не используется (`0` шт. — двери стоковых комнат спавнятся кодом движка), но активно применяется в аддонных комнатах (`6` шт. в `Server\addons\LabTest\rooms\lobby.rmesh` [`RoomMesh2`], `35` шт. в `Steam\addons\Laboratory\map\*.rmesh` [`RoomMesh2.1`]). Формат идентичен в `RoomMesh2` и `RoomMesh2.1` (**ровно 37 байт** после `class_name`):

| Смещение | Размер | Тип | Поле | Описание и сопоставление с `Breach\include\uerm.as` |
|---:|---:|---|---|---|
| `+0` | 12 | `vec3f` | `pos (x, y, z)` | Позиция двери в комнате |
| `+12` | 12 | `vec3f` | `rot (rx, ry, rz)` | Поворот в градусах (напр. `(360, 0, 360)`, `(360, 90, 360)`, `(360, -180, 360)`) |
| `+24` | 1 | `uint8` | `start_open` | Начальное состояние открытости (`0` закрыта, `1` открыта) |
| `+25` | 4 | `int32` | `door_type` | `enum DoorType`: `0` DEFAULT, `1` ELEVATOR, `2` HEAVY, `3` BIG, `4` OFFICE, `5` WOODEN, `6` FENCE, `7` ONE_SIDED, `8` SCP_914 (наблюд.: `0, 2, 3, 4`) |
| `+29` | 4 | `int32` | `keycard` | `enum DoorKeycards`: `0` нет карты, `2` Lvl0, `3` Lvl1, `4` Lvl2, `5` Lvl3, `6` Lvl4, `7` Lvl5, `1` Lvl6, `8` Omni, `9` SCP-005, `-1/-2/-3` руки (white/black/yellow), `-4` SCP-860, `-5/-6` ключи, `-66` lost key (наблюд.: `0, 3, 4, 5, 6, 9, -3`) |
| `+33` | 4 | `int32` | `keypad_code` | 4-значный числовой код клавиатуры (`0` = без кодовой панели; наблюд.: `1109, 1111, 1611, 1924, 1984, 2023, 2405, 3725`) |

### 3.10. Устаревшие entity (`screen`, `model`)

Присутствуют в `LoadRMesh()` (`uerm.exe @0xf8cf25`) только ради вывода ошибки несовместимости (`runerr/screen.support`, `runerr/model.support`). Использовать `save_screen` и `mesh` вместо них.

### 3.11. Сводная статистика верифицированного корпуса `.rmesh`

| Корпус | Формат | Файлов | Мешей | Вершин | Треуг. | Коллизий | Объём | Entities |
|---|---|---:|---:|---:|---:|---:|---:|---|
| `GFX\Map` (верх. ур.) | `RoomMesh2` | 34 | 251 | 156 698 | 78 722 | 11 | 7.49 MiB | `mesh`: 601, `spotlight`: 201, `waypoint`: 146, `light`: 40, `soundemitter`: 13, `save_screen`: 3 |
| `GFX\Map\dimension1499` | `RoomMesh2` | 16 | 17 | 8 409 | 3 829 | 1 | 0.39 MiB | `light`: 4 |
| `GFX\Map` (верх. ур.) | `RoomMesh2.1` | 121 | 1 645 | 527 176 | 267 056 | 110 | 26.44 MiB | `mesh`: 6 354, `spotlight`: 1 206, `waypoint`: 899, `soundemitter`: 260, `reflectionprobe`: 122, `light`: 85, `save_screen`: 62 |
| **Итого сток `GFX\Map`** | **Оба** | **171** | **1 913** | **692 283** | **349 607** | **122** | **34.32 MiB** | **9 996 entity** (`100%` чистый разбор на Server и Steam) |
| Аддоны (Server + Steam) | `RoomMesh2` (1) + `2.1` (13) | 14 | 277 | 154 796 | 78 628 | 14 | 7.58 MiB | `mesh`: 1 306, `spotlight`: 269, `light`: 82, `waypoint`: 82, `door`: 41, `soundemitter`: 18, `save_screen`: 13 |

---

## 4. Метрики комнат, проёмов, потолков и сетки (`Shape 1 / 2 / 2C / 3 / 4`)

Замеры по всем **120** комнатам из `rooms.ini` (из 171 `.rmesh`; ещё 51 файл — хардкодные туннели `mt1..4`, лифты, `dimension_106_2..4`, `dimension_1499_object(1..15)`, жалюзи/субмеши):

### 4.1. Канонические проёмы и выходы по `Shape`

- **Размер ячейки**: `2048 × 2048` ед. (`X ∈ [-1024, +1024]`, `Z ∈ [-1024, +1024]`).
- **Уровень пола на всех стыках**: **`Y = 0.0`** (допускается микро-подъём пола внутри комнаты до `Y = 4.0` для настилов/решёток HCZ).
- **Стандартный дверной проём на границе ячейки (`±1024`)**:
  - **Ширина**: **`192` ед.** (строго от **`-96.0` до `+96.0`** по перпендикулярной оси; в мировых ед. `0.75`).
  - **Высота**: **`320` ед.** (строго от **`Y = 0.0` до `Y = 320.0`**; в мировых ед. `1.25`).
  - Редкие исключения: `room2_3_hcz` и `room4_gw` имеют расширенный проём `238` ед. (`-119 .. +119`, высота `320`).
- **Стандартные waypoints на выходах**: `Y = 32.0` (реже `36.0`), `±640` (или `±512` / `±608`) по оси выхода + центральный `(0, 32, 0)`.

| `Shape` | Тип комнаты | Грани стыковки (выходы на `±1024`) | Координаты проёмов (`W × H`) | Типовые waypoints выходов |
|---|---|---|---|---|
| `1` | Тупик (dead end) | **`-Z`** | `Z = -1024`, `X ∈ [-96, 96]`, `Y ∈ [0, 320]` | `(0, 32, -640)` / `(0, 32, -384..-768)` |
| `2` | Прямой коридор | **`+Z`, `-Z`** | `Z = ±1024`, `X ∈ [-96, 96]`, `Y ∈ [0, 320]` | `(0, 32, 0)`, `(0, 32, ±640)` |
| `2C` | Угол (corner) | **`+X`, `-Z`** | `X = +1024` и `Z = -1024`, `192 × 320` | `(0, 32, 0)`, `(640, 32, 0)`, `(0, 32, -640)` |
| `3` | Т-перекрёсток | **`+X`, `-X`, `-Z`** | `X = ±1024` и `Z = -1024`, `192 × 320` | `(0, 32, 0)`, `(±640, 32, 0)`, `(0, 32, -640)` |
| `4` | Крестовина | **`+X`, `-X`, `+Z`, `-Z`** | Все 4 грани `±1024`, `192 × 320` | `(0, 32, 0)`, `(±640, 32, 0)`, `(0, 32, ±640)` |

### 4.2. Типовые высоты потолков (стандартные комнаты `Commonness > 0`)

| Зона | Преобладающие высоты потолка (`Y`, ед. комнаты) | Характерный стиль |
|---|---|---|
| **Zone 1 (LCZ)** | `384`, `540–544`, `632`, `704`, **`800`** (самая частая: 7 комнат) | Светлый бетон, высокие коридоры 544/704/800, пониженные 384 |
| **Zone 2 (HCZ)** | **`384`** (6 комнат), `448`, `544`, `704–727`, шахты до `1024–1056` и вниз до `-448 / -960` | Тёмный металл, мостики над провалами, тоннели |
| **Zone 3 (EZ)** | `384`, **`417`** (8 офисных комнат), `505`, `704–714`, `794–840` | Офисы с подвесными потолками 384/417 и двухэтажные залы ~800 |

### 4.3. Выход за пределы ячейки `[-1024, +1024]` и `DisableOverlapCheck`

- Стандартные комнаты должны укладываться в `[-1024, +1024]` по `X` и `Z`, иначе возможны пересечения с соседними ячейками при генерации.
- Из 120 комнат в `rooms.ini` **47** выходят за `±1030`:
  - **14** имеют `DisableOverlapCheck = 1` (крупнейшие уникальные: `cont1_173`, `cont1_173_intro`, `room3_storage`, `cont1_079`, `cont1_106`, `room2_mt`, `room2_nuke`, `cont2_008`, `cont2_049`, `cont2_409`, `gate_a`, `gate_b`, `gate_a_b`, `dimension_1499`).
  - **33** не имеют `DisableOverlapCheck = 1` — генератор проверяет их AABB против соседей (большинство — уникальные с `Commonness = 0`, либо небольшие выступы на 53–544 ед. вбок у `room2_7_lcz`, `room2c_2_lcz`, `room3_lcz`, `room1_dead_end_ez`, `room2_3_ez`, `room2_6_ez`).

---

## 5. PBR-материалы (`Data\materials.ini`) и шейдеры (`GFX\Shaders\`)

### 5.1. Структура `Data\materials.ini`

- **Объём**: `2 059` строк, `465` секций (2 дубликата без учёта регистра: `[pdfloor.jpg]`, `[d_9341.png]`).
- **Имя секции**: `[texture_filename.ext]` — имя базовой диффузной текстуры (с расширением).
- **Отличие Server vs Steam**: ровно 1 секция (`[whitewall.png]`, строки 109–110):
  - Server: `roughmetalmap = GFX\Map\Textures\Metallic\whitewall_RM.png` + `envmap = GFX\EnvMaps\metal4.png`
  - Steam: `ormmap = GFX\Map\Textures\Metallic\whitewall_ORM.png` (миграция на ORM).

#### Полный список всех 16 ключей `materials.ini` (подтверждены `LoadMaterials()` в `uerm.exe @0xf8ccbc`)

| Ключ | Кол-во в стоке | Формат / Значения | Назначение в движке и шейдере `Input.fx` |
|---|---:|---|---|
| `normal` | 330 | Путь к карте нормалей | Слот `t1`/`s1` (`#define NORMALMAP`), tangent-space normal map (`bump.xy *= 1.8`) |
| `roughmetalmap` | 322 | Путь к RM-карте | Слот `t2`/`s2` (`#define ROUGHMAP`, без `ORM`), устаревший формат (см. §5.2) |
| `ormmap` | 8 (9 в Steam) | Путь к ORM-карте | Слот `t2`/`s2` (`#define ROUGHMAP` + `#define ORM`), новый стандарт (см. §5.2) |
| `emissive` | 92 | Путь к карте свечения | Слот `t3`/`s3` (`#define EMISSIVEMAP`), добавляется к буферу цвета после sRGB→Linear и ослабляет туман |
| `heightmap` | 11 | Путь к карте высот | Слот `t5`/`s5` (`#define HEIGHTMAP`), Parallax Occlusion Mapping (`ParallaxOcclusionMapping`) |
| `roughness` | 62 | `float` (`0.0 .. 1.0`, чаще `0.8`, `0.25`) | Скалярное **аддитивное** смещение `Material.b` (`clamp(map.r + Material.b, 0.02, 1.0)`) |
| `metallic` | 15 | `float` (`0.0 .. 1.0`, чаще `0.35`) | Скалярное **аддитивное** смещение `Material.a` (`clamp(map.g + Material.a, 0.0, 1.0)`) |
| `type` | 47 | `int` (`2`: 40, `3`: 7) | Тип материала поверхности для попаданий/декалей (`0` по умолч./бетон, `2` металл, `3` стекло) |
| `stepsound` | 17 | `int` (`0..5`; в файле: `1`: 14, `2`: 2, `5`: 1) | Звук шагов (Ground type): `0` Normal, `1` Metal, `2` PD, `3` Cloth, `4` Forest, `5` Fluid |
| `reactblackout` | 17 | `0` / `1` | При `1` эмиссия отключается во время блэкаута комплекса |
| `emissivecolor` | 8 | `0` / `1` | `#define EMISSIVECOLOR`: умножает `emissive` на `EntityColor` (RGB-цвет entity `mesh` в `RoomMesh2.1`, используется для `lamp_c/d/h` и др.) |
| `animated` | 8 | `W\|H\|start\|count` | Спрайт-лист анимации (напр. `1024\|768\|0\|2`, `1024\|768\|0\|6` для `GFX\Map\Screens\*.png`) |
| `envmap` | 6 (5 в Steam) | Путь из `GFX\EnvMaps\` | Кубическая/сферическая env-карта (`metal4.png`, `metal5.png`, `metal4_dark.png`) |
| `envmapadd` | 1 | `1` (только `[scp_009.png]`) | Аддитивное наложение `envmap` (legacy-ключ) |
| `transparent` | 5 | `0` / `1` | `#define TRANSPARENT`: форвардный проход прозрачности (`glass.png`, `mat_glass.png`, `vehicle_window.png`, `scp_789_j_face.png`) |
| `masked` | 4 | `0` / `1` | `#define MASKED`: альфа-тест `clip(diffuse.a - 0.5f)` (листва, волосы: `tree1.png`, `branch.png`, `scp_860_2_leaf.png`, `scp_939_hair.png`) |

### 5.2. Упаковка каналов PBR (`Input.fx` / `PBR.fx` / `Shade.fx` / `ReflectionProbe.fx`)

Конвейер CB2 — **Deferred PBR (Direct3D 11 + fallback Direct3D 9)** с Reversed-Z, GGX (`D_GGX`), Smith Joint (`V_SmithJointApprox`), Schlick Fresnel (`F_Schlick`, `F0 = lerp(0.04, max(0.04, diffuse), metallic)`), Lambert diffuse и IBL (`EnvBRDFApprox` + `BoxProject`).

- **Каналы `ormmap` (`#ifdef ORM`, новый стандарт, `Input.fx:262–265`)**:
  - `R` = Ambient Occlusion (`diffuse.rgb *= AO`)
  - `G` = Roughness
  - `B` = Metalness
  - В коде: `MaterialData = SampleTexture(MaterialMap, texCoords).gbra;` → `.r` = Roughness, `.g` = Metalness, `.b` = AO.
- **Каналы `roughmetalmap` (устаревший RM, `Input.fx:267–291`)**:
  - **Внимание на расхождение комментария и кода HLSL!** Комментарий в `Input.fx:267` гласит `R - Roughness, B - Metalness`, но фактический код строк 268 и 290–291 читает:
    - `material.x = MaterialData.r + Material.b;` (**`R` = Roughness**)
    - `material.y = MaterialData.g + Material.a;` (**`G` = Metalness**!)
  - В подпапках `Roughness\` лежат grayscale/R-карты (где `G` обычно `0` для диэлектриков), а в `Metallic\` — RM/ORM-карты.
- **G-Buffer (`PS_Deferred`)**:
  - `RT0 (Color)`: `diffuse * ambient * (1 - metallic) + emissive`
  - `RT1 (Albedo)`: `float4(diffuse.rgb, fogFactor)`
  - `RT2 (Normal)`: `float4(normal * roughness, metallic)` (в `Shade.fx`: `roughness = length(Normals.xyz)`, `normal = normalize(Normals.xyz)`, `metallic = Normals.a`)
  - `RT3 (Depth)`: `input.Depth.x / input.Depth.y`
- **Подпапки текстур в `GFX\Map\Textures\`**:
  - `GFX\Map\Textures\` — diffuse
  - `GFX\Map\Textures\Normal\` — `*_Normal.png` / `*_normal.png`
  - `GFX\Map\Textures\Metallic\` — `*_RM.png`, `*_ORM.png` (плюс `Metallic\deprecated\`)
  - `GFX\Map\Textures\Roughness\` — `*_Roughness.png`
  - `GFX\Map\Textures\Emission\` — `*_Emission.png`
  - `GFX\Map\Textures\Heightmap\` — `*_heightmap.png`
- **Шейдеры в `GFX\Shaders\`**:
  - `Deferred/`: `Input.fx`, `PBR.fx`, `ReflectionProbe.fx`, `Shade.fx`, `Tools.fx`, `Transform.fx`
  - `PostEffects/`: `BilateralBlur.fx`, `BlendProbes.fx`, `Bloom.fx`, `FXAA.fx`, `FXAATool.fx`, `Fog.fx`, `MotionBlur.fx`, `Present.fx`, `SSAO.fx` (на сервере также присутствуют `ColorCorrection.fx`, `SSGI.fx`, `SSR.fx`)
  - `Custom/SCP939.fx`, `Test/Test.fx`, `Test/Tools.fx`
- **EnvMaps (`GFX\EnvMaps\`, 17 файлов)**: `EZ_env.png`, `HCZ_env.png`, `LCZ_env.png`, `PD_env.png`, `Global.png`, `forest_env.png`, `forest_red_env.png`, `outside_env.png`, `metal1..5.png`, `metal4_dark.png`, `copper.png`, `LitSphere_example_3.jpg`, `normaltest.jpg`.

### 5.3. Инвентарь ассетов (Server vs Steam)

| Каталог | Server (файлов / состав) | Steam (файлов / состав) |
|---|---|---|
| `GFX\Map\Textures` (всего) | **566** (`.png`: 505, `.jpg`: 58, `.exe`: 2, `.txt`: 1) | **529** (`.png`: 471, `.jpg`: 55, `.exe`: 2, `.txt`: 1) |
| ↳ корень `Textures\` | 309 | 301 |
| ↳ `Normal\` | 92 | 90 |
| ↳ `Roughness\` | 77 | 50 |
| ↳ `Metallic\` (+ `deprecated\`) | 46 (+ 7) | 46 (+ 7) |
| ↳ `Emission\` | 26 | 26 |
| ↳ `Heightmap\` | 9 | 9 |
| `GFX\Map\Props` | **177** (176 `.b3d` + 1 `.txt`) | **176** (175 `.b3d` + 1 `.txt`) |
| `GFX\NPCs` (всего) | **201** (51 `.b3d`, 146 `.png`, 1 `.aij`, 1 `.pt`, 1 `.exe`, 1 `.txt`; подпапки: `Emission` 7, `Normal` 8, `RM` 11) | **199** (51 `.b3d`, 144 `.png`, 1 `.aij`, 1 `.pt`, 1 `.exe`, 1 `.txt`; подпапки: `Emission` 7, `Normal` 8, `RM` 11) |

---

## 6. Конфигурационные INI-файлы и `addons.jsonc`

### 6.1. `Data\rooms.ini`

- **Объём**: `121` секция (`[room ambience]` + `120` шаблонов комнат).
- **Отличие Server vs Steam**: ровно 1 строка (строка 920): в Steam у `[room4_3_ez]` добавлен ключ `SpecialClip = 1`.
- **Ключи секции комнаты**:
  - `Descr` — описание комнаты (используется редактором/документацией).
  - `Mesh Path` — путь к `.rmesh` относительно `GFX\Map\` (для аддонов: `..\..\addons\<folder>\...`).
  - `Shape` — `1`, `2`, `2C`, `3`, `4`.
  - `Zone1` (движок поддерживает `Zone1`, `Zone2`, ...): `1` = LCZ, `2` = HCZ, `3` = EZ. Отсутствует у 9 авторазмещаемых комнат (`cont1_173`, `cont1_173_intro`, оба чекпоинта, `gate_a`, `gate_b`, `gate_a_b`, `dimension_106`, `dimension_1499`).
  - `Commonness` — целочисленный вес выбора при генерации карты; `0` = уникальная/движковая комната (64 шт. в стоке).
  - `DisableDecals` — `1..4` (47 комнат): ограничение спавна декалей (`1`: 6, `2`: 24, `3`: 8, `4`: 9).
  - `DisableOverlapCheck` — `1` (15 комнат): отключает проверку пересечения AABB с соседями.
  - `SpecialClip` — `1` (4 комнаты на Server: `cont2c_096`, `room3_hcz`, `cont3_966`, `room3_3_ez`; + `room4_3_ez` на Steam): отключает агрессивный фрустум/портал-клиппинг.
  - **Дополнительные ключи движка (`LoadRoomTemplates()` в `uerm.exe @0xf8db49`)**, не используемые в стоке: `Additive`, `AZone`, `AChance`, `ARoomID`, `ASurface`.

#### Секция `[room ambience]` (`Ambience0` .. `Ambience11`)

| Индекс | Файл | Индекс | Файл |
|---:|---|---:|---|
| `Ambience0` | `SFX\Ambient\Room ambience\rumble.ogg` | `Ambience6` | `SFX\Ambient\Room ambience\895.ogg` |
| `Ambience1` | `SFX\Ambient\Room ambience\lowdrone.ogg` | `Ambience7` | `SFX\Ambient\Room ambience\fuelpump.ogg` |
| `Ambience2` | `SFX\Ambient\Room ambience\pulsing.ogg` | `Ambience8` | `SFX\Ambient\Room ambience\Fan.ogg` |
| `Ambience3` | `SFX\Ambient\Room ambience\ventilation.ogg` | `Ambience9` | `SFX\Ambient\Room ambience\servers1.ogg` |
| `Ambience4` | `SFX\Ambient\Room ambience\drip.ogg` | `Ambience10` | `SFX\Ambient\Room ambience\173chamber.ogg` |
| `Ambience5` | `SFX\Alarm\Alarm0.ogg` | `Ambience11` | `SFX\Ambient\Room ambience\372Cell.ogg` |

#### Точные суммы `Commonness` по `(Zone, Shape)` (CB2 v2.1.5)

| Зона | `Shape = 1` | `Shape = 2` | `Shape = 2C` | `Shape = 3` | `Shape = 4` | Итого комнат |
|---|---:|---:|---:|---:|---:|---:|
| **Zone 1 (LCZ)** | **100** (1 / 4 уник.) | **320** (9 / 12 уник.) | **100** (3 / 1 уник.) | **150** (3 / 3 уник.) | **140** (3 / 1 уник.) | 40 |
| **Zone 2 (HCZ)** | **100** (1 / 4 уник.) | **300** (8 / 9 уник.) | **120** (3 / 1 уник.) | **150** (3 / 2 уник.) | **150** (3 / 1 уник.) | 35 |
| **Zone 3 (EZ)** | **100** (1 / 4 уник.) | **205** (8 / 10 уник.) | **100** (2 / 2 уник.) | **145** (5 / 1 уник.) | **135** (3 / 0 уник.) | 36 |
| **Без `Zone1`** | **0** (0 / 7 уник.) | **0** (0 / 2 уник.) | — | — | — | 9 |

> **Правило аддонов:** поле `"roomtemplates"` в `addons.jsonc` **полностью заменяет** `Data\rooms.ini`. Аддон обязан начинаться с полной копии стокового `rooms.ini` и лишь дописывать/изменять секции; иначе все стоковые комнаты исчезнут. Вероятность выпадения кастомной комнаты с весом `W` в ячейке `(Zone, Shape)` ≈ `W / (S_stock + ΣW_custom)`.

### 6.2. `Data\props.ini` (физика физических предметов/пропов)

Идентичен между Server и Steam (`66` секций по имени `.b3d`-модели, напр. `[paper.b3d]`, `[key_card.b3d]`, `[ak12_wm.b3d]`). Все **7** поддерживаемых ключей (подтверждены `LoadPropsSettings()` в `uerm.exe @0xf8ce52`):

| Ключ | Обязательность | Тип / Значения |
|---|---|---|
| `mass` | 66/66 | `float` (кг, `0.001 .. 39.0`) |
| `friction` | 66/66 | `float` (`0.3 .. 2.0`) |
| `restitution` | 66/66 | `float` (`0.0 .. 0.2`) |
| `lineardamping` | 66/66 | `float` (`0.05 .. 0.8`) |
| `angulardamping` | 66/66 | `float` (`0.05 .. 0.8`) |
| `heightmultiplier` | 6/66 | `float` (`2.0`, `4.0`, `6.0`, `8.0` — утолщение коллайдера плоских объектов: бумага, ключ-карты, кольца) |
| `shape` | 3/66 | `box` (по умолч.), `cylinder` (`cup.b3d`, `eye_drops.b3d`), `ellipse` (`m69_wm.b3d`) |

### 6.3. `Data\NPCBones.ini`

Идентичен между Server и Steam (`1` секция `[Guard]`, **18 ключей** — контроллеры поворота головы и торса NPC):
- Голова: `head_bonename` (`Neck`), `head_controller_max` (`2`), `head_controlleraxis1` (`yaw`), `head_controlleraxis1_min` (`-60`), `head_controlleraxis1_max` (`60`), `head_controlleraxis1_offset` (`180`), `head_controlleraxis1_smoothing` (`10`), `head_controlleraxis2` (`pitch`), `head_controlleraxis2_min` (`-60`), `head_controlleraxis2_max` (`60`), `head_controlleraxis2_inverse` (`1`), `head_controlleraxis2_offset` (`15`).
- Грудь: `chest_bonename` (`Chest`), `chest_controller_max` (`1`), `chest_controlleraxis1` (`pitch`), `chest_controlleraxis1_min` (`-60`), `chest_controlleraxis1_max` (`60`), `chest_controlleraxis1_offset` (`25`).

### 6.4. `addons.jsonc` (манифест контента сервера и клиентов)

Формат JSON с поддержкой комментариев `//` (и `/* */`), без строгой запрещённости хвостовых запятых в некоторых парсерах, но для совместимости с RapidJSON (`main_server.exe`) и `CB2Toolkit` следует писать валидный JSON + `//`-комментарии.

**Полная схема верхнеуровневых ключей и лимитов ID (верифицирована по `Server\Tools\addons.jsonc`, `CB2Toolkit.Core/Models/jsonc` и парсеру `main_server.exe @0xc46567`):**

| Верхнеуровневый ключ | Тип | Лимиты ID (`main_server.exe`) | Ключи элементов / назначение |
|---|---|---|---|
| `serverfolder` | `string` | — | Имя папки аддона внутри `Server\addons\` |
| `files` | `array` | — | `{ url, export, hash }` — список `.cbpak`-архивов для загрузки клиентами (`hash` = MD5 всего `.cbpak`) |
| `roomtemplates` | `string` | — | Путь к кастомному `rooms.ini` (относительно корня игры/сервера) |
| `materials` | `string` | — | Путь к кастомному `materials.ini` |
| `propssettings` | `string` | — | Путь к кастомному `props.ini` (поддерживается `main_server.exe`) |
| `playermodels` | `array` | `id: 1..63` | `id, filename, offsety, offsetyaw, headbone, spinebone, handbone, forearmbone, maximumspinepitch, maximumspinepitchdist, maximumheadpitch, fixedspinerotation, usedefaultrolls, collisionradius, scale, stepsound, stamina, speed, viewoffsety, holdingitemoffset*, forearmholding*, hitbox{width,height,depth}, movesound, disableroll, disablebloodloss, disableinjuries, flippitch, disableinteractitems, rotationmode, comparedspinerotation, disablejump, material, collisiontype, emitterbones, boneemitter, constantinvisibility, light*, copyattaches`, влож.: `animations` (`id: 1..63`: `id, start, end, speed, stepaccum, bones, disablespine`), `deadanimations` (`id: 0..7`), `idlesounds` (`id: 0..3`: `id, filename, selfplay`) |
| `playertextures` | `array` | `id: 1..127` | `id, filename, terminatefilename` |
| `playerweapontextures` | `array` | `id: 1..127` | `id, filename` |
| `attaches` | `array` | `id: 1..511` | `id, filename, texture, rigged, variety, playeranimation`, влож.: `presets` (`id, bone, offset{x,y,z,pitch,yaw,roll}, scale, variety`), `sounds` (`id: 0..3`: `id, filename`) |
| `weapons` | `array` | `id: 1..255` | `id, filename, weapontype, attachid, offset*, scale, muzzleflash*, recoil, spread, shootrate, recoilseed, damage, maxammo, maxclipammo, reloadtime, shootrange, *sound, hitsounds (0..7), sight*, isviewmodel, applyitemtexture, isselectable, notexture, handsurface, pump, pellets, combat, shootafteranim, playeranimation, shell*, itemid, itemname, itemworldmodel, itemicon, itemscale, itempicksound, itemimpactsound`, влож.: `animations` (`id: 1..8`) |
| `items` | `array` | `id >= 1` | `id, name, worldmodel, icon, scale, picksound, weapon, impactsound, color` |
| `objects` | `array` | `id: 1..999` | `id, filename` (мировые `.b3d`/`.fbx` объекты, спавнящиеся из скриптов) |
| `textures` | `array` | `id: 1..999` | `id, filename` |
| `fonts` | `array` | `id: 16..23` | `id, filename, size` |
| `spritefonts` | `array` | — | `name, filename` |
| `lights` | `array` | — | `roomname, type, range, castshadows, scattering, pitch, yaw, coneangle` (динамические огни из манифеста) |

---

## 7. Бинарный формат архивов `.cbpak`

Проверено по `CB2Toolkit.Core/Services/CbpakService.cs`, `cbpak.py` и реальному архиву `Server\lab.cbpak` (`19 917 759` байт, `56` файлов, `0` лишних байт).

### 7.1. Байтовая структура

| Смещение / Секция | Тип | Значение / Описание |
|---|---|---|
| Заголовок (`+0`) | `int32` | Магическая константа версии **`26534`** (`0x000067A6`, LE: `A6 67 00 00`) |
| Цикл записей (`0..N`) | `int32` | Флаг продолжения: **`1`** = далее идёт запись файла; **`0`** = конец архива |
| ↳ `metadata_line` | `UTF-8 bytes` + `\r\n` | Строка формата `<relpath>:::<md5_hex>\r\n`, где `relpath` — путь относительно папки аддона в нижнем регистре с прямым слэшем `/`, `md5_hex` — 32-символьный hex MD5 содержимого файла в нижнем регистре |
| ↳ `file_size` | `int32` | Размер файла в байтах (при чтении в `CbpakService` маскируется `size & 0x7FFFFFFF`) |
| ↳ `file_data` | `uint8[file_size]` | Сырые байты файла (без сжатия!) |
| Терминатор (конец) | `int32` | **`0`** (`00 00 00 00`) |

### 7.2. Ограничения и правила упаковки

- `MAX_FILE_SIZE = 268 435 456` байт (**256 MiB**) — файлы `>= 256 MiB` пропускаются.
- `MAX_PACK_SIZE = 1 431 655 765` байт (**≈ 1.33 GiB**) — при превышении `CbpakService` закрывает том (`0`) и создаёт `<name>2.cbpak`, `<name>3.cbpak`, ...
- Исключаются `addons.jsonc`, `*.cbpak` и исполняемые/офисные расширения (`exe, dll, bat, cmd, ps1, js, jar, vbs, reg, lnk, pdf, doc*, xls*, ppt*`, полный список из 40 расширений в `CbpakService._blockedExtensions`).
- В `addons.jsonc` (`files[].hash`) указывается MD5 **всего собранного `.cbpak`-файла** в нижнем регистре; обновлять нужно **обе копии** `addons.jsonc` (на сервере и на HTTP-раздаче `contenturl`).

---

## 8. Интеграция AngelScript и `ascompiler.exe`

### 8.1. Состав и принцип работы `Server\Tools\ASCompiler\`

- Состав: 32-битный Win32 PE `ascompiler.exe` (`16.37 MiB`) + `bass.dll` + `uemph.dll`.
- Зарегистрированный API: **`504` декларации** методов/функций/классов (извлекаются напрямую из бинарника через `extract_api.py`), константы и колбэки определены в `Server\Tools\Gamemodes\Breach\include\uerm.as`.
- **Вызов**: `ascompiler.exe "<main.as>"` с `WorkingDirectory`, установленным в папку скрипта.
  - Компилирует главный `.as` вместе со всеми `#include` и создаёт скомпилированный байткод `<main>.asc` рядом с исходником.
  - Поддерживает подключение серверных плагинов (`.as` и `.asc`) из каталога `plugins/` рядом с `ascompiler.exe`.
  - Пишет диагностику в `templog.txt` (может создаваться в `WorkingDirectory` либо в папке `ascompiler.exe`) в формате `file (line, col) : ERR|WARN|INFO : message`.
  - **Особенность завершения**: после компиляции `ascompiler.exe` печатает `"Application will close in 10 seconds..."` и ждёт 10 секунд. В `CB2Toolkit` (`CompilerService.cs`) реализован паттерн быстрого опроса `templog.txt` (каждые 15 мс с таймаутом 2.5 с) с последующим `process.Kill(true)` сразу после записи лога и `.asc`.
  - **Linux/headless**: 32-битный Wine (`wine32:i386` + `wine64`) **обязательно** под `xvfb-run -a`, так как и `ascompiler.exe`, и `main_server.exe` инициализируют Direct3D9 на старте.

### 8.2. Связь карт (`.rmesh` / `rooms.ini`) со скриптами AngelScript

- **Поиск кастомных комнат**: стоковые комнаты имеют числовые идентификаторы `r_*` (`Room.GetIdentifier()`), а аддонные комнаты не получают нового ID и определяются по имени секции из `rooms.ini` через `Room.GetName()` или `world.GetRoomByName("<section>")`.
- **Предметы и логика дверей**: `.rmesh` не несёт игровых предметов (`item`) — спавн лута выполняется в скрипте по колбэку `WorldLoaded` (`RegisterEventCallback(16, "...")`, с таймером `2000–3000` мс после загрузки). Входные двери ячеек расставляет генератор карты; скрипты могут читать/менять их `Door.SetKeycard(...)` (`enum DoorKeycards`) и `Door.SetCode(...)`.
- **Перевод локальных координат комнаты в мировые**: локальные координаты `.rmesh` масштабируются на `ROOM_SCALE = 8.0 / 2048.0` и трансформируются относительно позиции и угла поворота объекта `Room` (`room.GetPosition()`, `room.GetAngle()`).
- **Детерминированность сида (`server.mapseed`)**: при неизменном `rooms.ini` одинаковый сид гарантированно порождает идентичную раскладку карты (включая кастомные комнаты из аддонов).
