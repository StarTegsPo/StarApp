# ANIMATION_ASSET_REQUIREMENTS — анимации NIGHT SHIFT

**Выдуманных AnimationId нет.** Все слоты пустые; системы подключения готовы и проверены тестами:

* игрок — `src/shared/Config/PlayerAnimationConfig.luau` → `PlayerAnimationController` (клиент, через Animator
  персонажа, поэтому анимации видны всем игрокам). Пока ID пусты — стандартные R15 анимации Roblox
  и эффекты камеры от первого лица (`PlayerAnimator`).
* монстр — `MonsterConfig.Animations` → `MonsterAnimator`. Пока ID пусты — процедурная анимация суставов
  (уже есть позы всех состояний, наклон в поворотах, рывок при остановке, «обнаружение»).

## Где создать / найти

1. **Roblox Animation Editor** (Studio → Avatar → Animation Editor) — основной способ. Риг игрока: стандартный
   R15 (Rig Builder → R15). Риг монстра: модель `Stocker`, которую строит `MonsterBuilder` (Motor6D: Root, Waist,
   Spine, Neck, Skull, JawJoint, Left/RightShoulder, Elbow, Wrist, Hip, Knee, Ankle, уши, когти) — запустите игру,
   скопируйте модель из `Workspace.Monster` в режиме Play и откройте её в Animation Editor.
2. **Blender** — анимация на копии рига, экспорт FBX, импорт через Animation Editor → Import → FBX Animation.
3. **Roblox Creator Store** — только анимации, которые разрешено использовать (владелец — вы или группа игры;
   чужие анимации Roblox не воспроизведёт).

Публикация: Animation Editor → Publish to Roblox → **владелец = тот же пользователь/группа, что и у игры**,
иначе анимация не загрузится. Полученный ID вписать как `"rbxassetid://<число>"`.

## Анимации игрока (27 слотов)

| Слот | Назначение | Приоритет | Длительность | Переход / скорость | Чем включается |
|---|---|---|---|---|---|
| Idle | стоит, дышит | Idle | 2–4 с, цикл | — | Animate.idle (заменяет стандартную) |
| Walk | обычная ходьба 11 стад/с | Movement | ~1 с цикл | скорость подгоняется по 11.4 | Animate.walk |
| FastWalk | бег трусцой (Run) 16 | Movement | ~0.8 с цикл | AdjustSpeed по 16 | трек |
| Sprint | спринт 21 | Movement | ~0.6 с цикл | Animate.run | Animate.run |
| CrouchIdle | присед на месте | Movement | 2 с цикл | вход из Idle 0.25 с | трек |
| CrouchWalk | крадущийся шаг 7 | Movement | 1.2 с цикл | AdjustSpeed по 7 | трек |
| CartPush | ходьба, руки на ручке тележки | Movement | 1 с цикл | — | трек |
| Stop | резкая остановка после бега | Action | 0.4 с | разово | трек |
| StartRun | рывок в начале спринта | Action | 0.3 с | разово | трек |
| TurnLeft / TurnRight | разворот на месте | Action | 0.4 с | разово | трек |
| PickupItem | взять товар с полки | Action | 0.5 с | разово | PickupFx |
| PlaceItem | товар падает в корзину | Action | 0.4 с | разово | CartCount |
| OpenDoor / CloseDoor | дверь | Action | 0.5 с | разово | подсказка двери |
| Interact / UseObject | касса, рубильник, прочее | Action | 0.6–1 с | разово | PromptTriggered |
| UseFlashlight | включить фонарик | Action | 0.3 с | разово | атрибут Flashlight |
| EnterHiding / ExitHiding | в шкафчик / из него | Action | 0.6 с | разово | атрибут Hidden |
| CartInteraction | взять тележку | Action | 0.4 с | разово | атрибут Pushing |
| Fear | напряжённая поза (наложение) | Action, вес 0.3–1 | цикл | вес = страх | FearController |
| Exhausted | одышка (наложение) | Action, вес 0.4–1 | цикл | вес = усталость | выносливость |
| Suspicious | настороженная поза | Action, вес 0.5 | цикл | — | страх 0.35–0.65 |
| Startled | вздрагивание при ударе | Action | 0.4 с | разово | событие Damage |
| Recovery | подъём после возрождения | Action | 1 с | разово | Alive |
| Landing / Fall | приземление / падение | Action / Movement | 0.3 с / цикл | — | состояния Humanoid |

Переходы: плавность задаёт `fade` слота (0.05–0.6 с), шаговые анимации подгоняются `AdjustSpeed` под реальную
скорость (`speedRef`), наложения — `AdjustWeight`. Треки создаются один раз на персонажа и удаляются при респавне.

## Анимации монстра (11 слотов)

| Слот | Состояния ИИ | Характер | Длительность |
|---|---|---|---|
| Walk | PATROL | тяжёлая сутулая ходьба | 1.2 с цикл, под 13.5 стад/с |
| FastWalk | INVESTIGATE, RETURN | быстрая крадущаяся ходьба | 1 с цикл, под 15 |
| Run | CHASE | низкий галоп, руки вперёд | 0.6 с цикл, под 18–20 |
| Turn | разворот на месте | корпус поворачивается раньше ног | 0.5 с |
| Stop | IDLE | остановка, тяжёлое дыхание | 2 с цикл |
| Listen | LISTENING | замирает, голова набок | цикл |
| Suspicious | SUSPICIOUS | шея вытянута к звуку | цикл |
| Search | SEARCHING, LOSING_TARGET | водит головой, щупает воздух | цикл |
| Detect | начало CHASE | вскидывается и кричит | 0.7 с разово |
| Attack | ATTACK, GRAB | замах и удар (удар на 0.6 с) | 0.9 с разово |
| Recover | RECOVER | трясёт головой | 1.3 с |

Сопоставление состояний ИИ и слотов — `MonsterConfig.AnimationForState`. Скорость ходьбы/бега подгоняется под
реальную скорость монстра; переходы — 0.3 с.

## Как проверить

1. Вписать ID → `rojo build` / синхронизация → Play.
2. Вывод: не должно быть предупреждений `[PlayerAnimation] could not load` / `[MonsterAnimator] could not load`.
3. Пройти по сценарию: стоять, идти, присесть, бежать, спринт, взять товар, спрятаться, получить удар —
   каждое действие должно сменять анимацию без рывков. Вторым клиентом (Test → Players: 2) проверить, что
   анимации видны другому игроку. Для монстра — F8 (панель диагностики) показывает его состояние.
4. Тест `player animation states` (`tests/client.spec.luau`) проверяет формат ID и выбор состояний.
