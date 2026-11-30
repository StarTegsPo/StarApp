--!strict
-- Locale: English is the source language of the game; this module holds the
-- Russian translation and turns any English UI string into Russian.
--   Exact    - whole strings
--   Formats  - string.format templates as written in the code (%d / %s ...);
--              they are compiled into patterns, RU uses %1..%n for the values
--   Patterns - Lua patterns for messages glued together with player names
-- Values captured from a pattern are translated too (product names, zones...).
-- Pure module: unit-tested in tests/run.luau.

local Locale = {}

Locale.Languages = { "auto", "en", "ru" }
Locale.LanguageNames = { auto = "Auto", en = "English", ru = "Русский" }

Locale.Exact = {
	["  ·  clocked out"] = "  ·  ушёл со смены",
	[" (saved)"] = " (сохранено)",
	[" (saving delayed - will retry automatically)"] = " (сохранение отложено — повторим автоматически)",
	[" (this session is not being saved)"] = " (эта сессия не сохраняется)",
	[" DAYS"] = " СМЕН",
	[" ON"] = " ВКЛ",
	["'s Shift"] = " — смена",
	["( ^ ‿ ^ )\n\nHI! I'M\nSHELBY\n\nSHOP LATE,\nSHOP QUIET"] = "( ^ ‿ ^ )\n\nПРИВЕТ!\nЯ ШЕЛБИ\n\nПОКУПАЙ\nТИХО",
	["+15% of the hiding spots are usable."] = "+15% укрытий доступны.",
	["+2 batteries hidden in the store each shift."] = "+2 батарейки в магазине каждую смену.",
	["...and remember: a good associate is QUIET, HELPFUL and ALWAYS ON THE CLOCK. A good associate never leaves before the shift is done. Say it with me: I'm here to help. I'm here to help. I'm here to--"] = "...и помните: хороший сотрудник ТИХИЙ, ОТЗЫВЧИВЫЙ и ВСЕГДА НА СМЕНЕ. Хороший сотрудник никогда не уходит раньше конца смены. Повторяйте за мной: я здесь, чтобы помочь. Я здесь, чтобы помочь. Я здесь, чтобы...",
	["...for working the night shift. Please stay quiet."] = "...за работу в ночную смену. Пожалуйста, соблюдайте тишину.",
	["...right?"] = "...правда?",
	["02:14 - something tall in aisle 8, facing the shelf. 02:15 - it tilts its head. Toward the break room. Toward ME. I didn't make a sound. Did I?"] = "02:14 — что-то высокое в 8-м ряду, стоит лицом к полке. 02:15 — наклоняет голову. В сторону комнаты отдыха. В МОЮ сторону. Я не издал ни звука. Ведь так?",
	["25¢ RIDE"] = "КАТАНИЕ 25¢",
	["<b>[C]</b> sneak   <b>[Shift]</b> run   <b>[F]</b> flashlight"] = "<b>[C]</b> красться   <b>[Shift]</b> бег   <b>[F]</b> фонарик",
	["<b>[P]</b> settings"] = "<b>[P]</b> настройки",
	["<b>[Q]</b> let go of the cart  ·  don't crash it - it's LOUD"] = "<b>[Q]</b> отпустить тележку  ·  не врезайтесь — это ГРОМКО",
	["<b>[Q]</b> take your cart back"] = "<b>[Q]</b> взять тележку обратно",
	["<b>[Space]</b> hold breath  ·  <b>[E]</b> leave hiding spot"] = "<b>[Space]</b> задержать дыхание  ·  <b>[E]</b> выйти из укрытия",
	["<font color=\"#CD2D30\">DEAD</font>"] = "<font color=\"#CD2D30\">МЁРТВ</font>",
	["???"] = "???",
	["A CO-OP HORROR SHIFT  ·  1-4 PLAYERS"] = "КООПЕРАТИВНЫЙ ХОРРОР  ·  1–4 ИГРОКА",
	["A secret achievement."] = "Секретное достижение.",
	["ACCESSIBILITY"] = "СПЕЦ. ВОЗМОЖНОСТИ",
	["ACHIEVEMENTS"] = "ДОСТИЖЕНИЯ",
	["ADMIN"] = "АДМИН",
	["ADMIN PANEL"] = "АДМИН-ПАНЕЛЬ",
	["ALARM"] = "СИГНАЛИЗАЦИЯ",
	["ALERT"] = "ТРЕВОГА",
	["ALL DAYS SURVIVED"] = "ВСЕ СМЕНЫ ПРОЙДЕНЫ",
	["AMOUNT"] = "КОЛИЧЕСТВО",
	["ARCHIVE"] = "АРХИВ",
	["ARCHIVIST"] = "АРХИВАРИУС",
	["ATTACK"] = "АТАКА",
	["AUDIO"] = "ЗВУК",
	["Alarm blaring"] = "Воет сигнализация",
	["All sounds are Roblox built-in client sounds, reshaped with pitch, reverb and distortion effects. Plug your own uploaded audio into AudioConfig."] = "Все звуки — встроенные звуки клиента Roblox, переработанные эффектами высоты, реверберации и искажения. Свои загруженные звуки подключаются в AudioConfig.",
	["Already in this room"] = "Вы уже в этой комнате",
	["Already starting"] = "Уже запускается",
	["Ambience volume"] = "Громкость окружения",
	["An original co-op horror experience built entirely with Luau and Roblox primitives."] = "Оригинальный кооперативный хоррор, полностью собранный на Luau из примитивов Roblox.",
	["Another crew is on shift in this server. You will start automatically when the store is free."] = "На этом сервере уже идёт смена другой команды. Вы начнёте автоматически, когда магазин освободится.",
	["Another crew is on shift. You're next in line."] = "Сейчас работает другая команда. Вы следующие.",
	["Apples"] = "Яблоки",
	["Associates are reminded that lockers are for PERSONAL BELONGINGS. Do not hide in the lockers. Do not hold your breath in the lockers. It checks the lockers."] = "Напоминаем сотрудникам: шкафчики — для ЛИЧНЫХ ВЕЩЕЙ. Не прячьтесь в шкафчиках. Не задерживайте дыхание в шкафчиках. Оно проверяет шкафчики.",
	["Associates, please return carts to the corral. Quietly."] = "Сотрудники, верните тележки на место. Тихо.",
	["Atmospheric effects (dust, steam, fog)"] = "Атмосферные эффекты (пыль, пар, туман)",
	["Attention night crew: the stockroom is off limits after midnight. Thank you."] = "Внимание, ночная смена: после полуночи вход на склад запрещён. Спасибо.",
	["Auto"] = "Авто",
	["Awake when it is."] = "Не спит, когда не спит оно.",
	["BACK"] = "НАЗАД",
	["BACK ROOMS"] = "ПОДСОБКИ",
	["BADGES"] = "ЗНАЧКИ",
	["BAKERY"] = "ВЫПЕЧКА",
	["BEVERAGES"] = "НАПИТКИ",
	["BONUS TASK: a checkout scanner jammed and is beeping - fix it!"] = "ДОП. ЗАДАНИЕ: сканер на кассе заклинило и он пищит — почините!",
	["BREATH"] = "ДЫХАНИЕ",
	["Back to your crew..."] = "Возвращаемся к команде...",
	["Bad request"] = "Неверный запрос",
	["Baguette"] = "Багет",
	["Bakery"] = "Выпечка",
	["Bananas"] = "Бананы",
	["Battery"] = "Батарейка",
	["Be the first to survive the night."] = "Станьте первыми, кто переживёт ночь.",
	["Beans"] = "Фасоль",
	["Bread"] = "Хлеб",
	["Breaker room warning"] = "Предупреждение в электрощитовой",
	["Butter"] = "Сливочное масло",
	["Buy"] = "Купить",
	["Buy and equip classes in the SHOP (main menu)."] = "Классы покупаются и надеваются в МАГАЗИНЕ (главное меню).",
	["CALM"] = "СПОКОЙНО",
	["CAMERA"] = "КАМЕРА",
	["CANCEL"] = "ОТМЕНА",
	["CANNED GOODS"] = "КОНСЕРВЫ",
	["CART"] = "ТЕЛЕЖКА",
	["CARTS"] = "ТЕЛЕЖКИ",
	["CAUGHT"] = "ПОЙМАН",
	["CAUTION\nWET FLOOR"] = "ОСТОРОЖНО\nМОКРЫЙ ПОЛ",
	["CEREAL & GRAINS"] = "КРУПЫ И ХЛОПЬЯ",
	["CHAPTER 1 · THE NIGHT MARKET"] = "ГЛАВА 1 · НОЧНОЙ МАРКЕТ",
	["CHASE"] = "ПОГОНЯ",
	["CHECKOUTS"] = "КАССЫ",
	["CLASSES"] = "КЛАССЫ",
	["CLOCK OUT"] = "УЙТИ СО СМЕНЫ",
	["CLOCKED IN"] = "НА СМЕНЕ",
	["CLOCKED OUT"] = "СМЕНА ЗАКОНЧЕНА",
	["CLOCKING IN"] = "ВЫХОД НА СМЕНУ",
	["CLOSE"] = "ЗАКРЫТЬ",
	["CODES"] = "КОДЫ",
	["COLD DRINKS"] = "ХОЛОДНЫЕ НАПИТКИ",
	["COLD STORAGE"] = "ХОЛОДИЛЬНИКИ",
	["CONTROLS"] = "УПРАВЛЕНИЕ",
	["CONTROLS (MOBILE)"] = "УПРАВЛЕНИЕ (ТЕЛЕФОН)",
	["CONTROLS (PC)"] = "УПРАВЛЕНИЕ (ПК)",
	["COURIER"] = "КУРЬЕР",
	["CRASH! That was loud - it heard you."] = "БАХ! Это было громко — оно вас услышало.",
	["CREATE PRIVATE"] = "СОЗДАТЬ ЗАКРЫТУЮ",
	["CREATE PUBLIC"] = "СОЗДАТЬ ОТКРЫТУЮ",
	["CREDITS"] = "АВТОРЫ",
	["CREW"] = "КОМАНДА",
	["CUSTOMER SERVICE"] = "СТОЛ ПОКУПАТЕЛЯ",
	["Camera effects (shake, FOV pulse)"] = "Эффекты камеры (тряска, пульс поля зрения)",
	["Can silence store alarms"] = "Может отключать сигнализацию",
	["Canned"] = "Консервы",
	["Canned Beans"] = "Консервированная фасоль",
	["Cannot change difficulty"] = "Нельзя изменить сложность",
	["Cannot change mode"] = "Нельзя изменить режим",
	["Cannot change now"] = "Сейчас нельзя изменить",
	["Cannot change ready state"] = "Нельзя изменить готовность",
	["Cannot start"] = "Нельзя начать",
	["Carries 5 items by hand; pushes carts 15% faster with a 40% quieter squeak."] = "Носит в руках 5 предметов; катит тележку на 15% быстрее и на 40% тише.",
	["Cart Pilot"] = "Пилот тележки",
	["Cart squeak -25%. Carts become a real option during the hunt."] = "Скрип тележек −25%. С тележкой можно работать даже во время охоты.",
	["Cart squeak is 40% quieter"] = "Скрип тележки на 40% тише",
	["Caught by The Stocker"] = "Пойман Грузчиком",
	["Cereal"] = "Хлопья",
	["Checking..."] = "Проверка...",
	["Checkout"] = "Касса",
	["Cheese"] = "Сыр",
	["Chips"] = "Чипсы",
	["Chocolate"] = "Шоколад",
	["Classes give advantages only. Cosmetics never change gameplay."] = "Классы дают только преимущества. Косметика не влияет на геймплей.",
	["Clicking nearby"] = "Щелчки рядом",
	["Close"] = "Закрыть",
	["Code has no reward"] = "У кода нет награды",
	["Codes are case-insensitive. Each code works once per player."] = "Регистр не важен. Каждый код работает один раз на игрока.",
	["Coffee"] = "Кофе",
	["Cola"] = "Кола",
	["Cola 2L"] = "Кола 2 л",
	["Cold LED"] = "Холодный LED",
	["Collect 10 products"] = "Соберите 10 товаров",
	["Collect 100 products."] = "Соберите 100 товаров.",
	["Collect 25 products"] = "Соберите 25 товаров",
	["Collect 500 products."] = "Соберите 500 товаров.",
	["Congratulations on joining the NIGHT SHIFT MARKET family! Night associates restock the floor between 11 PM and 6 AM. Please work quietly: our neighbours have complained about noise. Thank you for being here to help!"] = "Поздравляем со вступлением в семью NIGHT SHIFT MARKET! Ночные сотрудники выкладывают товар с 23:00 до 6:00. Пожалуйста, работайте тихо: соседи жалуются на шум. Спасибо, что вы здесь, чтобы помогать!",
	["Cookies"] = "Печенье",
	["Corporate"] = "Головной офис",
	["Cosmetics never change gameplay."] = "Косметика не влияет на геймплей.",
	["Could not create room"] = "Не удалось создать комнату",
	["Could not join"] = "Не удалось войти",
	["Could not join the shift."] = "Не удалось присоединиться к смене.",
	["Could not start the shift."] = "Не удалось начать смену.",
	["Crash in the warehouse"] = "Грохот на складе",
	["Creature volume"] = "Громкость существа",
	["Credits"] = "Авторы",
	["Crisp, blue-white light."] = "Чёткий бело-голубой свет.",
	["Customer service"] = "Стол покупателя",
	["Customer service is closed. Please do not knock."] = "Стол покупателя закрыт. Пожалуйста, не стучите.",
	["DAIRY"] = "МОЛОЧНЫЕ ПРОДУКТЫ",
	["DANGER\nHIGH VOLTAGE"] = "ОПАСНО\nВЫСОКОЕ НАПРЯЖЕНИЕ",
	["DAY 1 / 5"] = "СМЕНА 1 / 5",
	["DAYS"] = "СМЕНЫ",
	["DAYS CLEARED"] = "ПРОЙДЕНО СМЕН",
	["DEAD"] = "МЁРТВ",
	["DESIGN & CODE"] = "ДИЗАЙН И КОД",
	["DETAILS"] = "ПОДРОБНЕЕ",
	["DIFFICULTY"] = "СЛОЖНОСТЬ",
	["DON'T. MOVE."] = "НЕ. ДВИГАЙТЕСЬ.",
	["DONE"] = "ГОТОВО",
	["Dairy"] = "Молочное",
	["Dale R."] = "Дейл Р.",
	["Dale's notebook (torn page)"] = "Блокнот Дейла (вырванная страница)",
	["Darkroom Red"] = "Красный фотолаб",
	["Distracted: own footsteps are 15% louder."] = "Рассеянный: собственные шаги на 15% громче.",
	["Door"] = "Дверь",
	["Drinks"] = "Напитки",
	["EASY"] = "ЛЕГКО",
	["EMPLOYEES ONLY"] = "ТОЛЬКО ДЛЯ СОТРУДНИКОВ",
	["EMPLOYEE\nOF THE MONTH\n\n(position\nvacant)"] = "СОТРУДНИК\nМЕСЯЦА\n\n(вакансия\nоткрыта)",
	["ENDLESS NIGHT · 5 SHIFTS"] = "БЕСКОНЕЧНАЯ НОЧЬ · 5 СМЕН",
	["ENTER CODE"] = "ВВЕДИТЕ КОД",
	["EQUIP"] = "НАДЕТЬ",
	["EQUIPPED"] = "НАДЕТО",
	["ESCAPE"] = "ЭВАКУАЦИЯ",
	["EVERYONE IS HERE · HOLD POSITION..."] = "ВСЕ НА МЕСТЕ · ДЕРЖИТЕСЬ...",
	["EXIT"] = "ВЫХОД",
	["Each shift needs more products, the creature gets faster and its hearing sharper. It is faster than you walking - only running gets you away. When the lights go out, it hunts."] = "С каждой сменой товаров нужно больше, существо быстрее, а слух у него острее. Оно быстрее вас при ходьбе — уйти можно только бегом. Когда гаснет свет, начинается охота.",
	["Eat"] = "Съесть",
	["Eat 10 bags of spicy chips."] = "Съешьте 10 пачек острых чипсов.",
	["Eat spicy chips"] = "Съешьте острые чипсы",
	["Effective immediately: no radios, no running, no slamming freezer lids. Carts must be pushed SLOWLY. I don't care how it sounds, just follow the policy. Anyone caught making noise after 1 AM will be written up. Or worse."] = "С сегодняшнего дня: никаких радио, никакого бега, не хлопать крышками морозильников. Тележки катать МЕДЛЕННО. Мне всё равно, как это звучит, просто соблюдайте правила. Кто будет шуметь после часа ночи, получит выговор. Или хуже.",
	["Eggs"] = "Яйца",
	["Eggs (12)"] = "Яйца (12 шт.)",
	["English"] = "English",
	["Enter a valid code"] = "Введите корректный код",
	["Enter an amount."] = "Введите количество.",
	["Every few seconds: what the creature is doing, where and how far"] = "Каждые несколько секунд: что делает существо, где и как далеко",
	["Every shift you start with a cart (it holds 5 products). Find the products on the list - they are outlined and marked - and scan them at the checkout by the exit. When the list is complete, the whole crew gathers in the SAFE ZONE by the exit."] = "Каждую смену вы начинаете с тележкой (в неё помещается 5 товаров). Найдите товары из списка — они подсвечены и отмечены — и пробейте их на кассе у выхода. Когда список выполнен, вся команда собирается в БЕЗОПАСНОЙ ЗОНЕ у выхода.",
	["Everyone must be ready"] = "Все должны быть готовы",
	["Everyone to the EXIT by the entrance."] = "Все к ВЫХОДУ у входа.",
	["Everyone to the SAFE ZONE by the exit"] = "Все в БЕЗОПАСНУЮ ЗОНУ у выхода",
	["Everyone to the SAFE ZONE by the exit."] = "Все в БЕЗОПАСНУЮ ЗОНУ у выхода.",
	["Everyone's footsteps are 10% quieter."] = "Шаги всей команды на 10% тише.",
	["FIND A SHIFT"] = "НАЙТИ СМЕНУ",
	["FIRE"] = "ОГНЕТУШИТЕЛЬ",
	["FISH WEEK!"] = "НЕДЕЛЯ РЫБЫ!",
	["FLASHLIGHT BEAMS"] = "ЛУЧИ ФОНАРИКА",
	["FREE  ·  no drawbacks"] = "БЕСПЛАТНО  ·  без минусов",
	["FRENZY"] = "ЯРОСТЬ",
	["FRESH BATTERIES"] = "СВЕЖИЕ БАТАРЕЙКИ",
	["FRESH PRODUCE"] = "ОВОЩИ И ФРУКТЫ",
	["FRESH TODAY\napples · bananas\n(please don't\nleave at night)"] = "СВЕЖЕЕ\nяблоки · бананы\n(пожалуйста, не\nуходите ночью)",
	["FROZEN FOODS"] = "ЗАМОРОЖЕННЫЕ ПРОДУКТЫ",
	["FULL"] = "ЗАНЯТО",
	["Facilities"] = "Техслужба",
	["Fewer products, a slower monster that is hard of hearing."] = "Меньше товаров, монстр медленнее и хуже слышит.",
	["Field of view"] = "Поле зрения",
	["Find a shift"] = "Найти смену",
	["Find all 12 notes."] = "Найдите все 12 записок.",
	["Find the main breaker in the ELECTRICAL room"] = "Найдите главный рубильник в ЭЛЕКТРОЩИТОВОЙ",
	["Find the products on your list and load them into a cart"] = "Найдите товары из списка и положите их в тележку",
	["Finds the products."] = "Находит товары.",
	["Fits any plan."] = "Подходит под любой план.",
	["Fix scanner"] = "Починить сканер",
	["Flashlight"] = "Фонарик",
	["Flashlight battery is dead. Find batteries!"] = "Фонарик разрядился. Найдите батарейки!",
	["Flashlight battery lasts 10% longer"] = "Батарейка фонарика держит на 10% дольше",
	["Flashlight battery lasts 15% longer"] = "Батарейка фонарика держит на 15% дольше",
	["Footsteps"] = "Шаги",
	["For those who like it grim."] = "Для любителей мрака.",
	["Free - every new crew member has it"] = "Бесплатно — есть у каждого новичка",
	["Freezer B door seal damaged from the INSIDE. Claw-like marks on the lining. Technician refused to finish the job. Please advise. Also: who keeps unplugging the stockroom radio?"] = "Уплотнитель двери морозильника B повреждён ИЗНУТРИ. На обшивке следы, похожие на когти. Техник отказался заканчивать работу. Прошу указаний. И ещё: кто постоянно выдёргивает радио на складе из розетки?",
	["Fries"] = "Картошка фри",
	["Frozen"] = "Заморозка",
	["Frozen Fries"] = "Замороженная картошка фри",
	["Frozen Pizza"] = "Замороженная пицца",
	["GAMEPLAY"] = "ИГРА",
	["GET OUT"] = "УХОДИТЕ",
	["GHOST"] = "ПРИЗРАК",
	["GIVE"] = "ВЫДАТЬ",
	["GRAPHICS"] = "ГРАФИКА",
	["Game design, systems, AI, UI and level generation: the NIGHT SHIFT team."] = "Геймдизайн, системы, ИИ, интерфейс и генерация уровня: команда NIGHT SHIFT.",
	["Get caught 20 times."] = "Попадитесь 20 раз.",
	["Gets a report of what the creature is doing and roughly where, every few seconds, and can warn the team."] = "Каждые несколько секунд узнаёт, что делает существо и примерно где оно, и может предупредить команду.",
	["Gets a report of what the creature is doing and roughly where, every few seconds, and has quieter footsteps."] = "Каждые несколько секунд узнаёт, что делает существо и примерно где оно, и ходит тише.",
	["Give or take Night Tokens. Players in this server."] = "Выдать или забрать ночные жетоны. Игроки на этом сервере.",
	["Glass and cans are loud. Carts squeak."] = "Стекло и банки громкие. Тележки скрипят.",
	["Grab"] = "Взять",
	["Grab your cart (E) - products go straight into it."] = "Возьмите тележку (E) — товары сразу попадают в неё.",
	["Grains"] = "Крупы",
	["HARD"] = "СЛОЖНО",
	["HI! I'M HERE TO HELP"] = "ПРИВЕТ! Я ЗДЕСЬ, ЧТОБЫ ПОМОЧЬ",
	["HOLDING YOUR BREATH..."] = "ВЫ ЗАДЕРЖАЛИ ДЫХАНИЕ...",
	["HOST"] = "ХОСТ",
	["HOUSEHOLD"] = "ХОЗТОВАРЫ",
	["HOW TO PLAY"] = "КАК ИГРАТЬ",
	["HUNT"] = "ОХОТА",
	["HUNTED"] = "ПОГОНЯ",
	["Hale's resignation (unsent)"] = "Заявление Хейла об уходе (не отправлено)",
	["Head bob"] = "Покачивание камеры",
	["Heading to the store..."] = "Едем в магазин...",
	["Heavy footsteps"] = "Тяжёлые шаги",
	["Heavy toolbelt: can carry only 2 items by hand."] = "Тяжёлый пояс с инструментами: в руках только 2 предмета.",
	["Here To Help"] = "Всегда помогу",
	["Hide"] = "Спрятаться",
	["Hide 25 times."] = "Спрячьтесь 25 раз.",
	["Hide from it 3 times"] = "Спрячьтесь от него 3 раза",
	["Hide in lockers - but not when it is close."] = "Прячьтесь в шкафчиках — но не когда оно рядом.",
	["Hiding spot"] = "Укрытие",
	["High"] = "Высокое",
	["Hold"] = "Зажать",
	["Hold CTRL/C to sneak. Shift = run (loud!)."] = "CTRL/C — красться. Shift — бег (громко!).",
	["Household"] = "Хозтовары",
	["I wrote the noise policy for a reason. Corporate says to keep the store open 24/7. They say it is harmless if the quota is met. They say it only wants the shelves stocked. They never stayed until morning."] = "Я не просто так написал правила тишины. Начальство велит держать магазин открытым круглосуточно. Говорят, оно безобидно, если план выполнен. Говорят, ему нужны только полные полки. Они ни разу не оставались до утра.",
	["IDLE"] = "ПОКОЙ",
	["IN QUEUE"] = "В ОЧЕРЕДИ",
	["INTERFACE"] = "ИНТЕРФЕЙС",
	["INVENTORY"] = "ИНВЕНТАРЬ",
	["INVENTORY MANAGER"] = "ЗАВСКЛАДОМ",
	["INVESTIGATE"] = "ПРОВЕРЯЕТ",
	["IT FOUND YOU"] = "ОНО ВАС НАШЛО",
	["IT HEARD YOU"] = "ОНО ВАС УСЛЫШАЛО",
	["IT IS BLIND. IT HEARS EVERYTHING."] = "ОНО СЛЕПОЕ. ОНО СЛЫШИТ ВСЁ.",
	["IT IS ENRAGED"] = "ОНО В ЯРОСТИ",
	["IT'S CLOSE"] = "ОНО РЯДОМ",
	["IT'S CLOSE - HOLD THE BREATH BUTTON"] = "ОНО РЯДОМ — ДЕРЖИТЕ КНОПКУ ДЫХАНИЯ",
	["IT'S CLOSE - HOLD [SPACE] TO HOLD YOUR BREATH"] = "ОНО РЯДОМ — ДЕРЖИТЕ [ПРОБЕЛ], ЧТОБЫ ЗАДЕРЖАТЬ ДЫХАНИЕ",
	["IT'S NOT PERSONAL"] = "НИЧЕГО ЛИЧНОГО",
	["ITEM SCANNED"] = "ТОВАР ПРОБИТ",
	["Ice Cream"] = "Мороженое",
	["IceCream"] = "Мороженое",
	["If you hear clicking, STOP. Don't run. It can't see you. It only knows where you WERE."] = "Слышишь щелчки — ЗАМРИ. Не беги. Оно тебя не видит. Оно знает только, где ты БЫЛ.",
	["Intel"] = "Сводка",
	["Intercom"] = "Громкая связь",
	["Invalid code"] = "Неверный код",
	["Inventory log - aisle 8"] = "Журнал учёта — ряд 8",
	["It hunts by sound. Move carefully. Hide when it's close."] = "Оно охотится на звук. Двигайтесь осторожно. Прячьтесь, когда оно рядом.",
	["It sounds restless"] = "Оно беспокоится",
	["It used to work here. I'm sure of it. It wears the apron. It stocks the shelves the way they taught us in training. It just never stopped working the night shift."] = "Оно раньше здесь работало. Я уверен. Оно носит фартук. Оно раскладывает товар так, как нас учили на тренинге. Просто оно так и не закончило свою ночную смену.",
	["Item: 1 employee name tag, 'HI! I'M HERE TO HELP'. Found: hanging from the ceiling in the warehouse, bay 3. No name on the back. It was warm."] = "Предмет: 1 бейдж сотрудника «ПРИВЕТ! Я ЗДЕСЬ, ЧТОБЫ ПОМОЧЬ». Найден: висел под потолком склада, секция 3. Имени на обороте нет. Он был тёплым.",
	["JOIN"] = "ВОЙТИ",
	["JOIN BY CODE"] = "ВОЙТИ ПО КОДУ",
	["Jammed checkout"] = "Заклинившая касса",
	["Join"] = "Войти",
	["Joining the crew on shift..."] = "Присоединяемся к команде на смене...",
	["Juice"] = "Сок",
	["Jumpscare on death"] = "Скример при смерти",
	["Just your rank."] = "Только ваш ранг.",
	["Keeps the store running."] = "Держит магазин в рабочем состоянии.",
	["Knocking"] = "Стук",
	["LANE CLOSED"] = "КАССА ЗАКРЫТА",
	["LANGUAGE"] = "ЯЗЫК",
	["LEAVE"] = "ВЫЙТИ",
	["LEAVE GAME"] = "ПОКИНУТЬ ИГРУ",
	["LEAVE SHIFT"] = "ПОКИНУТЬ СМЕНУ",
	["LIGHT"] = "СВЕТ",
	["LIGHT 100%"] = "СВЕТ 100%",
	["LIGHTS ON"] = "ДА БУДЕТ СВЕТ",
	["LIGHTS OUT"] = "СВЕТ ПОГАС",
	["LIST COMPLETE"] = "СПИСОК ВЫПОЛНЕН",
	["LIST COMPLETE - EVERYONE back to the EXIT by the entrance!"] = "СПИСОК ВЫПОЛНЕН — ВСЕ к ВЫХОДУ у входа!",
	["LIST COMPLETE · EVERYONE TO THE SAFE ZONE BY THE EXIT"] = "СПИСОК ВЫПОЛНЕН · ВСЕ В БЕЗОПАСНУЮ ЗОНУ У ВЫХОДА",
	["LISTENING"] = "СЛУШАЕТ",
	["LIVES"] = "ЖИЗНИ",
	["LIVES LOST"] = "ПОТЕРЯНО ЖИЗНЕЙ",
	["Language"] = "Язык",
	["Leave the shift? Your crew will continue without you."] = "Покинуть смену? Команда продолжит без вас.",
	["Leave your current room first"] = "Сначала выйдите из текущей комнаты",
	["Light on their feet but out of breath fast: sprinting costs 25% more."] = "Лёгок на ногу, но быстро выдыхается: спринт тратит на 25% больше.",
	["List done? Everyone to the SAFE ZONE by the exit."] = "Список готов? Все в БЕЗОПАСНУЮ ЗОНУ у выхода.",
	["Load items"] = "Загрузить товары",
	["Loading profile..."] = "Загрузка профиля...",
	["Lost & found tag"] = "Бирка бюро находок",
	["Low"] = "Низкое",
	["Low: no shadows, particles or bloom, fewer lights and ambience sources - for phones and weak PCs."] = "Низкое: без теней, частиц и свечения, меньше источников света и звука — для телефонов и слабых ПК.",
	["MAIN BREAKER"] = "ГЛАВНЫЙ РУБИЛЬНИК",
	["MEAT  &  DELI"] = "МЯСО  И  ДЕЛИКАТЕСЫ",
	["MEAT & DELI"] = "МЯСО И ДЕЛИКАТЕСЫ",
	["MENU"] = "МЕНЮ",
	["MISSING\nDALE R.\nnight stocker\nlast seen\nat work"] = "РАЗЫСКИВАЕТСЯ\nДЕЙЛ Р.\nночной грузчик\nв последний раз\nвидели на работе",
	["Main breaker"] = "Главный рубильник",
	["Maintenance request #4471"] = "Заявка в техслужбу №4471",
	["Management thanks you for your silence."] = "Администрация благодарит вас за тишину.",
	["Master volume"] = "Общая громкость",
	["Meat"] = "Мясо",
	["Medium"] = "Среднее",
	["Memo: lockers"] = "Служебная записка: шкафчики",
	["Memo: noise policy"] = "Служебная записка: правила тишины",
	["Military surplus."] = "Армейские излишки.",
	["Milk"] = "Молоко",
	["Milk Jug"] = "Молоко",
	["More products, a faster monster with razor-sharp hearing. No healing."] = "Больше товаров, монстр быстрее и слышит всё. Без восстановления жизней.",
	["Mouse sensitivity"] = "Чувствительность мыши",
	["Moves 15% faster with the cart"] = "С тележкой на 15% быстрее",
	["Moves the goods."] = "Перевозит товары.",
	["Music"] = "Музыка",
	["Music volume"] = "Громкость музыки",
	["NEW NOTE"] = "НОВАЯ ЗАПИСКА",
	["NEW NOTE ADDED TO THE ARCHIVE"] = "НОВАЯ ЗАПИСКА В АРХИВЕ",
	["NIGHT CREW"] = "НОЧНАЯ СМЕНА",
	["NIGHT SHIFT"] = "НОЧНАЯ СМЕНА",
	["NIGHT SHIFT MARKET · FRESH 24/7"] = "NIGHT SHIFT MARKET · СВЕЖЕЕ 24/7",
	["NIGHT SHIFT MARKET · OPEN 24/7"] = "NIGHT SHIFT MARKET · КРУГЛОСУТОЧНО",
	["NIGHT VETERAN"] = "НОЧНОЙ ВЕТЕРАН",
	["NIGHTMARE"] = "КОШМАР",
	["NO POWER"] = "НЕТ ПИТАНИЯ",
	["NOISE"] = "ШУМ",
	["NORMAL"] = "НОРМАЛЬНО",
	["NOT READY"] = "НЕ ГОТОВ",
	["NOW HIRING · NIGHT CREW · ASK INSIDE"] = "ТРЕБУЮТСЯ · НОЧНАЯ СМЕНА · СПРАШИВАЙТЕ ВНУТРИ",
	["Needed products outlined through shelves (also on Nightmare)"] = "Контуры нужных товаров сквозь полки (и на «Кошмаре»)",
	["Night Crew"] = "Ночная смена",
	["Night Manager"] = "Ночной управляющий",
	["Night Owl"] = "Сова",
	["Night Tester"] = "Ночной тестер",
	["Night Vision"] = "Ночное видение",
	["Night crew, remember: lockers are for personal belongings only."] = "Ночная смена, помните: шкафчики — только для личных вещей.",
	["Night security"] = "Ночная охрана",
	["No answer from the server. Try again."] = "Сервер не отвечает. Попробуйте ещё раз.",
	["No badge"] = "Без значка",
	["No open shifts. Create one or press QUICK PLAY."] = "Открытых смен нет. Создайте свою или нажмите БЫСТРАЯ ИГРА.",
	["No shifts recorded yet."] = "Смен пока не было.",
	["No special tools or information."] = "Без особых инструментов и сведений.",
	["Not enough players"] = "Недостаточно игроков",
	["Not enough tokens"] = "Недостаточно жетонов",
	["Not in a room"] = "Вы не в комнате",
	["Not yet - the door is still swinging."] = "Пока нельзя — дверь ещё качается.",
	["Nothing here yet - buy it in the SHOP."] = "Здесь пока пусто — купите в МАГАЗИНЕ.",
	["Nothing to scan. Bring products (or push a cart into the lane)."] = "Нечего пробивать. Принесите товары (или вкатите тележку в кассу).",
	["OBSERVER"] = "НАБЛЮДАТЕЛЬ",
	["OFF"] = "ВЫКЛ",
	["OILED WHEELS"] = "СМАЗАННЫЕ КОЛЁСА",
	["ON"] = "ВКЛ",
	["OPEN SHIFTS"] = "ОТКРЫТЫЕ СМЕНЫ",
	["OUT OF ORDER\n- don't use after 1am"] = "НЕ РАБОТАЕТ\n— не пользоваться после 1:00",
	["Objective"] = "Задача",
	["Only a Technician knows how to silence the alarm."] = "Отключить сигнализацию умеет только Техник.",
	["Only the host can change difficulty"] = "Сложность меняет только хост",
	["Only the host can change the mode"] = "Режим меняет только хост",
	["Only the host can start"] = "Начать может только хост",
	["Open"] = "Открыта",
	["Orange Juice"] = "Апельсиновый сок",
	["OrangeJuice"] = "Апельсиновый сок",
	["Oranges"] = "Апельсины",
	["Outline all needed products"] = "Подсвечивать все нужные товары",
	["Own footsteps are 10% quieter"] = "Собственные шаги на 10% тише",
	["PATROL"] = "ПАТРУЛЬ",
	["PAUSED"] = "ПАУЗА",
	["PLAY"] = "ИГРАТЬ",
	["POWER FAILURE"] = "ОТКЛЮЧЕНИЕ ПИТАНИЯ",
	["POWER FAILURE - the main breaker is in the ELECTRICAL room (staff wing)"] = "ОТКЛЮЧЕНИЕ ПИТАНИЯ — главный рубильник в ЭЛЕКТРОЩИТОВОЙ (служебное крыло)",
	["POWER ON"] = "ПИТАНИЕ ЕСТЬ",
	["POWER OUT"] = "НЕТ ПИТАНИЯ",
	["POWER RESTORED"] = "ПИТАНИЕ ВОССТАНОВЛЕНО",
	["PREPARE"] = "ПОДГОТОВКА",
	["PRODUCT"] = "ТОВАР",
	["PRODUCTS"] = "ТОВАРЫ",
	["PROMO CODES"] = "ПРОМОКОДЫ",
	["PROMO ONLY"] = "ТОЛЬКО ПО КОДУ",
	["PUMPKINS 2 FOR 1"] = "ТЫКВЫ 2 ПО ЦЕНЕ 1",
	["Parking-lot orange."] = "Оранжевый, как на парковке.",
	["Pick a player first."] = "Сначала выберите игрока.",
	["Pizza"] = "Пицца",
	["Play 2 shifts"] = "Сыграйте 2 смены",
	["Play 25 shifts."] = "Сыграйте 25 смен.",
	["Play your first shift."] = "Сыграйте первую смену.",
	["Please wait..."] = "Подождите...",
	["Pop"] = "Газировка",
	["Press READY when you're set."] = "Нажмите ГОТОВ, когда будете готовы.",
	["Private"] = "Закрытая",
	["Produce"] = "Овощи и фрукты",
	["Product markers are visible 50% farther."] = "Метки товаров видны на 50% дальше.",
	["Product markers visible twice as far on Nightmare"] = "На «Кошмаре» метки товаров видны вдвое дальше",
	["Products count once scanned in a checkout lane"] = "Товар засчитывается, только когда пробит на кассе",
	["Products you take go straight into your cart. Release it with Q, grab it again with E. A cart that crashes into anything is the LOUDEST sound in the store - it will come running."] = "Взятые товары сразу попадают в вашу тележку. Отпустить тележку — Q, снова взять — E. Удар тележки обо что угодно — САМЫЙ ГРОМКИЙ звук в магазине: оно прибежит.",
	["Products you take go straight into your cart. You never let go of it (after hiding, Q takes it back). A cart that crashes into anything is the LOUDEST sound in the store - it will come running."] = "Взятые товары сразу попадают в вашу тележку. Вы её не отпускаете (после укрытия Q возвращает её в руки). Удар тележки обо что угодно — САМЫЙ ГРОМКИЙ звук в магазине: оно прибежит.",
	["Profile unavailable"] = "Профиль недоступен",
	["Promo-code exclusive."] = "Только по промокоду.",
	["Public"] = "Открытая",
	["Push"] = "Взять",
	["Push the cart into a CHECKOUT LANE to scan the products"] = "Вкатите тележку в КАССОВУЮ ЗОНУ, чтобы пробить товары",
	["Pushes the cart 15% faster with a 40% quieter squeak and catches their breath 20% faster."] = "Катит тележку на 15% быстрее, скрип на 40% тише, выносливость восстанавливается на 20% быстрее.",
	["QUALITY"] = "КАЧЕСТВО",
	["QUICK PLAY"] = "БЫСТРАЯ ИГРА",
	["Quality"] = "Качество",
	["Quick Shift"] = "Быстрая смена",
	["Quick play failed"] = "Быстрая игра не удалась",
	["R. Hale"] = "Р. Хейл",
	["R. Hale, night manager"] = "Р. Хейл, ночной управляющий",
	["READY"] = "ГОТОВ",
	["RECOVER"] = "ПЕРЕДЫШКА",
	["REDEEM"] = "АКТИВИРОВАТЬ",
	["REFRESH"] = "ОБНОВИТЬ",
	["REGULAR"] = "ЗАВСЕГДАТАЙ",
	["REJOIN SHIFT"] = "ВЕРНУТЬСЯ В СМЕНУ",
	["RESTROOMS"] = "ТУАЛЕТЫ",
	["RESUME"] = "ПРОДОЛЖИТЬ",
	["RETURN TO LOBBY"] = "В ЛОББИ",
	["ROOM CODE"] = "КОД КОМНАТЫ",
	["RUN"] = "БЕГ",
	["Read"] = "Читать",
	["Read the list. Your cart holds 5 products - scan them at the checkout by the exit."] = "Прочитайте список. В тележку помещается 5 товаров — пробейте их на кассе у выхода.",
	["Read your list. Pick roles. Grab a cart."] = "Прочитайте список. Выберите роли. Возьмите тележку.",
	["Reads the creature."] = "Читает существо.",
	["Ready to clock in."] = "Готовы выходить на смену.",
	["Release"] = "Отпустить",
	["Reminder: running in the store is strictly prohibited. It can hear you."] = "Напоминаем: бегать в магазине строго запрещено. Оно вас слышит.",
	["Repairs jammed checkouts fast"] = "Быстро чинит заклинившие кассы",
	["Restore power"] = "Включить питание",
	["Restore the power 5 times."] = "Включите питание 5 раз.",
	["Restores power quickly and quietly, can silence alarms at the breaker, repairs faulty equipment fast."] = "Быстро и тихо восстанавливает питание, может отключить сигнализацию у щитка, быстро чинит неисправности.",
	["Returning to the parking lot..."] = "Возвращение на парковку...",
	["Rice"] = "Рис",
	["Room is full"] = "Комната заполнена",
	["Room not found"] = "Комната не найдена",
	["Run button"] = "Кнопка бега",
	["SAFE ZONE"] = "БЕЗОПАСНАЯ ЗОНА",
	["SALE"] = "СКИДКА",
	["SALES FLOOR"] = "ТОРГОВЫЙ ЗАЛ",
	["SCOUT"] = "РАЗВЕДЧИК",
	["SEARCHING"] = "ИЩЕТ",
	["SECOND WIND"] = "ВТОРОЕ ДЫХАНИЕ",
	["SETTINGS"] = "НАСТРОЙКИ",
	["SHIFT"] = "СМЕНА",
	["SHIFT TERMINAL"] = "ТЕРМИНАЛ СМЕН",
	["SHOP"] = "МАГАЗИН",
	["SHOP & INVENTORY"] = "МАГАЗИН И ИНВЕНТАРЬ",
	["SHOPPING"] = "ПОКУПКИ",
	["SHOPPING LIST"] = "СПИСОК ПОКУПОК",
	["SILENT"] = "ТИХО",
	["SNACKS & SWEETS"] = "СНЕКИ И СЛАДОСТИ",
	["SNEAK"] = "КРАСТЬСЯ",
	["SOFT SOLES"] = "МЯГКАЯ ПОДОШВА",
	["SOMETHING IS WRONG"] = "ЧТО-ТО НЕ ТАК",
	["SORRY, WE'RE CLOSED"] = "ИЗВИНИТЕ, МЫ ЗАКРЫТЫ",
	["SPARE LOCKER KEYS"] = "ЗАПАСНЫЕ КЛЮЧИ",
	["STAFF ONLY"] = "ТОЛЬКО ДЛЯ ПЕРСОНАЛА",
	["STAMINA"] = "ВЫНОСЛИВОСТЬ",
	["START SHIFT"] = "НАЧАТЬ СМЕНУ",
	["STARTING"] = "ЗАПУСК",
	["STATISTICS"] = "СТАТИСТИКА",
	["STAY"] = "ОСТАТЬСЯ",
	["STOCK BOY"] = "КЛАДОВЩИК",
	["STORE MAP"] = "КАРТА МАГАЗИНА",
	["SUPERMARKET · OPEN 24/7"] = "СУПЕРМАРКЕТ · КРУГЛОСУТОЧНО",
	["SURVIVE"] = "ВЫЖИВАНИЕ",
	["SURVIVED ALL "] = "ПЕРЕЖИЛИ ВСЕ ",
	["SURVIVOR"] = "ВЫЖИВШИЙ",
	["SURVIVORS"] = "ВЫЖИЛИ",
	["Sausage"] = "Сосиски",
	["Sausages"] = "Сосиски",
	["Saving failed - retrying automatically. Your progress is kept."] = "Сохранение не удалось — повторяем автоматически. Прогресс не потерян.",
	["Scan items"] = "Пробить товары",
	["Screeching, running toward a sound"] = "Визг, бежит на звук",
	["Security camera log"] = "Журнал камер наблюдения",
	["Sees product markers twice as far and the outlines of needed products through shelves."] = "Видит метки товаров вдвое дальше и контуры нужных товаров сквозь полки.",
	["Sees the outlines of needed products through shelves even on Nightmare, markers twice as far, and sprints longer."] = "Видит контуры нужных товаров сквозь полки даже на «Кошмаре», метки вдвое дальше и дольше бежит спринтом.",
	["Selected: -"] = "Выбран: —",
	["Settings can't be saved this session (data service unavailable)."] = "В этой сессии настройки не сохранятся (сервис данных недоступен).",
	["Shelves in 8 were full when I clocked in. Came back from break and they were full AGAIN. Somebody restocked them. Nobody else was on shift. Labels all facing perfectly forward. I checked the cameras: nothing."] = "Когда я пришёл на смену, полки в 8-м ряду были полные. Вернулся с перерыва — они СНОВА полные. Кто-то их переложил. Кроме меня на смене никого не было. Все этикетки идеально смотрят вперёд. Проверил камеры: ничего.",
	["Shh."] = "Тсс.",
	["Shift Lead"] = "Старший смены",
	["Shift already starting"] = "Смена уже начинается",
	["Shift starting..."] = "Смена начинается...",
	["Shift starts... now."] = "Смена начинается... сейчас.",
	["Shift terminal"] = "Терминал смен",
	["Show noise percentage"] = "Показывать процент шума",
	["Shows stains you'd rather not see."] = "Показывает пятна, которые лучше не видеть.",
	["Silence alarm"] = "Отключить сигнализацию",
	["Silent Step"] = "Тихий шаг",
	["Slow to catch their breath: stamina regenerates 30% slower."] = "Долго переводит дух: выносливость восстанавливается на 30% медленнее.",
	["Snacks"] = "Снеки",
	["Sneak button"] = "Кнопка приседа",
	["Soda"] = "Газировка",
	["Sodium"] = "Натриевый",
	["Something is moving in the back rooms..."] = "В подсобках что-то шевелится...",
	["Something is walking the aisles. It is blind - it hunts by SOUND."] = "Между рядами кто-то ходит. Оно слепое — охотится на ЗВУК.",
	["Something lives in the store. It is blind - but it hears EVERYTHING. Footsteps, carts, dropped items, doors. The louder you are, the farther it hears you."] = "В магазине кто-то живёт. Оно слепое — но слышит ВСЁ: шаги, тележки, упавшие товары, двери. Чем громче вы, тем дальше оно вас слышит.",
	["Something went wrong. Please try again."] = "Что-то пошло не так. Попробуйте ещё раз.",
	["Sound captions (with direction)"] = "Субтитры звуков (с направлением)",
	["Sound volume"] = "Громкость звуков",
	["Soup"] = "Суп",
	["Spicy Chips"] = "Острые чипсы",
	["Sprinting costs 10% less stamina"] = "Спринт тратит на 10% меньше выносливости",
	["Sprinting costs 15% less stamina"] = "Спринт тратит на 15% меньше выносливости",
	["Squeak-free since day one."] = "Без скрипа с первого дня.",
	["Stamina recovers 20% faster"] = "Выносливость восстанавливается на 20% быстрее",
	["Stamina recovers 20% faster."] = "Выносливость восстанавливается на 20% быстрее.",
	["Standard issue. Reliable."] = "Стандартный. Надёжный.",
	["Stay still. Leave with [E]."] = "Не двигайтесь. Выйти — [E].",
	["Steadier breathing and a better battery: sprinting costs 10% less, flashlight lasts 15% longer."] = "Ровнее дыхание и лучше батарейка: спринт тратит на 10% меньше, фонарик работает на 15% дольше.",
	["Steak"] = "Стейк",
	["Sticky note on the time clock"] = "Стикер на табельных часах",
	["Stock Clerk"] = "Кладовщик",
	["Store PA plays a warped jingle"] = "Из динамиков играет искажённый джингл",
	["Store management"] = "Администрация магазина",
	["Survive 10 shifts."] = "Переживите 10 смен.",
	["Survive 3 shifts"] = "Переживите 3 смены",
	["Survive 50 shifts."] = "Переживите 50 смен.",
	["Survive a shift"] = "Переживите смену",
	["TAKE"] = "ЗАБРАТЬ",
	["TAP"] = "НАЖМИТЕ",
	["TASK: turn the power back on at the MAIN BREAKER (electrical room, staff wing)"] = "ЗАДАНИЕ: включите питание на ГЛАВНОМ РУБИЛЬНИКЕ (электрощитовая, служебное крыло)",
	["TECHNICIAN"] = "ТЕХНИК",
	["TENSION"] = "НАПРЯЖЕНИЕ",
	["THANK YOU"] = "СПАСИБО",
	["THE JOB"] = "РАБОТА",
	["THE LIGHTS ARE OUT. It's in the store now. Listen."] = "СВЕТ ПОГАС. Теперь оно в магазине. Слушайте.",
	["THE LIGHTS ARE OUT. TASK: turn the power back on at the MAIN BREAKER (electrical room, staff wing)."] = "СВЕТ ПОГАС. ЗАДАНИЕ: включите питание на ГЛАВНОМ РУБИЛЬНИКЕ (электрощитовая, служебное крыло).",
	["THE NIGHT IS OVER"] = "НОЧЬ ОКОНЧЕНА",
	["THE STOCKER"] = "ГРУЗЧИК",
	["THROW"] = "БРОСОК",
	["TIME"] = "ВРЕМЯ",
	["TIME CLOCK"] = "ТАБЕЛЬ",
	["TODAY'S TASKS"] = "ЗАДАНИЯ НА СЕГОДНЯ",
	["TOO HOT"] = "СЛИШКОМ ОСТРО",
	["TOTAL TIME"] = "ОБЩЕЕ ВРЕМЯ",
	["Take"] = "Взять",
	["Take battery"] = "Взять батарейку",
	["Tap to toggle"] = "Нажать (вкл/выкл)",
	["Technician"] = "Техник",
	["Teleport failed, please try again."] = "Телепорт не удался, попробуйте ещё раз.",
	["That player is not in this server."] = "Этого игрока нет на сервере.",
	["That player's profile is not loaded."] = "Профиль игрока не загружен.",
	["That shift has already ended."] = "Эта смена уже закончилась.",
	["That's a teammate's cart."] = "Это тележка напарника.",
	["The One Who Stayed"] = "Тот, кто остался",
	["The Stocker"] = "Грузчик",
	["The alarm masks your footsteps - MOVE NOW"] = "Сигнализация заглушает шаги — ДВИГАЙТЕСЬ СЕЙЧАС",
	["The breaker is 70% quieter when you throw it"] = "Рубильник щёлкает на 70% тише",
	["The creature can't be muted completely: you find it by ear."] = "Существо нельзя заглушить полностью: его ищут на слух.",
	["The crew clocked out. For now."] = "Команда ушла со смены. Пока что.",
	["The intended NIGHT SHIFT experience."] = "NIGHT SHIFT таким, каким он задуман.",
	["The lights are on - but it is already walking the aisles. Stay quiet."] = "Свет горит — но оно уже бродит между рядами. Не шумите.",
	["The lights are on. Work fast, stay quiet."] = "Свет горит. Работайте быстро и тихо.",
	["The lights flicker. Something moves in the back."] = "Свет мигает. В подсобке что-то движется.",
	["The main breaker is LOUD when you throw it. If the power goes out, consider waiting for the backup to kick in. Consider it very carefully."] = "Главный рубильник ГРОМКО щёлкает. Если пропал свет, подумайте, не подождать ли резервное питание. Подумайте очень хорошо.",
	["The night goes on without you. It can still hear you."] = "Ночь продолжается без вас. Оно всё ещё вас слышит.",
	["The noise covers your steps... and draws it in"] = "Шум скрывает ваши шаги... и приманивает его",
	["The original long mode: the creature is awake from the start."] = "Классический длинный режим: существо не спит с самого начала.",
	["The shift hasn't started yet."] = "Смена ещё не началась.",
	["This cart is full"] = "Тележка заполнена",
	["This code has been disabled"] = "Этот код отключён",
	["This code has expired"] = "Срок действия кода истёк",
	["This code has reached its limit"] = "Лимит активаций кода исчерпан",
	["This code's reward is no longer available"] = "Награда за этот код больше недоступна",
	["This item can't be bought"] = "Этот предмет нельзя купить",
	["This server failed to set up the store. Please join another server."] = "Этот сервер не смог построить магазин. Зайдите на другой сервер.",
	["This shift already started. Sending you back..."] = "Эта смена уже началась. Возвращаем вас...",
	["This shift has already started"] = "Эта смена уже началась",
	["Three shifts. Shop while the lights are on. When they go out, it hunts."] = "Три смены. Собирайте товары, пока горит свет. Когда он погаснет — начнётся охота.",
	["Throw an item (G) to lure it away."] = "Бросьте предмет (G), чтобы отвлечь его.",
	["Thumbstick to move · on-screen buttons for RUN, SNEAK, LIGHT and CART · tap prompts to interact · gear button = settings"] = "Стик — движение · кнопки БЕГ, КРАСТЬСЯ, СВЕТ и ТЕЛЕЖКА · нажмите на подсказку для действия · шестерёнка — настройки",
	["Thumbstick to move · on-screen buttons for RUN, SNEAK, LIGHT, THROW and CART · tap prompts to interact"] = "Стик — движение · экранные кнопки: БЕГ, КРАСТЬСЯ, СВЕТ, БРОСОК и ТЕЛЕЖКА · нажмите на подсказку, чтобы взаимодействовать",
	["Tighter time, fewer batteries and hiding spots, a more persistent hunter."] = "Меньше времени, батареек и укрытий, охотник упорнее.",
	["Time is up. Finish the list. Get out."] = "Время вышло. Закончите список. Уходите.",
	["Tomato Soup"] = "Томатный суп",
	["Trainee"] = "Стажёр",
	["Training video transcript"] = "Расшифровка обучающего видео",
	["Tuna"] = "Тунец",
	["Turn the power back on"] = "Включите питание",
	["Turns the power back on in a fraction of the time"] = "Включает питание в разы быстрее",
	["UI scale"] = "Масштаб интерфейса",
	["Ultra"] = "Ультра",
	["Ultraviolet"] = "Ультрафиолет",
	["Unknown code"] = "Неизвестный код",
	["Unknown difficulty"] = "Неизвестная сложность",
	["Unknown item"] = "Неизвестный предмет",
	["Unknown mode"] = "Неизвестный режим",
	["Up to 4 night-crew members per shift."] = "До 4 человек ночной смены.",
	["VOLUME"] = "ГРОМКОСТЬ",
	["WAITING"] = "ОЖИДАНИЕ",
	["WAREHOUSE"] = "СКЛАД",
	["WASD move · Shift run · C/Ctrl sneak · E interact / push cart · R load cart · Q release cart · G throw item · F flashlight · P pause · Q/E switch player while spectating"] = "WASD — движение · Shift — бег · C/Ctrl — красться · E — действие / взять тележку · R — загрузить тележку · Q — отпустить тележку · G — бросить предмет · F — фонарик · P — пауза · Q/E — сменить игрока в режиме наблюдения",
	["WASD move · Shift run · C/Ctrl sneak · E take / interact · Q let go of / take back your cart · F flashlight · P settings · Q/E switch player while spectating"] = "WASD — движение · Shift — бег · C/Ctrl — красться · E — взять / действие · Q — отпустить / взять тележку · F — фонарик · P — настройки · Q/E — сменить игрока в режиме наблюдения",
	["WASD move · Shift run · C/Ctrl sneak · E take / interact · Q take your cart back (after hiding) · F flashlight · P settings · Q/E switch player while spectating"] = "WASD — движение · Shift — бег · C/Ctrl — красться · E — взять / действие · Q — вернуть тележку (после укрытия) · F — фонарик · P — настройки · Q/E — сменить игрока в режиме наблюдения",
	["WATCH YOUR CREW"] = "СМОТРЕТЬ ЗА КОМАНДОЙ",
	["WHAT IT DOES"] = "ЧТО ДАЁТ",
	["Waiting for crew..."] = "Ждём команду...",
	["Waiting for everyone to be ready."] = "Ждём, пока все будут готовы.",
	["Waiting for the host to start."] = "Ждём, пока хост начнёт смену.",
	["Waiting for your crew..."] = "Ждём вашу команду...",
	["Walk to the <b>SHIFT TERMINAL</b> to find a shift"] = "Подойдите к <b>ТЕРМИНАЛУ СМЕН</b>, чтобы найти смену",
	["Warm Beam"] = "Тёплый луч",
	["Watch the NOISE meter. Sneak (C / Ctrl) to stay silent, walk normally, run (Shift) only when you must. Sprinting is fast but deafening."] = "Следите за индикатором ШУМА. Крадитесь (C / Ctrl), чтобы не шуметь, ходите спокойно, бегите (Shift) только когда нужно. Спринт быстрый, но оглушительно громкий.",
	["Watch your NOISE meter at all times."] = "Всегда следите за индикатором ШУМА.",
	["Water"] = "Вода",
	["Watermelon"] = "Арбуз",
	["Welcome to the night crew"] = "Добро пожаловать в ночную смену",
	["Win a whole chapter."] = "Пройдите главу целиком.",
	["Would the associate in aisle seven please... stop moving."] = "Сотрудник в седьмом ряду, пожалуйста... перестаньте двигаться.",
	["YOU ARE DEAD  ·  SPECTATING"] = "ВЫ ПОГИБЛИ  ·  НАБЛЮДЕНИЕ",
	["YOU DIED"] = "ВЫ ПОГИБЛИ",
	["YOU SURVIVED THE NIGHT SHIFT"] = "ВЫ ПЕРЕЖИЛИ НОЧНУЮ СМЕНУ",
	["YOU'RE OUT OF TIME. IT IS ENRAGED."] = "ВРЕМЯ ВЫШЛО. ОНО В ЯРОСТИ.",
	["YOUR CLASS"] = "ВАШ КЛАСС",
	["YOUR ROLE"] = "ВАША РОЛЬ",
	["YOUR SHIFT IS OVER"] = "ВАША СМЕНА ОКОНЧЕНА",
	["Yogurt"] = "Йогурт",
	["You already used this code"] = "Вы уже использовали этот код",
	["You are already in a room"] = "Вы уже в комнате",
	["You are not an admin."] = "Вы не администратор.",
	["You are not carrying anything"] = "Вы ничего не несёте",
	["You can't change class during a shift."] = "Во время смены роль менять нельзя.",
	["You can't climb the shelves."] = "На полки залезать нельзя.",
	["You can't reach it through the shelf - walk around."] = "Через полку не дотянуться — обойдите.",
	["You gasp for air!"] = "Вы жадно глотаете воздух!",
	["You have 5 lives: when it catches you, you wake up at the entrance with one life less. The SAFE ZONE by the exit always protects you. Hide in lockers, stalls and box forts, throw items (G) to lure it away. Batteries and spicy chips (faster run) lie on the shelves."] = "У вас 5 жизней: если оно вас поймает, вы очнётесь у входа, потеряв одну жизнь. БЕЗОПАСНАЯ ЗОНА у выхода защищает всегда. Прячьтесь в шкафчиках, кабинках и коробках, бросайте предметы (G), чтобы отвлечь его. На полках лежат батарейки и острые чипсы (быстрый бег).",
	["You have 5 lives: when it catches you, you wake up at the entrance with one life less. The SAFE ZONE by the exit always protects you. Hide in lockers, stalls and box forts. Batteries and spicy chips (faster run) lie on the shelves."] = "У вас 5 жизней: если оно вас поймает, вы очнётесь у входа, потеряв одну жизнь. БЕЗОПАСНАЯ ЗОНА у выхода защищает всегда. Прячьтесь в шкафчиках, кабинках и коробках. На полках лежат батарейки и острые чипсы (быстрый бег).",
	["You made it... barely. It was enraged."] = "Вы справились... едва. Оно было в ярости.",
	["You're out of breath..."] = "Вы выдохлись...",
	["Your cart holds 5 products. Scan them at the checkout."] = "В тележку помещается 5 товаров. Пробейте их на кассе.",
	["Your crew is still on shift - press REJOIN SHIFT to go back."] = "Ваша команда ещё на смене — нажмите ВЕРНУТЬСЯ В СМЕНУ.",
	["Your flashlight died."] = "Фонарик погас.",
	["Your hands are full! Load them into a cart."] = "Руки заняты! Положите товары в тележку.",
	["Your profile is still loading"] = "Ваш профиль ещё загружается",
	["Your profile is still loading - you'll join the next shift."] = "Ваш профиль ещё загружается — вы присоединитесь к следующей смене.",
	["Your profile is still loading."] = "Ваш профиль ещё загружается.",
	["Your progress could not be loaded. It won't be saved this session."] = "Не удалось загрузить прогресс. В этой сессии он не сохранится.",
	["Your shift is about to begin..."] = "Ваша смена вот-вот начнётся...",
	["best: day "] = "рекорд: смена ",
	["click anywhere to close"] = "нажмите в любом месте, чтобы закрыть",
	["don't crash your cart - it's LOUD"] = "не врезайтесь тележкой — это ГРОМКО",
	["has stopped to listen"] = "замерло и слушает",
	["heard something faint"] = "услышало что-то тихое",
	["is HUNTING someone"] = "кого-то ПРЕСЛЕДУЕТ",
	["is attacking"] = "атакует",
	["is investigating a sound"] = "идёт на звук",
	["is patrolling"] = "патрулирует",
	["is recovering"] = "приходит в себя",
	["is searching"] = "ищет",
	["is somewhere"] = "где-то здесь",
	["is standing still"] = "стоит на месте",
	["is wandering off"] = "уходит",
	["lost its prey"] = "потеряло добычу",
	["no shifts yet"] = "смен пока нет",
	["reached day "] = "дошли до смены ",
	["unknown"] = "неизвестно",
	["Русский"] = "Русский",
}

