# ASSET_INSTALLATION_GUIDE — как подключить свои ассеты

Все системы уже готовы: достаточно загрузить ассет и вписать его ID. Код менять не нужно.

## 0. Общие правила
1. Загружайте ассеты **от того же владельца, что и игра** (ваш аккаунт или группа). Иначе Roblox
   не загрузит анимации, а аудио может быть заблокировано для чужого опыта.
2. ID записывается строкой: `"rbxassetid://1234567890"`.
3. После правки: `rojo build default.project.json -o build/NightShift.rbxlx` (или Rojo serve в Studio).
4. Пустая строка `""` = использовать встроенную замену. Ошибочный ID выводит предупреждение в Output, игра не ломается.

## 1. Звук
1. Studio → Asset Manager → Bulk Import (или Creator Dashboard → Audio). OGG/MP3, ≤ 7 минут.
2. Скопируйте ID → `AudioConfig.luau`, нужный ключ: `id = "rbxassetid://…"`.
3. Тот же ID в `AudioAssetManifest.luau` (тест `audio manifest` проверяет совпадение).
4. Громкость/эффекты оставьте — они уже подобраны под категорию (SFX/Ambience/Monster/Music).

## 2. Музыка
`AudioConfig.Music.<Состояние>.id` — Lobby, Shop, Preparation, Shopping, Suspense, MonsterNearby, Chase,
Escape, Results. Если ID задан, этот трек **заменяет** процедурную музыку только в этом состоянии;
остальные состояния продолжают играть `MusicPatterns`. Треки должны быть зациклены (loop).

## 3. Анимации
1. Avatar → Animation Editor → риг (R15 для игрока; копия `Workspace.Monster` из Play для монстра).
2. Publish to Roblox → ID.
3. Игрок: `PlayerAnimationConfig.Slots.<Имя>.id`. Монстр: `MonsterConfig.Animations.<Имя>`.
4. Проверка: Play → движение/действия, в Output нет `could not load`.

## 4. Материалы
См. MATERIAL_ASSET_REQUIREMENTS.md: Material Manager → MaterialVariant → имя в `MaterialPass.Variants`.

## 5. Проверка после подключения
```
python3 tests/bundle.py
luau tests/run.spec.luau && luau tests/services.spec.luau && luau tests/world.spec.luau && luau tests/client.spec.luau
```
Затем в Studio: Play (1 игрок) и Test → Clients and Servers (2–4 игрока), F8 — диагностика.
