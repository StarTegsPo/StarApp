--!nocheck
-- Client smoke test: builds every ScreenGui and drives the main UI flows
-- against the Roblox mock (catches nil-index / bad-call errors in UI code).
--   python3 tests/bundle.py && luau tests/client.spec.luau
local R = require("./mock/Roblox")
R.lenientEvents = true
local T = require("./TestKit")
local Loader = require("./mock/Loader")
local requireModule, Shared, Server, Client = Loader.requireModule, Loader.Shared, Loader.Server, Loader.Client

-- environment a LocalScript expects
requireModule(Server.Services.MatchState) -- creates ReplicatedStorage.MatchState
requireModule(Shared.Util.Net).init()
local Players = R.game:GetService("Players")
local localPlayer = R.Instance.new("Player")
localPlayer.Name = "LocalTester"
localPlayer.UserId = 1
localPlayer.DisplayName = "Tester"
local playerGui = R.Instance.new("PlayerGui")
playerGui.Name = "PlayerGui"
playerGui.Parent = localPlayer
localPlayer.Parent = Players
rawset(Players, "LocalPlayer", localPlayer)
local camera = R.Instance.new("Camera")
camera.ViewportSize = R.Vector2.new(1366, 768)
camera.CFrame = R.CFrame.new(0, 10, 0)
rawset(R.workspace, "CurrentCamera", camera)

local ORDER = { "SettingsController", "LocaleController", "UIController", "NoiseController", "InteractionController", "CameraController", "PlayerAnimator", "PlayerAnimationController", "AudioController", "AmbienceController", "WeatherController", "MusicSequencer", "MonsterAnimator", "LightingController", "EnvironmentController", "ProductMarkers", "SpectateController", "FearController", "EffectsController", "DeathController", "DiagnosticsController" }
local C = {}
T.test("client controllers load", function()
	for _, name in ORDER do
		C[name] = requireModule(Client.Controllers[name])
		T.ok(C[name], name)
	end
end)
T.test("client controllers Init + Start", function()
	for _, name in ORDER do
		C[name]:Init(C)
	end
	for _, name in ORDER do
		local ok, err = pcall(function() C[name]:Start() end)
		T.ok(ok, name .. ": " .. tostring(err))
	end
end)
T.test("all ScreenGuis exist", function()
	for _, name in { "MainMenu", "LobbyUI", "GameHUD", "SettingsUI", "ResultsUI", "Transition", "Effects", "Notifications" } do
		T.ok(playerGui:FindFirstChild(name), name)
	end
end)

local UI = Client.UI
local LobbyUI = requireModule(UI.Screens.LobbyUI)
local GameHUD = requireModule(UI.Screens.GameHUD)
local ResultsUI = requireModule(UI.Screens.ResultsUI)
local SettingsUI = requireModule(UI.Screens.SettingsUI)
local Transition = requireModule(UI.Screens.Transition)
local MainMenu = requireModule(UI.Screens.MainMenu)

