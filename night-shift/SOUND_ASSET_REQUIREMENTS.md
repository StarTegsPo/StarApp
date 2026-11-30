# SOUND_ASSET_REQUIREMENTS — звуки и музыка NIGHT SHIFT

Список сгенерирован из `src/shared/Config/AudioAssetManifest.luau` (тест проверяет, что манифест
совпадает с `AudioConfig`). **Ни одного выдуманного SoundId нет.** Сейчас каждый ключ играет
встроенный звук клиента Roblox (`rbxasset://sounds/...`), обработанный эффектами, а музыка —
оригинальный процедурный саундтрек (`MusicPatterns` + `MusicSequencer`).

## Где брать звуки (с проверкой лицензии каждого файла)

1. **Roblox Creator Store → Audio** — звуки, разрешённые к использованию в опыте; использовать можно
   только аудио с открытым доступом или загруженное вами. Проверить: страница ассета → «Allow copying / Public».
2. **Собственная запись** (диктофон, Audacity/Reaper) — лучший вариант для шагов, скрипа, тележки.
3. **Freesound.org** — только файлы с лицензией **CC0** или **CC-BY** (тогда автора указать в титрах игры);
   CC-BY-NC не подходит, если игра монетизируется.
4. **Pixabay Sound Effects** — по их Content License (без отдельного указания автора), проверить условия на странице.
5. **OpenGameArt.org** — CC0 / CC-BY / OGA-BY, лицензия на странице каждого ассета.

Музыку чужих коммерческих саундтреков использовать нельзя. Для оригинальной музыки — заказ композитору
или собственная работа (в DAW), требования к каждой теме — ниже (раздел Music.*).

## Как подключить

Загрузить файл на create.roblox.com → Development Items → Audio → получить `rbxassetid://<число>` →
вписать в поле `id` нужного ключа в `src/shared/Config/AudioConfig.luau` (`Sounds.<Ключ>` или `Music.<Состояние>`).
Громкость, дальность (RollOff), эффекты и группа уже настроены. Музыкальный трек состояния заменяет
процедурную тему этого состояния автоматически. Проверка: тест `audio manifest covers every sound`
(`tests/services.spec.luau`) отклоняет неверный формат ID.

## Таблица (приоритет 1 = игроки «читают» игру по этому звуку)

