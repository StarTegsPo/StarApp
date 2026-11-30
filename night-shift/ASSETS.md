# NIGHT SHIFT — список внешних ассетов

Игра полностью работает **без** внешних ассетов: всё построено из встроенных средств Roblox
(детали, материалы, SurfaceGui, встроенные звуки клиента, процедурные анимации).
Ниже перечислено, что нужно загрузить в Roblox (своё или лицензированное), чтобы
поднять качество ещё выше, и куда подключить каждый ассет. **Случайные Asset ID не используются.**

## Звук (AudioConfig.luau)

Полный машинно-проверяемый список — `src/shared/Config/AudioAssetManifest.luau`: для каждого
ключа тип, смысл для игрока, требования (длина, характер), приоритет (1 — игроки «читают»
игру по этому звуку) и скрипт, который его проигрывает. `Manifest.missing()` возвращает всё,
что ещё играет на встроенной заглушке, приоритет 1 первым. ID ассетов в нём нет и не будет —
их вписывает владелец, только для своего или лицензированного звука.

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

**Крик существа (приоритет 1):** сейчас собран из трёх обработанных встроенных звуков
(`MonsterScreech` + слои `ScreechTear`, `ScreechThroat`). Для по-настоящему страшного крика
загрузите свой звук (1.5–2 с, пронзительный) и впишите его id в `Sounds.MonsterScreech`,
слои можно убрать (`layers = nil`).

## Анимации существа (6.0): `MonsterConfig.Animations`

Слот на каждое поведение; пустой слот = процедурная анимация. Как только задан хотя бы один ID,
`MonsterAnimator` проигрывает настоящие AnimationTrack с плавным переходом между состояниями
и подгоняет скорость шагов под реальную скорость. Нужны анимации под риг The Stocker
(Motor6D: Root, Waist, Spine, Neck, Skull, JawJoint, плечи / локти / кисти, бёдра / колени / лодыжки):

| Слот | Когда играет | Характер |
|---|---|---|
| Walk | PATROL | тяжёлая сутулая ходьба, цикл |
| FastWalk | INVESTIGATE, RETURN | быстрая крадущаяся ходьба, цикл |
| Run | CHASE | низкий галоп, руки вперёд, цикл |
| Turn | (поворот на месте) | разворот корпуса, разово |
| Stop | IDLE | остановка, дыхание |
| Listen | LISTENING | замирает, голова набок, цикл |
| Suspicious | SUSPICIOUS | шея вытянута к звуку, цикл |
| Search | SEARCHING, LOSING_TARGET | водит головой, щупает воздух, цикл |
| Detect | начало CHASE | вскидывается и кричит, разово |
| Attack | ATTACK, GRAB | замах и удар, разово |
| Recover | RECOVER | трясёт головой, тяжело дышит |

Новые звуковые ключи 6.0 (все — встроенные заглушки, описаны в `AudioAssetManifest`):
`FridgeHum`, `VentHum`, `ElectricHum`, `ServerFans`, `Machinery`, `WarehouseWind`, `DistantClank`,
музыка по состояниям `AudioConfig.Music.{Lobby, Preparation, Shopping, Suspense, MonsterNearby,
Chase, Escape, Results}`.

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
