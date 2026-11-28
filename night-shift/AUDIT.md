# NIGHT SHIFT — аудит проекта (перед модернизацией)

Резервная точка: коммит `439cba6` (исходная версия 1.0.0). Любой файл можно вернуть: `git checkout 439cba6 -- <путь>`.

## 1. Карта модулей и зависимостей

```
Shared/Config  (GameConfig, Difficulty, Product, Noise, Monster, UI, Audio, MapLayout)   ← все
Shared/Util    Net ← RateLimiter, GameConfig      RoomLogic / Hearing / Quota (чистые)
               AudioPlayer ← AudioConfig          Signal, Format

Server Main → World(Builder ← Props ← Supermarket/Lobby/Monster/ProductModels, LightingSetup)
            → Services (реестр S, Init → Start):
  CharacterService ← GameManager
  DataManager      ← Net
  NoiseManager     ← CharacterService, GameManager, MatchState          → Heard(Signal) → MonsterAI
  MonsterAI        ← NoiseManager, HidingManager, HealthManager, GameManager, EventManager, MonsterBuilder
  HealthManager    ← NoiseManager, CartManager, ProductManager, HidingManager, FlashlightManager, MonsterAI, GameManager
  ProductManager   ← CartManager, NoiseManager, RoundManager, DataManager, GameManager
  CartManager      ← ProductManager, NoiseManager, GameManager
  Hazard/Event/Hiding/Flashlight/Movement ← NoiseManager, GameManager, CharacterService
  RoundManager     ← почти все (оркестрация дня);  GameManager ← RoundManager, LobbyManager
  LobbyManager     ← RoomLogic, GameManager, DataManager

Client Main → Controllers (Settings → UI → Noise → Interaction → Camera → Audio → MonsterAnimator
              → Environment → ProductMarkers → Spectate → Effects);  UI/Components ← все экраны
Репликация: атрибуты ReplicatedStorage.MatchState + атрибуты Player; события — Net.
```

Архитектура (реестр сервисов, чистые модули логики, серверный авторитет) — хорошая, её сохраняем.

## 2. Найденные проблемы

### Ошибки и уязвимости (высокий приоритет)
| # | Модуль | Проблема | Последствие |
|---|---|---|---|
| B1 | DataManager | Нет блокировки сессии; сохранение перезаписывает данные «вслепую» | При телепорте лобби↔игра новый сервер может загрузить старые данные до сохранения лобби, затем перезаписать прогресс |
| B2 | NoiseManager | Шум считается только по `AssemblyLinearVelocity` | Эксплойт, двигающий персонажа через CFrame, полностью бесшумен; нет защиты от speed-hack |
| B3 | HidingManager | Прятаться можно бесконечно, внутри полная тишина | Укрытия обходят все угрозы |
| B4 | Net | Корзины rate-limiter не очищаются при выходе | Утечка памяти на долгоживущих серверах |
| B5 | Interaction | Несколько ProximityPrompt на одной клавише конфликтуют (тележка/товар/дверь) | Нажимается «не тот» объект |
| B6 | HealthManager | `ChangeState(Physics)` на сервере для персонажа, которым владеет клиент | Не работает, анимации смерти нет |
| B7 | MonsterAI | В LISTENING сервер поворачивает корень при включённом AutoRotate | Дрожание модели |
| B8 | EventManager | Нет контроля одновременности и условий событий | Сирена + отключение света + грохот одновременно |

### Производительность
| # | Модуль | Проблема |
|---|---|---|
| P1 | EnvironmentController | 8 раз/с пишет Color/Material во все ~437 светильников, даже без изменений |
| P2 | ProductMarkers | Отдельный бесконечный поток анимации на каждый маркер (~100 потоков) |
| P3 | ClientState | `noise`/`danger` вызывают сигнал Changed каждый кадр → все подписчики отрабатывают каждый кадр |
| P4 | Освещение | ~180 динамических PointLight, сетка светильников не связана с рядами |

### Слабые места геймплея и качества
* Нет «сдачи» товаров: товар засчитывается в момент попадания в тележку, перевозить тележку незачем.
* Монстр: нет состояний IDLE и RECOVER, память — только список точек; после потери цели не предполагает направление.
* Нет связи шума с состоянием монстра, кроме бонусов слуха.
* Карта: стеллажи одинаковые (2 блока товара на полку), отделы различаются только цветом, светильники не выровнены по рядам, нет истории.
* Освещение: нет явных визуальных состояний, Technology не задан.
* Аудио: только 3 группы громкости, нет зональных фоновых звуков, нет субтитров.
* UI: список покупок без отделов и анимаций, нет трекера цели («что делать дальше»).
* Укрытия: свободный обзор камеры внутри шкафчика.

## 3. План (по фазам)

| Фаза | Работы |
|---|---|
| 2 | B1–B8, P3; фабрика подсказок с `Exclusivity`; блокировка сессий как чистый модуль с тестами |
| 3 | Карта: стеллажи с «фейсингами» товаров и разной высотой, оформление каждого отдела, история (заметки, следы), выровненное освещение рядов, служебные зоны |
| 4 | Монстр: новый силуэт; состояния IDLE и RECOVER; тепловая карта зон; экстраполяция следа; засада; подозрительные укрытия; анимации всех 9 состояний, фокус головы на звуке |
| 5 | Сдача товаров на кассе со сканированием (шум!), вес тележки, задержка дыхания и лимит пряток, записки (история), новые товары и формы, задачи-цели |
| 6 | Аудио: группы Music/SFX/Ambient/Monster/UI, зональный фон, субтитры с направлением |
| 7 | UI: трекер цели, новый список покупок с отделами и анимациями, настройки по категориям, экран записок |
| 8 | 5 визуальных состояний освещения с плавными переходами |
| 9–10 | Сеть, очистка, P1–P4 |
| 11 | Новые тесты, полный прогон |