| Ключ | Тип | Назначение | Характеристики / длительность | Приор. | Где играет | Сейчас | SoundId после получения |
|---|---|---|---|---|---|---|---|
| `Alarm` | loop | alarm = huge noise that attracts it | seamless 2 s store alarm loop | 1 | EventManager / AudioController | встроенная заглушка `electronicpingshort.wav` | — |
| `CanCrash` | sfx | can display knocked over = very loud noise | 1.2 s cascading tins | 1 | HazardManager | встроенная заглушка `impact_explosion_03.mp3` | — |
| `CartBump` | sfx | cart hits a shelf = noise event | 0.5 s metal crash, 3 variations | 1 | CartManager | встроенная заглушка `action_jump_land.mp3` | — |
| `NoiseBomb` | sfx | noise bomb rattle (shift tool) = real sound event | 1 s wind-up alarm bell rattle in a tin can | 2 | ItemService | встроенная заглушка `electronicpingshort.wav` | — |
| `CartRoll` | loop | cart wheels rolling (volume follows speed; the creature hears only crashes) | seamless 2-4 s loop, squeaky wheels | 1 | AudioController | встроенная заглушка `action_swim.mp3` | — |
| `Damage` | sfx | a crew member was hit (3D, heard by others) | 0.6 s pained grunt | 1 | HealthManager | встроенная заглушка `uuhhh.mp3` | — |
| `DamageLocal` | sfx | YOU were hit | 0.8 s muffled impact + ringing | 1 | AudioController | встроенная заглушка `impact_explosion_03.mp3` | — |
| `DropItem` | sfx | product dropped = LOUD noise event | 0.5 s clatter, 3 variations | 1 | ProductManager | встроенная заглушка `action_jump_land.mp3` | — |
| `Footstep` | sfx | your own / teammates' steps on tile (the creature hears these) | 6+ variations, 0.2 s, tile floor | 1 | RbxCharacterSounds (client_override) | встроенная заглушка `action_footsteps_plastic.mp3` | — |
| `Glass` | sfx | broken glass stepped on = noise | 0.4 s crunch, 3 variations | 1 | HazardManager | встроенная заглушка `glassbreak.wav` | — |
| `Heartbeat` | sfx | danger proximity (rate rises as it gets closer) | single beat, 0.4 s, dry low end | 1 | AudioController | встроенная заглушка `action_jump_land.mp3` | — |
| `MonsterAttack` | sfx | attack wind-up (last chance to dodge) | 0.6 s inhale + snarl, ends on the hit | 1 | MonsterAI.startAttack | встроенная заглушка `impact_explosion_03.mp3` | — |
| `MonsterBreath` | loop | proximity tell when it is very close | seamless 3 s ragged breathing loop | 1 | MonsterAI | встроенная заглушка `action_swim.mp3` | — |
| `MonsterClick` | sfx | WARNING: it is listening (freeze!) | 0.3 s echolocation click series | 1 | MonsterAI (Signals.LISTENING) | встроенная заглушка `snap.wav` | — |
| `MonsterGrowl` | sfx | WARNING: it heard you and is coming to check | 1.5 s low growl, rising | 1 | MonsterAI (Signals.INVESTIGATE) | встроенная заглушка `uuhhh.mp3` | — |
| `MonsterScreech` | sfx | WARNING: it found you - chase started (also the death screamer) | 1.5-2 s piercing high scream, audible across the store; the built-in placeholder is 3 layered processed sounds | 1 | MonsterAI (Signals.CHASE) | встроенная заглушка `uuhhh.mp3` | — |
| `MonsterSniff` | sfx | it is searching nearby | 1 s wet sniffing | 1 | MonsterAI (Signals.SEARCHING) | встроенная заглушка `swoosh.wav` | — |
| `MonsterStep` | sfx | where it is and how fast it moves | heavy bare footfall, 4 variations, strong low end | 1 | MonsterAI | встроенная заглушка `action_jump_land.mp3` | — |
| `PowerDown` | sfx | BLACKOUT: the hunt begins | 2 s electrical wind-down + breaker clunk | 1 | AudioController (EventManager.Blackout) | встроенная заглушка `impact_explosion_03.mp3` | — |
| `AnomalySting` | sfx | something is wrong | 2 s dissonant swell | 2 | AudioController | встроенная заглушка `uuhhh.mp3` | — |
| `Breath` | sfx | holding breath / exhaustion | 1 s inhale and exhale variants | 2 | HidingManager | встроенная заглушка `swoosh.wav` | — |
| `CartLoad` | sfx | product put in the cart | 0.3 s wire basket clink | 2 | CartManager | встроенная заглушка `action_jump_land.mp3` | — |
| `ChaseStinger` | music | chase start hit | 1 s orchestral/industrial hit | 2 | AudioController | встроенная заглушка `impact_explosion_03.mp3` | — |
| `ClockOut` | sfx | evacuation complete | 0.6 s time clock punch | 2 | RoundManager | встроенная заглушка `electronicpingshort.wav` | — |
| `Death` | sfx | your death scene | 2 s impact + tail | 2 | AudioController | встроенная заглушка `uuhhh.mp3` | — |
| `DoorClose` | sfx | staff door closes | 0.5 s thud | 2 | HazardManager | встроенная заглушка `action_jump_land.mp3` | — |
| `DoorOpen` | sfx | staff door opens | 0.8 s heavy hinge | 2 | HazardManager | встроенная заглушка `action_get_up.mp3` | — |
| `ElectricHum` | loop | electrical room / ovens: mains hum | seamless 3 s 50-60 Hz hum with crackle | 2 | AmbienceController | встроенная заглушка `action_swim.mp3` | — |
| `FridgeHum` | loop | refrigeration hum near fridges / freezers | seamless 4-8 s compressor loop, low | 2 | AmbienceController | встроенная заглушка `action_swim.mp3` | — |
| `HideEnter` | sfx | entering a hiding spot | 0.5 s cloth / locker creak | 2 | HidingManager | встроенная заглушка `action_get_up.mp3` | — |
| `Intercom` | sfx | intercom chime before an announcement | 0.8 s two-tone chime | 2 | EventManager / AudioController | встроенная заглушка `electronicpingshort.wav` | — |
| `JumpscareHit` | sfx | impact under the death screamer | 0.5 s loud distorted hit | 2 | DeathController.jumpscare | встроенная заглушка `impact_explosion_03.mp3` | — |
| `LightBuzz` | loop | fluorescent tube hum | seamless loop, 120 Hz hum | 2 | AudioController | встроенная заглушка `action_swim.mp3` | — |
| `PAJingle` | loop | store PA jingle during calm shopping | original 15-30 s chime melody, low-fi | 2 | EventManager | встроенная заглушка `victory.wav` | — |
| `PhantomKnock` | sfx | tension-phase scare | 3 knocks behind a wall | 2 | AudioController | встроенная заглушка `action_jump_land.mp3` | — |
| `PhantomSteps` | sfx | tension-phase scare (no gameplay meaning) | distant footsteps, 2 s | 2 | AudioController (EventManager.StartTensionCues) | встроенная заглушка `action_footsteps_plastic.mp3` | — |
| `PickupItem` | sfx | product picked up | 0.2 s packaging rustle | 2 | ProductManager | встроенная заглушка `snap.wav` | — |
| `PowerUp` | sfx | power restored (Endless mode) | 1.5 s hum rising | 2 | EventManager.RestorePower | встроенная заглушка `electronicpingshort.wav` | — |
| `Puddle` | sfx | splash = noise | 0.3 s splash | 2 | HazardManager | встроенная заглушка `impact_water.mp3` | — |
| `Rain` | loop | rain outside / drumming on the roof | seamless 20-30 s steady rain loop | 2 | WeatherController | встроенная заглушка `impact_water.mp3` | — |
| `Scan` | sfx | register scan beep (also a noise event) | 0.15 s retail scanner beep | 2 | CartManager | встроенная заглушка `electronicpingshort.wav` | — |
| `ShutterClose` | sfx | shutter rolls down (route closed) | 2 s rolling metal shutter | 2 | HazardManager | встроенная заглушка `action_falling.mp3` | — |
| `StorageBang` | sfx | loud bang from the back rooms | 1 s metal slam with tail | 2 | EventManager | встроенная заглушка `impact_explosion_03.mp3` | — |
| `BatteryPickup` | sfx | battery collected | 0.2 s click + chirp | 3 | FlashlightManager | встроенная заглушка `electronicpingshort.wav` | — |
| `Countdown` | ui | lobby countdown tick | 0.2 s beep | 3 | LobbyUI | встроенная заглушка `electronicpingshort.wav` | — |
| `CountdownGo` | ui | shift starts | 0.6 s low reverberant tone | 3 | LobbyUI | встроенная заглушка `electronicpingshort.wav` | — |
| `DayComplete` | music | shift survived | 3 s relief sting | 3 | ResultsUI | встроенная заглушка `victory.wav` | — |
| `Defeat` | music | the crew fell | 4 s low drone sting | 3 | ResultsUI | встроенная заглушка `uuhhh.mp3` | — |
| `DistantClank` | sfx | random distant mechanical noise (atmosphere only) | 1-2 s far metal clank with tail, 4 variations | 3 | AmbienceController | встроенная заглушка `action_jump_land.mp3` | — |
| `FlashlightClick` | sfx | flashlight toggle | 0.1 s plastic click | 3 | FlashlightManager | встроенная заглушка `clickfast.wav` | — |
| `Machinery` | loop | generators / compactor | seamless 6 s low machine rumble | 3 | AmbienceController | встроенная заглушка `action_falling.mp3` | — |
| `ScreechTear` | sfx | high tearing layer of the scream | layer of MonsterScreech; drop it once a real scream is uploaded | 3 | AudioPlayer (layer of MonsterScreech) | встроенная заглушка `glassbreak.wav` | — |
| `ScreechThroat` | sfx | throat layer of the scream | layer of MonsterScreech; drop it once a real scream is uploaded | 3 | AudioPlayer (layer of MonsterScreech) | встроенная заглушка `uuhhh.mp3` | — |
| `ServerFans` | loop | server room fans | seamless 5 s fan whir | 3 | AmbienceController | встроенная заглушка `action_swim.mp3` | — |
| `Thunder` | sfx | distant thunder (with a lightning flash) | 4-6 s far rolling thunder, 3 variations | 3 | WeatherController | встроенная заглушка `impact_explosion_03.mp3` | — |
| `UIClick` | ui | button press | <0.15 s muted click | 3 | UI/Components | встроенная заглушка `button.wav` | — |
| `UIClose` | ui | panel closes | 0.2 s reverse whoosh | 3 | reserved (currently unused) | встроенная заглушка `swoosh.wav` | — |
| `UIError` | ui | action refused | 0.3 s dull buzz | 3 | UIController | встроенная заглушка `electronicpingshort.wav` | — |
| `UIHover` | ui | hover feedback | <0.1 s soft tick | 3 | UI/Components | встроенная заглушка `clickfast.wav` | — |
| `UIOpen` | ui | panel opens | 0.2 s low whoosh | 3 | UI/Components | встроенная заглушка `swoosh.wav` | — |
| `VentHum` | loop | air vents in the ceiling | seamless 6 s air-flow loop | 3 | AmbienceController | встроенная заглушка `impact_water.mp3` | — |
| `Victory` | music | chapter cleared | 5 s resolve sting | 3 | ResultsUI | встроенная заглушка `victory.wav` | — |
| `WarehouseWind` | loop | big empty warehouse air | seamless 10 s low wind / roof creaks | 3 | AmbienceController | встроенная заглушка `action_falling.mp3` | — |
| `Music.Chase` | music | active chase | 60 s driving percussion loop, loops cleanly | 1 | AudioController (Chase) | процедурная тема / слои | — |
| `Music.Escape` | music | list complete: get to the safe zone | 60 s urgent rising loop | 2 | AudioController (Escape) | процедурная тема / слои | — |
| `Music.Lobby` | music | parking-lot lobby / menus | 2-3 min seamless ambient loop, sparse | 3 | AudioController (Lobby) | процедурная тема / слои | — |
| `Music.MonsterNearby` | music | the creature is close | 60 s low drone + heartbeat-friendly, no drums | 2 | AudioController (MonsterNearby) | процедурная тема / слои | — |
| `Music.Preparation` | music | preparation: read the list | 1-2 min quiet expectant loop | 3 | AudioController (Preparation) | процедурная тема / слои | — |
| `Music.Results` | music | results / upgrade vote | 1-2 min calm relief loop | 3 | AudioController (Results) | процедурная тема / слои | — |
| `Music.Shop` | music | shop / inventory screen | 1-2 min light, friendly supermarket jingle loop | 3 | AudioController (Shop) - procedural theme in MusicPatterns until uploaded | процедурная тема / слои | — |
| `Music.Shopping` | music | calm shopping phase | 2-3 min near-silent pad loop - must not cover footsteps | 2 | AudioController (Shopping) | процедурная тема / слои | — |
| `Music.Suspense` | music | tension / the creature is around | 1-2 min uneasy pulse loop | 2 | AudioController (Suspense) | процедурная тема / слои | — |