T.test("main menu + profile", function()
	C.UIController:OpenMenu()
	MainMenu.setProfile({ tokens = 120, totalTokens = 300, title = "Stock Clerk", saving = true, stats = { bestDay = 3, wins = 1, productsCollected = 44, fastestDay = 210 } })
	MainMenu.setProfile(nil)
end)
T.test("lobby browser and room render", function()
	C.UIController:OpenLobby()
	LobbyUI.update({ rooms = { { id = "room1", name = "A's Shift", host = "A", players = 2, max = 4, difficulty = "Normal", status = "Open" }, { id = "room2", name = "B", host = "B", players = 4, max = 4, difficulty = "Nightmare", status = "Countdown" } }, myRoom = nil, storeBusy = false, mode = "Single", maxPlayers = 4 })
	LobbyUI.update({ rooms = {}, myRoom = { id = "room1", name = "Tester's Shift", host = "Tester", players = 2, max = 4, difficulty = "Easy", status = "Open", code = "AB2C", isPrivate = true, isHost = true, queued = false, canStart = true, members = { { name = "Tester", userId = 1, ready = true, host = true, title = "Trainee" }, { name = "Friend", userId = 2, ready = false, host = false, title = "Night Crew" } } }, storeBusy = false, mode = "Single", maxPlayers = 4 })
	LobbyUI.countdown(3)
	LobbyUI.countdown(0)
	LobbyUI.countdown(-1)
	C.UIController:CloseLobby()
end)
T.test("game HUD renders every widget", function()
	GameHUD.setVisible(true)
	GameHUD.updateList()
	GameHUD.renderNoise(95, 0.016)
	GameHUD.renderNoise(10, 0.016)
	GameHUD.toast("Hello", "danger", 1)
	GameHUD.banner("POWER FAILURE", "sub")
	GameHUD.setSpectating("Friend")
	GameHUD.setSpectating(nil)
	GameHUD.updateLives(true)
	GameHUD.updateHints()
end)
T.test("results: day, victory and defeat", function()
	local players = { { name = "Tester", userId = 1, products = 4, livesLost = 1, lives = 4, alive = true, noisePeak = 77, clockedOut = true } }
	ResultsUI.show({ kind = "Day", day = 1, maxDays = 5, quota = 5, collected = 5, livesLost = 1, time = 301, frenzy = false, players = players, tokens = { ["1"] = 33 }, nextDay = 2, nextQuota = 8, duration = 2 })
	ResultsUI.show({ kind = "Victory", day = 5, maxDays = 5, daysCleared = 5, totalProducts = 61, livesLost = 3, time = 3000, players = players, tokens = {}, difficulty = "NORMAL", duration = 2 })
	ResultsUI.show({ kind = "Defeat", day = 3, maxDays = 5, daysCleared = 2, totalProducts = 20, livesLost = 10, time = 1200, players = players, tokens = {}, difficulty = "NIGHTMARE", duration = 2 })
	ResultsUI.hide()
end)
T.test("settings, pause, transition", function()
	SettingsUI.show()
	C.SettingsController:Set("musicVolume", 0.3)
	C.SettingsController:Set("quality", "Low")
	SettingsUI.hide()
	Transition.play("DAY 1", "Collect 5 products", 4)
	Transition.blink(0.2)
	Transition.clear()
end)

T.test("notes, archive, objective, breath and captions", function()
	local NoteUI = requireModule(UI.Screens.NoteUI)
	NoteUI.show("N01", true)
	NoteUI.hide()
	NoteUI.showArchive({ N01 = true, N07 = true })
	NoteUI.hideArchive()
	GameHUD.updateObjective()
	GameHUD.updateBreath()
	GameHUD.caption("[Clicking nearby - close, left]")
	C.AudioController:Caption("test", "Footsteps", R.Vector3.new(10, 0, 0), 0)
	T.ok(C.LightingController:GetStateName() == "Outside")
end)

T.test("shop and promo screens", function()
	local ShopUI = requireModule(UI.Screens.ShopUI)
	local PromoUI = requireModule(UI.Screens.PromoUI)
	ShopUI.show({ tokens = 300, xp = 450, inventory = { beam_warm = true, badge_none = true }, equipped = { Flashlight = "beam_warm" } })
	ShopUI.setProfile({ tokens = 10, xp = 0, inventory = {}, equipped = {} })
	ShopUI.hide()
	PromoUI.show()
	PromoUI.hide()
end)

