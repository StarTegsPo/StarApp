--!nocheck
-- Server services smoke + behaviour test against the Roblox mock:
--   * every service module loads, Init()s and Start()s without errors
--   * the daily product spawner produces the right amount of products
--   * the monster's hearing state machine reacts correctly to sounds
--   python3 tests/bundle.py && luau tests/services.spec.luau
local R = require("./mock/Roblox")
local T = require("./TestKit")
local Loader = require("./mock/Loader")
local requireModule, Shared, Server = Loader.requireModule, Loader.Shared, Loader.Server

local World = Server:FindFirstChild("World")
local Services = Server:FindFirstChild("Services")
local layout = requireModule(World:FindFirstChild("SupermarketBuilder")).build()
local lobbyLayout = requireModule(World:FindFirstChild("LobbyBuilder")).build()

local ORDER = { "CharacterService", "DataManager", "PromoService", "ShopService", "ClassService", "NoiseManager", "HealthManager", "MovementManager", "FlashlightManager", "PickupService", "AdminService", "DiagnosticsService", "AchievementService", "HidingManager", "CartManager", "ProductManager", "HazardManager", "MonsterAI", "EventManager", "NoteManager", "UpgradeService", "ShiftDirector", "SideTaskService", "ItemService", "SignalService", "RoundManager", "GameManager", "LobbyManager" }
local S = { Layout = layout, LobbyLayout = lobbyLayout, Mode = "Single" }
T.test("world validator accepts the generated store", function()
	local ok, problems = requireModule(World:FindFirstChild("WorldValidator")).validate(layout)
	T.ok(ok, table.concat(problems, "; "))
end)
T.test("services load", function()
	S.MatchState = requireModule(Services:FindFirstChild("MatchState"))
	requireModule(Shared.Util.Net).init()
	for _, name in ORDER do
		S[name] = requireModule(Services:FindFirstChild(name))
		T.ok(S[name], name)
	end
end)
T.test("services Init + Start", function()
	for _, name in ORDER do
		S[name]:Init(S)
	end
	for _, name in ORDER do
		local ok, err = pcall(function()
			S[name]:Start()
		end)
		T.ok(ok, name .. " Start: " .. tostring(err))
	end
end)

