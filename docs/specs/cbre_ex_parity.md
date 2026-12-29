# Спецификация паритета функциональности: CBRE-EX → CBRE-EX-BLOOD

> **Источник аудита:** `AnalogFeelings/cbre-ex` (`https://codeberg.org/AnalogFeelings/cbre-ex.git`)
> **Назначение:** Полная техническая спецификация исходной кодовой базы CBRE-EX для проектирования и реализации переработки **CBRE-EX-BLOOD**, с разбивкой по приоритетам:
> - **[Must-Have Parity]** — обязательный паритет 1:1 для полноценной работы мапперов SCP:CB / CBRE-EX.
> - **[Modern CB2 / AI Upgrades]** — современные архитектурные улучшения, поддержка CB2/нового пайплайна и AI-инструменты.
> - **[Legacy GoldSrc / Drop]** — рудименты Sledge / Valve Hammer / GoldSrc / Source, подлежащие осознанному удалению.

---

## 1. Обзор решения, архитектуры и модулей (`CBRE.sln`)

Исходный CBRE-EX — форк **CBRE** (от `juanjp600`), который, в свою очередь, является форком **Sledge** (редактора карт для GoldSrc/Half-Life от `LogicAndTrick`). Платформа: **.NET Framework 4.8** (C# 7.3), WinForms, **OpenTK 1.0** (OpenGL 2.1 / GLSL `#version 120` + legacy immediate mode `GL.Begin`/`GL.End`), x86/x64 (`LargeAddressAware`).

### 1.1. Структура проектов в `CBRE.sln`

| Проект | Назначение в CBRE-EX | Ключевые зависимости | Статус для CBRE-EX-BLOOD |
|---|---|---|---|
| `CBRE.Editor` | Главный WinExe-редактор: UI, инструменты, CSG-экшены, лайтмаппер, экспортёры, рендерер, настройки | `OpenTK`, `OpenTK.GLControl`, `Poly2Tri`, `Newtonsoft.Json`, `DiscordRichPresence`, `WindowsAPICodePack` | **Must-Have Parity** (ядро перерабатывается на современный стек UI/рендера) |
| `CBRE.DataStructures` | Геометрия (`Coordinate`/`CoordinateF`, `Box`, `Plane`, `Polygon`, `Matrix`, `Quaternion`, `CsgSolid`), DOM карты (`Map`, `World`, `Solid`, `Face`, `Vertex`, `Entity`, `Group`, `Visgroup`, `Camera`), `GameData`, `CustomEntity`, `Models` | `Newtonsoft.Json` | **Must-Have Parity** (ядро DOM и геометрии; вычистить `Displacement`, `Path`, `Output`, `IO`) |
| `CBRE.Providers` | Провайдеры карт (`CBRProvider`, `VmfProvider`, `L3DWProvider`, `MSL2Provider`), моделей (`AssimpProvider`), текстур (`MiscTexProvider`), `GenericStructure` (VDF-подобный парсер), `FgdProvider` | `AssimpNet 4.1.0` | **Must-Have Parity** (кроме `FgdProvider` → **Drop**) |
| `CBRE.Graphics` | Обёртка над OpenGL: `VBO`, `ShaderProgram`, `GLTexture`, `Camera`, `RenderContext`, `GLX` | `OpenTK` | **Modern Upgrade** (заменить OpenGL 2.1 / immediate mode на современный рендер-бэкенд) |
| `CBRE.UI` | Базовые контролы вьюпортов (`ViewportBase`, `Viewport2D`, `Viewport3D`), `KeyboardState`, `UnitedNumericUpDown`, `FlashWindow` | `OpenTK.GLControl`, WinForms | **Modern Upgrade** (перенести семантику 2D/3D вьюпортов на новый UI-стек) |
| `CBRE.Settings` | Статические классы настроек (`General`, `View`, `Grid`, `Select`, `Directories`, `Exporting`, `LightmapConfig`, `Layout`), `Hotkeys`, `SettingsManager` (`Settings.vdf`), legacy-модели (`Steam`, `Game`, `Build`, `Fgd`) | — | **Must-Have Parity** (оставить актуальные конфиги; вырезать `Steam`, `Build`, `Fgd`) |
| `CBRE.Common` | `Mediator` (pub/sub шина событий), `ITexture`, `TextureFlags`, `DMath`, `Colour`, `Easings` | — | **Must-Have Parity** (сохранить/модернизировать event bus и математику) |
| `CBRE.FileSystem` | Абстракция ФС (`IFile`, `NativeFile`, `RootFile`, `CompositeFile`, `VirtualFile`, `InlinePackageFile`) | `CBRE.Packages` | **Modern Upgrade** (упростить до нативных путей + опционально VFS для модов CB2) |
| `CBRE.SMFConverter` | Отдельная CLI-утилита drag-and-drop: конвертация Leadwerks `.smf` → DirectX `.x` через Assimp | `AssimpNet` | **Must-Have Parity** (интегрировать напрямую как провайдер загрузки/конвертации `.smf`) |
| `CBRE.QuickForms` | Конструктор простых модальных WinForms-диалогов в коде (`Make Hollow`, `Go to Coordinates`, `New Visgroup`) | WinForms | **Legacy / Drop** (заменить нативными диалогами нового UI) |
| `CBRE.Packages` | Чтение архивов Quake/GoldSrc `.pak` (`PakPackage`) и Source `.vpk` (`VpkDirectory`) | — | **Legacy GoldSrc / Drop** |
| `CBRE.Updater` | Автообновлятор из GitHub Releases `AnalogFeelings/cbre-ex` (`.zip` + `.sha256`) | `HttpClient` | **Modern Upgrade** (привязать к релизному каналу CBRE-EX-BLOOD или сделать опциональным) |
| `CBRE.DataStructures.Rendering` | Пустой `.csproj` (v4.0) от Sledge, не подключён к `.sln` | — | **Legacy GoldSrc / Drop** |

### 1.2. Система координат (критическая особенность)

CBRE-EX унаследовал от Sledge/Hammer **Z-up** систему координат внутри редактора, тогда как SCP:CB (Blitz3D / DirectX / 3DWS) использует **Y-up** (левостороннюю).
- Внутри DOM (`Coordinate`, `Solid`, `Entity.Origin`, 3D-камера `Vector3.UnitZ` = up): **X — вправо, Y — вперёд/вглубь, Z — вверх**.
- При экспорте в `.rmesh`, `.rm2`, `AssimpProvider.SaveToFile` и при импорте `.3dw`/`.msl` происходит **перестановка осей Y ↔ Z**: записывается `(X, Z, Y)`.
- В подписях 2D-вьюпортов (`ViewportLabelListener`) и меню `Align`/`Flip` (`MenuManager.cs`) названия осей **переименованы под Blitz3D** (`Top (x/z)`, `Front (z/y)`, `Side (x/y)`; меню `Align Y` вызывает `AlignZ`, `Flip Y` вызывает `FlipZ`), но в `Go to Coordinates`, `TransformDialog` и `PasteSpecialDialog` отображаются внутренние X/Y/Z!
- **Требование для CBRE-EX-BLOOD:** сохранять точную математику конвертации координат при импорте/экспорте `.vmf`/`.cbr`/`.3dw`/`.msl`/`.rmesh`/`.rm2`, но унифицировать отображение осей во всех диалогах и вьюпортах без рассинхрона.

---

## 2. Сводная матрица группировки фич

| Категория | Must-Have Parity (CBRE-EX 1:1) | Modern CB2 / AI Upgrades | Legacy GoldSrc / Drop |
|---|---|---|---|
| **Вьюпорты и рендер** | 4-оконная сетка (`3D Lightmapped/Textured/Shaded/Flat/Wireframe`, `2D Top/Front/Side`), 2D-сетка с 2 уровнями подсветки, 3D-сетка, превью лайтмапы с 2x overbright, скриншот вьюпорта, настраиваемые окна (`ViewportWindow`, `LayoutSettings`) | OpenGL 4.6 / Vulkan / WebGPU бэкенд, PBR/normal/specular preview (для CB2), real-time GI/preview света, gizmos (Translate/Rotate/Scale в 3D), HiDPI, dark theme | OpenTK 1.0, `GL.Begin`/`GL.End`, `OpenTK.TextPrinter`, `Viewport3DRenderOptions` legacy |
| **Инструменты (Tools)** | Все 7 активных инструментов: `SelectTool` (Resize/Rotate/Skew + 3D `RotationWidget`), `CameraTool`, `EntityTool`, `BrushTool` (11 примитивов), `TextureTool` (Face Edit + Power Tools), `ClipTool`, `VMTool` (Standard/Scale/EditFace + Errors) | Исправление Undo внутри `VMTool`, авто-фикс ошибок в `VM Errors`, полноценный 3D-`SketchTool`, Extrude/Inset граней, 3D-гексагональный/локальный гизмо | `DisplacementTool` (закомментирован), `Decal` tool (`HotkeyTool.Decal`), `Cordon` tool (`HotkeyTool.Cordon`) |
| **CSG и операции** | `Carve`, `MakeHollow`, `Clip`, `Group`/`Ungroup`, `IgnoreGrouping`, `TieToEntity`/`TieToWorld`, `Transform`, `Align` (6), `Flip` (3), `Rotate` ±90°, `Snap` (group/individual), `PasteSpecial`, `ReplaceTextures`, `Visgroups`, `QuickHide` | Недеструктивный CSG, реальные UI-операции `Union` / `Subtract` / `Intersect` (на базе надёжного exact-arithmetic CSG вместо неиспользуемого `CsgSolid`), `CheckForProblems` с UI и авто-фиксом, AI-ассистент генерации комнат и планировок | Мёртвый код `CsgSolid` (не подключён), `ToggleHideDisplacementSolids`, `ToggleCordon` |
| **Сущности (Entities)** | 7 встроенных классов (`light`, `spotlight`, `waypoint`, `soundemitter`, `model`, `screen`, `noshadow`), кастомные JSON-сущности из `Entities/*.json` (`EntityHowto.md`), `Sprite` + `UseModelRendering` + тинт спрайта по `Color255`, SmartEdit/DumbEdit, `AngleControl`, `EntityReportDialog` | Фикс бага отсутствующего `range` у `soundemitter`, SmartEdit-контролы для `Float`, `Vector`, `File/ModelPicker`, `TexturePicker`, `Choices`, поддержка кастомных brush-сущностей (CB2 triggers/zones), live-reload JSON, AI-разметка `waypoint`/navmesh и проп-дрессинг | `FgdProvider` (`.fgd`), `spawnflags`, `InputsTab`/`OutputsTab`, `IO`/`Output`, `worldspawn.wad`, `infodecal`, ссылки на `info_player_start` / `trigger_once` |
| **Лайтмаппер и запекание** | 1:1 совместимость по выходу: атласы `*_lm.png` / `*_lm_0..3.png` (до 4 шт.), `TextureDims`, `DownscaleFactor`, `BlurRadius`, `AmbientColor`, `AmbientNormal`, `BakeModelShadows`, `noshadow`, `tooltextures/block_light`, `MaxThreadCount`, превью в 3D | Ускорение на BVH / GPU Compute / Embree-подобном трассировщике (вместо O(N) перебора граней на CPU и `Thread.Abort`), исправление sRGB/gamma, корректный `Cancel` через `CancellationToken`, мульти-отскок (GI/bounces), настраиваемые тени (soft/area/sun), запекание вертексного/лайтмап света для моделей CB2, опциональный AI-деноизер (OIDN) | `Thread.Abort()`, `GC.Collect()`, жёсткая привязка к `System.Drawing.Bitmap` и GDI+ `LockBits` |
| **Форматы файлов** | Load: `.vmf`/`.vmx`, `.cbr`, `.3dw`, `.msl`; Save: `.vmf` (+ вернуть полноценное сохранение `.cbr`); Export: `.rmesh`, `.rm2`, `.fbx`, `.obj`, `.stl`, `.ply`; Models: `.b3d`, `.fbx`, `.x`; Textures: `.png`, `.jpg`, `.jpeg`; `SMFConverter` (`.smf`) | Полный round-trip `.cbr` и новый проектный формат (JSON/binary CB2-сцены с метаданными AI), экспорт/импорт `.gltf`/`.glb`, `.dae`, загрузка `.obj`/`.smf` напрямую как моделей-пропов, импорт `.rmesh` обратно в геометрию, `.dds`/`.webp`/`.tga` текстуры | `PakPackage` (`.pak`), `VpkDirectory` (`.vpk`), `RMF22.txt`, `MAPFiles.pdf`, `FgdProvider` |
| **Настройки и UX** | 5 вкладок (`General`, `2D Views` + 6 цветовых пресетов, `3D Views`, `Hotkeys` с переназначением и детектом конфликтов, `Directories`), мульти-вкладки документов, сессия, недавние файлы, Undo/Redo стек, Drag&Drop файлов, Discord RPC (опционально) | JSON/TOML-конфиг с миграцией из `Settings.vdf`, профили проектов (CB 1.3.11 / CB Ultimate / CB2), встроенный AI-чат/панель генерации и валидации комнат, CLI/headless-режим для пакетной сборки и AI-пайплайнов | Мёртвые обработчики Steam/Game/Build в `SettingsForm.cs`, `Steam.cs`, `Build.cs`, `BuildProfile.cs`, `Engine.cs`, `FileTypeRegistration` через реестр `CBREEditor`, `SingleInstance` (опц.) |

---

## 3. Детальная спецификация инструментов редактора (Tools) `[Must-Have Parity]`

В `ToolManager.Init()` регистрируется **7 активных инструментов** (плюс 2 закомментированных: `DisplacementTool` и недоделанный `SketchTool`).

### 3.1. `SelectTool` (`Shift+S`)
- **Назначение:** выделение объектов в 2D/3D и интерактивные трансформации.
- **Выделение в 2D:**
  - Одиночный клик: поиск пересечения ребра/бокса с допуском `4 / viewport.Zoom` (либо только по center handles, если включён `ClickSelectByCenterHandlesOnly`).
  - `Ctrl+Click`: множественное выделение / снятие выделения.
  - Рамка выделения (Selection Box): выделяет пересекающие объекты; с `Shift` — только полностью содержащиеся внутри рамки; если `BoxSelectByCenterHandlesOnly` — по центрам. Подтверждение по `Enter` (или автоматически при отпускании мыши, если `AutoSelectBox = true`); `Escape` отменяет рамку.
  - Учёт `IgnoreGrouping`: при `false` выбор любого дочернего элемента выделяет всю верхнюю группу/brush-сущность (`Group`/`Entity`); при `true` выделяются только листовые объекты.
- **Выделение в 3D:**
  - Raycast от курсора по непрозрачным/видимым граням (`Opacity > 0 && !IsHidden`).
  - **Глубинное переключение колесом мыши (3D Select Cycle):** удерживая ЛКМ в 3D-вьюпорте, прокрутка колеса циклически переключает выделение между всеми объектами, попавшими на луч!
  - Двойной клик в 3D (`DoubleClick3DAction`): `Nothing`, `ObjectProperties` (по умолчанию) или переключение на `TextureTool`.
- **3 режима трансформации (`TransformationTools`),** переключаются повторным кликом по рамке в 2D или кнопками на боковой панели `SelectToolSidebarPanel`:
  1. `ResizeTool` (панель: **Translate**): 8 квадратных ручек по краям/углам + перетаскивание центра. `Ctrl` — пропорциональное масштабирование. **`Shift+Drag`** за центр — клонирование выделения при переносе.
  2. `RotateTool` (панель: **Rotate**): 4 круглые угловые ручки в 2D; вращение с шагом 15° согласно `RotationStyle` (`SnapOnShift` / `SnapOffShift` / `SnapNever`). Предоставляет 3D-виджет **`RotationWidget`** (если включён чекбокс `Show 3D Widgets`):
     - В 2D отображается перетаскиваемый `PivotPoint` (двойной круг cyan/white), привязывается к сетке/выделению (`_autoPivot` сбрасывается при ручном перемещении).
     - В 3D рендерятся 4 окружности (32 сегмента, радиус `0.15 * dist`): X (красная), Y (зелёная), Z (синяя) с отсечением задней полусферы (`ClipPlane0`) + внешняя экранная окружность `Outer` (1.2× радиуса).
  3. `SkewTool` (панель: **Skew**): 4 ручки на серединах сторон (Top/Bottom/Left/Right) для сдвига (shear) в плоскости активного 2D-вьюпорта; `Shift` привязывает сдвиг к половине шага сетки (`GridSpacing / 2`).
- **Стрелки (Nudge):** если включён `ArrowKeysNudgeSelection`, стрелки двигают выделение на `NudgeUnits` (или на `GridSpacing` в зависимости от `NudgeStyle` + `Ctrl`); **`Shift+Arrows`** клонирует выделение со смещением.
- **Боковая панель `SelectToolSidebarPanel`:** кнопки режимов `Translate` / `Rotate` / `Skew`, чекбокс `Show 3D Widgets`, быстрые кнопки `Move to World` и `Tie to Entity`.

### 3.2. `CameraTool` (`Shift+C`)
- **Назначение:** размещение и переключение множественных 3D-камер на карте (`Map.Cameras`, `Map.ActiveCamera`).
- **2D-взаимодействие:**
  - Камера рисуется в 2D как круг (`EyePosition`, активная — `DarkOrange`, неактивная — `LawnGreen`) + линия + треугольная стрелка направления (`LookPosition`, активная — `Red`, неактивная — `Cyan`).
  - Перетаскивание круга/стрелки двигает позицию/точку взгляда; удержание `Ctrl` перемещает обе точки синхронно.
  - **`Shift+Click`** в 2D создаёт новую камеру и сразу переходит к перетаскиванию её направления.
- **3D-взаимодействие:** в `CameraTool` нажатие ЛКМ или ПКМ в 3D-вьюпорте сразу включает FreeLook без удержания `Space` (см. `Camera3DViewportListener`).
- **Горячие клавиши инструмента:** `Tab` / `PgDn` (`CameraNext`), `PgUp` (`CameraPrevious`), `Del` (`OperationsDelete` перехватывается для удаления активной камеры, если камер ≥ 2).

### 3.3. `EntityTool` (`Shift+E`)
- **Назначение:** размещение точечных сущностей (`ClassType.Point`).
- **Размещение:**
  - В 3D: одиночный ЛКМ по поверхности бросает луч и мгновенно создаёт сущность в точке пересечения (`hit.Intersection`).
  - В 2D: ЛКМ ставит/перетаскивает маркер-перекрестие с привязкой к сетке; `Enter` создаёт сущность, `Escape` сбрасывает маркер.
  - ПКМ в 2D открывает иерархическое контекстное меню всех point-сущностей (сгруппированных по префиксу до `_`), плюс верхний пункт `Create <selected>`.
- **Боковая панель `EntitySidebarPanel`:** выпадающий/списочный выбор класса сущности из `GameData.Classes` (отсортированный по имени).
- **Настройки поведения:** `SelectCreatedEntity`, `DeselectOthersWhenSelectingCreation`, `SwitchToSelectAfterEntity`.

### 3.4. `BrushTool` (`Shift+B`) и все 11 примитивов (`BrushManager`)
- **Назначение:** рисование 2D-бокса (сохраняет глубину по 3-й оси из `_lastBox` либо из текущего выделения / `GridSpacing`), live-превью в 2D (wireframe) и 3D (полупрозрачный + `GreenYellow` wireframe), подтверждение по `Enter` или ПКМ → `Create Object`, отмена по `Escape`. Ограничение диагонали бокса: `1_000_000`.
- **Многобрашевые примитивы** (`Pipe`, `Arch`, `Torus`, `Text`) при генерации > 1 `Solid` автоматически объединяются в `Group`.
- **Боковая панель `BrushSidebarPanel`:** выбор типа браша, чекбокс `Round created vertices` (`true` → `roundDecimals = 0`, `false` → `2`), динамическая подгрузка контролов выбранного `IBrush`.
- **Полный реестр 11 примитивов (`BrushManager.Init()`):**

| # | Класс / `Name` | `CanRound` | Параметры (UI-контролы, диапазон, default) | Примечания по генерации |
|---|---|---|---|---|
| 1 | `BlockBrush` (`Block`) | `true` | Нет | 6-гранный параллелепипед, `AlignTextureToFace()` |
| 2 | `TetrahedronBrush` (`Tetrahedron`) | `true` | `Top vertex at centroid` (Bool, default `false`) | Треугольное основание на `Start.Z`; вершина в центре бокса или центроиде основания |
| 3 | `PyramidBrush` (`Pyramid`) | `true` | Нет | Квадратное основание на `Start.Z`, 4 боковых треугольника к `(Center.X, Center.Y, End.Z)` |
| 4 | `WedgeBrush` (`Wedge`) | `true` | Нет | Призма с треугольными торцами по X и гребнем по `Center.X, End.Z` |
| 5 | `CylinderBrush` (`Cylinder`) | `true` | `Number of sides` (Int, 3..128, default `8`) | Эллиптический цилиндр, вписанный в `box.Width`/`box.Length` |
| 6 | `ConeBrush` (`Cone`) | `true` | `Number of sides` (Int, 3..128, default `8`) | Эллиптический конус с вершиной на `End.Z` |
| 7 | `PipeBrush` (`Pipe`) | `true` | `Number of sides` (3..128, def `8`), `Wall width` (1..1024, step/prec 1, def `32`) | Генерирует `numSides` отдельных брашей-сегментов |
| 8 | `ArchBrush` (`Arch`) | `true` | `Number of sides` (3..128, def `8`), `Wall width` (1..1024, prec 1, def `32`), `Arc` (1..1440, def `360`), `Start angle` (0..359, def `0`), `Add height` (-1024..1024, prec 1, def `0`), `Curved ramp` (Bool, def `false`), `Tilt angle` (-63.4..63.4, prec 1, def `0`, активен при `Curved ramp`), `Tilt interpolation` (Bool, def `false`, активен при `Curved ramp`) | При `Curved ramp = true` каждый сегмент триангулируется в 2 призмы; `AlignTextureToWorld()` |
| 9 | `SphereBrush` (`Sphere`) | `false` | `Number of sides` (3..128, def `8`) | Всегда `roundDecimals = 2`; полярные шапки — треугольники, средние пояса — квады |
| 10 | `TorusBrush` (`Torus`) | `true` | `Cross sec. sides` (3..128, def `8`), `Ring width` (16..1024, prec 1, def `32`), `Cross sec. start` (0..359, def `0`), `Make hollow` (Bool, def `false`), `Cross sec. arc` (1..360, def `360`, при hollow), `Hollow wall width` (1..1024, prec 1, def `16`, при hollow), `Ring sides` (3..128, def `8`), `Ring arc` (1..1080, def `360`), `Ring start` (0..359, def `0`), `Rotation height` (-1024..1024, prec 1, def `0`) | Спиральный/полый тор; при `Make hollow` генерирует `ringSides * crossSides` брашей |
| 11 | `TextBrush` (`Text`) | `true` | `FontChooserControl` (системный шрифт), `Aliasing Factor` (0.1..10.0, prec 1, step 0.1, def `1`), `TextControl` (def `"Enter text here"`) | Контуры глифов через GDI+ `GraphicsPath.Flatten`, триангуляция с дырками через **Poly2Tri** (`P2T.Triangulate`), выдавливание каждого треугольника в `Solid` |

### 3.5. `TextureTool` (`Shift+A`) — Texture Application Tool
- **Режим выделения:** при входе автоматически переключает документ в `FaceSelection` (записывая переход в историю), при выходе возвращает `ObjectSelection`.
- **Визуализация в 3D:** рисует оси текстуры на каждой выделенной грани (U — жёлтая, V — зелёная, длина 20 юнитов), если не включён `HideFaceMask`. Игнорирует tool-текстуры при raycast, если включён `HideToolTextures`.
- **Плавающее окно `TextureApplicationForm`:**
  - `Scale X/Y` (-4096..4096, 4 знака, шаг 0.01), `Shift X/Y` (-4096..4096), `Rotation` (-360..360, 2 знака). При разных значениях у выделенных граней поле очищается и применяется только при явном редактировании.
  - `Align`: чекбоксы с 3 состояниями `World` / `Face`.
  - `Justify`: кнопки `T` (Top), `L` (Left), `C` (Center), `R` (Right), `B` (Bottom), `Fit` + чекбокс `Treat as One` (объединяет вершины всех выделенных граней в общее `Cloud`).
  - `Hide Mask` (toggle-кнопка).
  - `Browse...` (открывает `TextureBrowser`; если `ApplyTextureImmediately = true`, сразу применяет), `Apply`, `Replace...` (открывает `TextureReplaceDialog`).
  - Два списка превью (`TextureListPanel`, 64px): `SelectedTexturesList` (текстуры выбранных граней) и `RecentTexturesList` + поле `Filter Recent`.
  - Комбобоксы действий кликов в 3D:
    - `Left Click`: `Lift and Select` (def), `Lift`, `Select`. Модификаторы: `Ctrl` (мультивыбор), `Shift` (все грани браша), `Shift+Ctrl` (инверсия граней браша).
    - `Right Click`: `Apply Texture` (def), `Apply Texture and Values`, `Align To View`. Модификаторы: `Shift` (на весь браш), `Alt` (применить с выравниванием по первой выделенной грани `AlignTextureWithFace`).
- **Перехват горячих клавиш:** блокирует Copy/Cut/Paste/PasteSpecial; **`Delete` применяет `tooltextures/remove_face` ко всем выделенным граням!**
- **Боковая панель `TextureToolSidebarPanel` ("Texture Power Tools"):**
  - `Randomize Shift Values`: `Min` (-4096..4096, def 0), `Max` (-4096..4096, def 256), отдельные кнопки `Randomize` для X и Y.
  - `Times To Tile On Face`: `X` (min 1, def 1), `Y` (min 1, def 1) + кнопка `Fit` (вызывает `FitTextureToPointCloud(..., tileX, tileY)` с учётом `Treat as One`).

### 3.6. `ClipTool` (`Shift+X`)
- **Назначение:** разрезание выделенных брашей произвольной 3-точечной плоскостью.
- **2D/3D взаимодействие:**
  - Drag в 2D создаёт `Point1` и `Point2`, `Point3` выносится вдоль 3-й оси на `128` юнитов (с привязкой к сетке). Любую из 3 точек можно перетаскивать в любом 2D-вьюпорте (создавая наклонные 3D-плоскости); с `Ctrl` сдвигаются все 3 точки одновременно.
  - В 2D и 3D рисуется live-превью результата `Solid.Split(...)` белым каркасом толщиной 2px; в 3D также рисуется полупрозрачный полигон плоскости отсечения (Turquoise, alpha 100).
  - **Циклическое переключение стороны (`ClipSide`):** повторное нажатие `Shift+X` переключает режим: `Both` (оставить обе части) → `Front` → `Back`.
  - `Enter` выполняет действие `Clip`; `Escape` сбрасывает плоскость.

### 3.7. `VMTool` (`Shift+V`) — Vertex Manipulation Tool
- **Архитектура:** при выборе скрывает оригинальные выделенные браши (`IsCodeHidden = true`) и редактирует их клоны (`_copies`), коммитя единым `ReplaceObjects` при снятии выделения или выходе из инструмента. (Ограничение оригинала: перехватывает `Ctrl+Z`/`Ctrl+Y` с сообщением *"Please exit the VM tool to undo any changes"* — в CBRE-EX-BLOOD подлежит исправлению).
- **Цикл отображения точек (`ShowPoints`):** повторное нажатие `Shift+V` переключает `All` (вершины + середины рёбер) → `Vertices` → `Midpoints`.
- **Выделение и перемещение:** клик в 2D/3D выбирает совпадающие вершины одного браша (`Ctrl` — мультивыбор, `Shift` — только верхняя точка по глубине), рамка выделения в 2D, `Shift+Drag` сохраняет суб-грид смещение (`_snapPointOffset`), стрелки двигают выбранные точки (Nudge).
- **3 под-инструмента (`VMSubTool`) в `VMSidebarPanel`:**
  1. `StandardTool` (`Alt+W`): перемещение вершин/рёбер, `Merge overlapping vertices` (порог `0.01`, чекбокс `Merge automatically` = `true`, авто-удаление вырожденных граней `< 3` вершин), `Split face` (`Ctrl+F` — разрезает грань по 2 несмежным выбранным точкам/серединам рёбер, добавляя вершину на смежные грани).
  2. `ScaleTool` (`Alt+E`): перетаскиваемый 2D-центр масштабирования (`_origin`, cyan круг), `Scale distance (%)` (10..10000%, шаг 10, def 100%), кнопки `Reset` и `Reset Origin`.
  3. `EditFaceTool` (`Alt+R`): выделение граней клонов в 3D (`Ctrl` — мультивыбор, `Shift` — весь браш), операции `Poke by N units` (1..1000, def 16 — заменяет грань пирамидой из треугольников к выдвинутому центру) и `Bevel by N units` (1..1000, def 16 — сжимает грань на `0.9×`, выдвигает вдоль нормали и строит боковые квады).
- **Панель `VMErrorsSidebarPanel` ("VM Errors"):** в реальном времени валидирует 5 типов ошибок геометрии:
  1. `Coplanar faces`
  2. `Backwards face` (допуск `0.5`)
  3. `Nonplanar vertex` (допуск `0.5`)
  4. `Overlapping vertices`
  5. `Concave face`
  *(В CBRE-EX кнопки `Fix`/`Fix All` в `VMTool.cs` — пустые заглушки; в CBRE-EX-BLOOD должны реально исправлять геометрию.)*

---

## 4. Меню, тулбар, контекстные меню и CSG-операции `[Must-Have Parity]`

### 4.1. Главное меню (`MenuManager.cs`) и ToolStrip

- **File:** `New` [TB], `Open` [TB], `Close` [TB], `Save` [TB], `Save As...`, `Export / Lightmap` [TB], `Recent Files` (список из `Settings.vdf`), `Exit`.
- **Edit:** `Undo` [TB], `Redo` [TB], `Cut` [TB], `Copy` [TB], `Paste` [TB], `Paste Special...` [TB], `Delete` [TB], `Clear Selection`, `Select All`, `Object Properties` [TB].
- **Map:**
  - `Snap to Grid` [TB, check], `Show 2D Grid` [TB, check], `Show 3D Grid` [TB, check]
  - `Grid Settings` → `Smaller Grid` [TB], `Bigger Grid` [TB] (степени двойки от `1` до `1024`)
  - `Ignore Grouping` [TB, check]
  - `Texture Lock` [TB, check], `Texture Scaling Lock` [TB, check]
  - `Hide Tool Textures` [TB, check], `Hide Entity Sprites` [TB, check], `Hide Map Origin` [TB, check]
  - `Show Information` (`MapInformationDialog`: статистика solids/faces/point & solid entities/unique textures/texture memory/packages)
  - `Show Selected Brush ID` (MessageBox с ID выделенных объектов)
  - `Entity Report...` (`EntityReportDialog`: фильтры All/Point/Brush, Include Hidden, Class exact/contains, Key/Value exact/contains, Follow Selection, сортировка по колонкам, Go To / Delete / Properties)
  - `Show Logical Tree` (`MapTreeWindow`: дерево DOM карты с инспекцией плоскостей, UV, вершин и свойств)
  - `Map Properties...` (`ObjectPropertiesDialog` на `WorldSpawn`)
- **View:**
  - `Autosize All Views`, `Center All Views on Selection`, `Center 2D Views on Selection`, `Center 3D View on Selection`
  - `Go to Brush ID...`, `Go to Coordinates...`
  - `Hide Selected Objects` [TB], `Hide Unselected Objects` [TB], `Show Hidden Objects` [TB] (работают через скрытую авто-висгруппу `"Autohide"`)
- **Tools:**
  - `Carve` [TB], `Make Hollow` [TB]
  - `Group` [TB], `Ungroup` [TB]
  - `Tie to Entity`, `Move to World`
  - `Replace Textures` (`TextureReplaceDialog`: область Selection / Visible / Everything; режимы Exact / Partial / Substitute / Select only; флаг `Rescale textures for new dimensions`)
  - `Transform...` (`TransformDialog`: `Rotate` / `Translate` / `Scale` по X/Y/Z в диапазоне ±16384 с кнопками `0` и `Source` = размер бокса)
  - `Snap Selected to Grid` (по общему bbox), `Snap Selected to Grid Individually` (по каждому объекту)
  - `Align Objects`: `To X Axis Min/Max`, `To Y Axis Min/Max` (→ `AlignZMin/Max`), `To Z Axis Min/Max` (→ `AlignYMin/Max`)
  - `Flip Objects`: `X Axis` (`FlipX`), `Y Axis` (`FlipZ`), `Z Axis` (`FlipY`)
  - `Options...` [TB]
- **Help:** `Check For Updates...`, `Report A Bug...`, `About CBRE-EX`.

### 4.2. Контекстные меню, правый сайдбар и статусбар
- **Контекстное меню 2D-вьюпорта (`ViewportContextMenu`):**
  - Без выделения / вне рамки: `Paste`, `Paste Special`, `Undo`, `Redo`.
  - Внутри рамки выделения (`SelectTool`): `Cut`, `Copy`, `Delete`, `Paste Special`, `Transform...`, `Undo`, `Redo`, `Carve`, `Hollow`, `Group`, `Ungroup`, `Tie To Entity`, `Move To World`, `Align` (`Top`/`Left`/`Right`/`Bottom` в координатах данного 2D-вида), `Properties`.
  - Переопределяется активным инструментом (`BrushTool` → `Create Object`, `EntityTool` → дерево классов сущностей).
- **Контекстное меню метки вьюпорта (`ViewportLabelListener`):** `3D Lightmapped`, `3D Textured`, `3D Shaded`, `3D Flat`, `3D Wireframe`, `2D Top (x/z)`, `2D Side (x/y)`, `2D Front (z/y)`, `Take Screenshot...` (размер `640..5000 × 480..5000`, копирование в буфер или сохранение `.png`/`.jpg`/`.bmp`).
- **Правый сайдбар (`SidebarManager`):** сворачиваемые панели с сохранением ширины и состояния (`Layout.SidebarLayout`):
  - Постоянные: `Textures` (`TextureSidebarPanel`: выбор пакета, превью, размеры, `Browse`, `Apply`, `Replace`), `Visgroups` (`VisgroupSidebarPanel`: дерево пользовательских и авто-висгрупп, `Select`, `Edit`, `Show All`, `New`), `Contextual Help` (`HelpSidebarPanel`).
  - Контекстные панели активного инструмента (вставляются перед `Contextual Help`).
- **Диалог `TextureBrowser`:** дерево пакетов (`Texture dir N`, `Tool textures`, `Sprites`), дерево `FavouriteTextureFolders` с drag-and-drop, текстовый фильтр (вкл. type-to-filter по фокусу на списке), `Used Textures Only`, размер миниатюр (`SizeCombo`), сортировка (`TextureSortOrder`, `SortDescending`), кнопка `Select` (выделить все грани/объекты с выбранными текстурами).
- **Диалог `PasteSpecialDialog`:** `NumberOfCopies`, `StartPoint` (`Origin` / `CenterOriginal` / `CenterSelection`), `Grouping` (`None` / `Individual` / `All`), `AccumulativeOffset` (X/Y/Z + кнопки `0` и `Source`), `AccumulativeRotation` (X/Y/Z + `0`), `MakeEntitiesUnique`, `PrefixEntityNames` + `EntityNamePrefix`.
- **Статусбар (`Editor.cs`):** имя/количество выделенных объектов, привязанные к сетке координаты курсора `X Y Z`, габариты бокса `W x L x H`, `Zoom: 0.00`, `Grid: N`, статусный текст.

### 4.3. CSG и геометрические операции

| Операция | Реализация в CBRE-EX | Примечания для CBRE-EX-BLOOD |
|---|---|---|
| `Carve` | Последовательный `Solid.Split(plane)` по всем плоскостям первого выделенного браша для каждого пересекающегося `Solid` на карте; сохраняет внешние (front) фрагменты | **Must-Have Parity** (+ опция поддержки нескольких carver-брашей и валидация) |
| `MakeHollow` | Клонирует каждый выделенный браш, масштабирует вокруг центра на `current - 2 * width` (минимум 1 юнит по оси; при отрицательном `width` исходный браш становится внутренним, а увеличенный — внешним) и выполняет `Carve` внешним по внутреннему. Диапазон `width`: `-1024..1024`, default `32`, ≠ 0 | **Must-Have Parity** (починить неравномерную толщину стенок на непрямоугольных брашах через смещение плоскостей вдоль нормалей!) |
| `Clip` | Разделение выделенных `Solid` плоскостью `Plane(p1, p2, p3)` с флагами `keepFront`, `keepBack` | **Must-Have Parity** |
| `Group` / `Ungroup` | Древовидный `Group` (`MapObject`), сохраняется в `.vmf` и `.cbr` | **Must-Have Parity** |
| `TieToEntity` / `TieToWorld` | Оборачивает выделенные браши в brush-сущность (`noshadow` — единственная встроенная `ClassType.Solid`) или возвращает дочерние браши обратно в `WorldSpawn` | **Must-Have Parity** (расширить для CB2 brush-триггеров и зон) |
| `CsgSolid.Union / Subtract / Intersect` | Порт `evanw/csg.js` в `CBRE.DataStructures/Geometric/CsgSolid.cs`, **нигде не вызывается** | **Modern Upgrade**: подключить CSG `Union` / `Subtract` / `Intersect` + `Merge Solids` (convex hull / BSP) в меню Tools |
| `ProblemChecker` | 12 классов в `CBRE.Editor/Problems/` (`DuplicateFaceIDs`, `DuplicateKeyValues`, `DuplicateObjectIDs`, `GroupWithoutChildren`, `InvalidSolids`, `PointEntityWithChildren`, `SolidEntityWithEntityChildren`, `SolidEntityWithoutChildren`, `SolidWithChildren`, `TargetWithoutMatchingName`, `TextureAxisPerpendicularToFace`, `TextureNotFound`). Подписка есть, **хэндлера и UI-окна нет!** | **Modern Upgrade**: довести до рабочего `Check for Problems` (Alt+P) с подсветкой и 1-click Auto-Fix + AI-аудитом комнаты |

---

## 5. Полная таблица горячих клавиш по умолчанию `[Must-Have Parity]`

### 5.1. Настраиваемые хоткеи (`CBRE.Settings/Hotkeys.cs` — все 53 определения)

| Группа | Действие (`HotkeysMediator` / имя) | Клавиша по умолчанию |
|---|---|---|
| **Виды (4-view)** | `ViewportAutosize` (Autosize Views) | *(не назначена)* |
| | `FourViewFocusTopLeft` (Focus 3D View) | `F5` |
| | `FourViewFocusTopRight` (Focus XY View) | `F2` |
| | `FourViewFocusBottomLeft` (Focus YZ View) | `F4` |
| | `FourViewFocusBottomRight` (Focus XZ View) | `F3` |
| | `FourViewFocusCurrent` (Focus Current View) | `Shift+Z` |
| **Файлы и вкладки** | `FileNew` | `Ctrl+N` |
| | `FileOpen` | `Ctrl+O` |
| | `FileSave` | `Ctrl+S` |
| | `FileSaveAs` | `Ctrl+Alt+S` |
| | `FileCompile` (Export / Lightmap) | `F9` |
| | `PreviousTab` | `Ctrl+Shift+Tab` |
| | `NextTab` | `Ctrl+Tab` |
| **Сетка (Grid)** | `GridIncrease` (Bigger Grid) | `]` |
| | `GridDecrease` (Smaller Grid) | `[` |
| | `ToggleShow2DGrid` | `Shift+R` |
| | `ToggleShow3DGrid` | `P` |
| | `ToggleSnapToGrid` | `Shift+W` |
| | `SnapSelectionToGrid` | `Ctrl+B` |
| | `SnapSelectionToGridIndividually` | `Ctrl+Shift+B` |
| **История и буфер** | `HistoryUndo` | `Ctrl+Z` |
| | `HistoryRedo` | `Ctrl+Y` |
| | `OperationsCopy` | `Ctrl+C`, `Ctrl+Ins` |
| | `OperationsCut` | `Ctrl+X`, `Shift+Del` |
| | `OperationsPaste` | `Ctrl+V`, `Shift+Ins` |
| | `OperationsPasteSpecial` | `Ctrl+Shift+V` |
| | `OperationsDelete` | `Del` |
| **Выделение и свойства** | `SelectAll` | `Ctrl+A` |
| | `SelectionClear` (Deselect All) | `Shift+Q`, `Escape` |
| | `ObjectProperties` | `Alt+Enter` |
| **Группы и видимость** | `GroupingGroup` | `Ctrl+G` |
| | `GroupingUngroup` | `Ctrl+U` |
| | `ToggleIgnoreGrouping` | `Ctrl+W` |
| | `QuickHideSelected` | `H` |
| | `QuickHideUnselected` | `Ctrl+H` |
| | `QuickHideShowAll` | `U` |
| | `VisgroupCreateNew` | `Alt+V` |
| **Навигация** | `Center2DViewsOnSelection` | `Ctrl+E` |
| | `Center3DViewsOnSelection` | `Ctrl+Shift+E` |
| | `GoToBrushID` | `Ctrl+Shift+G` |
| **Геометрия и CSG** | `TieToEntity` | `Ctrl+T` |
| | `TieToWorld` (Move to World) | `Ctrl+Shift+W` |
| | `Carve` | `Ctrl+Shift+C` |
| | `MakeHollow` | `Ctrl+Shift+H` |
| | `Transform` | `Ctrl+M` |
| | `RotateClockwise` (90° CW в активном 2D) | `N` |
| | `RotateCounterClockwise` (90° CCW в активном 2D) | `M` |
| | `FlipX` | `Ctrl+L` |
| | `FlipY` | `Ctrl+I` |
| | `FlipZ` | `Ctrl+K` |
| **Текстуры** | `ToggleTextureLock` | `Shift+L` |
| | `ApplyCurrentTextureToSelection` | `Shift+T` |
| **Инструменты (SwitchTool)** | `HotkeyTool.Selection` | `Shift+S` |
| | `HotkeyTool.Camera` | `Shift+C` |
| | `HotkeyTool.Entity` | `Shift+E` |
| | `HotkeyTool.Brush` | `Shift+B` |
| | `HotkeyTool.Texture` | `Shift+A` |
| | `HotkeyTool.Clip` | `Shift+X` |
| | `HotkeyTool.VM` | `Shift+V` |
| **VM Tool режимы** | `VMStandardMode` | `Alt+W` |
| | `VMScalingMode` | `Alt+E` |
| | `VMFaceEditMode` | `Alt+R` |
| | `VMSplitFace` | `Ctrl+F` |
| **Camera Tool** | `CameraNext` | `Tab`, `PgDn` |
| | `CameraPrevious` | `PgUp` |

*(Примечание: в `HotkeysMediator` также объявлены без дефолтных привязок: `FileClose`, `ToggleTextureScalingLock`, `ToggleHideFaceMask`, `ToggleHideToolTextures`, `ToggleHideEntitySprites`, `ToggleHideMapOrigin`, `ShowLogicalTree`, `ShowMapInformation`, `ShowEntityReport`, `ScreenshotViewport`, `CenterAllViewsOnSelection`, `GoToCoordinates`, `ShowSelectedBrushID`, `ReplaceTextures`, `AlignX/Y/Z Min/Max`.)*

### 5.2. Встроенное управление вьюпортами (Hardcoded в Listeners)

- **3D-вьюпорт (`Camera3DViewportListener`):**
  - `W` / `S` / `A` / `D` — движение вперёд/назад/стрейф (с плавным разгоном `Sinusoidal Out` за `TimeToTopSpeed`).
  - `Q` / `E` — вертикальный подъём/спуск по мировой Z (`AscendAbsolute`).
  - `Arrows` — поворот/наклон камеры (±2°); `Shift+Arrows` — стрейф и подъём (Hammer-стиль).
  - `Z` — переключение режима `FreeLookToggle` (захват курсора, белый крестик в центре).
  - `Space` (или `Space+LMB/RMB` при `Camera3DPanRequiresMouseClick`) — временный FreeLook: ЛКМ/Z — поворот; ПКМ — стрейф/подъём; ЛКМ+ПКМ — стрейф/вперёд-назад.
  - Колесо мыши — шаг вперёд/назад на `MouseWheelMoveDistance`.
- **2D-вьюпорт (`Camera2DViewportListener`):**
  - `Space` (или `Space+LMB` при `Camera2DPanRequiresMouseClick`) / `MMB` — панорамирование.
  - Колесо мыши — зум к курсору (`ScrollWheelZoomMultiplier`); `Ctrl+Wheel` синхронизирует зум во всех 2D-вьюпортах.
  - Цифры `1..9, 0` (и NumPad) — пресеты зума `2^(press-6)` (от `1/32` до `16`).
  - `Arrows` (когда нет выделения или выключен Nudge) — прокрутка вьюпорта на 1/4 экрана.
  - Автоскролл при перетаскивании ЛКМ у краёв вьюпорта (`ScrollPadding = 40px`).

---

## 6. Система сущностей (Built-in & Custom Entities) `[Must-Have Parity]`

### 6.1. Встроенные сущности (`CBRE.DataStructures/GameData/GameData.cs`)

Всем сущностям с `ClassType != ClassType.Solid` автоматически добавляется свойство `position` (`Vector`, default `"0 0 0"`).

| Класс | `ClassType` | Спрайт (`Sprites/*.png`) | `useModels` | Свойства (Name : Type = DefaultValue) | Примечания |
|---|---|---|---|---|---|
| `light` | `Point` | `sprites/lightbulb` | Нет | `color: Color255 = "255 255 255"`, `intensity: Float = "1.0"`, `range: Float = "1.0"`, `hassprite: Bool = "Yes"` | Экспортируется в `.rmesh` только если `hassprite == Yes/True`, но в лайтмаппере участвуют ВСЕ `light`! Fallback `range` в лайтмаппере = `100.0` |
| `spotlight` | `Point` | `sprites/spotlight` | Нет | Все свойства `light` + `innerconeangle: Float = "45"`, `outerconeangle: Float = "90"`, `angles: Vector = "0 0 0"` | В `.rmesh` записывается как обычный `light` (если `hassprite`), но лайтмаппер считает конус (`innerCos`/`outerCos`, направление `yaw*pitch*roll * UnitY`) |
| `waypoint` | `Point` | `sprites/waypoint` | Нет | *(только `position`)* | В `.rm2` строится граф прямой видимости между всеми `waypoint` через raycast по `LMFace` |
| `soundemitter` | `Point` | `sprites/speaker` | Нет | `sound: Integer = "1"` | **БАГ CBRE-EX:** `RMeshExport.cs:316` читает `range` (`float.Parse`), которого нет в определении класса в `GameData.cs`! В CBRE-EX-BLOOD **обязательно добавить** `range: Float = "512.0"` |
| `model` | `Point` | `sprites/model` | **Да** | `file: String = ""`, `angles: Vector = "0 0 0"`, `scale: Vector = "1 1 1"` | Если `file` найден в `ModelDirs` (`.fbx`/`.x`/`.b3d`), рендерится 3D-модель с дистанцией отсечения `scale.Length * ModelRenderDistance`; иначе fallback на спрайт |
| `screen` | `Point` | `sprites/screen` | Нет | `imgpath: String = ""` | Экран сохранения в SCP:CB |
| `noshadow` | `Solid` | — | Нет | *(нет)* | Единственная встроенная brush-сущность; отключает `CastsShadows` у всех дочерних граней в лайтмаппере |

### 6.2. Кастомные JSON-сущности (`EntityHowto.md` + `GameData.cs`)

- **Загрузка:** при создании `Document` (`new GameData()`) сканируются все `Entities/*.json` относительно рабочей директории редактора. Ошибки валидации собираются в `CustomEntityErrors` и показываются в `EntityErrorWindow`.
- **Схема JSON (`CustomEntity`):**
  ```json
  {
    "Name": "string (обязательно, уникально)",
    "Description": "string",
    "Sprite": "sprites/mysprite (относительно корня редактора, без расширения)",
    "UseModelRendering": true,
    "Properties": [
      {
        "Name": "string (обязательно; для UseModelRendering требуется 'file')",
        "Type": "Bool | Color255 | Float | Integer | String | Vector",
        "SmartEditName": "string",
        "DefaultValue": "string",
        "HelpText": "string"
      }
    ]
  }
  ```
- **Типы свойств (`VariableType`) и SmartEdit-виджеты:**
  - `Bool` (1) → `SmartEditBoolean` (Yes/No)
  - `Color255` (2) → `SmartEditColor255` (RGB 0..255 + ColorDialog)
  - `Float` (3) → fallback на `DumbEditControl` (в CBRE-EX-BLOOD сделать числовой спиннер!)
  - `Integer` (4) → `SmartEditInteger`
  - `String` (5) → `SmartEditString`
  - `Vector` (6) → fallback на `DumbEditControl` (в CBRE-EX-BLOOD сделать 3-полевой вектор X/Y/Z!)
  - `Choices` (7) → `SmartEditChoices` (в `VariableType` есть, но в `CBRProvider.GetFromStream` бросает `NotImplementedException` и в `RMeshExport` не сериализуется).
  - Свойство `angles` дополнительно синхронизируется с компасом `AngleControl` в `ObjectPropertiesDialog` и рисует стрелку направления в 2D (`EntityAngleHelper`, если `DrawEntityAngles = true` и `Zoom >= 0.5`).
- **Рендеринг `Sprite` vs `UseModelRendering`:**
  - `ModelExtensions`: если у класса есть поведение `"useModels"` (`UseModelRendering = true`), ищет `Path.GetFileNameWithoutExtension(file)` в `Directories.ModelDirs` (по порядку расширений `fbx`, `x`, `b3d`). Ошибки загрузки пишутся в `modelLoadErrors.txt`.
  - `SpriteExtensions`: если `file` пуст или не найден, использует поведение `"sprite"` (bbox 64×64×64). `EntitySpriteHelper` рендерит billboard в 3D и **окрашивает спрайт цветом первого свойства типа `Color255`**.
  - Неизвестные сущности при загрузке карты (`GameData == null`): выдают предупреждение, отображаются цветным кубом в 3D и **не экспортируются** в `.rmesh`.
- **Сериализация кастомных сущностей в `.rmesh` (`RMeshExport.WriteCustomEntityProperty`):**
  1. `WriteB3DString(ClassName)`
  2. Позиция: 3× `float` `(X, Z, Y)`
  3. Далее в порядке объявления в JSON (кроме `position`): `Bool` → `bool` (1 byte), `Integer` → `Int32`, `Color255` → `WriteB3DString("R G B")`, `Float` → `Single`, `String` → `WriteB3DString`, `Vector` → 3× `Single` `(X, Y, Z)` *(без перестановки Y/Z!)*.

---

## 7. Лайтмаппер, запекание моделей и Export Dialog `[Must-Have Parity]`

### 7.1. Параметры `LightmapConfig` и элементы `ExportForm` (`F9`)

| Параметр (`LightmapConfig`) | UI-контрол в `ExportForm` | Диапазон / Шаг | Default | Назначение |
|---|---|---|---|---|
| `TextureDims` | `Texture Dimensions` (`px`) | `512..4096`, шаг `32` | `512` | Размер одного тайла лайтмапы (до 4 тайлов → макс. общий битмап `2 × TextureDims`) |
| `DownscaleFactor` | `Downscale Factor` (`x`) | `1..128`, шаг `1` | `15` | Размер одного люкселя в мировых юнитах (чем меньше, тем выше детализация) |
| `BlurRadius` | `Blur Radius` (`px`) | `0..150`, шаг `1` | `2` | Радиус кругового box-blur по люкселям внутри каждого `LightmapGroup` |
| `MaxThreadCount` | `Max Thread Count` (`threads`) | `2..256`, шаг `1` | `Clamp(CPU, 2, 256)` | Максимум одновременно активных потоков рендера граней |
| `AmbientColorR/G/B` | 3× TextBox + кликабельный ColorBox | `0..255` | `30, 30, 30` | Базовый цвет фонового освещения |
| `AmbientNormalX/Y/Z` | *(нет в UI, только в `Settings.vdf`)* | `float` | `1.0, 2.0, 3.0` | Направление полусферного ambient-множителя: `(dot(N, norm(AmbNorm)) + 1.5) * 0.4` |
| `PlaneMargin` | *(нет в UI, только в `Settings.vdf`)* | `int` | `1` | Отступ в пикселях между упакованными `LightmapGroup` |
| `BakeModelShadows` | Radio `Yes` / `No` | `bool` | `false` | Включает треугольники 3D-моделей в список `exclusiveBlockers` (с предупреждением, если `Exporting.ShowModelBakingWarning = true`) |
| `ViewAfterExport` | CheckBox `View output on explorer after export?` | `bool` | `false` | Открывает `explorer.exe /select,"<path>"` после экспорта |

**Действия `ExportForm`:**
- `Render`: вызывает `Lightmapper.Render(...)` без сохранения файла и переключает все 3D-вьюпорты в режим `Lightmapped`.
- `Export`: открывает `SaveFileDialog` (`.rmesh`, `.fbx`, `.obj`, `.stl`, `.ply`; `.rm2` только при `#if RM2`), запускает рендер/экспорт в отдельном потоке.
- `Cancel`: в оригинале вызывает `actionThread.Abort()` и `thread.Abort()` по всем `FaceRenderThreads` (**Modern Upgrade:** заменить на `CancellationToken`).
- Индикация: `ProgressBar` (0..10000), `RichTextBox` лог, Windows Taskbar progress (`TaskbarManager`), мигание окна по завершении (`FlashWindowEx`).

### 7.2. Точный алгоритм `Lightmapper.cs`

1. **Сбор видимых граней (`LMFace.FindFacesAndGroups`):**
   - Пропускаются грани без текстуры, с `IsToolTexture == true`, либо с `Texture.HasTransparency() == true`. Всем вершинам исходно задаётся `LMU = LMV = -500.0f` (маркер «не запечена»).
   - Для каждой грани считается `CastsShadows = !(solid.Parent is "noshadow")`, тангент-базис `(Tangent, Bitangent, Normal)` и **3 вектора Valve Radiosity Normal Mapping (`LightBasis0..2`)**.
   - Копланарные и смежные грани (bbox расширен на ±3 юнита, `|N1 - N2|^2 < 0.01`, расстояние до плоскости ≤ 4.0) объединяются в `LightmapGroup`, затем идёт второй проход слияния пересекающихся групп (`|N1 - N2|^2 < 0.001`).
2. **Сбор окклюдеров (blockers):**
   - `allBlockers` = все `LMFace` с `CastsShadows == true` ∪ грани с текстурой `tooltextures/block_light` (`exclusiveBlockers`).
   - **Model Baking (`BakeModelShadows == true`):** перебираются все сущности с поведением `"useModels"`. Для каждой берётся `ModelReference` из кэша документа (`ModelCache`), строится матрица `Translation(Origin) * RotX(euler.X) * RotY(euler.Z) * RotZ(euler.Y) * Scale(scale.XZY())`, применяются костные матрицы `modelTransforms`, и **каждый треугольник меша** оборачивается в `LMFace` с `CastsShadows = true` и добавляется в `exclusiveBlockers`. *(Причина медленной работы — отсутствие BVH/Octree; в CBRE-EX-BLOOD решается ускоряющей структурой!)*
3. **Упаковка UV (`CalculateUV`):**
   - Группы сортируются по убыванию `(Width, Height, Centroid)`.
   - Рекурсивная упаковка (аналог guillotine bin-packing с авто-поворотом `SwapUV()` и отступом `PlaneMargin`) в 1..4 квадрата размером `(TextureDims - 2) × (TextureDims - 2)` внутри общего атласа `TextureDims` (если `lmCount == 1`) или `2 * TextureDims` (если `lmCount` 2..4). Если не влезает в 4 атласа — исключение.
4. **Трассировка света (`RenderLightOntoFace` — по 1 потоку на грань, пул ограничен `MaxThreadCount`):**
   - Выделяются 4 float-буфера `BGRA` (`buffers[0..2]` — 3 базиса RNM для `.rm2`, `buffers[3]` — стандартная нормаль для `.rmesh` и 3D-превью).
   - Для грани отбираются источники `light` и `spotlight`, чья AABB `[Origin ± Range]` пересекает `targetFace.BoundingBox`.
   - Для каждого источника фильтруются `applicableBlockerFaces` (пересекающие объединённый bbox `[targetFace, light ± 30]`, исключая текущую `group`).
   - Для каждого люкселя `(x, y)` с шагом `DownscaleFactor`:
     - Проверка дистанции `< lightRange` и трассировка луча `LineF(lightPos, pointOnPlane)` против `applicableBlockerFaces` (с эвристикой move-to-front последнего блокировщика и `leewayPoint` для устранения самозатенения).
     - Затухание: `brightness = (lightRange - dist) / lightRange`, далее **квадратичное**: `dot(L, Basis) * brightness * brightness`.
     - Для `spotlight`: линейная интерполяция между `outerCos` и `innerCos`.
     - Дизеринг: `rand.NextDouble() - 0.5f) * 0.005f` (фиксированный seed `666`).
     - Запись в общий буфер по правилу max-яркости (для перекрывающихся полей краёв граней).
5. **Постобработка (Blur + Ambient + RNM Normalization):**
   - Круговой box-blur радиуса `BlurRadius` строго внутри прямоугольника каждого `LightmapGroup` (учитывая только валидные люксели с `alpha >= 1.0`).
   - Смешивание с направленным ambient: `c = mAmbient + c * (1 - mAmbient)`, clamp `[0, 1]`.
   - Нормализация RNM-базисов: `buffers[0..2] *= buffers[3] / ((b0 + b1 + b2) / sqrt(3))`.
   - Конвертация в 4 `Bitmap` (`Format32bppArgb`, порядок байт B, G, R, A).
6. **Сохранение (`SaveLightmaps`):**
   - Для `.rmesh` (`threeBasisModel = false`, берётся `Lightmaps[3]`): при `lmCount == 1` → `<room>_lm.png`; при `lmCount > 1` → `<room>_lm_0.png .. _3.png`.
   - Для `.rm2` (`threeBasisModel = true`, берутся `Lightmaps[0..2]`): `<room>_lm0.png .. _lm2.png` (или `*_lm0_0.png ..`).
7. **Отображение в 3D (`MapObject3D.frag`):** `outputColor = texColour * 2.0 * texture2D(lightmapTexture, lightmapCoord)` (2x overbright для совпадения с Blitz3D).

---

## 8. Провайдеры форматов файлов `[Must-Have Parity]`

### 8.1. Карты и экспорт геометрии

| Формат | Класс | Чтение | Запись | Экспорт | Детали и особенности реализации |
|---|---|---|---|---|---|
| `.vmf` / `.vmx` | `VmfProvider` | Да | **Да** (основной) | — | Текстовый Valve Map Format. Сохраняет `versioninfo` (`editorname = "CBRE-EX"`), `visgroups`, `viewsettings`, `world` (с `solid`/`side` + расширение CBRE: явный блок `vertex`!), `entity`, `cameras`, `cordon`. Используется также буфером обмена (`CreateCopyStream`/`ExtractCopyStream`) |
| `.cbr` | `CBRProvider` | Да | Реализовано, но `CanSave = false`! | — | Бинарный формат CBRE (`"CBR"` + `uint32 revision=0`). Хранит **встроенные 4 PNG-лайтмапы**, словарь текстур, браши с вершинами и `LMU/LMV`, типизированные brush/point сущности, иерархические висгруппы и группы. В `FileTypeRegistration.cs` сохранение отключено (`false`) — в CBRE-EX-BLOOD рекомендуется вернуть сохранение `.cbr` (или ввести v1) |
| `.3dw` | `L3DWProvider` | Да | Нет (`NotImplemented`) | — | Бинарный Leadwerks 3D World Studio. Импортирует `group`, `visgroup`, `material`, `meshreference`, `mesh` (→ `model`), `entity`, `brush` (`field_hit` → `tooltextures/invisible_collision`; `faceFlags & 4` → `tooltextures/remove_face`; невыпуклые браши разбиваются через `SolidifyFace` на пирамиды/тетраэдры с `remove_face` на внутренних гранях). Выдаёт warning при наличии `terrain` |
| `.msl` | `MSL2Provider` | Да | Нет (`NotImplemented`) | — | Бинарный Mapscape 2. Восстанавливает браши из DirectX FVF memblocks, конвертирует `pointlight`/`spotlight` (включая `innerang/outerang * 0.5` и вектор `direction` → Euler), и **матчит меши пропов по вершинам против всех моделей в `ModelDirs`**, восстанавливая имя файла, углы и масштаб |
| `.rmesh` | `RMeshExport` | Нет | — | **Да** | Бинарный SCP:CB v1.3.11 (`WriteB3DString("RoomMesh")`). Секции: 1) текстурированные субмеши по `(texture, lmIndex)` с флагами (`flag=1` для lightmapped, `flag=0,3` для прозрачных; лимит `UInt16.MaxValue` вершин на субмеш), вершины `(X, Z, Y, DiffU, DiffV, LMU, LMV, 255, 255, 255)`; 2) один меш `tooltextures/invisible_collision`; 3) сущности: `light` (`hassprite`), `waypoint`, `soundemitter`, `model`, `screen`, + все кастомные JSON-сущности |
| `.rm2` | `RM2Export` | Нет | — | Только `#if RM2` | Чанковый формат SCP:CB v1.4 (`".RM2"`): `Textures(1)`, `VisibleGeometry(2)` (индексы `UInt16`, 3-базисный лайтмап), `InvisibleGeometry(3)`, `Waypoint(4)` с предрасчитанной таблицей связей прямой видимости, `PointLight(5)`, `Prop(7)` |
| `.fbx`, `.obj`, `.stl`, `.ply` (`.dae`) | `GenericExport` → `AssimpProvider.SaveToFile` | — | — | **Да** | Экспорт геометрии карты через Assimp, сгруппированный по текстурам (исключая `tooltextures/remove_face`), оси `(X, Z, Y)`. `.dae` есть в `_GenericExtensions`, но отсутствует в фильтре `SaveFileDialog` |
| `.rmf` / `.map` | *(отсутствуют)* | Нет | Нет | Нет | **Не реализованы в CBRE-EX** (остались только справочные файлы `RMF22.txt` и `MAPFiles.pdf` от Sledge) |

