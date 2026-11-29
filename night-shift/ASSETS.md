# NIGHT SHIFT — список внешних ассетов

Игра полностью работает **без** внешних ассетов: всё построено из встроенных средств Roblox
(детали, материалы, SurfaceGui, встроенные звуки клиента, процедурные анимации).
Ниже перечислено, что нужно загрузить в Roblox (своё или лицензированное), чтобы
поднять качество ещё выше, и куда подключить каждый ассет. **Случайные Asset ID не используются.**

## Звук (AudioConfig.luau)
| Ключ | Тип | Назначение | Сейчас (заглушка) |
|---|---|---|---|
| `AudioConfig.Music.Lobby` | Music, loop, 1–3 мин | тихая тревожная тема лобби | процедурный дрон `LobbyDrone` |
| `AudioConfig.Music.Ambient` | Music, loop | фон магазина ночью | `StoreHum` + звуки зон |
| `AudioConfig.Music.Tension` | Music, loop | напряжение, когда монстр рядом | `TensionDrone` |
| `AudioConfig.Music.Chase` | Music, loop | погоня | `ChaseNoise` |
| `Sounds.MonsterStep` | SFX, 0.3–0.6 с | тяжёлый шаг существа | обработанный `action_jump_land` |
| `Sounds.MonsterClick` | SFX | эхолокационные щелчки | обработанный `snap.wav` |
| `Sounds.MonsterScreech` | SFX, 1–2 с | крик перед погоней / при захвате | обработанный `uuhhh.mp3` |
| `Sounds.MonsterBreath` | SFX loop | дыхание существа | обработанный `action_swim` |
| `ProceduralLayers.ZoneCold` | Ambience loop | гул компрессоров холодильников | обработанный `action_swim` |
| `Sounds.CartRoll` | SFX loop | скрип колёс тележки | обработанный `action_swim` |
| `Sounds.Scan` | SFX, 0.2 с | писк кассового сканера | обработанный `electronicpingshort` |
| `Sounds.DoorOpen` / `DoorClose` | SFX | двери | обработанные встроенные |
| `Sounds.Death` | SFX | финальная сцена смерти | обработанный `uuhhh.mp3` |

Подключение: впишите `rbxassetid://<id>` в поле `id`; громкость и эффекты уже настроены.

## Анимации (Roblox Animation, R15)
| Назначение | Где подключить | Сейчас |
|---|---|---|
| Ходьба/бег/погоня монстра (кастомный риг Stocker) | `MonsterConfig.Animations.Walk/Run` + AnimationController | процедурный `MonsterAnimator` (9 состояний) |
| Атака и захват монстра | `MonsterConfig.Animations.Attack` | процедурный замах/удар, состояние GRAB |
| Приседание игрока | новая анимация в `PlayerAnimator` | опускание камеры |
| Усталость (тяжёлое дыхание) | `PlayerAnimator` | покачивание камеры + звук дыхания |
| Взаимодействие (взять товар, нажать кнопку) | `PlayerAnimator` | «нырок» камеры |
| Толкание тележки | `PlayerAnimator` | наклон камеры |
| Смерть игрока | `DeathController` | падение (Physics) + кинематографичная камера |

## Модели / текстуры
| Назначение | Тип | Сейчас |
|---|---|---|
| Голова и тело Stocker | MeshPart + SurfaceAppearance (кожа, фартук) | детали Roblox, материалы Rubber/Fabric |
| Товары (упаковки с этикетками) | MeshPart / Decal-текстуры этикеток | формы из деталей, цветные этикетки |
| Стеллажи, холодильники | MeshPart (опционально) | детали |

## Иконки интерфейса
| Назначение | Тип | Сейчас |
|---|---|---|
| Иконки классов (5) | Image 128×128 | цветной значок с аббревиатурой (NC/SC/TE/CO/OB) |
| Иконки товаров | Image 64×64 | цветной чип с кодом (MLK, BRD…) |