Locale.Formats = {
	["%d / %d notes found. Notes appear in staff rooms, back rooms and the warehouse."] = "Найдено записок: %1 / %2. Записки лежат в служебных помещениях, подсобках и на складе.",
	["%d NIGHT TOKENS"] = "%1 НОЧНЫХ ЖЕТОНОВ",
	["%d items inside"] = "Внутри товаров: %1",
	["%d lives"] = "жизней: %1",
	["%d products  ·  %d hits  ·  peak noise %d%%  ·  %s"] = "товаров: %1  ·  ударов: %2  ·  пик шума %3%%  ·  %4",
	["%s  +%d tokens"] = "%1  +%2 жетонов",
	["%s room  ·  %d / %d crew"] = "%1 комната  ·  %2 / %3 в команде",
	["+%d NIGHT TOKENS"] = "+%1 НОЧНЫХ ЖЕТОНОВ",
	["+%d tokens · resets at 00:00 UTC"] = "+%1 жетонов · обновление в 00:00 UTC",
	["ACHIEVEMENT: %s (+%d tokens)"] = "ДОСТИЖЕНИЕ: %1 (+%2 жетонов)",
	["AISLE %d  ·  %s"] = "РЯД %1  ·  %2",
	["All %d days cleared on %s. The store will open... eventually."] = "Все %1 смен пройдены на сложности %2. Когда-нибудь магазин откроется...",
	["Amount must be 1 - %d"] = "Количество от 1 до %1",
	["An admin gave you %d Night Tokens"] = "Администратор выдал вам ночные жетоны: %1",
	["An admin took %d Night Tokens"] = "Администратор забрал ночные жетоны: %1",
	["BUY · %d"] = "КУПИТЬ · %1",
	["Back at the entrance · %d lives left"] = "Снова у входа · осталось жизней: %1",
	["CART %d / %d"] = "ТЕЛЕЖКА %1 / %2",
	["Collect %d products · %s"] = "Соберите товаров: %1 · %2",
	["DAILY TASK DONE: %s (+%d tokens)"] = "ЕЖЕДНЕВНОЕ ЗАДАНИЕ: %1 (+%2 жетонов)",
	["DAY %d / %d"] = "СМЕНА %1 / %2",
	["DAY %d SURVIVED"] = "СМЕНА %1 ПРОЙДЕНА",
	["Find %d more product%s · scan them at a checkout"] = "Найдите ещё товаров: %1 · пробейте их на кассе",
	["GET TO THE EXIT · %d crew member%s still outside"] = "К ВЫХОДУ · вне зоны ещё: %1",
	["IT %s · %s · ~%dm %s"] = "ОНО %1 · %2 · ~%3 м %4",
	["LEVEL %d  ·  %d XP"] = "УРОВЕНЬ %1  ·  %2 XP",
	["LIGHT %d%%%s"] = "СВЕТ %1%%%2",
	["Night %d  ·  products you picked up: %d\nThe creature found you by sound. Survivors still on shift: %d"] = "Ночь %1  ·  ваших товаров: %2\nСущество нашло вас по звуку. Выживших на смене: %3",
	["PRICE: %d NIGHT TOKENS  ·  no drawbacks"] = "ЦЕНА: %1 НОЧНЫХ ЖЕТОНОВ  ·  без минусов",
	["Returning to the parking lot in %d..."] = "Возвращение на парковку через %1...",
	["SHIFT %d / %d"] = "СМЕНА %1 / %2",
	["SHOPPING LIST   %d / %d SCANNED"] = "СПИСОК ПОКУПОК   ПРОБИТО %1 / %2",
	["SPICY CHIPS · FASTER RUN %ds"] = "ОСТРЫЕ ЧИПСЫ · БЫСТРЫЙ БЕГ %1 с",
	["SPICY! You run faster for %d s"] = "ОСТРО! Вы бегаете быстрее %1 с",
	["Shifts played %d  ·  survived %d  ·  wins %d\nProducts %d  ·  times caught %d  ·  power restored %d\nHidden %d times  ·  notes %d / 12  ·  best day %d"] = "Смен сыграно %1  ·  пережито %2  ·  побед %3\nТоваров %4  ·  пойман %5 раз  ·  свет включён %6 раз\nУкрытий %7  ·  записок %8 / 12  ·  лучшая смена %9",
	["TASK COMPLETE: power restored (+%d tokens)"] = "ЗАДАНИЕ ВЫПОЛНЕНО: питание восстановлено (+%1 жетонов)",
	["The crew fell on day %d (%s). It's still hungry."] = "Команда пала в смену %1 (%2). Оно всё ещё голодно.",
	["Vote for a crew upgrade · shift %d (%d products) begins in %d..."] = "Голосуйте за улучшение · смена %1 (товаров: %2) начнётся через %3...",
	["Your cart is full (%d/%d) - scan it at the checkout by the exit."] = "Тележка заполнена (%1/%2) — пробейте товары на кассе у выхода.",
	["\n%d / 12 notes found"] = "\nНайдено записок: %1 / 12",
}