### 8.2. Модели, текстуры и служебные ассеты

- **Модели (`AssimpProvider` + `Directories.ModelExtensions`):** поддерживаются только **`.fbx`, `.x`, `.b3d`**! Загружается первый найденный diffuse-материал (TODO на мульти-текстуры), при отсутствии — серая заглушка 64×64. Оси при загрузке трансформируются как `(X, -Z, Y)`, V-координата инвертируется `-V`.
- **Утилита `CBRE.SMFConverter`:** конвертирует `.smf` (Leadwerks Static Mesh, бинарное дерево узлов с `position/rotation/scale`, текстурами, вершинами/нормалями/UV, `UInt16` индексами с реверсом winding) в `.x`.
- **Текстуры (`MiscTexProvider`):** рекурсивный скан `.jpg`, `.jpeg`, `.png` из `Directories.TextureDirs`, `<exe>/ToolTextures/` (префикс `tooltextures/`) и `<exe>/Sprites/` (префикс `sprites/`). Игнорируются файлы, содержащие `_lm`, `sky` или оканчивающиеся на `bump`, `_mask`. Прозрачность определяется выборкой сетки 4×4 пикселей (`A != 255`).
- **3 встроенные Tool-текстуры (`ToolTextures/*.png`, прозрачность 0.5 в 3D):**
  1. `tooltextures/remove_face` — грань исключается из лайтмапа, `.rmesh`/`.rm2` и Assimp-экспорта.
  2. `tooltextures/invisible_collision` — грань не рендерится в видимой геометрии и лайтмапе, но экспортируется в коллизионный блок `.rmesh`/`.rm2`.
  3. `tooltextures/block_light` — грань невидима в экспорте, но участвует в лайтмаппере как `exclusiveBlocker` (отбрасывает тени).