T.test("master spec screens: conditions vote, shapliki results, tools shop, progress tabs, signals", function()
	-- lobby room with votes -> SHIFT CONDITIONS screen
	LobbyUI.update({ rooms = {}, myRoom = { id = "room1", name = "Tester's Shift", host = "Tester", players = 2, max = 6, difficulty = "Nightmare", status = "Open", code = "AB2C", isPrivate = false, isHost = true, queued = false, canStart = true, conditions = { "Stocktake" }, conditionVotes = { Stocktake = 2, WetFloors = 1 }, myVotes = { Stocktake = true }, members = { { name = "Tester", userId = 1, ready = true, host = true, title = "Trainee" }, { name = "Friend", userId = 2, ready = true, host = false, title = "Night Crew" } } }, storeBusy = false, mode = "Single", maxPlayers = 6 })
	local ShiftPrepUI = requireModule(UI.Screens.ShiftPrepUI)
	ShiftPrepUI.show()
	T.ok(ShiftPrepUI.isVisible())
	T.ok(string.find(ShiftPrepUI.summary({ conditions = { "Stocktake" } }), "STOCKTAKE", 1, true) ~= nil)
	ShiftPrepUI.hide()
	-- results with shapliki (count-up + breakdown + balance)
	local players = { { name = "Tester", userId = 1, products = 4, livesLost = 0, lives = 5, alive = true, noisePeak = 40 } }
	ResultsUI.show({ kind = "Day", day = 1, maxDays = 3, quota = 8, collected = 8, livesLost = 0, time = 300, players = players, tokens = { ["1"] = 40 }, shapliki = { ["1"] = { total = 77, lines = { { "Shift completed", 30 }, { "Products", 8 } } } }, balances = { ["1"] = 177 }, sideTasks = 1, conditions = { "Stocktake", "FreezerFailure" }, nextDay = 2, nextQuota = 12, duration = 2 })
	ResultsUI.show({ kind = "Victory", day = 3, maxDays = 3, daysCleared = 3, totalProducts = 36, livesLost = 0, time = 900, players = players, tokens = {}, shapliki = {}, runShapliki = { ["1"] = 250 }, balances = { ["1"] = 400 }, conditions = { "Stocktake" }, difficulty = "NORMAL", duration = 2 })
	ResultsUI.hide()
	-- shop: tools tab with a confirmation dialog
	local ShopUI = requireModule(UI.Screens.ShopUI)
	ShopUI.show({ tokens = 10, shapliki = 120, xp = 0, items = { NoiseBomb = 1 }, inventory = {}, equipped = {} })
	ShopUI.setProfile({ tokens = 10, shapliki = 0, xp = 0, items = {}, inventory = {}, equipped = {} })
	ShopUI.hide()
	-- progress: achievements / collections / history
	local AchievementsUI = requireModule(UI.Screens.AchievementsUI)
	AchievementsUI.show({ stats = { sideTasks = 2 }, achievements = {}, collections = { note_N01 = true, prod_Milk = true, cond_Storm = true }, history = { { t = 1764460800, result = "Victory", day = 3, difficulty = "Normal", shapliki = 250, conditions = { "Storm" } } }, totalShapliki = 250 })
	AchievementsUI.hide()
	-- HUD: optional tasks, shift tool chip, team signal marker
	local HttpService = R.game:GetService("HttpService")
	local MatchState = requireModule(Server.Services.MatchState)
	MatchState.set("SideTasks", HttpService:JSONEncode({ { id = 1, type = "Repair", title = "FIX THE FAULTY PANEL (SALES FLOOR)", zone = "SalesFloor", done = false, x = 0, y = 0, z = 0 }, { id = 2, type = "Inspect", title = "CHECK THE WAREHOUSE", zone = "Warehouse", done = true, x = 10, y = 0, z = 10 } }))
	GameHUD.updateSideTasks()
	GameHUD.updateItems()
	GameHUD.showSignal("Friend", "Danger", R.Vector3.new(0, 3, 0))
	GameHUD.clearMarkers()
	-- notifications: one system, auto-dismiss, clear
	local Notifications = requireModule(UI.Notifications)
	Notifications.clear()
	for i = 1, 6 do
		Notifications.push("message " .. i, "info", 2)
	end
	T.ok(Notifications.visibleCount() <= 3, "at most 3 on screen")
	Notifications.clear()
	T.eq(Notifications.visibleCount(), 0)
end)
T.test("death screen", function()
	local DeathScreen = requireModule(UI.Screens.DeathScreen)
	C.UIController:ShowDeathScreen({ cause = "Caught by The Stocker", day = 2, products = 3 }, 1)
	T.ok(DeathScreen.isVisible())
	C.UIController:ShowDeathScreen({}, 0)
	C.UIController:HideDeathScreen()
end)