Locale.Patterns = {
	{ "^(.+) was caught! %((%d+) lives left%)$", "%1 пойман(а)! (осталось жизней: %2)" },
	{ "^(.+) didn't make it%.%.%.$", "%1 не выжил(а)..." },
	{ "^(.+) joined the shift$", "%1 присоединяется к смене" },
	{ "^(.+) left the shift$", "%1 покидает смену" },
	{ "^(.+) joined the crew$", "%1 присоединяется к команде" },
	{ "^(.+) left the crew$", "%1 покидает команду" },
	{ "^(.+)'s profile is still loading%. Try again in a moment%.$", "Профиль игрока %1 ещё загружается. Попробуйте через минуту." },
	{ "^(.+) is pushing this cart$", "Эту тележку везёт %1" },
	{ "^(.+) restored the power$", "%1 восстанавливает питание" },
	{ "^(.+) silenced the alarm$", "%1 отключает сигнализацию" },
	{ "^(.+) fixed the scanner %(%+30 tokens%)$", "%1 чинит сканер (+30 жетонов)" },
	{ "^(%d+) passage%(s%) have been sealed tonight%. Find another way%.$", "Этой ночью перекрыто проходов: %1. Ищите обход." },
	{ "^%+(%d+)%% flashlight battery$", "+%1%% заряда фонарика" },
	{ "^The team already has enough (.+)$", "У команды уже достаточно: %1" },
	{ "^Crew upgrade: (.+) %- (.+)$", "Улучшение команды: %1 — %2" },
	{ "^Code redeemed: (.+)$", "Код активирован: %1" },
	{ "^%+(%d+) tokens$", "+%1 жетонов" },
	{ "^You already own (.+)$", "У вас уже есть: %1" },
	{ "^You don't own (.+)$", "У вас нет: %1" },
	{ "^Bought (.+)$", "Куплено: %1" },
	{ "^Equipped (.+)$", "Надето: %1" },
	{ "^INTERCOM: (.+)$", "ГРОМКАЯ СВЯЗЬ: %1" },
	{ "^by (.+)$", "игрок: %1" },
	{ "^%+ (.+)$", "+ %1" },
	{ "^Cart (%d+)$", "Тележка %1" },
	{ "^CART (%d+)$", "ТЕЛЕЖКА %1" },
	{ "^DOCK (%d+)$", "ДОК %1" },
	{ "^(.+)'s Shift$", "Смена: %1" },
	{ "^best: day (%d+)$", "рекорд: смена %1" },
	{ "^Selected: (.+)$", "Выбран: %1" },
	{ "^(.+) reconnected to the shift$", "%1 вернулся(лась) в смену" },
	{ "^The store failed its safety check %- the shift was not started%. %((.+)%)$", "Магазин не прошёл проверку — смена не начата. (%1)" },
	{ "^Gave (%d+) tokens to (.+)$", "Выдано %1 жетонов игроку %2" },
	{ "^Took (%d+) tokens from (.+)$", "Забрано %1 жетонов у игрока %2" },
	{ "^(.+)  %(@(.+)%)  ·  (.+) tokens$", "%1  (@%2)  ·  жетонов: %3" },
}