- **6 встроенных спрайтов (`Sprites/*.png`):** `lightbulb.png`, `spotlight.png`, `waypoint.png`, `speaker.png`, `model.png`, `screen.png`.

---

## 9. Настройки (`SettingsForm`) и персистентность `[Must-Have Parity]`

Хранение настроек: `%APPDATA%\CBRE-EX\Settings.vdf` (сериализация `GenericStructure`), плюс `%APPDATA%\CBRE-EX\session` (открытые вкладки) и `%APPDATA%\CBRE-EX\TextureCache`. При первом запуске без настроенных `TextureDirs` автоматически открывается вкладка `Directories` (индекс 4).

### 9.1. Пять активных вкладок `SettingsForm`

1. **`General`** (динамический список настроек по секциям):
   - *General Settings:* `CheckUpdatesOnStartup` (`true`), `EnableDiscordPresence` (`true`).
   - *Object Creation:* `SwitchToSelectAfterCreation` (`false`), `SwitchToSelectAfterEntity` (`false`), `SelectCreatedBrush` (`true`), `SelectCreatedEntity` (`true`), `DeselectOthersWhenSelectingCreation` (`true`), `ResetBrushTypeOnCreation` (`true`), `KeepVisgroupsWhenCloning` (`true`).
   - *Multiple Files:* `LoadSession` (`true`), `KeepCameraPositions` (`false`), `KeepSelectedTool` (`false`).
   - *Lightmapping:* `ShowModelBakingWarning` (`true`).
   - *Textures:* `ApplyTextureImmediately` (`false`).
   - *Rendering:* `ViewportAntiAliasing` (`None` / `2` / `4` [def] / `8` / `16` samples), `DisableToolTextureTransparency` (`false`), `GloballyDisableTransparency` (`false`), `DisableModelRendering` (`false`), `DisableSpriteRendering` (`false`).
   - *Center Handles:* `DrawCenterHandles` (`false`), `CenterHandlesActiveViewportOnly` (`true`), `CenterHandlesFollowCursor` (`true`), `BoxSelectByCenterHandlesOnly` (`false`), `ClickSelectByCenterHandlesOnly` (`false`).
   - *Interaction:* `DoubleClick3DAction` (`Nothing` / `ObjectProperties` [def] / `TextureTool`), `OpenObjectPropertiesWhenCreatingEntity` (`true`).
   - *2D Vertices:* `Draw2DVertices` (`false`), `VertexPointSize` (1..10, def `3`), `OverrideVertexColour` (`false`), `VertexOverrideColour` (`White`).
   - *Selection Box:* `AutoSelectBox` (`false`), `DrawBoxText` (`true`), `DrawBoxDashedLines` (`false`), `ScrollWheelZoomMultiplier` (1.01..10.0, def `1.20`), `SelectionBoxBackgroundOpacity` (0..128, def `64`).
   - *Camera:* `Camera2DPanRequiresMouseClick` (`false`), `Camera3DPanRequiresMouseClick` (`false`).
   - *Undo Stack:* `UndoStackSize` (1..1000, def `100`), `SkipSelectionInUndoStack` (`false`), `SkipVisibilityInUndoStack` (`false`).
