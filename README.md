# CBRE-EX-BLOOD

Модульный реворк **CBRE-EX** на языке **Blood** (`v0.0.26`) для создания, редактирования и аудита комнат **SCP: Containment Breach 2 (v2.1.5)** — с нативным **Direct3D 12** десктоп-редактором, понятным режимом для новичков и полноценным **MCP / ACP** стеком для ИИ-агентов.

## Возможности

- **100% соответствие CB2 v2.1.5 (`RoomMesh2.1`)**: бинарный кодек верифицирован на всех 171 стоковых и 14 аддоновых `.rmesh` файлах, Deferred PBR (без устаревших `*_lm*`), Tube Lights, downward spotlights, `reflectionprobe` (440 B), `door` (37 B), кодек `.cbpak` с MD5, слияние `rooms.ini` с сохранением стоковых секций, парсер `materials.ini` (465 материалов), экспорт `.obj`, генератор `AngelScript` (`WorldLoaded_c = 16`) и сниппета `addons.jsonc`.
- **Нативный десктоп-редактор (`dist/cbre-ex-blood.exe`)**: Windows Direct3D 12 + DirectWrite без внешних DLL, локализация **RU / EN**, режимы **Новичок / Профи**, **Room Wizard**, кэшированный CSG-рендер 3D / 2D План / 4 Окна (`Lit`, `Normals`, `Wireframe`, `Collision`), подсветка проёмов `192×320` и ячейки `2048×2048`, живой **Audit** с кнопкой «Исправить» (`Auto-Fix`) и перелётом камеры, **ACP Dock** и **Export** с чек-листом.
- **Агентский MCP-сервер (`dist/cbrx.exe mcp --stdio`)**: 20 инструментов редактирования, пространственных запросов (BVH raycast/LOS/капсула), аудита, оффскрин-рендера 3×2 PNG contact sheet и визуального diff против чекпоинтов (`image/png` base64), 9 ресурсов (`room://active/*` и `docs://cb2/*`) и 4 промпта.
- **Защита стоковых файлов (`SafetyPolicy`)**: запись в read-only каталоги игры Steam CB2 и сервера заблокирована на уровне UI, CLI, MCP и ACP.

## Архитектура (13 пакетов Blood)

| Пакет | Назначение |
| --- | --- |
| `packages/cbrx-math` | Векторы, AABB, плоскости, лучи, константы CB2 (`CELL_SIZE=2048`, `DOOR=192×320`, `ROOM_SCALE=8/2048`), `swap_yz` |
| `packages/cbrx-schema` | Документ `.cbrx.json`, CSG-браши, сырые поверхности, все типы сущностей CB2, якоря, `RoomIniMeta` |
| `packages/cbrx-csg` | Полупространственный CSG, триангуляция, `clip_brush`, `carve_aabb`, примитивы и генератор оболочек комнат CB2 |
| `packages/cbrx-formats` | Чтение/запись `RoomMesh2.1` / `RoomMesh2` / `RoomMesh`, `.cbpak`, `rooms.ini`, `materials.ini`, `.obj` |
| `packages/cbrx-kb` | Встроенная база знаний CB2 (`docs://cb2/*`), таблицы `Ambience`/`DoorKeycards`/`Commonness`, генератор `.as` и `addons.jsonc` |
| `packages/cbrx-spatial` | BVH-индекс, `raycast`, видимость (LOS), высота пола/потолка, проверка капсулы, пересечений, проёмов и вейпоинтов |
| `packages/cbrx-commands` | 20 команд, атомарные транзакции (`execute_batch` с откатом), Undo/Redo, именованные чекпоинты A/B |
| `packages/cbrx-render` | Чистый софтверный 5-проходный рендерер (`Lit`, `Normals`, `LuxHeatmap`, `Collision`, `Wireframe`), 3×2 contact sheet, PNG, `render_diff` |
| `packages/cbrx-audit` | 20+ детерминированных проверок геометрии, сетки 2048, проёмов, вейпоинтов, света и хоррор-эстетики (0..100) |
| `packages/cbrx-acp` | Клиент ACP JSON-RPC 2.0, `SafetyPolicy`, NDJSON Live IPC |
| `packages/cbrx-mcp` | MCP-сервер (20 инструментов, 9 ресурсов, 4 промпта, `serve_stdio`) |
| `packages/cbrx-ui` | Нативный редактор Windows Direct3D 12 + DirectWrite (`dist/cbre-ex-blood.exe`) |
| `packages/cbrx-cli` | Единый CLI и запуск MCP-сервера (`dist/cbrx.exe`) |