T.test("UI scale: the largest window fits on every common screen", function()
	local Components = requireModule(UI.Components)
	-- largest designed windows: 760x680 (lobby room) + margins
	local screens = { { 1920, 1080 }, { 1366, 768 }, { 1280, 720 }, { 2560, 1080 }, { 1024, 768 }, { 844, 390 }, { 667, 375 }, { 1180, 820 }, { 800, 360 } }
	for _, sz in screens do
		for _, user in { 0.7, 1, 1.3 } do
			local s = Components.scaleFor(sz[1], sz[2], user)
			T.ok(760 * s <= sz[1] and 700 * s <= sz[2] * 1.0 + 0.5, string.format("%dx%d user %.1f -> scale %.2f", sz[1], sz[2], user, s))
		end
	end
	T.ok(Components.scaleFor(844, 390, 1) > 0.45, "phone UI is not microscopic")
end)
T.test("phones: readable UI scale, tall windows shrink themselves to fit", function()
	local Components = requireModule(UI.Components)
	for _, sz in { { 844, 390 }, { 667, 375 }, { 800, 360 }, { 932, 430 } } do
		local s = Components.scaleFor(sz[1], sz[2], 1, true)
		T.ok(s >= 0.6, string.format("%dx%d phone scale %.2f", sz[1], sz[2], s))
		-- a 760x680 window inside the phone design area after its own fit scale
		local design = R.Vector2.new(sz[1] / s, sz[2] / s)
		local fit = math.min((design.X - 16) / 760, (design.Y - 16) / 680, 1)
		T.ok(680 * fit * s <= sz[2] and 760 * fit * s <= sz[1], "window fits " .. sz[1] .. "x" .. sz[2])
	end
	T.eq(Components.scaleFor(1366, 768, 1, true), Components.scaleFor(1366, 768, 1, false), "tablets / PCs unchanged")
end)

T.test("language switch: Russian everywhere in the UI, English restored", function()
	local function findText(root, text)
		for _, d in root:GetDescendants() do
			if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and d.Text == text then
				return d
			end
		end
		return nil
	end
	T.ok(findText(playerGui, "PLAY") ~= nil, "English by default")
	C.SettingsController:Set("language", "ru")
	T.eq(C.LocaleController:GetLanguage(), "ru")
	T.ok(findText(playerGui, "ИГРАТЬ") ~= nil, "main menu button translated")
	T.ok(findText(playerGui, "PLAY") == nil, "no English left on that button")
	-- a label that changes its text later is translated too
	local probe = R.Instance.new("TextLabel")
	probe.Parent = playerGui:FindFirstChild("MainMenu")
	probe.Text = "SAFE ZONE"
	T.eq(probe.Text, "БЕЗОПАСНАЯ ЗОНА")
	probe.Text = string.format("SHIFT %d / %d", 1, 3)
	T.eq(probe.Text, "СМЕНА 1 / 3")
	C.SettingsController:Set("language", "en")
	T.eq(probe.Text, "SHIFT 1 / 3", "English restored")
	T.ok(findText(playerGui, "PLAY") ~= nil, "menu back in English")
	probe:Destroy()
end)