----------------------------------------------------------------------
-- compiler + translator
----------------------------------------------------------------------
type Rule = { pattern: string, template: string, weight: number }
local rules: { Rule }? = nil

local MAGIC = { ["("] = true, [")"] = true, ["."] = true, ["%"] = true, ["+"] = true, ["-"] = true, ["*"] = true, ["?"] = true, ["["] = true, ["]"] = true, ["^"] = true, ["$"] = true }

-- "Collect %d products · %s" -> "^Collect (%-?%d+) products · (.-)$"
function Locale.formatToPattern(fmt: string): (string, number)
	local out = { "^" }
	local literal = 0
	local i = 1
	local n = #fmt
	while i <= n do
		local c = string.sub(fmt, i, i)
		if c == "%" then
			local spec = string.match(fmt, "^%%[-0-9.]*[dsf%%]", i)
			if spec then
				local kind = string.sub(spec, -1)
				if kind == "%" then
					table.insert(out, "%%")
					literal += 1
				elseif kind == "d" then
					table.insert(out, "(%-?%d+)")
				elseif kind == "f" then
					table.insert(out, "(%-?[%d%.]+)")
				else
					table.insert(out, "(.-)")
				end
				i += #spec
				continue
			end
		end
		table.insert(out, if MAGIC[c] then "%" .. c else c)
		literal += 1
		i += 1
	end
	table.insert(out, "$")
	return table.concat(out), literal