Спецификации проекта: [`docs/specs/cb2_formats.md`](docs/specs/cb2_formats.md), [`docs/specs/cbre_ex_parity.md`](docs/specs/cbre_ex_parity.md).

## Сборка и проверка (Windows PowerShell)

```powershell
. .\scripts\blood-env.ps1
blood check
blood test
blood lint
blood build cbrx.ui.main -o dist/cbre-ex-blood.exe
blood build cbrx.cli.main -o dist/cbrx.exe
```

## Запуск редактора (GUI)

```powershell
.\dist\cbre-ex-blood.exe
```

## Команды CLI (`dist/cbrx.exe`)

```powershell
# Создать готовую комнату HCZ Corner (форма 2C, 2048x2048, проёмы 192x320, вейпоинты, свет, зонд)
.\dist\cbrx.exe new out/my_corner.cbrx.json --name my_hcz_corner --zone hcz --shape 2C

# Аудит комнаты (текст или JSON; --strict возвращает код 2 при ошибках CB2)
.\dist\cbrx.exe audit out/my_corner.cbrx.json --strict
.\dist\cbrx.exe audit out/my_corner.cbrx.json --json

# Рендер 3x2 contact sheet PNG (lit | normals | lux | collision | wireframe)
.\dist\cbrx.exe render out/my_corner.cbrx.json --out out/sheet.png --pass lit --tile-w 240 --tile-h 180

# Экспорт RoomMesh2.1 (.rmesh) + OBJ + AngelScript (.as) + слияние со стоковым rooms.ini
.\dist\cbrx.exe export out/my_corner.cbrx.json `
  --rmesh out/addon/rooms/my_hcz_corner/my_hcz_corner.rmesh `
  --obj out/my_hcz_corner.obj `
  --as out/room_my_hcz_corner.as `
  --stock-rooms-ini "<CB2_GAME_DIR>\Data\rooms.ini" `
  --out-rooms-ini out/rooms_merged.ini

# Конвертация существующего .rmesh в .cbrx.json
.\dist\cbrx.exe convert path/to/room.rmesh out/imported.cbrx.json

# Работа с архивами .cbpak
.\dist\cbrx.exe cbpak pack out/addon out/my_addon.cbpak
.\dist\cbrx.exe cbpak list out/my_addon.cbpak
.\dist\cbrx.exe cbpak unpack out/my_addon.cbpak out/unpacked
.\dist\cbrx.exe cbpak md5 out/my_addon.cbpak

# Встроенная база знаний CB2 v2.1.5
.\dist\cbrx.exe kb list
.\dist\cbrx.exe kb search RoomMesh2.1
.\dist\cbrx.exe kb show docs://cb2/lighting-pbr
```

## Подключение MCP-сервера к ИИ-агентам

Добавьте в `mcp_config.json` (Claude Code, OpenCode, Cursor, Antigravity и др.):

```json
{
  "mcpServers": {
    "cbre-ex-blood": {
      "command": "<PATH_TO_REPO>\\dist\\cbrx.exe",
      "args": [
        "mcp",
        "--stdio",
        "--project-root",
        "<PATH_TO_REPO>"
      ]
    }
  }
}
```

Опциональные флаги `cbrx mcp`: `--room <file.cbrx.json|file.rmesh>` (предзагрузить комнату при старте) и `--game-root <dir>` (добавить дополнительный read-only каталог защиты).
