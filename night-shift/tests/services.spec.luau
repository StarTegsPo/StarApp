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

local ORDER = { "CharacterService", "DataManager", "NoiseManager", "HealthManager", "MovementManager", "FlashlightManager", "HidingManager", "CartManager", "ProductManager", "HazardManager", "MonsterAI", "EventManager", "RoundManager", "GameManager", "LobbyManager" }
local S = { Layout = layout, LobbyLayout = lobbyLayout, Mode = "Single" }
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
		for _, model in folder:GetChildren() do
			if model:GetAttribute("Needed") then needed += 1 else decoys += 1 end
		end
		T.ok(needed >= cfg.quota, string.format("day %d: %d needed products for quota %d", day, needed, cfg.quota))
		T.ok(decoys > 0, "decoys spawned")
		T.eq(S.ProductManager:CollectedTotal(), 0)
		T.eq(S.ProductManager:IsQuotaComplete(), false)
	end
	S.ProductManager:EndDay()
	T.eq(#R.workspace:FindFirstChild("ActiveProducts"):GetChildren(), 0, "cleared")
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
	T.ok(S.MonsterAI:GetState() == "LISTENING" or S.MonsterAI:GetState() == "CHASE")
	hear(p, R.Vector3.new(58, 0, 0), 0.68, "Movement", fakePlayer)
	T.eq(S.MonsterAI:GetState(), "CHASE")
end)
T.test("environment noises cause investigation but never a chase", function()
	local p = spawnMonster()
	for _ = 1, 5 do hear(p, R.Vector3.new(90, 0, 0), 0.85, "Event", nil) end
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
T.test("losing the chased player leads to a search or an ambush, never back to patrol", function()
	local p = spawnMonster()
	for _ = 1, 3 do hear(p, R.Vector3.new(20 + _ * 4, 0, 0), 0.68, "Movement", fakePlayer) end
	T.eq(S.MonsterAI:GetState(), "CHASE")
	S.MonsterAI:Step() -- the fake player is not an active match player -> target lost
	local st = S.MonsterAI:GetState()
	T.ok(st == "SEARCHING" or st == "LISTENING", "state after losing target: " .. st)
end)
S.MonsterAI:Despawn()

local failures = T.summary()
if failures > 0 then error("service tests failed") end