T.test("ProductManager spawns needed + extra + decoys for every day", function()
	local GameConfig = requireModule(Shared.Config.GameConfig)
	local Quota = requireModule(Shared.Util.Quota)
	for day, cfg in GameConfig.Days do
		local required = S.ProductManager:StartDay(cfg.quota)
		T.eq(Quota.total(required), cfg.quota, "quota day " .. day)
		local folder = R.workspace:FindFirstChild("ActiveProducts")
		local needed, decoys = 0, 0
		for _, model in folder:FindFirstChild("Needed"):GetChildren() do
			T.ok(model:GetAttribute("Needed"), "only needed products in the highlight model")
			needed += 1
		end
		for _, model in folder:FindFirstChild("Other"):GetChildren() do
			T.ok(not model:GetAttribute("Needed"), "no needed products outside it")
			decoys += 1
		end
		T.eq(needed, cfg.quota, string.format("day %d: exactly the listed amount of needed products (quota %d)", day, cfg.quota))
		local problems = S.ProductManager:VerifySpawned()
		T.eq(#problems, 0, "every required product was placed: " .. table.concat(problems, ", "))
		T.ok(decoys > 0, "decoys spawned")
		T.eq(S.ProductManager:CollectedTotal(), 0)
		T.eq(S.ProductManager:IsQuotaComplete(), false)
	end
	S.ProductManager:EndDay()
	T.eq(#R.workspace:FindFirstChild("ActiveProducts"):FindFirstChild("Needed"):GetChildren(), 0, "cleared")
end)

T.test("products only count after being scanned at a checkout", function()
	local required = S.ProductManager:StartDay(5)
	local MS = S.MatchState
	local id = required[1].id
	T.eq(S.ProductManager:Deliver(id, nil), false, "cannot scan what is not in a cart")
	S.ProductManager:RegisterCarted(id)
	T.eq(S.ProductManager:CollectedTotal(), 0, "in cart is not collected yet")
	T.eq(S.ProductManager:InCartTotal(), 1)
	T.ok(string.find(MS.get("Objective"), "Find") ~= nil, "objective: " .. tostring(MS.get("Objective")))
	T.eq(S.ProductManager:Deliver(id, nil), true)
	T.eq(S.ProductManager:CollectedTotal(), 1)
	T.eq(S.ProductManager:InCartTotal(), 0)
	-- load everything that is still needed -> objective tells you to scan
	for _, entry in required do
		local remaining = entry.need - (if entry.id == id then 1 else 0)
		for _ = 1, remaining do S.ProductManager:RegisterCarted(entry.id) end
	end
	S.ProductManager:Publish()
	T.ok(string.find(MS.get("Objective"), "CHECKOUT") ~= nil, "objective: " .. tostring(MS.get("Objective")))
	T.eq(S.ProductManager:RemainingNeed(id), 0, "no more of that product needed")
	S.ProductManager:EndDay()
end)

T.test("event director: budgets, cooldowns and one major event at a time", function()
	local GameConfig = requireModule(Shared.Config.GameConfig)
	local log = {}
	local original = S.EventManager.RunEvent
	S.EventManager.RunEvent = function(self, name, elapsed)
		table.insert(log, { name = name, t = elapsed })
		return original(self, name, elapsed)
	end
	for day = 1, 5 do
		table.clear(log)
		S.MatchState.set("Phase", "Day")
		S.EventManager:StartDay(day, GameConfig.Days[day], GameConfig.Days[day].time)
		for t = 0, GameConfig.Days[day].time do
			S.EventManager:Tick(t)
		end
		local majors, lastMajor = 0, -math.huge
		local last = {}
		for _, e in log do
			local def = S.EventManager.Catalogue[e.name]
			T.ok(day >= def.minDay, e.name .. " before its first day")
			if last[e.name] then
				T.ok(e.t - last[e.name] >= def.cooldown, e.name .. " cooldown")
			end
			last[e.name] = e.t
			if def.major then
				majors += 1
				T.ok(e.t - lastMajor >= def.duration[1], "majors overlap on day " .. day)
				lastMajor = e.t
			end
		end
		T.ok(majors <= GameConfig.Days[day].events, "day " .. day .. " majors " .. majors)
		T.ok(#log >= 2, "day " .. day .. " had events: " .. #log)
		S.EventManager:StopDay()
	end
	S.EventManager.RunEvent = original
	S.MatchState.set("Phase", "Lobby")
end)

T.test("profile states: Missing before load, SessionOnly after, saving refused", function()
	local Players = R.game:GetService("Players")
	local p = R.Instance.new("Player")
	p.Name = "StateTester"
	p.UserId = -9
	p.Parent = Players
	T.eq(S.DataManager:GetState(p), "Missing")
	T.eq(S.DataManager:Get(p), nil, "no profile before loading")
	T.eq(S.PromoService:Redeem(p, "TEST_TOKENS").ok, false, "promo refused before the profile is ready")
	T.eq(S.ShopService:Action(p, "Buy", "beam_cold").ok, false, "shop refused before the profile is ready")
	local readyFired = false
	local c = S.DataManager.ProfileReady:Connect(function(who, state)
		if who == p then readyFired = state end
	end)
	S.DataManager:Load(p)
	c:Disconnect()
	T.eq(S.DataManager:GetState(p), "SessionOnly")
	T.eq(readyFired, "SessionOnly", "ProfileReady fired")
	T.eq(S.DataManager:AwaitProfileReady(p, 1), "SessionOnly")
	T.eq(S.DataManager:IsPersistent(p), false)
	T.eq(S.DataManager:Save(p, true), false, "a session-only profile is never written")
	T.eq(p:GetAttribute("ProfileState"), "SessionOnly")
end)
T.test("promo codes: reward once, never twice; shop buy + equip", function()
	S.PromoService:UseBuiltInOnly()
	local Players = R.game:GetService("Players")
	local p = R.Instance.new("Player")
	p.Name = "PromoTester"
	p.UserId = -7
	p.Parent = Players
	S.DataManager:Load(p)
	local before = S.DataManager:Get(p).tokens
	local r1 = S.PromoService:Redeem(p, "test_tokens")
	T.ok(r1.ok, r1.message)
	T.eq(S.DataManager:Get(p).tokens, before + 250)
	local r2 = S.PromoService:Redeem(p, "TEST_TOKENS")
	T.eq(r2.ok, false, "second use rejected")
	T.eq(S.DataManager:Get(p).tokens, before + 250, "no double reward")
	T.eq(S.PromoService:Redeem(p, "TEST_EXPIRED").ok, false, "expired")
	T.eq(S.PromoService:Redeem(p, "DOES_NOT_EXIST").ok, false)
	T.eq(S.PromoService:Redeem(p, { "table" }).ok, false, "garbage input")
	local r3 = S.PromoService:Redeem(p, "TEST_BADGE")
	T.ok(r3.ok and S.DataManager:Owns(p, "badge_tester"), "cosmetic granted")
	-- shop
	T.eq(S.ShopService:Action(p, "Buy", "badge_tester").ok, false, "promo item not buyable twice")
	T.eq(S.ShopService:Action(p, "Equip", "beam_uv").ok, false, "cannot equip unowned")
	local buy = S.ShopService:Action(p, "Buy", "beam_cold")
	T.ok(buy.ok, buy.message)
	T.eq(S.DataManager:Equipped(p, "Flashlight"), "beam_cold")
	T.eq(S.ShopService:Action(p, "Buy", "beam_uv").ok, false, "not enough tokens")
	T.eq(S.ShopService:Action(p, "Hack", "beam_uv").ok, false)
end)

T.test("classes: bought in the shop, equipped from the inventory, advantages only", function()
	local ClassConfig = requireModule(Shared.Config.ClassConfig)
	local ShopConfig = requireModule(Shared.Config.ShopConfig)
	local Players = R.game:GetService("Players")
	local p = R.Instance.new("Player")
	p.Name = "ClassTester"
	p.UserId = -8
	p.Parent = Players
	S.DataManager:Load(p)
	S.ClassService:Select(p, "Hacker")
	T.eq(S.ClassService:Get(p), "Universal", "invalid class rejected")
	S.ClassService:Select(p, "Technician")
	T.eq(S.ClassService:Get(p), "Universal", "a class you don't own can't be equipped")
	T.eq(S.ShopService:Action(p, "Buy", "class_Technician").ok, false, "not enough tokens")
	S.DataManager:AddTokens(p, 1000)
	local bought = S.ShopService:Action(p, "Buy", "class_Technician")
	T.ok(bought.ok, bought.message)
	T.eq(S.ClassService:Get(p), "Technician", "bought = equipped")
	T.eq(S.ClassService:Mod(p, "technician", false), true)
	T.eq(S.ShopService:Action(p, "Equip", "class_Universal").ok, true, "the free class is always owned")
	T.eq(S.ClassService:Get(p), "Universal")
	T.eq(S.ShopService:Action(p, "Equip", "class_Technician").ok, true, "owned classes stay in the inventory")
	T.eq(S.ClassService:Get(p), "Technician")
	-- no class has a drawback: every multiplier helps
	local better = { staminaDrain = -1, batteryDrain = -1, footstepNoise = -1, cartNoise = -1, breakerNoise = -1, staminaRegen = 1, cartSpeed = 1, markerRange = 1 }
	for _, id in ClassConfig.Order do
		local def = ClassConfig.get(id)
		T.ok(#def.passive > 10 and #def.details > 0 and def.icon ~= "", id .. " has a description and details")
		T.ok(ShopConfig.ById["class_" .. id] ~= nil, id .. " is sold in the shop")
		for key, value in def.mods do
			if type(value) == "number" then
				local dir = better[key]
				T.ok(dir ~= nil and (value - 1) * dir > 0, id .. "." .. key .. " is not a drawback")
			end
		end
	end
	T.eq(ClassConfig.get("Universal").price, 0)
end)

T.test("difficulty: 4 presets, each changes more than speed, ordered sensibly", function()
	local Difficulty = requireModule(Shared.Config.DifficultyConfig)
	local order = Difficulty.Order
	T.eq(#order, 4)
	local keys = { "eventGapMultiplier", "batteryMultiplier", "hideSpotFraction", "aggression", "extraBrokenLights", "quotaMultiplier", "timeMultiplier" }
	for _, id in order do
		for _, k in keys do
			T.ok(type(Difficulty.get(id)[k]) == "number", id .. "." .. k)
		end
	end
	for i = 2, #order do
		local a, b = Difficulty.get(order[i - 1]), Difficulty.get(order[i])
		T.ok(b.aggression >= a.aggression and b.hideSpotFraction <= a.hideSpotFraction and b.batteryMultiplier <= a.batteryMultiplier, order[i] .. " is harder than " .. order[i - 1])
	end
end)
T.test("lighting priority: outage > final > hunt > alert > base", function()
	local Difficulty = requireModule(Shared.Config.DifficultyConfig)
	local GameConfig = requireModule(Shared.Config.GameConfig)
	S.EventManager:StartDay(3, GameConfig.Days[3], 600, Difficulty.get("Normal"), 0)
	S.EventManager:SetLightFlag("alert", true)
	T.eq(S.MatchState.get("LightingState"), "Alert")
	S.EventManager:SetLightFlag("hunt", true)
	T.eq(S.MatchState.get("LightingState"), "Hunt")
	S.EventManager:SetLightFlag("final", true)
	T.eq(S.MatchState.get("LightingState"), "Final")
	S.MatchState.set("PowerOn", true)
	S.EventManager:PowerOutage(30)
	T.eq(S.MatchState.get("LightingState"), "Blackout")
	S.EventManager:RestorePower(nil)
	T.eq(S.MatchState.get("LightingState"), "Final")
	S.EventManager:StopDay()
	T.eq(S.MatchState.get("LightingState"), "Normal")
end)
T.test("difficulty seals a share of hiding spots", function()
	S.HidingManager:SetAvailableFraction(0.5)
	local sealed = 0
	for _, spot in layout.hideSpots do
		if spot:GetAttribute("Sealed") then sealed += 1 end
	end
	T.ok(sealed > 0 and sealed < #layout.hideSpots, "some, not all, sealed: " .. sealed)
	S.HidingManager:SetAvailableFraction(1)
	for _, spot in layout.hideSpots do
		T.ok(not spot:GetAttribute("Sealed"))
	end
end)

T.test("Chapter 1: 3 shifts with quotas 8 / 12 / 16, phases configured", function()
	local GameConfig = requireModule(Shared.Config.GameConfig)
	local mode = GameConfig.mode("Chapter1")
	T.eq(#mode.days, 3)
	T.eq(mode.days[1].quota, 8); T.eq(mode.days[2].quota, 12); T.eq(mode.days[3].quota, 16)
	T.ok(mode.phased and mode.sealWarehouse)
	for _, d in mode.days do
		T.ok(d.prep > 0 and d.shopping > 0 and d.tension > 0 and d.time > d.prep + d.shopping + d.tension, "phase timings fit in the day")
	end
	T.eq(#GameConfig.mode("Endless").days, 5, "the long mode is kept separately")
	T.eq(GameConfig.mode(nil).id, "Chapter1", "default mode")
end)
T.test("sealed warehouse: shutters close, no product placed there, quota exactly as shown", function()
	local MapLayout = requireModule(Shared.Config.MapLayout)
	S.HazardManager:SetWarehouseSealed(true)
	local closed = 0
	for _, shutter in layout.shutters do
		if shutter:GetAttribute("SealsWarehouse") and shutter:GetAttribute("Closed") then closed += 1 end
	end
	T.eq(closed, 6, "all six ways into the warehouse are shut")
	S.ProductManager:StartDay(20, true)
	T.eq(S.ProductManager:QuotaTotal(), 20, "requirement equals the requested quota")
	T.eq(#S.ProductManager:VerifySpawned(), 0)
	local folder = R.workspace:FindFirstChild("ActiveProducts")
	for _, model in folder:FindFirstChild("Needed"):GetChildren() do
		local zone = MapLayout.zoneAt(model.PrimaryPart.Position)
		T.ok(not zone or zone.id ~= "Warehouse", "product in the sealed warehouse")
	end
	S.ProductManager:EndDay()
	-- the creature never spawns in the sealed area
	S.MonsterAI:Spawn(1, requireModule(Shared.Config.DifficultyConfig).get("Normal"), {})
	local zone = MapLayout.zoneAt(S.MonsterAI:GetPosition())
	T.ok(not zone or zone.id ~= "Warehouse", "monster spawned in the sealed warehouse")
	S.MonsterAI:Despawn()
	S.HazardManager:SetWarehouseSealed(false)
end)
T.test("Chapter 1 director: no hunt events and no random blackout before the hunt", function()
	local GameConfig = requireModule(Shared.Config.GameConfig)
	local mode = GameConfig.mode("Chapter1")
	local log = {}
	local original = S.EventManager.RunEvent
	S.EventManager.RunEvent = function(self, name, elapsed)
		table.insert(log, name)
		return original(self, name, elapsed)
	end
	S.MatchState.set("Phase", "Day")
	S.EventManager:StartDay(3, mode.days[3], mode.days[3].time, requireModule(Shared.Config.DifficultyConfig).get("Nightmare"), 0.3, mode)
	for t = 0, mode.days[3].time do
		S.EventManager:Tick(t)
	end
	for _, name in log do
		local def = S.EventManager.Catalogue[name]
		T.ok(def.phase ~= "hunt" and name ~= "PowerOutage", "ran " .. name .. " before the hunt")
	end
	S.EventManager:StopDay()
	S.EventManager.RunEvent = original
	S.MatchState.set("Phase", "Lobby")
end)
T.test("blackout = a task: the breaker turns the light back on, the restorer is rewarded", function()
	local GameConfig = requireModule(Shared.Config.GameConfig)
	S.EventManager:StartDay(1, GameConfig.mode("Chapter1").days[1], 600, nil, 0, GameConfig.mode("Chapter1"))
	S.EventManager:Blackout()
	T.eq(S.MatchState.get("PowerOn"), false)
	T.eq(S.MatchState.get("PowerTask"), true, "the crew has a power task")
	local Players = R.game:GetService("Players")
	local p = R.Instance.new("Player")
	p.Name = "Electrician"
	p.UserId = -31
	p.Parent = Players
	S.DataManager:Load(p)
	local before = S.DataManager:Get(p).tokens
	S.EventManager:RestorePower(p)
	T.eq(S.MatchState.get("PowerOn"), true, "lights back on")
	T.eq(S.MatchState.get("PowerTask"), false, "task done")
	T.ok(S.DataManager:Get(p).tokens >= before + GameConfig.PowerTaskReward, "task reward (+ a daily task / achievement may pay too)")
	T.eq(S.DataManager:Get(p).stats.powerRestored, 1, "counted for achievements")
	S.EventManager:StopDay()
end)
T.test("evacuation: nobody alive = not complete; the exit zone covers the entrance", function()
	local MapLayout = requireModule(Shared.Config.MapLayout)
	local allInside = S.RoundManager:EvacuationStatus()
	T.eq(allInside, false)
	T.ok(MapLayout.inExit(R.Vector3.new(0, 3, 470)), "entrance is in the exit zone")
	T.ok(not MapLayout.inExit(R.Vector3.new(0, 3, 300)), "the shop floor is not")
	T.ok(MapLayout.inExit(layout.clockOut.Position), "the time clock marks the exit")
end)

T.test("audio manifest covers every sound, no invalid ids, gameplay cues first", function()
	local Manifest = requireModule(Shared.Config.AudioAssetManifest)
	local issues = Manifest.validate()
	T.eq(#issues, 0, table.concat(issues, "; "))
	local missing = Manifest.missing()
	T.ok(#missing > 0 and missing[1].entry.priority == 1, "priority-1 assets listed first")
	for _, item in missing do
		T.ok(item.status == "builtin" or item.status == "procedural", item.key .. " status " .. item.status)
	end
end)
T.test("every monster state has a warning signal; threat rises with danger", function()
	local MonsterConfig = requireModule(Shared.Config.MonsterConfig)
	for _, stateName in MonsterConfig.States do
		T.ok(MonsterConfig.Signals[stateName] ~= nil, "no signal for " .. stateName)
	end
	local sig = MonsterConfig.Signals
	T.ok(sig.PATROL.threat < sig.LISTENING.threat and sig.LISTENING.threat < sig.INVESTIGATE.threat and sig.INVESTIGATE.threat < sig.CHASE.threat)
	S.MonsterAI:Spawn(1, requireModule(Shared.Config.DifficultyConfig).get("Normal"), {})
	S.MonsterAI:ForceState("CHASE")
	T.eq(S.MatchState.get("MonsterThreat"), 3)
	S.MonsterAI:Despawn()
end)
T.test("difficulty ladder: each step is strictly more dangerous", function()
	local D = requireModule(Shared.Config.DifficultyConfig)
	for i = 2, #D.Order do
		local a, b = D.get(D.Order[i - 1]), D.get(D.Order[i])
		T.ok(b.calmMultiplier < a.calmMultiplier and b.huntGraceSeconds < a.huntGraceSeconds, b.id .. " calm/grace")
		T.ok(b.hearingMultiplier > a.hearingMultiplier and b.monsterSpeedMultiplier > a.monsterSpeedMultiplier, b.id .. " monster")
		T.ok(b.hideSpotFraction <= a.hideSpotFraction and b.batteryMultiplier <= a.batteryMultiplier, b.id .. " resources")
	end
	-- Chapter 1 phases still fit inside the shift on the slowest setting
	local mode = requireModule(Shared.Config.GameConfig).mode("Chapter1")
	for _, id in D.Order do
		local d = D.get(id)
		for _, day in mode.days do
			T.ok((day.prep + day.shopping + day.tension) * d.calmMultiplier + d.huntGraceSeconds < day.time * d.timeMultiplier, id .. " phases fit")
		end
	end
end)

T.test("shelf pickups: batteries + spicy chips on free shelf spots, never on a product", function()
	local GameConfig = requireModule(Shared.Config.GameConfig)
	S.ProductManager:StartDay(12, false)
	S.PickupService:SpawnForDay(1)
	local pickups = R.workspace:FindFirstChild("Pickups"):GetChildren()
	local batteries, chips = 0, 0
	local productAt = {}
	for _, model in R.workspace:FindFirstChild("ActiveProducts"):FindFirstChild("Needed"):GetChildren() do
		local pos = model.PrimaryPart.Position
		productAt[string.format("%.1f,%.1f,%.1f", pos.X, pos.Y, pos.Z)] = true
	end
	for _, model in pickups do
		if model.Name == "ShelfBattery" then batteries += 1 elseif model.Name == "SpicyChips" then chips += 1 end
		T.ok(model.PrimaryPart:FindFirstChildOfClass("ProximityPrompt") ~= nil, model.Name .. " has a prompt")
		T.ok(model.PrimaryPart.Position.Y > 1, model.Name .. " sits on a shelf, not the floor")
	end
	T.eq(batteries, GameConfig.Flashlight.ShelfBatteries)
	T.eq(chips, GameConfig.SpicyChips.PerShift)
	T.eq(#S.ProductManager:VerifySpawned(), 0, "products unaffected")
	S.PickupService:Clear()
	S.ProductManager:EndDay()
	T.eq(#R.workspace:FindFirstChild("Pickups"):GetChildren(), 0)
end)
T.test("spicy chips boost: timed, refills stamina, cleared on reset", function()
	local Players = R.game:GetService("Players")
	local p = R.Instance.new("Player")
	p.Name = "ChipsTester"
	p.UserId = -11
	p.Parent = Players
	p:SetAttribute("Stamina", 10)
	T.eq(S.PickupService:IsBoosted(p), false)
	S.PickupService:Boost(p)
	T.eq(S.PickupService:IsBoosted(p), true)
	T.eq(p:GetAttribute("Stamina"), 100, "stamina refilled")
	S.MovementManager:ResetStamina(p)
	T.eq(S.PickupService:IsBoosted(p), false, "boost cleared on a new shift / respawn")
	local GameConfig = requireModule(Shared.Config.GameConfig)
	T.ok(GameConfig.Movement.Sprint * GameConfig.SpicyChips.RunSpeedMultiplier * GameConfig.Movement.PushMultiplier > requireModule(Shared.Config.MonsterConfig).speedFor("CHASE", 5, 1), "boosted sprint escapes even a day-5 chase")
end)
T.test("cart rules: 5 products, a crash is the loudest noise; safe zone + drop-in idle outside a shift", function()
	local GameConfig = requireModule(Shared.Config.GameConfig)
	local NoiseConfig = requireModule(Shared.Config.NoiseConfig)
	T.eq(GameConfig.CartCapacity, 5)
	T.ok(GameConfig.StarterCart)
	T.eq(NoiseConfig.Impulses.CartBumpMin, 1)
	for name, value in NoiseConfig.Impulses do
		T.ok(value <= NoiseConfig.Impulses.CartBumpMin, name .. " is louder than a cart crash")
	end
	T.eq(S.GameManager:CanDropIn(1), false, "no shift running -> nothing to drop into")
	local MapLayout = requireModule(Shared.Config.MapLayout)
	T.ok(MapLayout.inExit(MapLayout.ExitCenter), "exit center inside the safe zone")
	T.ok(MapLayout.inCheckout(R.Vector3.new(0, 3, 370)), "checkout lanes right next to the exit")
	local sign = R.workspace:FindFirstChild("SafeZoneBillboard", true)
	T.ok(sign ~= nil, "SAFE ZONE billboard built")
end)

T.test("cart: exactly 5 slots, reservations count, scanning frees a slot", function()
	local GameConfig = requireModule(Shared.Config.GameConfig)
	S.CartManager:SpawnForDay(1)
	local model = R.workspace:FindFirstChild("Carts"):GetChildren()[1]
	T.ok(model ~= nil, "a cart exists")
	for i = 1, GameConfig.CartCapacity do
		T.ok(S.CartManager:Reserve(model), "slot " .. i)
	end
	T.eq(S.CartManager:Reserve(model), false, "sixth product does not fit")
	for _ = 1, GameConfig.CartCapacity do
		T.ok(S.CartManager:AddItem(model, "Milk"))
	end
	T.eq(model:GetAttribute("Items"), 5)
	T.eq(S.CartManager:FreeSlots(model), 0)
	T.eq(#model:FindFirstChild("Contents"):GetChildren(), 5, "five products visible in the basket")
	T.eq(GameConfig.HandCarry, false, "no hand inventory")
	S.CartManager:Clear()
end)

T.test("admin panel: only admins, give and take tokens, never below zero", function()
	local GameConfig = requireModule(Shared.Config.GameConfig)
	T.ok(table.find(GameConfig.AdminUsernames, "Amir453567") and table.find(GameConfig.AdminUsernames, "Lovely_CJGF"), "both admins configured")
	local Players = R.game:GetService("Players")
	local admin = R.Instance.new("Player")
	admin.Name = "Amir453567"
	admin.UserId = -21
	admin.Parent = Players
	local other = R.Instance.new("Player")
	other.Name = "RandomPlayer"
	other.UserId = -22
	other.Parent = Players
	S.DataManager:Load(other)
	rawset(Players, "GetPlayerByUserId", function(_, id)
		if id == -22 then return other elseif id == -21 then return admin end
		return nil
	end)
	T.eq(S.AdminService:Action(admin, "Give", -22, 100).ok, false, "a matching NAME alone is not enough (UserId required)")
	table.insert(GameConfig.Admins, -21) -- stands in for the UserId resolved from "Amir453567"
	S.AdminService:Reload()
	T.eq(S.AdminService:Action(other, "Give", -22, 100).ok, false, "a normal player is refused")
	local before = S.DataManager:Get(other).tokens
	local give = S.AdminService:Action(admin, "Give", -22, 250)
	T.ok(give.ok, give.message)
	T.eq(S.DataManager:Get(other).tokens, before + 250)
	local take = S.AdminService:Action(admin, "Take", -22, 999999)
	T.ok(take.ok, take.message)
	T.eq(S.DataManager:Get(other).tokens, 0, "never negative")
	T.eq(S.AdminService:Action(admin, "Give", -22, -5).ok, false, "negative amounts refused")
	T.eq(S.AdminService:Action(admin, "Give", -99, 5).ok, false, "offline target refused")
end)

T.test("diagnostics: healthy store passes, a missing key object blocks the shift", function()
	local ok = S.DiagnosticsService:PreMatch("Chapter1")
	T.ok(ok.ok, table.concat(ok.critical, "; "))
	local breaker = layout.breaker
	layout.breaker = nil
	local bad = S.DiagnosticsService:PreMatch("Chapter1")
	layout.breaker = breaker
	T.eq(bad.ok, false, "missing breaker is critical")
	T.ok(string.find(bad.critical[1], "breaker") ~= nil, bad.critical[1] or "")
	local spots = layout.spawnCount
	layout.spawnCount = 10
	T.eq(S.DiagnosticsService:PreMatch("Chapter1").ok, false, "not enough product spots for the quota")
	layout.spawnCount = spots
	local live = S.DiagnosticsService:Run(false)
	T.ok(live.info.version ~= nil and live.info.netErrors ~= nil, "report has info")
end)
T.test("no duplicates: extra carts merge into one, products returned to a shelf exactly once", function()
	local Players = R.game:GetService("Players")
	local p = R.Instance.new("Player")
	p.Name = "DupTester"
	p.UserId = -41
	p.Parent = Players
	S.ProductManager:StartDay(8, false)
	S.CartManager:SpawnForDay(2)
	local carts = R.workspace:FindFirstChild("Carts"):GetChildren()
	carts[1]:SetAttribute("Owner", -41)
	carts[2]:SetAttribute("Owner", -41)
	S.CartManager:AddItem(carts[2], "Milk")
	S.ProductManager:RegisterCarted("Milk")
	local before = #R.workspace:FindFirstChild("Carts"):GetChildren()
	T.eq(S.CartManager:RemoveDuplicateCarts(p), 1)
	T.eq(#R.workspace:FindFirstChild("Carts"):GetChildren(), before - 1, "one cart removed")
	local total = 0
	for _, c in R.workspace:FindFirstChild("Carts"):GetChildren() do
		total += c:GetAttribute("Items") or 0
	end
	T.eq(total, 1, "the product moved, not duplicated")
	-- returning a product that is not in any cart does nothing
	T.eq(S.ProductManager:ReturnToShelf("Bananas"), false)
	S.CartManager:Clear()
	S.ProductManager:EndDay()
end)

T.test("cart crash = a real obstacle in front of the basket, never thin air", function()
	S.CartManager:SpawnForDay(1)
	local model = R.workspace:FindFirstChild("Carts"):GetChildren()[1]
	-- open floor in the middle of an aisle crossing: nothing ahead
	model:PivotTo(R.CFrame.new(-80, 0.1, 400))
	T.eq(S.CartManager.ObstacleAhead(model), false, "empty space is not a crash")
	-- a wall right in front of the basket
	local wall = R.Instance.new("Part")
	wall.Size = R.Vector3.new(10, 10, 1)
	wall.CanCollide = true
	wall.Position = R.Vector3.new(-80, 5, 400 - 2.6)
	wall.Parent = R.workspace
	T.eq(S.CartManager.ObstacleAhead(model), true, "the wall is detected")
	wall.CanCollide = false
	T.eq(S.CartManager.ObstacleAhead(model), false, "non-colliding decoration is ignored")
	wall:Destroy()
	S.CartManager:Clear()
end)

T.test("achievements + daily tasks: progress from server stats, each reward paid exactly once", function()
	local AchievementConfig = requireModule(Shared.Config.AchievementConfig)
	local Players = R.game:GetService("Players")
	local p = R.Instance.new("Player")
	p.Name = "AchTester"
	p.UserId = -51
	p.Parent = Players
	S.DataManager:Load(p)
	local profile = S.DataManager:Get(p)
	local before = profile.tokens
	S.DataManager:AddStat(p, "gamesPlayed", 1) -- CLOCKED IN (+50), maybe a daily task too
	T.ok(profile.achievements.FirstShift ~= nil, "achievement recorded")
	local after = profile.tokens
	T.ok(after >= before + 50, "reward paid")
	S.AchievementService:Check(p, nil, nil)
	S.AchievementService:Check(p, nil, nil)
	T.eq(profile.tokens, after, "re-checking never pays twice")
	-- daily tasks: today's 3 tasks, different stats, deterministic per date
	local tasks = AchievementConfig.tasksFor("20261130")
	T.eq(#tasks, 3)
	T.ok(tasks[1].stat ~= tasks[2].stat and tasks[2].stat ~= tasks[3].stat and tasks[1].stat ~= tasks[3].stat, "distinct stats")
	T.eq(AchievementConfig.tasksFor("20261130")[1].id, tasks[1].id, "same tasks for everybody that day")
	-- a new day resets the daily progress (claimed tasks can be done again tomorrow)
	profile.daily = { day = "20000101", progress = { productsCollected = 99 }, claimed = { Scan10 = true } }
	S.AchievementService:Check(p, nil, nil)
	T.ok(profile.daily.day ~= "20000101" and (profile.daily.progress.productsCollected or 0) == 0, "reset at the new day")
end)

T.test("shapliki: separate currency, a reward id pays once, spending never goes negative", function()
	local Players = R.game:GetService("Players")
	local p = R.Instance.new("Player")
	p.Name = "ShapTester"
	p.UserId = -61
	p.Parent = Players
	S.DataManager:Load(p)
	local profile = S.DataManager:Get(p)
	local tokens = profile.tokens
	T.eq(profile.shapliki, 0)
	T.ok(S.DataManager:AddShapliki(p, 50, "runA:d1"), "paid")
	T.eq(S.DataManager:AddShapliki(p, 50, "runA:d1"), false, "the same shift is never paid twice (rejoin / retry)")
	T.eq(profile.shapliki, 50)
	T.eq(profile.tokens, tokens, "tokens untouched: a separate currency")
	T.eq(S.DataManager:AddShapliki(p, -10, "x"), false, "no negative rewards")
	T.eq(S.DataManager:SpendShapliki(p, 51), false, "not enough")
	T.eq(profile.shapliki, 50)
	S.DataManager:RecordShift(p, { t = 1, result = "Victory", shapliki = 50 })
	T.eq(#profile.history, 1)
	T.ok(S.DataManager:Unlock(p, "cond_Storm"))
	T.eq(S.DataManager:Unlock(p, "cond_Storm"), false, "collections unlock once")
end)

T.test("item shop: the server checks price, balance and stack; nothing from the client is trusted", function()
	local ItemConfig = requireModule(Shared.Config.ItemConfig)
	local Players = R.game:GetService("Players")
	local p = R.Instance.new("Player")
	p.Name = "ShopTester"
	p.UserId = -62
	p.Parent = Players
	S.DataManager:Load(p)
	local profile = S.DataManager:Get(p)
	local bomb = ItemConfig.Items.NoiseBomb
	T.eq(S.ItemService:Buy(p, "NoiseBomb").ok, false, "no shapliki")
	T.eq(S.ItemService:Buy(p, "FreeStuff").ok, false, "unknown item")
	S.DataManager:AddShapliki(p, bomb.cost * 10, "test:buy")
	local r = S.ItemService:Buy(p, "NoiseBomb")
	T.ok(r.ok, r.message)
	T.eq(profile.shapliki, bomb.cost * 9, "price taken from the server config")
	T.eq(S.DataManager:ItemCount(p, "NoiseBomb"), 1)
	for _ = 1, bomb.maxOwned + 3 do
		S.ItemService:Buy(p, "NoiseBomb")
	end
	T.eq(S.DataManager:ItemCount(p, "NoiseBomb"), bomb.maxOwned, "stack limit")
	local spent = bomb.cost * 10 - profile.shapliki
	T.eq(spent, bomb.cost * bomb.maxOwned, "paid exactly for what was given")
	-- outside a shift the tool can't be used and nothing is consumed
	local ok = S.ItemService:Use(p, "NoiseBomb", R.Vector3.new(0, 0, -1))
	T.eq(ok, false)
	T.eq(S.DataManager:ItemCount(p, "NoiseBomb"), bomb.maxOwned)
end)

T.test("optional tasks: placed on a reachable point, completed once, cleared at the end of the day", function()
	local HttpService = R.game:GetService("HttpService")
	S.SideTaskService:EndDay()
	T.ok(S.SideTaskService:SpawnNow("Repair", "SalesFloor"), "repair task placed")
	T.ok(S.SideTaskService:SpawnNow("LostKeys", "StaffWing"), "keys task placed")
	local list = HttpService:JSONDecode(S.MatchState.get("SideTasks"))
	T.eq(#list, 2)
	T.ok(R.workspace:FindFirstChild("SideTasks"):FindFirstChild("FaultyPanel"), "a real object to repair")
	local id = list[1].id
	T.ok(S.SideTaskService:Complete(id, nil))
	T.eq(S.SideTaskService:Complete(id, nil), false, "never twice")
	T.eq(S.SideTaskService:CompletedCount(), 1)
	T.eq(R.workspace:FindFirstChild("SideTasks"):FindFirstChild("FaultyPanel"), nil, "the panel is gone once fixed")
	S.SideTaskService:EndDay()
	T.eq(S.MatchState.get("SideTasks"), "[]")
	T.eq(R.workspace:FindFirstChild("SideTasks"), nil, "cleaned up")
end)

T.test("shift director: conditions change real values; incidents are compatible; everything cleaned", function()
	local HttpService = R.game:GetService("HttpService")
	S.ShiftDirector:SetConditions({ "Stocktake", "RushHour", "WetFloors" }, 1234)
	local list = S.ShiftDirector:GetConditions()
	T.eq(#list, 2, "forged list sanitised")
	T.eq(S.ShiftDirector:Value("extraQuota", 0), 2)
	T.eq(S.ShiftDirector:Value("movementNoise", 1), 1.25)
	T.eq(S.ShiftDirector:Value("timeMultiplier", 1), 1.15)
	S.ShiftDirector:BeginDay(2, requireModule(Shared.Config.DifficultyConfig).get("Nightmare"))
	local today = HttpService:JSONDecode(S.MatchState.get("Conditions"))
	T.ok(#today == 3, "Nightmare: an incident every day (" .. #today .. ")")
	T.ok(S.ShiftDirector:GetIncident() ~= nil)
	S.ShiftDirector:BeginDay(2, requireModule(Shared.Config.DifficultyConfig).get("Nightmare"))
	T.eq(HttpService:JSONDecode(S.MatchState.get("Conditions"))[3], today[3], "same seed + day = same incident")
	-- thunder masks noise briefly
	T.eq(S.ShiftDirector:NoiseMask(nil), 1)
	S.ShiftDirector:Reset()
	T.eq(S.MatchState.get("Conditions"), "[]")
	T.eq(S.ShiftDirector:Value("extraQuota", 0), 0)
end)

T.test("team signals: only during a live shift, rate limited by the server", function()
	local Players = R.game:GetService("Players")
	local p = R.Instance.new("Player")
	p.Name = "SignalTester"
	p.UserId = -63
	p.Parent = Players
	T.eq(S.SignalService:Send(p, "Danger"), false, "not in a shift")
	T.eq(S.SignalService:Send(p, "Nonsense"), false, "unknown kind")
end)

-- monster hearing behaviour --------------------------------------------
local Difficulty = requireModule(Shared.Config.DifficultyConfig)
local fakePlayer = setmetatable({ Name = "Tester", Parent = true }, { __index = function() return nil end })
local function spawnMonster(day)
	S.MonsterAI:Spawn(day or 1, Difficulty.get("Normal"), {})
	S.MonsterAI:SetGrace(-1)
	return S.MonsterAI:GetPosition()
end
local function hear(pos, offset, loudness, kind, source)
	S.NoiseManager.Heard:Fire({ position = pos + offset, loudness = loudness, source = source, kind = kind, time = os.clock() })
end

T.test("patrol tour: it visits most sectors of the store and avoids the safe zone", function()
	local MonsterConfig = requireModule(Shared.Config.MonsterConfig)
	local MapLayout = requireModule(Shared.Config.MapLayout)
	S.MonsterAI:Spawn(1, requireModule(Shared.Config.DifficultyConfig).get("Normal"), {})
	local sectors, goals = {}, {}
	local size = MonsterConfig.Patrol.SectorSize
	for _, wp in layout.waypoints do
		sectors[string.format("%d:%d", math.floor(wp.position.X / size), math.floor(wp.position.Z / size))] = true
	end
	local total = 0
	for _ in sectors do total += 1 end
	local seen, nearExit = {}, 0
	for _ = 1, 60 do
		local goal = S.MonsterAI:DebugPatrolGoal()
		local key = string.format("%d:%d", math.floor(goal.X / size), math.floor(goal.Z / size))
		seen[key] = true
		if MapLayout.inExit(goal) then nearExit += 1 end
		table.insert(goals, goal)
	end
	local covered = 0
	for _ in seen do covered += 1 end
	T.ok(covered >= math.floor(total * 0.6), string.format("covered %d of %d sectors", covered, total))
	T.eq(nearExit, 0, "never patrols into the safe zone")
	S.MonsterAI:Despawn()
end)
T.test("faint sound = SUSPICIOUS, a second sound = investigate; it never gets the exact position", function()
	local p = spawnMonster()
	hear(p, R.Vector3.new(32, 0, 0), 0.24, "Movement", fakePlayer) -- walking, 32 studs away: faint
	T.eq(S.MonsterAI:GetState(), "SUSPICIOUS")
	hear(p, R.Vector3.new(30, 0, 0), 0.24, "Movement", fakePlayer)
	T.eq(S.MonsterAI:GetState(), "INVESTIGATE")
	-- the investigated point is a GUESS near the sound, not the sound itself
	local errors = 0
	for _ = 1, 10 do
		local q = spawnMonster()
		hear(q, R.Vector3.new(120, 0, 0), 1, "Event", nil)
		local guess = S.MonsterAI:Debug().target
		if guess and (guess - (q + R.Vector3.new(120, 0, 0))).Magnitude > 0.01 then errors += 1 end
	end
	T.ok(errors >= 8, "localization error applied: " .. errors .. "/10")
	S.MonsterAI:Despawn()
end)

T.test("personalities: five profiles that really change the behaviour", function()
	local MonsterConfig = requireModule(Shared.Config.MonsterConfig)
	T.eq(#MonsterConfig.ProfileOrder, 5)
	-- aggressive hunts sooner than cautious for the same repeated footsteps
	local function chaseAfter(profileName)
		S.MonsterAI:SetProfile(profileName)
		local p = spawnMonster()
		local n = 0
		for i = 1, 20 do
			hear(p, R.Vector3.new(16, 0, 0), 0.24, "Movement", fakePlayer)
			if S.MonsterAI:GetState() == "CHASE" then n = i break end
		end
		S.MonsterAI:Despawn()
		return if n == 0 then 99 else n
	end
	local aggressive, cautious = chaseAfter("Aggressive"), chaseAfter("Cautious")
	T.ok(aggressive < cautious, string.format("aggressive %d steps vs cautious %d", aggressive, cautious))
	S.MonsterAI:SetProfile("Standard")
	T.eq(S.MonsterAI:GetProfile(), "Standard")
end)
T.test("monster ignores a sneaking player 30 studs away", function()
	local p = spawnMonster()
	for _ = 1, 10 do hear(p, R.Vector3.new(30, 0, 0), 0.09, "Movement", fakePlayer) end
	T.eq(S.MonsterAI:GetState(), "PATROL")
end)
T.test("monster ignores walking 45 studs away", function()
	local p = spawnMonster()
	for _ = 1, 6 do hear(p, R.Vector3.new(0, 0, 45), 0.24, "Movement", fakePlayer) end
	T.eq(S.MonsterAI:GetState(), "PATROL")
end)
T.test("walking 20 studs away makes it stop and listen", function()
	local p = spawnMonster()
	hear(p, R.Vector3.new(20, 0, 0), 0.24, "Movement", fakePlayer)
	T.eq(S.MonsterAI:GetState(), "LISTENING")
end)
T.test("repeated close footsteps escalate into a chase", function()
	local p = spawnMonster()
	for _ = 1, 8 do hear(p, R.Vector3.new(14, 0, 0), 0.24, "Movement", fakePlayer) end
	T.eq(S.MonsterAI:GetState(), "CHASE")
end)
T.test("a sprint 60 studs away is enough to hunt you", function()
	local p = spawnMonster()
	hear(p, R.Vector3.new(60, 0, 0), 0.68, "Movement", fakePlayer)
	local st = S.MonsterAI:GetState()
	T.ok(st == "INVESTIGATE" or st == "LISTENING" or st == "CHASE", st)
	hear(p, R.Vector3.new(58, 0, 0), 0.68, "Movement", fakePlayer)
	T.eq(S.MonsterAI:GetState(), "CHASE")
end)
T.test("environment noises cause investigation but never a chase", function()
	local p = spawnMonster()
	for _ = 1, 5 do hear(p, R.Vector3.new(90, 0, 0), 0.85, "Event", nil) end
	-- a very loud sound: it RUSHES there (investigate at a run), but no chase
	T.eq(S.MonsterAI:GetState(), "INVESTIGATE")
end)
T.test("loud sound = it runs there faster than a walking player; quiet = listens first", function()
	local GameConfig = requireModule(Shared.Config.GameConfig)
	local MonsterConfig = requireModule(Shared.Config.MonsterConfig)
	local p = spawnMonster()
	hear(p, R.Vector3.new(70, 0, 0), 1, "Event", nil) -- e.g. a cart crash far away
	T.eq(S.MonsterAI:GetState(), "INVESTIGATE")
	local hum = R.workspace:FindFirstChild("Monster"):FindFirstChildWhichIsA("Model"):FindFirstChildOfClass("Humanoid")
	T.ok(hum.WalkSpeed >= MonsterConfig.speedFor("RUSH", 1, 0.5), "rush speed " .. hum.WalkSpeed)
	T.ok(MonsterConfig.speedFor("RUSH", 1, 1) > GameConfig.Movement.Run * GameConfig.Movement.PushMultiplier, "rush outruns a running player with a cart")
	T.ok(MonsterConfig.speedFor("PATROL", 1, 1) > GameConfig.Movement.Walk, "patrol is faster than walking")
	local push = GameConfig.Movement.PushMultiplier
	local cartSprint, cartRun = GameConfig.Movement.Sprint * push, GameConfig.Movement.Run * push
	for d = 1, 3 do
		local chase = MonsterConfig.speedFor("CHASE", d, 1)
		T.ok(chase < cartSprint, "Chapter 1 day " .. d .. ": a sprint with the cart outruns the chase")
		T.ok(chase > cartRun, "day " .. d .. ": running (not sprinting) gets caught")
	end
	local q = spawnMonster()
	hear(q, R.Vector3.new(20, 0, 0), 0.24, "Movement", fakePlayer)
	T.eq(S.MonsterAI:GetState(), "LISTENING")
end)
T.test("thrown items lure but don't make it hunt the thrower", function()
	local p = spawnMonster()
	for _ = 1, 4 do hear(p, R.Vector3.new(25, 0, 0), 0.7, "Drop", fakePlayer) end
	T.ok(S.MonsterAI:GetState() ~= "CHASE", "state " .. S.MonsterAI:GetState())
end)
T.test("out-of-range sprint is not heard", function()
	local p = spawnMonster()
	hear(p, R.Vector3.new(220, 0, 0), 0.68, "Movement", fakePlayer)
	T.eq(S.MonsterAI:GetState(), "PATROL")
end)
T.test("grace period ignores everything", function()
	local p = spawnMonster()
	S.MonsterAI:SetGrace(10)
	hear(p, R.Vector3.new(5, 0, 0), 1, "Movement", fakePlayer)
	T.eq(S.MonsterAI:GetState(), "PATROL")
end)
T.test("day 5 monster hears farther than day 1", function()
	local p = spawnMonster(1)
	hear(p, R.Vector3.new(36, 0, 0), 0.24, "Movement", fakePlayer)
	local day1 = S.MonsterAI:GetState()
	p = spawnMonster(5)
	hear(p, R.Vector3.new(36, 0, 0), 0.24, "Movement", fakePlayer)
	local day5 = S.MonsterAI:GetState()
	T.eq(day1, "PATROL", "day 1")
	T.eq(day5, "LISTENING", "day 5")
end)
T.test("it hears better standing still than while chasing (self-noise)", function()
	spawnMonster()
	S.MonsterAI:ForceState("IDLE")
	local idle = S.MonsterAI:Debug().sensitivity
	S.MonsterAI:ForceState("CHASE")
	local chasing = S.MonsterAI:Debug().sensitivity
	T.ok(idle > chasing * 1.4, string.format("idle %.2f vs chase %.2f", idle, chasing))
end)
T.test("zone heat remembers which area was noisy", function()
	local p = spawnMonster()
	for _ = 1, 3 do hear(p, R.Vector3.new(30, 0, 0), 0.4, "Event", nil) end
	local MapLayout = requireModule(Shared.Config.MapLayout)
	local zone = MapLayout.zoneAt(p + R.Vector3.new(30, 0, 0))
	T.eq(S.MonsterAI:Debug().hottestZone, zone and zone.id, "hottest zone")
end)
T.test("hearing someone get into a nearby hiding spot marks it suspicious (only when audible)", function()
	S.MonsterAI:Spawn(1, Difficulty.get("Normal"), {})
	S.MonsterAI:SetGrace(-1)
	local spot = layout.hideSpots[1]
	local inside = spot:FindFirstChild("Inside").Position
	local model = R.workspace:FindFirstChild("Monster"):GetChildren()[1]
	-- far away: the locker door is not heard
	model:PivotTo(R.CFrame.new(inside + R.Vector3.new(80, 4, 0)))
	hear(inside, R.Vector3.new(0, 0, 0), 0.22, "Hide", fakePlayer)
	T.eq(S.MonsterAI:Debug().suspicious, 0, "not heard from 80 studs")
	-- 15 studs away: it hears the door and remembers the spot
	model:PivotTo(R.CFrame.new(inside + R.Vector3.new(15, 4, 0)))
	hear(inside, R.Vector3.new(0, 0, 0), 0.22, "Hide", fakePlayer)
	T.ok(S.MonsterAI:Debug().suspicious >= 1, "spot marked")
end)
T.test("losing the chased player: LOSING_TARGET, then it keeps listening", function()
	local p = spawnMonster()
	for _ = 1, 3 do hear(p, R.Vector3.new(20 + _ * 4, 0, 0), 0.68, "Movement", fakePlayer) end
	T.eq(S.MonsterAI:GetState(), "CHASE")
	S.MonsterAI:Step() -- the fake player is not an active match player -> target lost
	T.eq(S.MonsterAI:GetState(), "LOSING_TARGET", "first it slows down and walks to its guess")
	-- regression: after the LOSING_TARGET beat it must move on to search / ambush
	local t0 = os.clock()
	while os.clock() - t0 < 2.8 do end -- the beat lasts 1.6-2.6 s (real clock)
	S.MonsterAI:Step()
	local after = S.MonsterAI:GetState()
	T.ok(after == "SEARCHING" or after == "LISTENING", "after losing the target: " .. after)
	S.MonsterAI:ForceState("LOSING_TARGET")
	-- while losing the target it still reacts to new sounds
	hear(p, R.Vector3.new(30, 0, 0), 0.6, "Event", nil)
	T.eq(S.MonsterAI:GetState(), "INVESTIGATE")
end)
T.test("noise bomb (Decoy): it investigates, never chases anyone; the same trick works less", function()
	local p = spawnMonster()
	hear(p, R.Vector3.new(40, 0, 0), 0.62, "Decoy", nil)
	local first = S.MonsterAI:GetState()
	T.ok(first == "INVESTIGATE" or first == "LISTENING" or first == "SUSPICIOUS", "reacts: " .. first)
	for _ = 1, 6 do hear(p, R.Vector3.new(40, 0, 0), 0.62, "Decoy", nil) end
	T.ok(S.MonsterAI:GetState() ~= "CHASE", "a decoy never makes it hunt a player")
	T.ok(S.MonsterAI:Debug().memories > 0, "remembered as heard sounds")
end)
T.test("a search that finds nothing is remembered: the creature moves on", function()
	local p = spawnMonster()
	hear(p, R.Vector3.new(30, 0, 0), 0.5, "Event", nil)
	S.MonsterAI:ForceState("SEARCHING")
	T.ok(S.MonsterAI:Debug().failedSearches ~= nil)
end)
T.test("Nightmare only: the advanced director searches longer; other modes unchanged", function()
	local normal = Difficulty.get("Normal")
	local nightmare = Difficulty.get("Nightmare")
	T.eq(normal.advanced, nil)
	T.ok(nightmare.advanced.searchDuration > 1 and nightmare.advanced.memoryDuration > 1)
	S.MonsterAI:Spawn(1, nightmare, {})
	S.MonsterAI:SetGrace(-1)
	T.ok(S.MonsterAI:IsActive())
end)
T.test("performance: one creature think step and one heard sound stay cheap (measured)", function()
	local p = spawnMonster(3)
	local steps = 300
	local t0 = os.clock()
	for _ = 1, steps do
		S.MonsterAI:Step()
	end
	local stepMs = (os.clock() - t0) * 1000 / steps
	local t1 = os.clock()
	for i = 1, steps do
		hear(p, R.Vector3.new(60 + (i % 7), 0, 40), 0.3, "Movement", fakePlayer)
	end
	local hearMs = (os.clock() - t1) * 1000 / steps
	print(string.format("    MonsterAI: %.3f ms per think step (10 Hz), %.3f ms per heard sound (luau CLI, mock)", stepMs, hearMs))
	T.ok(stepMs < 5, "think step " .. stepMs)
	T.ok(hearMs < 2, "hearing " .. hearMs)
end)
S.MonsterAI:Despawn()

local failures = T.summary()
if failures > 0 then error("service tests failed") end