end

local function compile(): { Rule }
	local list: { Rule } = {}
	for en, ru in Locale.Formats :: { [string]: string } do
		local pattern, weight = Locale.formatToPattern(en)
		table.insert(list, { pattern = pattern, template = ru, weight = weight })
	end
	for _, entry in Locale.Patterns :: { { string } } do
		-- weight = literal characters, so specific rules win over generic ones
		local pattern, template = entry[1], entry[2]
		local literal = #(string.gsub(pattern, "%%?%b()", ""))
		table.insert(list, { pattern = pattern, template = template, weight = literal })
	end
	table.sort(list, function(a, b)
		return a.weight > b.weight
	end)
	return list
end

local cache: { [string]: string } = {}

-- UTF-8 aware upper case (string.upper leaves Cyrillic untouched)
function Locale.upper(text: string): string
	local out = {}
	for _, code in utf8.codes(text) do
		if code >= 0x430 and code <= 0x44F then
			code -= 0x20
		elseif code >= 0x450 and code <= 0x45F then
			code -= 0x50
		elseif code >= 97 and code <= 122 then
			code -= 32
		end
		table.insert(out, utf8.char(code))
	end
	return table.concat(out)
end

-- "MILK JUG" -> "МОЛОКО": the UI upper-cases some names (markers, headings)
local upperIndex: { [string]: string }? = nil
local function upperLookup(text: string): string?
	if not upperIndex then
		local index = {}
		for en, ru in Locale.Exact :: { [string]: string } do
			local key = string.upper(en)
			if key ~= en and index[key] == nil then
				index[key] = Locale.upper(ru)
			end
		end
		upperIndex = index
	end
	return (upperIndex :: { [string]: string })[text]