2. **`2D Views`:**
   - *Options:* `CrosshairCursorIn2DViews` (`false`), `DrawEntityNames` (`true`), `DrawEntityAngles` (`true`).
   - *Rotation Style:* `SnapNever` / `SnapOnShift` [def] / `SnapOffShift` (15°).
   - *Snap to Grid:* `SnapOffAlt` [def] / `SnapOnAlt`.
   - *Nudge Grid:* `ArrowKeysNudgeSelection` (`true`), `NudgeUnits` (def `1`), `NudgeStyle` (`GridOnCtrl` [def] / `GridOffCtrl`).
   - *Grid Settings:* `DefaultSize` (def `4`), `HideSmallerOn` (`true`), `HideSmallerThan` (`4` px), `HideFactor` (`8`).
   - *Grid Colour Settings:* цвета `Background`, `Grid`, `Zero Axes`, `Boundaries`, `Highlight 1` (каждые `8` линий), `Highlight 2` (каждые `1024` юнитов) + **6 встроенных пресетов**: `CBRE-EX Default`, `Hammer 3`, `Hammer 4`, `GtkRadiant`, `QuArK`, `Unreal Editor`.
3. **`3D Views`:**
   - *General:* `ViewportBackground` (`Black`), `CameraFOV` (def `60`).
   - *Navigation:* `ForwardSpeed` (def `1000` u/s), `TimeToTopSpeed` (def `0.5` s), `InvertX`/`InvertY` (`false`), `MouseWheelMoveDistance` (def `500`).
   - *Performance:* `BackClippingPane` (def `6000`), `ModelRenderDistance` (def `2000`), `DetailRenderDistance` (def `2000`).