T.test("music state machine: one state at a time, sensible priorities", function()
	local A = C.AudioController
	local base = { inMatch = true, results = false, stage = "Shopping", danger = 0, monsterState = "PATROL" }
	local function with(t) local c = table.clone(base) for k, v in t do c[k] = v end return A.MusicState(c) end
	T.eq(with({ inMatch = false }), "Lobby")
	T.eq(with({ results = true }), "Results")
	T.eq(with({ stage = "Preparation" }), "Preparation")
	T.eq(with({}), "Shopping")
	T.eq(with({ stage = "Hunt" }), "Suspense")
	T.eq(with({ danger = 0.6 }), "MonsterNearby")
	T.eq(with({ danger = 0.3, monsterState = "CHASE" }), "Chase")
	T.eq(with({ stage = "Escape" }), "Escape")
	T.eq(with({ stage = "Escape", danger = 0.5, monsterState = "CHASE" }), "Chase", "a chase beats everything")
	for _, state in { "Lobby", "Preparation", "Shopping", "Suspense", "MonsterNearby", "Chase", "Escape", "Results" } do
		T.ok(A.MusicMix[state] ~= nil, state .. " has a mix")
	end
end)
T.test("ambience pool: only the nearest sources in range play", function()
	local Amb = C.AmbienceController
	local list = {}
	for i = 1, 20 do
		table.insert(list, { position = R.Vector3.new(i * 10, 0, 0), range = 60 })
	end
	local picked = Amb.rank(list, R.Vector3.new(0, 0, 0), 8)
	T.eq(#picked, 6, "only sources within range (10..60 studs)")
	T.eq(picked[1], 1, "nearest first")
	T.eq(#Amb.rank(list, R.Vector3.new(100, 0, 0), 4), 4, "pool size respected")
end)

T.test("HUD layout: no overlapping elements on phones, tablets and PCs", function()
	local Components = requireModule(UI.Components)
	local hudRoot = playerGui:FindFirstChild("GameHUD"):FindFirstChild("Root"):FindFirstChild("GameHUD")
	local function rect(frame, design, height)
		assert(frame, "frame missing")
		local pos, size = frame.Position, frame.Size
		local anchor = frame.AnchorPoint
		if type(anchor) ~= "table" or anchor.X == nil then anchor = R.Vector2.new(0, 0) end
		local function u(v) -- mock UDim2 (XS, XO, YS, YO)
			return v.XS or 0, v.XO or 0, v.YS or 0, v.YO or 0
		end
		local pxs, pxo, pys, pyo = u(pos)
		local sxs, sxo, sys, syo = u(size)
		local w = sxo + sxs * design.X
		local h = height or (syo + sys * design.Y)
		local x = pxo + pxs * design.X - anchor.X * w
		local y = pyo + pys * design.Y - anchor.Y * h
		return { x = x, y = y, w = w, h = h }
	end
	local function overlap(a, b)
		return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
	end
	local GameHUD = requireModule(UI.Screens.GameHUD)
	for _, sz in { { 844, 390, true }, { 667, 375, true }, { 932, 430, true }, { 1180, 820, true }, { 1366, 768, false }, { 1920, 1080, false } } do
		local s = Components.scaleFor(sz[1], sz[2], 1, sz[3])
		local design = R.Vector2.new(sz[1] / s, sz[2] / s)
		local touch = sz[3] and math.min(sz[1], sz[2]) < 600
		GameHUD.setCompactList(touch)
		local rects = {
			shift = rect(hudRoot:FindFirstChild("ShiftCard"), design),
			list = rect(hudRoot:FindFirstChild("ShoppingList"), design, if touch then 70 else 300), -- 8 items expanded ~ 300
			noise = rect(hudRoot:FindFirstChild("NoiseMeter"), design),
			lives = rect(hudRoot:FindFirstChild("LivesCard"), design),
			cart = rect(hudRoot:FindFirstChild("CartSlots"), design),
			item = (function()
				local chip = hudRoot:FindFirstChild("ItemChip")
				local r = rect(chip, design, 30)
				local w = 280 -- AutomaticSize X: the longest label measured ~280 px
				r.x = (chip.Position.XO or 0) + (chip.Position.XS or 0) * design.X - chip.AnchorPoint.X * w
				r.w = w
				return r
			end)(),
			tasks = (function()
				local r = rect(hudRoot:FindFirstChild("SideTasks"), design, 60) -- 2 optional tasks
				return r
			end)(),
		}
		if touch then
			rects.buttons = rect(hudRoot:FindFirstChild("Mobile"), design)
		end
		local names = {}
		for k in rects do table.insert(names, k) end
		table.sort(names)
		for i = 1, #names do
			for j = i + 1, #names do
				T.ok(not overlap(rects[names[i]], rects[names[j]]), string.format("%dx%d: %s overlaps %s", sz[1], sz[2], names[i], names[j]))
			end
			local r = rects[names[i]]
			T.ok(r.x >= 0 and r.y >= 0 and r.x + r.w <= design.X + 0.5 and r.y + r.h <= design.Y + 0.5, string.format("%dx%d: %s off screen", sz[1], sz[2], names[i]))
		end
	end
	GameHUD.setCompactList(false)
end)

T.test("soundtrack: every music state has an original theme, notes stay in a playable range", function()
	local MusicPatterns = requireModule(Shared.Config.MusicPatterns)
	for _, state in { "Lobby", "Shop", "Preparation", "Shopping", "Suspense", "MonsterNearby", "Chase", "Escape", "Results" } do
		local name = C.MusicSequencer.patternFor(state)
		T.ok(name ~= nil and MusicPatterns.Patterns[name] ~= nil, state .. " has a theme")
	end
	T.eq(C.MusicSequencer.patternFor(nil), nil)
	for name, pattern in MusicPatterns.Patterns do
		T.ok(MusicPatterns.stepSeconds(pattern) > 0.05, name .. " tempo")
		local total = pattern.bars * pattern.stepsPerBar
		local notes = 0
		for step = 1, total do
			for _, note in MusicPatterns.notesAt(pattern, step) do
				notes += 1
				T.ok(MusicPatterns.Instruments[note[1]] ~= nil, name .. ": unknown instrument " .. tostring(note[1]))
				local speed = MusicPatterns.speedFor(note[1], note[2])
				T.ok(speed > 0.05 and speed < 6, string.format("%s: speed %.2f out of range", name, speed))
			end
		end
		T.ok(notes >= 6, name .. " has a real melody / rhythm (" .. notes .. " notes)")
	end
	T.eq(C.AudioController.MusicState({ inMatch = false, results = false, stage = "", danger = 0, monsterState = "", shop = true }), "Shop")
end)

T.test("player animation states: locomotion and overlays follow the real state", function()
	local Cfg = requireModule(Shared.Config.PlayerAnimationConfig)
	T.eq(Cfg.locomotion({ speed = 0, mode = "Walk" }), "Idle")
	T.eq(Cfg.locomotion({ speed = 0, mode = "Sneak" }), "CrouchIdle")
	T.eq(Cfg.locomotion({ speed = 6, mode = "Sneak" }), "CrouchWalk")
	T.eq(Cfg.locomotion({ speed = 11, mode = "Walk" }), "Walk")
	T.eq(Cfg.locomotion({ speed = 11, mode = "Walk", pushing = true }), "CartPush")
	T.eq(Cfg.locomotion({ speed = 16, mode = "Run" }), "FastWalk")
	T.eq(Cfg.locomotion({ speed = 21, mode = "Sprint" }), "Sprint")
	T.eq(Cfg.locomotion({ speed = 5, mode = "Walk", falling = true }), "Fall")
	T.eq((Cfg.overlay({ fear = 0.9, stamina = 100, exhausted = false, hidden = false })), "Fear")
	T.eq((Cfg.overlay({ fear = 0.1, stamina = 5, exhausted = true, hidden = false })), "Exhausted")
	T.eq((Cfg.overlay({ fear = 0.1, stamina = 100, exhausted = false, hidden = false })), nil)
	local required = { "Idle", "Walk", "FastWalk", "Sprint", "CrouchIdle", "CrouchWalk", "Stop", "StartRun", "TurnLeft", "TurnRight", "PickupItem", "PlaceItem", "OpenDoor", "CloseDoor", "Interact", "UseObject", "UseFlashlight", "EnterHiding", "ExitHiding", "CartInteraction", "Fear", "Exhausted", "Suspicious", "Startled", "Recovery", "Landing", "Fall" }
	for _, slot in required do
		T.ok(Cfg.Slots[slot] ~= nil, slot .. " slot exists")
		T.ok(Cfg.Slots[slot].id == "" or string.match(Cfg.Slots[slot].id, "^rbxassetid://%d+$") ~= nil, slot .. " id format")
	end
end)
T.test("fear: builds from real situations, stays bounded", function()
	local F = C.FearController
	local calm = F.target({ danger = 0, dark = false, flashlight = false, hiddenNear = false, chaseTime = 0, crewOut = 0, shock = 0 })
	local dark = F.target({ danger = 0, dark = true, flashlight = false, hiddenNear = false, chaseTime = 0, crewOut = 0, shock = 0 })
	local worst = F.target({ danger = 1, dark = true, flashlight = false, hiddenNear = true, chaseTime = 60, crewOut = 1, shock = 1 })
	T.eq(calm, 0)
	T.ok(dark > calm and dark < 0.3, "darkness alone is unsettling, not terrifying")
	T.eq(worst, 1, "clamped")
end)

T.test("weather: rain outside, a muffled drumming inside (louder near the storefront)", function()
	local W = C.WeatherController
	local outside, lvlOut = W.rainLevel(R.Vector3.new(0, 5, 700))
	local inside, lvlIn = W.rainLevel(R.Vector3.new(0, 5, 0))
	local _, lvlFront = W.rainLevel(R.Vector3.new(0, 5, 480))
	T.ok(outside and not inside)
	T.ok(lvlOut > lvlFront and lvlFront > lvlIn, "outside > storefront > deep inside")
end)

local failures = T.summary()
if failures > 0 then error("client tests failed") end
