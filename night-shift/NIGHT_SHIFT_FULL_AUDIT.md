# NIGHT SHIFT — полный аудит проекта (версия 8.0)

Аудит сделан по реальному коду (а не по названиям файлов): каждый модуль прочитан, связи
проверены скриптом перекрёстных вызовов, сетевые имена — по `Net.luau`. Дата: 2026-11-30.

## 1. Архитектура

* **Rojo-проект** (`default.project.json`), Luau со строгой типизацией (`--!strict`).
* **Сервер** — реестр сервисов: `Main.server.luau` создаёт мир (защищённо, pcall), затем вызывает
  `Init` у всех сервисов и `Start` по порядку; критические сервисы при ошибке помечают сервер нездоровым.
* **Клиент** — реестр контроллеров `Main.client.luau` (тот же шаблон Init/Start), интерфейс — экраны в `UI/Screens`.
* **Shared** — конфигурации (`Config/*`) и чистые модули без зависимостей от сервисов (`Util/*`), они покрыты юнит-тестами.
* **Сеть** — один модуль `Net`: все RemoteEvent/RemoteFunction по именам, у каждого серверного обработчика
  ограничитель частоты (token bucket) и pcall; ошибки обработчиков считаются для диагностики.
* **Состояние матча** — `MatchState` (атрибуты в ReplicatedStorage), сервер — единственный источник истины.
* **Данные** — `DataManager`: сессионная блокировка с арендой, автосохранение, резервная копия, миграции (`ProfileSchema`, v6).

## 2. Все скрипты (103 файлов, 24447 строк)