4. **`Hotkeys`:** таблица всех действий (`Action`, `Description`, `Hotkey`), `Reassign` (двойной клик / `Enter`), `Remove` (`Del`), `Add` (добавление альтернативной комбинации с предупреждением о конфликтах), `Reset to Defaults`.
5. **`Directories`:** две таблицы (`DataGridView`) с автодобавлением пустой строки и кнопками `X` / `...` для `TextureDirs` и `ModelDirs`.

---

## 10. Дорожная карта: Modern CB2 / AI Upgrades vs Legacy Drop

### 10.1. Modern CB2 / AI Upgrades (что проектировать сверх паритета)

1. **Ускоренный Lightmapper 2.0 (BVH + GPU/SIMD):**
   - Заменить `O(N)` перебор граней на BVH (SAH) для геометрии и моделей — это ускорит `BakeModelShadows` в 50–500× и сделает предупреждение о тормозах ненужным.
   - Корректная отмена через `CancellationToken` вместо опасного `Thread.Abort()`.
   - Поддержка опциональных multi-bounce GI, мягких теней (радиус источника), направленного солнца и деноизинга (OIDN / bilateral filter) при сохранении режима **Legacy CB 1.3.11 Compatible** для 100% визуального совпадения со старыми комнатами.
   - Устранить `BGRA`-путаницу и добавить честный sRGB-пайплайн с опцией 2x overbright.