end

local translate: (string, number) -> string

local function fill(template: string, captures: { string }, depth: number): string
	local text = string.gsub(template, "%%%%", "\0")
	text = string.gsub(text, "%%(%d)", function(index)
		local value = captures[tonumber(index) :: number]
		return if value then translate(value, depth + 1) else ""
	end)
	return (string.gsub(text, "%z", "%%"))
end

function translate(text: string, depth: number): string
	if text == "" or depth > 3 then
		return text
	end
	local exact = (Locale.Exact :: { [string]: string })[text]
	if exact then
		return exact
	end
	if depth == 0 then
		local cached = cache[text]
		if cached then
			return cached
		end
	end
	local upperHit = if string.upper(text) == text then upperLookup(text) else nil
	if upperHit then
		return upperHit
	end
	local result = text
	local matched = false
	if not rules then
		rules = compile()
	end
	for _, rule in rules :: { Rule } do
		local captures = { string.match(text, rule.pattern) }
		if #captures > 0 then
			result = fill(rule.template, captures, depth)
			matched = true
			break
		end
	end
	if not matched then
		-- multi-line text or "a  ·  b" rows: translate the pieces
		if string.find(text, "\n", 1, true) then
			local lines = string.split(text, "\n")
			for i, line in lines do
				lines[i] = translate(line, depth + 1)
			end
			result = table.concat(lines, "\n")
		else
			for _, sep in { "   ·   ", "  ·  ", " · " } do
				if string.find(text, sep, 1, true) then
					local parts = string.split(text, sep)
					for i, part in parts do
						parts[i] = translate(part, depth + 1)
					end
					result = table.concat(parts, sep)
					break
				end
			end
		end
	end
	if depth == 0 then
		cache[text] = result
	end
	return result
end

-- English text -> text in `language` ("en" returns it unchanged)
function Locale.translate(text: string, language: string?): string
	if language ~= "ru" or type(text) ~= "string" then
		return text
	end
	return translate(text, 0)
end

-- "auto" follows the Roblox account language (ru* -> Russian, else English)
function Locale.resolve(setting: string?, robloxLocale: string?): string
	if setting == "en" or setting == "ru" then
		return setting
	end
	local code = string.lower(string.sub(robloxLocale or "", 1, 2))
	return if code == "ru" then "ru" else "en"
end

-- strings that have no translation (Studio helper)
function Locale.isTranslated(text: string): boolean
	return Locale.translate(text, "ru") ~= text
end

return Locale