| Сторона | Файл | Строк | Назначение (из заголовка модуля) |
|---|---|---|---|
| Client | `client/ClientState.luau` | 117 | ClientState: small reactive store shared by all client controllers. |
| Client | `client/Controllers/AmbienceController.luau` | 163 | AmbienceController: spatial room ambience. |
| Client | `client/Controllers/AudioController.luau` | 393 | AudioController: ambience + dynamic music driven by danger. |
| Client | `client/Controllers/CameraController.luau` | 200 | CameraController: |
| Client | `client/Controllers/DeathController.luau` | 203 | DeathController: the death sequence of the local player. |
| Client | `client/Controllers/DiagnosticsController.luau` | 122 | DiagnosticsController: developer overlay (F8). Available in Studio and to |
| Client | `client/Controllers/EffectsController.luau` | 118 | EffectsController: screen-space horror effects (no image assets). |
| Client | `client/Controllers/EnvironmentController.luau` | 424 | EnvironmentController: all purely visual world effects (client only). |
| Client | `client/Controllers/FearController.luau` | 87 | FearController: the crew member's FEAR level (0..1, ClientState "fear"). |
| Client | `client/Controllers/InteractionController.luau` | 378 | InteractionController: input + interaction UI. |
| Client | `client/Controllers/LightingController.luau` | 110 | LightingController: five visual states for the store, blended smoothly. |
| Client | `client/Controllers/LocaleController.luau` | 187 | LocaleController: shows the game in English or Russian. |
| Client | `client/Controllers/MonsterAnimator.luau` | 339 | MonsterAnimator: procedural animation for The Stocker (client-side, visual only). |
| Client | `client/Controllers/MusicSequencer.luau` | 152 | MusicSequencer: plays the ORIGINAL procedural soundtrack (Shared/Config/ |
| Client | `client/Controllers/NoiseController.luau` | 50 | NoiseController: client side of the noise system. |
| Client | `client/Controllers/PlayerAnimationController.luau` | 234 | PlayerAnimationController: body animations of the LOCAL character (they |
| Client | `client/Controllers/PlayerAnimator.luau` | 94 | PlayerAnimator: procedural first-person body language for the local player |
| Client | `client/Controllers/ProductMarkers.luau` | 223 | ProductMarkers: visual markers above products that are still needed. |
| Client | `client/Controllers/SettingsController.luau` | 170 | SettingsController: applies + persists player settings. |
| Client | `client/Controllers/SpectateController.luau` | 113 | SpectateController: after losing all lives the player watches the |
| Client | `client/Controllers/UIController.luau` | 413 | UIController: builds every ScreenGui and decides what is visible. |
| Client | `client/Controllers/WeatherController.luau` | 120 | WeatherController: a rainy night (client-only, cosmetic). |
| Client | `client/Main.client.luau` | 59 | NIGHT SHIFT - client bootstrap. Init every controller, then Start them. |
| Client | `client/UI/Components.luau` | 543 | Components: the NIGHT SHIFT UI kit. Everything on screen is built from |
| Client | `client/UI/Screens/AchievementsUI.luau` | 100 | AchievementsUI: statistics, today's 3 daily tasks (with progress) and the |
| Client | `client/UI/Screens/AdminUI.luau` | 119 | AdminUI: admin panel - give / take Night Tokens from players in this server. |
| Client | `client/UI/Screens/DeathScreen.luau` | 63 | DeathScreen: shown after the death cinematic. Cause of death, stats and the |
| Client | `client/UI/Screens/GameHUD.luau` | 779 | GameHUD: everything on screen during a shift. |
| Client | `client/UI/Screens/LobbyUI.luau` | 409 | LobbyUI: room browser + room screen. |
| Client | `client/UI/Screens/MainMenu.luau` | 235 | MainMenu: PLAY · HOW TO PLAY · SETTINGS · CREDITS, plus the player's profile. |
| Client | `client/UI/Screens/NoteUI.luau` | 129 | NoteUI: reading a story note (paper card) and the ARCHIVE of found notes. |
| Client | `client/UI/Screens/PauseMenu.luau` | 67 | PauseMenu: Resume · Settings · Leave Game. |
| Client | `client/UI/Screens/PromoUI.luau` | 82 | PromoUI: enter a promo code. The server validates everything. |
| Client | `client/UI/Screens/ResultsUI.luau` | 178 | ResultsUI: end-of-day report, VICTORY and DEFEAT screens. |
| Client | `client/UI/Screens/SettingsUI.luau` | 219 | SettingsUI: audio / controls / graphics / camera / interface settings. |
| Client | `client/UI/Screens/ShopUI.luau` | 248 | ShopUI: the shop and the INVENTORY. |
| Client | `client/UI/Screens/Transition.luau` | 121 | Transition: full-screen fades with a typewriter title card. |
| Client | `client_override/RbxCharacterSounds.client.luau` | 108 | RbxCharacterSounds override (replaces Roblox's default character sounds). |
| Server | `server/Config/PromoCodes.luau` | 21 | PromoCodes: codes defined in code (server only - never replicated to clients). |
| Server | `server/Main.server.luau` | 236 | NIGHT SHIFT - server bootstrap. |
| Server | `server/Services/AchievementService.luau` | 75 | AchievementService: achievements + daily tasks (definitions in |
| Server | `server/Services/AdminService.luau` | 138 | AdminService: the admin panel (give / take Night Tokens). |
| Server | `server/Services/CartManager.luau` | 869 | CartManager: physical shopping carts. |
| Server | `server/Services/CharacterService.luau` | 115 | CharacterService: manual character spawning (Players.CharacterAutoLoads is off). |
| Server | `server/Services/ClassService.luau` | 152 | ClassService: the equipped class (bought + equipped in the shop) and |
| Server | `server/Services/DataManager.luau` | 731 | DataManager: persistent player profiles (stats, tokens, settings) and the |
| Server | `server/Services/DiagnosticsService.luau` | 286 | DiagnosticsService: one place that checks whether the game is in a sane |
| Server | `server/Services/EventManager.luau` | 628 | EventManager: per-day store conditions and random events. |
| Server | `server/Services/FlashlightManager.luau` | 188 | FlashlightManager: every player has a flashlight with a limited battery. |
| Server | `server/Services/GameManager.luau` | 615 | GameManager: owns the match lifecycle (one match per server; published |
| Server | `server/Services/HazardManager.luau` | 349 | HazardManager: interactive / noisy world elements. |
| Server | `server/Services/HealthManager.luau` | 174 | HealthManager: lives (not hit points). Each player has GameConfig.StartingLives. |
| Server | `server/Services/HidingManager.luau` | 277 | HidingManager: lockers, stalls and box forts. |
| Server | `server/Services/LobbyManager.luau` | 611 | LobbyManager: rooms / matchmaking on top of the pure RoomLogic module. |
| Server | `server/Services/MatchState.luau` | 80 | MatchState: replicated match state stored as attributes on |
| Server | `server/Services/MonsterAI.luau` | 1420 | MonsterAI: "The Stocker" - a blind hunter driven purely by sound. |
| Server | `server/Services/MovementManager.luau` | 217 | MovementManager: server-authoritative movement speeds + stamina. |
| Server | `server/Services/NoiseManager.luau` | 282 | NoiseManager: the authoritative sound-event system. |
| Server | `server/Services/NoteManager.luau` | 112 | NoteManager: places story notes around the store each day. |
| Server | `server/Services/PickupService.luau` | 151 | PickupService: things on the shelves that are not on the shopping list. |
| Server | `server/Services/ProductManager.luau` | 811 | ProductManager: daily shopping list, random product spawning, pickups, |
| Server | `server/Services/ProfileSchema.luau` | 98 | ProfileSchema: profile format version + migrations of older saves. |
| Server | `server/Services/PromoLogic.luau` | 87 | PromoLogic: pure validation for promo codes (unit-tested in tests/run.luau). |
| Server | `server/Services/PromoService.luau` | 290 | PromoService: promo code redemption + admin management. |
| Server | `server/Services/RoundManager.luau` | 418 | RoundManager: runs ONE shift. Every phase is its own state, published as |
| Server | `server/Services/ShopService.luau` | 76 | ShopService: buy / equip cosmetics with Night Tokens (server-validated). |
| Server | `server/Services/UpgradeService.luau` | 79 | UpgradeService: between-shift team upgrades (offer -> vote -> apply). |
| Server | `server/World/Builder.luau` | 290 | Builder: small helpers to construct anchored geometry from code. |
| Server | `server/World/LightingSetup.luau` | 67 | LightingSetup: global night lighting + post-processing. |
| Server | `server/World/LobbyBuilder.luau` | 227 | LobbyBuilder: the night-time parking lot in front of a (fake) store facade. |
| Server | `server/World/MaterialPass.luau` | 146 | MaterialPass: one visual style for NIGHT SHIFT. Runs once after the store |
| Server | `server/World/MonsterBuilder.luau` | 258 | MonsterBuilder: builds "The Stocker" — a gaunt, eyeless, 10 stud tall |
| Server | `server/World/ProductModels.luau` | 141 | ProductModels: builds small physical product models from ProductConfig |
| Server | `server/World/Props.luau` | 826 | Props: reusable furniture / fixtures for the supermarket and the lobby. |
| Server | `server/World/RoomDressing.luau` | 245 | RoomDressing: identity details for the rooms of the store + the sources of |
| Server | `server/World/SupermarketBuilder.luau` | 977 | SupermarketBuilder: generates the 1000 x 1000 stud night-time supermarket. |
| Server | `server/World/WorldValidator.luau` | 73 | WorldValidator: checks the generated store BEFORE any round may start. |
| Shared | `shared/Config/AchievementConfig.luau` | 75 | AchievementConfig: long-term goals. Pure data + pure checks (unit-tested); |
| Shared | `shared/Config/AudioAssetManifest.luau` | 173 | AudioAssetManifest: the list of custom audio the game is DESIGNED for. |
| Shared | `shared/Config/AudioConfig.luau` | 173 | AudioConfig: every sound in the game is referenced by key. |
| Shared | `shared/Config/ClassConfig.luau` | 91 | ClassConfig: player roles. Data-driven: gameplay systems ask |
| Shared | `shared/Config/DifficultyConfig.luau` | 121 | Difficulty presets selectable by the room host. |
| Shared | `shared/Config/GameConfig.luau` | 240 | GameConfig: global tuning values for NIGHT SHIFT. |
| Shared | `shared/Config/MapLayout.luau` | 71 | MapLayout: world-space layout constants shared by the server builders and |
| Shared | `shared/Config/MonsterConfig.luau` | 208 | MonsterConfig: tuning for "The Stocker", the blind creature of NIGHT SHIFT. |
| Shared | `shared/Config/MusicPatterns.luau` | 179 | MusicPatterns: ORIGINAL procedural soundtrack of NIGHT SHIFT. |
| Shared | `shared/Config/NoiseConfig.luau` | 107 | NoiseConfig: how loud every action is. |
| Shared | `shared/Config/NoteConfig.luau` | 33 | NoteConfig: collectible story notes found in the staff wing, back rooms and |
| Shared | `shared/Config/PlayerAnimationConfig.luau` | 95 | PlayerAnimationConfig: every body animation of a crew member (R15). |
| Shared | `shared/Config/ProductConfig.luau` | 98 | ProductConfig: every collectable product type. |
| Shared | `shared/Config/ShopConfig.luau` | 58 | ShopConfig: cosmetics bought with Night Tokens (earned by playing) or |
| Shared | `shared/Config/UIConfig.luau` | 45 | UIConfig: palette, fonts and animation timings for the whole interface. |
| Shared | `shared/Config/UpgradeConfig.luau` | 62 | UpgradeConfig: team upgrades voted on between shifts. Each one changes HOW |
| Shared | `shared/Util/AudioPlayer.luau` | 128 | AudioPlayer: builds Sound instances from AudioConfig definitions. |
| Shared | `shared/Util/Format.luau` | 20 | Format helpers shared by server and client. |
| Shared | `shared/Util/Hearing.luau` | 48 | Hearing: pure math for the blind monster's sense of hearing. |
| Shared | `shared/Util/Locale.luau` | 976 | Locale: English is the source language of the game; this module holds the |
| Shared | `shared/Util/Net.luau` | 218 | Net: single place that defines every remote of the game. |
| Shared | `shared/Util/Quota.luau` | 65 | Quota: pure generator for the daily shopping list. |
| Shared | `shared/Util/RateLimiter.luau` | 41 | Token bucket rate limiter, keyed by any value (usually a Player). |
| Shared | `shared/Util/RoomLogic.luau` | 308 | RoomLogic: pure matchmaking state machine (no Roblox APIs). |
| Shared | `shared/Util/SessionLock.luau` | 46 | SessionLock: pure transform functions used inside DataStore UpdateAsync |
| Shared | `shared/Util/Signal.luau` | 63 | Minimal pure-Lua signal (no BindableEvent, no instance allocation). |

## 3. Сетевые события (30)

| Имя | Описание | Ограничение частоты (GameConfig.RateLimits) |
|---|---|---|
| `Lobby` | (action: string, payload: any) | 4/с, всплеск 8 |
| `SetMovement` | (mode: "Sneak"|"Walk"|"Run") | 20/с, всплеск 30 |
| `ToggleFlashlight` |  | по умолчанию / сервер → клиент |
| `DropItem` |  | по умолчанию / сервер → клиент |
| `ExitHide` |  | по умолчанию / сервер → клиент |
| `HoldBreath` | (holding: boolean) while hidden | 10/с, всплеск 20 |
| `SelectClass` | (classId) lobby only | 1/с, всплеск 4 |
| `VoteUpgrade` | (upgradeId) during the results screen | 2/с, всплеск 5 |
| `CartAction` | ("Release") | по умолчанию / сервер → клиент |
| `SaveSettings` | (settings table) | 0.5/с, всплеск 3 |
| `LeaveMatch` |  | по умолчанию / сервер → клиент |
| `ClientReady` |  | по умолчанию / сервер → клиент |
| `Rejoin` | back into the crew's reserved shift server (after a disconnect) | 0.2/с, всплеск 2 |
| `LobbyUpdate` | (snapshot) | по умолчанию / сервер → клиент |
| `Notify` | (text, kind, duration) | по умолчанию / сервер → клиент |
| `ShowNote` | (noteId, isNew) | по умолчанию / сервер → клиент |
| `Damage` | (livesLeft, maxLives) | по умолчанию / сервер → клиент |
| `Died` |  | по умолчанию / сервер → клиент |
| `Results` | (payload) | по умолчанию / сервер → клиент |
| `Transition` | (title, subtitle, duration) | по умолчанию / сервер → клиент |
| `MatchEvent` | (eventName, data) | по умолчанию / сервер → клиент |
| `Countdown` | (seconds or -1 to cancel) | по умолчанию / сервер → клиент |
| `PickupFx` | (productId) | по умолчанию / сервер → клиент |
| `ProfileUpdate` | (publicProfile) | по умолчанию / сервер → клиент |
| `GetProfile` |  | по умолчанию / сервер → клиент |
| `GetLeaderboard` |  | по умолчанию / сервер → клиент |
| `RedeemCode` | (code) -> { ok, message } | 0.4/с, всплеск 3 |
| `ShopAction` | ("Buy" | "Equip", itemId) -> { ok, message } | 2/с, всплеск 5 |
| `AdminAction` | ("List" | "Give" | "Take", userId?, amount?) -> { ok, message, players? }  (admins only) | 3/с, всплеск 8 |
| `Diagnostics` | () -> report  (admins / Studio only: developer diagnostics overlay) | 1/с, всплеск 3 |

## Находки и приоритеты (8.0)

### P0 — исправлено в 8.0
| Проблема | Причина | Исправление |
|---|---|---|
| Тележка «бьётся о воздух» и шумит на максимум | удар определялся по резкому падению реплицированной скорости — дрожание сети давало ложные удары | удар засчитывается только при реальном препятствии перед корзиной (`GetPartBoundsInBox`), движении вперёд, скорости > 7 и кулдауне 1.2 с |
| Тележку водит влево-вправо при ходьбе/беге | корпус приваренной тележки сталкивался с полками/полом | пока тележка в руках, корпус без коллизии; коллизия возвращается при отпускании |
| Админ-доступ по имени | запасная проверка по `player.Name` | только проверенные `UserId` (`Players:GetUserIdFromNameAsync` на сервере, 4 попытки) |
| Мёртвый модуль PauseMenu | пауза заменена настройками | модуль и ссылки удалены |

### P1 — известные ограничения
* **Ассеты.** Все Sound/Animation/MaterialVariant ID пустые (правило «не выдумывать ID»). Игра работает на
  встроенных звуках, процедурной музыке, процедурной анимации монстра и стандартных анимациях Roblox.
  Подробно — NIGHT_SHIFT_ASSET_STATUS.md.
* **Проверка в Roblox Studio не выполнялась** (в этом окружении Studio нет). Все проверки — юнит/интеграционные
  тесты на моке Roblox API, компиляция, статический анализ и сборка `.rbxlx` через Rojo.
* **2–6 игроков** проверены только тестами `RoundManager`/`LobbyService` на моке; живой тест с несколькими
  клиентами нужен в Studio (Test → Clients and Servers).
* Код старого «переноса в руках» сохранён за флагом `HandCarry = false` — не удалялся как рабочая система.

### P2 — конфликт требований
* **Квота.** Промпт 8.0 просит «больше физических копий, чем нужно». Ранее вы просили ровно 8 предметов
  на день 1. Оставлено ровно 8 (`GameConfig.ExtraProductRatio = 0`). Чтобы появлялись лишние копии,
  поставьте, например, `0.5` (= 12 копий на 8 нужных). Квота при этом **не уменьшается**.

### P3 — не реализовано в 8.0 (план)
секретные комнаты и тайные события, новые главы/режимы, окно подтверждения и 3D-превью в магазине,
настройка расположения мобильных кнопок, коллекции, интерактивные компьютеры/выключатели, изменения карты
между сменами, склад/парковка как отдельные игровые зоны.

---

# Аудит 9.0 (Master Development Specification)

Резервная копия перед изменениями: git-тег `backup-before-master-spec` (коммит `eda034a`, версия 8.0.0)
и файл места `build/backup/NightShift_8.0.0_before_master.rbxlx` (локально, не в git).

## Что уже было в проекте (расширялось, а не дублировалось)

| Требование | Существующая система | Решение |
|---|---|---|
| Этапы смены (2.4) | `RoundManager`: Preparation → Shopping → Tension → Hunt → Escape, влияют на свет, звук, монстра | оставлены; к ним привязаны необязательные задания и происшествия |
| Случайные события (2.1) | `EventManager`: каталог событий, бюджеты, кулдауны, по одному крупному событию | оставлен как «движок событий дня»; поверх — `ShiftDirector` (условия забега, происшествие дня, совместимость) |
| Слух монстра (5.2) | `MonsterAI`: слух по комнатам, окклюзия, ошибка локализации, «тепловая» память зон | расширен: классификация звуков, привыкание, уровни достоверности, направление, память неудачных поисков (`SoundMemory`) |
| Патруль (5.4) | обход секторов, давно не посещённые сектора | расширен: обход углов, где поиск недавно провалился |
| Застревание (5.8) | `StuckTime`, `Unstick`, PathfindingService | без изменений (уже без телепорта к игрокам) |
| Укрытия (6.3) | `HidingManager`, задержка дыхания, проверка шкафчиков только «на слух» | без изменений |
| Страх (6.2) | `FearController` (близость, темнота, погоня, одиночество, испуг) | используется музыкальными слоями |
| Валюта | Ночные жетоны (классы, косметика) | **шаплики — отдельная валюта** (инструменты смены) |
| Достижения / задания дня | `AchievementService` | добавлены 3 достижения и 1 задание дня для новых систем |
| Уведомления (15.4) | тосты GameHUD уже исчезали сами, но без очереди, приоритетов, защиты от повторов и очистки; статусы магазина/промокодов/админки оставались навсегда | единая система `NotificationQueue` + `UI/Notifications`, все старые вызовы переведены |
| Звук тележки (13.5) | ключ `CartRoll` с громкостью 0 и **ни одного места, где он играл** | громкость 0.35, звук качения от скорости у всех тележек; монстр по-прежнему слышит только удары |

## Карта зависимостей новых систем

```
LobbyManager (голоса) ──conditions──▶ GameManager:StartMatch ──▶ ShiftDirector:SetConditions(seed)
RoundManager:RunDay ──▶ ShiftDirector:BeginDay (происшествие) ──Value()──▶ quota / время / батарейки
                    ──▶ EventManager:StartDay ──Value()──▶ сломанные лампы / закрытые проходы / частота событий
                    ──▶ ShiftDirector:ApplyWorld ──▶ MapVariation (валидация) / сломанный морозильник / гроза
                    ──▶ SideTaskService:StartDay ──▶ DataManager:AddStat("sideTasks")
NoiseManager ──Value("movementNoise"), NoiseMask()──▶ шум игроков ──Heard──▶ MonsterAI ──▶ SoundMemory
ItemService (шумовая бомба) ──NoiseManager:Emit("Decoy")──▶ MonsterAI (обычный слух)
RoundManager (итог дня) ──sideTasks, conditions──▶ GameManager:payShift ──▶ Economy ──▶ DataManager:AddShapliki(rewardId)
                                                                           └─ игрок вышел ──▶ DataManager:GrantOffline
SignalService ──Signal──▶ клиенты команды ──▶ GameHUD.showSignal ──▶ Notifications
```

## Найденные проблемы 9.0 (и исправления)
1. `CartRoll` не воспроизводился нигде, громкость 0 — исправлено.
2. Статусы магазина, промокодов и админ-панели не исчезали — теперь исчезают через 4–5 с.
3. Тосты без очереди, приоритетов и очистки при переходе между экранами — единая система.
4. В переводчике подстановка поддерживала только `%1`–`%9` — теперь любое число.
5. Мок `HttpService` возвращал заглушку вместо JSON — тесты не могли проверить состояние, публикуемое в JSON; добавлен настоящий кодек.

## Конфликты и решения
* «Больше 8 копий товара» (8.0) vs «ровно 8» (ваша просьба) — по-прежнему ровно 8, см. `ExtraProductRatio`.
* Пункты 44–48 (расширенный ассортимент, редкие предметы, новые системы контента) — **не внедрялись**
  (раздел 9 ТЗ); архитектура готова: `ItemConfig` (новый предмет = запись + обработчик),
  `CollectionConfig` (новая категория = функция), `MapVariation` (свои наборы комнат), `ShiftConditions`.
* Пустых кнопок и неработающих предметов не добавлено.