2. **Современный 3D-рендер и материалы CB2:**
   - Уход от OpenTK 1.0 / OpenGL 2.1 (`GL.Begin`) на современный графический API с PBR-материалами (albedo/normal/roughness/metallic для CB2), real-time превью точечных/конусных источников света, мульти-материальными 3D-моделями (`.gltf`/`.glb`, `.fbx`, `.obj`, `.b3d`, `.x`, `.smf`), 3D-гизмо для Translate/Rotate/Scale.
3. **Улучшение CSG и моделирования:**
   - Полноценные CSG-операции `Union` / `Subtract` / `Intersect`, `Hollow` со смещением плоскостей по нормали (равномерные стены для наклонных/непрямоугольных форм), Undo/Redo внутри `VMTool`, рабочие `Auto-Fix` в `VM Errors` и `Check for Problems`.
   - Доведение `SketchTool` (рисование и выдавливание брашей прямо в 3D-вьюпорте) и `Extrude Face`.
   - Полноценный `.cbr` Save/Load (и открытый JSON/бинарный проектный формат CB2) + импорт `.rmesh` для реверс-инжиниринга/редактирования готовых комнат.
4. **Исправление известных багов CBRE-EX:**
   - Добавить `range` (Float, default `512`) в встроенный `soundemitter` (исправляет крэш `RMeshExport`).
   - Исправить рассинхрон осей Y/Z между `ViewportLabel`, `Align`/`Flip` и `Transform`/`GoToCoordinates`.
   - Добавить SmartEdit-виджеты для `Float`, `Vector`, `Choices`, `FilePicker` (модели/текстуры) и поддержку пользовательских `ClassType.Solid` сущностей в `Entities/*.json` (триггеры/зоны CB2).
5. **AI-интеграция (CBRE-EX-BLOOD Native):**
   - Headless CLI / JSON-RPC / MCP-API для манипуляций над DOM карты (создание брашей, CSG, текстурирование, расстановка сущностей, запуск лайтмаппера и экспорта).
   - **AI Room Blockout & Dressing:** генерация планировок комнат SCP:CB/CB2 по текстовому описанию или схеме (с соблюдением сетки и стыковочных шлюзов/дверей 256×256).
   - **Auto-Waypoint & NavMesh Assistant:** автоматическая расстановка и проверка связности графа `waypoint` без «мёртвых» узлов.
   - **AI Lighting & Validation Critic:** проверка комнат на утечки света, просветы `remove_face`, висящие пропы, пересветы и несоответствие стилю зоны (LCZ/HCZ/EZ).

### 10.2. Legacy GoldSrc / Drop (что гарантированно НЕ переносить)

- **Архивы и конфиги Valve/GoldSrc:** `CBRE.Packages` (`PakPackage` `.pak`, `VpkDirectory` `.vpk`), `FgdProvider` (`.fgd`), `Steam.cs`, `Models/Game.cs`, `Models/Build.cs`, `Models/BuildProfile.cs`, `Models/Engine.cs`, `Models/Fgd.cs`, пустые обработчики Steam/Game/Build в `SettingsForm.cs`.
- **Неиспользуемые GoldSrc/Source сущности и свойства:** `worldspawn.wad` (до сих пор пишется в `Document.SaveFile`), `infodecal` / `DecalExtensions` / `DecalArray`, `Displacement` / `DisplacementPoint` / `HideDisplacementSolids` / `DisplacementTool`, `CordonHelper` / `CordonBounds`, `spawnflags`, `InputsTab` / `OutputsTab` / `IO.cs` / `Output.cs`, `Path` / `PathNode`, `SpecialTextureOpacities` для `null`/`bevel`/`tools/toolsnodraw`/`aaatrigger`/`clip`/`hint`/`origin`/`skip` (оставить только 3 реальных `tooltextures/*` + опционально CB2-аналоги).
- **Устаревшие форматы и документация Sledge:** `RMF22.txt`, `MAPFiles.pdf`, пустой `Sledge.DataStructures.Rendering.csproj`, `Build/Sledge.Editor.Installer.nsi`.
- **Устаревший UI/runtime-стек:** `CBRE.QuickForms` (WinForms-конструктор), `OpenTK 1.0` + `OpenTK.Compatibility`, `System.Drawing.Bitmap` для многопоточного рендера лайтмап, `Thread.Abort()`, жёсткая привязка автообновлятора к `AnalogFeelings/cbre-ex`.
